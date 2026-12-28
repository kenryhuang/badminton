extends SceneTree
const Receive=preload("support/receive.gd")
const F=preload("res://flight.gd")
const DT:=1./120.
var g
var a
var errors:=0
var trials:=0
var worst_contact:=0.
func _initialize(): call_deferred("run")

func check(ok:bool,msg:String):
	if not ok:
		if errors<10: push_error(msg)
		errors+=1

func tap(key:int):
	var event:=InputEventKey.new()
	event.keycode=key
	event.pressed=true
	g._input(event)
	event.pressed=false
	g._input(event)

func feed(delta:Vector3,auto_move:=false):
	g.reset()
	g.phase=g.PLAY
	g.receiver=0
	g.assist=auto_move
	g.ball=F.shot(Vector3(0,2.42,-5.8),F.CLEAR,-1,0,0,.36)
	g.plan()
	a.position=Vector3(0,0,g.landing.z)-delta
	g.plan()
	Receive.read_ball(g)

func play(track_load:=false):
	var idle:=0.
	var hanging:=0.
	var hip:=Vector3.ZERO
	for i in 500:
		if g.phase!=g.PLAY or g.rally: break
		g.tick(DT,DT)
		if track_load and a.position.y<=.001:
			var next:Vector3=a.to_global(a.rig.get_bone_global_pose(a.bones["Hip"]).origin)
			idle=idle+DT if hip.distance_to(next)<.0001 else 0.
			hip=next
			var shoe:float=a.rig.get_bone_global_pose(a.bones["ShoeR"]).origin.y
			hanging=hanging+DT if shoe>.15 else 0.
			check(idle<.18,"froze between opening and takeoff")
			check(hanging<.5,"held the moving foot off the floor waiting for a clear")
	check(g.rally==1,"missing return")
	if g.rally:
		var error:float=a.to_global(a.sweet_spot).distance_to(g.start)
		worst_contact=maxf(worst_contact,error)
		check(error<.005,"racket missed the shuttle")

# Play the same flight using the live match and the multiball receiver.
# Record the plan before moving, and verify the real strings at contact.
func receive_high(practice:bool,nearby:bool,space:bool,reverse:bool)->Array:
	g.split_only=practice
	if practice:
		g.multi=g.MultiBall.new()
		g.multi.mode=g.MultiBall.ATTACK
	g.reset()
	g.assist=false
	g.phase=g.PLAY
	g.receiver=0
	a.serving=false
	a.position=g.BASE_MARK
	g.ball=F.shot(Vector3(1.14,2.42,-4.85),F.CLEAR,-1,.11,1.,.20)
	g.plan(F.CLEAR)
	if nearby:
		a.position=g.landing.slide(Vector3.UP)-Vector3(.5,0.,0.)
		g.plan(F.CLEAR)
	a.pose(0.)
	Receive.read_ball(g)
	if space: tap(KEY_SPACE)
	var key:=InputEventKey.new()
	key.keycode=KEY_I
	key.pressed=true
	if not nearby and not reverse: tap(KEY_D)
	g._input(key)
	if not nearby and reverse:
		check(not g.on_route() and not g.jump_order and g.locked_hand==0,"shot took over the start")
		g.tick(DT,DT)
		tap(KEY_D)
		tap(KEY_SPACE)
		check(g.slot<0 and not g.jump_order,"stroke before direction armed the jump")
		g._input(key)
	key.pressed=false
	g._input(key)
	if not nearby:
		check(not g.jump_order,"missing final Space")
		tap(KEY_SPACE)
	g.power=.56
	check(g.on_route()!=nearby and g.aim==0.,"start or aim mismatch")
	check(g.jump_order==(space if nearby else true),"incorrect jump choice")
	if not nearby:
		check(a.footwork.china_jump and a.footwork.drive_start>0.,"no automatic split to China jump")
	var plan:=[g.meet,g.intercept,g.planned_hand,g.destination,a.footwork.pattern,a.footwork.split_time]
	play()
	check(g.last_jump==(space if nearby else true),"wrong contact mode")
	g.split_only=false
	return plan

func rear_opening(practice:bool,side:int,direction:int,stroke:int,radius:=1.62,seconds:=0.,rate:=1.):
	g.split_only=practice
	if practice:
		g.multi=g.MultiBall.new()
		g.multi.mode=g.MultiBall.ATTACK
	g.reset()
	g.phase=g.PLAY
	g.assist=false
	g.receiver=0
	a.serving=false
	if practice:
		var source:=Vector3(.15*side,2.48,-4.95)
		g.ball=F.new(source,g.MultiBall.arc(source,Vector3(2.08*side,0,5.96),.14,true))
	else:
		g.ball=F.shot(Vector3(1.14*side,2.42,-4.85),F.CLEAR,-1,.11*side,1.,.20)
	g.plan(F.CLEAR)
	a.position=g.landing.slide(Vector3.UP)-Vector3(1.22*side,0,1.06).normalized()*radius
	a.pose(0.)
	g.plan(F.CLEAR)
	Receive.read_ball(g)
	# On this flatter match feed the high contact needs an earlier split
	# than the control strokes, especially for the round-the-head turn.
	var ticks:=18 if stroke==KEY_I and not practice else 36
	while g.ball.elapsed<ticks*DT: g.tick(DT,DT)
	var close:bool=g.close_ball
	tap(direction)
	var w=a.footwork
	check(g.on_route()!=close and not g.jump_order,"direction alone ordered jump")
	if close: check(a.adjustment!=null,"lost close adjustment")
	if seconds>0.:
		for i in 16: g.tick(rate*seconds/16.,seconds/16.)
	var age:float=w.age
	var before:Vector3=a.position
	tap(stroke)
	check(not g.jump_order,"stroke skipped Space")
	tap(KEY_SPACE)
	var label:=" %d %s+%s practice %s %.3f m %.3f s"%[side,OS.get_keycode_string(direction),char(stroke),practice,radius,seconds]
	check(a.position==before,"teleported on selection"+label)
	if not close: check(w==a.footwork and w.age==age,"replayed split"+label)
	w=a.footwork
	check(g.on_route() and not g.close_ball and a.adjustment==null,"two active routes"+label)
	check(w.china_jump==(side>=0) and w.malay_jump==(side<0) and g.jump_order,"missed opening"+label)
	check(w.straight_jump==(side==0),"wrong rear jump type"+label)
	var line:bool=is_zero_approx(w.route.x) if side==0 else w.route.x*side>0.
	check(g.slot==g.SLOTS.find(stroke) and line and w.route.z>0.,"changed stroke or direction"+label)
	if side<0:
		check(w.left_pivot and w.malay_pad and not w.left_cross and not w.turn_step and g.round_head,"wrong pivot"+label)
	var launch:=Vector3(g.meet-sqrt(2.*g.jump_height/g.JUMP_G),g.jump_height,w.length)
	var tapped:=stroke in [KEY_I,KEY_K]
	if not tapped: g.power=.55
	play(practice)
	var height_ok:bool=a.position.y>(.18 if close else .27)
	if side<0: height_ok=a.position.y>=.18 and a.position.y<=.25
	check(g.last_jump and height_ok and a.struck_hand==1,"not an airborne forehand"+label)
	if tapped:
		var flight=F.new(g.start,g.ball.v)
		while not flight.landed and not flight.hit_net: flight.step()
		check(g.last_power==0. and not flight.hit_net and flight.p.z<0.,"tapped shot failed to cross"+label)
		check(is_zero_approx(g.ball.v.x),"start key steered the shot"+label)
	if side<0: check(a.around_head and w.exchange and a.hit.x<(.0 if close else -.15),"missing overhead exchange"+label)
	for i in 60:
		g.tick(DT,DT)
		if a.position.y<.002: break
	var left:Vector3=a.rig.get_bone_global_pose(a.bones["ShoeL"]).origin
	var right:Vector3=a.rig.get_bone_global_pose(a.bones["ShoeR"]).origin
	var support:=right if side>=0 else left
	var trail:=left if side>=0 else right
	check(a.position.y<.002 and support.y<.119 and trail.y>(.138 if side>=0 else .12),"wrong landing foot"+label)
	g.split_only=false
	return launch

func check_rear_smash(side:int,late:bool,practice:bool)->Array:
	g.split_only=practice
	g.multi=null
	if practice:
		g.multi=g.MultiBall.new()
		g.multi.mode=g.MultiBall.ATTACK
	g.reset()
	g.assist=false
	g.phase=g.PLAY
	g.receiver=0
	a.serving=false
	var lane:=-1 if side<0 else 1
	var src:=Vector3(.15,2.48,-4.95)
	g.ball=F.new(src,g.MultiBall.arc(src,Vector3(lane*2.08,0.,5.96),.14,true))
	g.plan(F.CLEAR)
	a.position=g.landing.slide(Vector3.UP)-Vector3(.54*side,0.,.61)
	a.pose(0.)
	g.plan(F.CLEAR)
	var at:float=g.smash_points.front()[2]-.50 if late else .26
	while g.ball.elapsed<at: g.tick(DT,DT)
	tap(KEY_S if side==0 else (KEY_A if side<0 else KEY_D))
	for i in 8: g.tick(DT,DT)
	tap(KEY_I)
	tap(KEY_SPACE)
	var tag:=" rear smash %d late %s practice %s"%[side,late,practice]
	var plan:=[g.meet,g.intercept,g.destination,g.jump_order]
	check(g.jump_order!=late,"wrong launch decision"+tag)
	var air:=0.
	var dropped:=false
	var rising:=false
	var previous:=Vector3.ZERO
	var guard:=false
	for i in 570:
		g.tick(F.DT,F.DT)
		if g.receiver!=0 or g.phase!=g.PLAY: break
		var left:float=g.meet-g.ball.elapsed
		var shaft:Vector3=a.shape.get_bone_global_pose(a.bones.Grip).basis.y
		if side<0 and left>.27 and left<.39 and a.position.y<=.001 and shaft.y>.85: guard=true
		if a.position.y<=.001: continue
		air=maxf(air,left)
		check(absf(a.stroke_time+left)<.00001,"arm lost contact deadline"+tag)
		if not previous.is_zero_approx():
			check(rad_to_deg(shaft.angle_to(previous))<11.,"racket skipped frames"+tag)
		previous=shaft
		if left>.27 and shaft.y>.85: guard=true
		if left>.155 and shaft.y<-.6: dropped=true
		if left>.02 and left<.05 and dropped and shaft.y>.2: rising=true
	check(g.last_jump!=late and g.rally==1 and a.struck_kind==F.SMASH,"lost smash"+tag)
	if late: check(air==0.,"late hop"+tag)
	else:
		var height_ok:=air>=.18 and air<=.23 if side<0 else air>.32
		check(height_ok and guard and dropped and rising,"incomplete swing"+tag)
		check(a.hit.z<-.19 and a.to_global(a.sweet_spot).distance_to(g.start)<.003,"rear contact"+tag)
	g.split_only=false
	g.multi=null
	return plan

func check_smash_support():
	# With the same flight and time left a balanced stance can load,
	# but a displaced centre or two suspended shoes cannot.
	g.assist=false
	feed(Vector3(0.,0.,.60),false)
	a.pose(0.)
	var sample:Array=g.smash_points.front()
	var p:Vector3=sample[0]
	var mark:=Vector3(p.x-.35,0.,p.z+.22)
	var rise:=sqrt(2.*(p.y-g.jump_base(0))/g.JUMP_G)
	g.ball.elapsed=sample[2]-rise+a.LOAD_START-.035
	var margin:=func():return g.smash_margin(0,p,sample[2],mark,0.,-a.LOAD_START)
	check(margin.call()>0.,"balanced takeoff rejected")
	a.weight_offset=Vector3.BACK*a.MAX_TRANSFER
	check(margin.call()<0.,"ignored weight transfer before takeoff")
	a.weight_offset=Vector3.ZERO
	var hip:int=a.bones.Hip
	var original:Vector3=a.rig.get_bone_pose_position(hip)
	a.rig.set_bone_pose_position(hip,original+Vector3.UP*.15)
	check(margin.call()<0.,"loaded before the feet came down")
	a.rig.set_bone_pose_position(hip,original)
	check(g.smash_margin(0,p,sample[2],mark+Vector3.FORWARD*.55,0.,-a.LOAD_START)<0.,"accepted contact behind hips")

func check_deep_smash():
	# The same deep feed can be taken after a retreat, but there is
	# no room to chase it with a single backward hop and still land.
	for at in [.86,1.05,1.54]:
		# At 1.05 the old planner lowered contact to squeeze in a jump.
		var early:bool=at<1.
		g.assist=false
		g.reset()
		g.phase=g.PLAY
		g.receiver=0
		a.serving=false
		var src:=Vector3(.15,2.48,-4.95)
		g.ball=F.new(src,g.MultiBall.arc(src,Vector3(2.08,0.,6.59),.14,true))
		g.plan(F.CLEAR)
		a.position=g.landing.slide(Vector3.UP)-Vector3.BACK*1.78
		a.pose(0.)
		g.plan(F.CLEAR)
		while g.ball.elapsed<at: g.tick(F.DT,F.DT)
		tap(KEY_S)
		for i in 17: g.tick(F.DT,F.DT)
		tap(KEY_I)
		tap(KEY_SPACE)
		check(not a.footwork.china_jump and g.jump_order==early,"unsafe deep jump or missed retreat")
		play()
		check(g.last_jump==early and a.hit.z<0.,"forced a deep contact behind the hips")

func close_rear_limits():
	g.split_only=false
	for scenario in ["inner","edge","front","level","wrong","direct","middle","reverse","straight","auto"]:
		g.reset()
		g.phase=g.PLAY
		g.assist=scenario=="auto"
		g.receiver=0
		a.serving=false
		var src:=Vector3(.15,2.48,-4.95)
		var goal:=Vector3(1.2,0.,3.9 if scenario=="middle" else 5.96)
		g.ball=F.new(src,g.MultiBall.arc(src,goal,.14,true))
		g.plan(F.CLEAR)
		var gap:=Vector3(.6,0.,.5)
		match scenario:
			"inner": gap*=.5
			"edge": gap=gap.normalized()*a.INNER_RADIUS
			"front": gap.z=-.1
			"level": gap.z=0.
			"straight": gap=Vector3.BACK*.85
		a.position=g.landing.slide(Vector3.UP)-gap
		a.pose(0.)
		g.plan(F.CLEAR)
		Receive.read_ball(g)
		check(g.close_ball and not g.high_points.is_empty(),"invalid high feed "+scenario)
		if scenario=="reverse":
			var held:=InputEventKey.new()
			held.keycode=KEY_J
			held.pressed=true
			g._input(held)
			g.tick(DT,DT)
			tap(KEY_RIGHT)
			held.pressed=false
			g._input(held)
		else:
			if scenario!="direct": tap(KEY_A if scenario=="wrong" else (KEY_S if scenario=="straight" else KEY_D))
			tap(KEY_J)
		if scenario=="reverse": check(g.aim>0. and not a.adjustment,"aim key moved feet")
		if scenario=="straight": tap(KEY_SPACE)
		var jump:bool=scenario=="straight"
		check(g.jump_order==jump and a.footwork.china_jump==jump,"incorrect rear trigger "+scenario)
		if jump:
			check(g.aim==0. and g.depth_aim==0.,"opening key changed shot direction")
			play()

# Exercise the live input path at both sides of the two coverage circles.
# The opening key can be released well before the player asks to jump.
func rear_match(gap:Vector3,direction:int,stroke:int,depth:float):
	g.split_only=false
	g.multi=null
	g.reset()
	g.assist=false
	g.phase=g.PLAY
	g.receiver=0
	a.serving=false
	var src:=Vector3(.15,2.48,-4.95)
	var goal:=Vector3(gap.x,0.,depth)
	g.ball=F.new(src,g.MultiBall.arc(src,goal,.14,true))
	g.plan(F.CLEAR)
	a.position=g.landing.slide(Vector3.UP)-gap
	a.pose(0.)
	g.plan(F.CLEAR)
	Receive.read_ball(g)
	tap(direction)
	var label:=str([gap,direction,stroke])
	check(g.rear_direction,"unrecognized rear start "+label)
	tap(KEY_SPACE)
	for i in 14: g.tick(DT,DT)
	tap(stroke)
	for i in 12: g.tick(DT,DT)
	check(g.rear_chord and not g.jump_order,"early Space queued a jump "+label)
	var before:Vector3=a.position
	tap(KEY_SPACE)
	var w=a.footwork
	check(g.jump_order and a.position==before,"missed jump or moved at selection "+label)
	check(w.malay_jump==(gap.x<0.) and w.china_jump==(gap.x>=0.) and w.straight_jump==(gap.x==0.),"wrong jump "+label)
	check(g.slot==g.SLOTS.find(stroke) and g.aim==0. and g.depth_aim==0.,"lost shot "+label)
	if w.china_jump:
		var end:Vector3=w.origin+w.route*w.china_distance(w.land_at+w.air_brake)
		check(absf(end.x)<=3.17 and end.z<=7.15,"jump could not brake "+label)
	play()
	check(g.last_jump and a.struck_hand==1,"missed airborne forehand "+label)

func china_limits():
	var gap:=Vector3(1.22,0,1.06)
	for scenario in ["inside","distant","assisted","late","wrong","sideline","low"]:
		var target:=gap
		if scenario=="inside": target=gap.normalized()*a.INNER_RADIUS
		if scenario=="distant": target=Vector3(2.32,0,1.15)
		feed(target,scenario=="assisted")
		if scenario in ["sideline","low"]:
			var source:=Vector3(.15,2.48,-4.95)
			var goal:=Vector3(2.57 if scenario=="sideline" else 1.2,0,5.5)
			g.ball=F.new(source,g.MultiBall.arc(source,goal,.14,scenario!="low"))
			a.position=goal-Vector3(1.87,0,.6)
			g.plan()
			Receive.read_ball(g)
			if scenario=="low": check(g.high_points.is_empty(),"low feed was high")
		if scenario!="assisted": tap(KEY_A if scenario=="wrong" else KEY_D)
		if scenario=="late":
			for i in 24: g.tick(DT,DT)
		tap(KEY_J)
		check(not g.jump_order and not a.footwork.china_jump,"unexpected jump: "+scenario)

func run():
	g=load("res://main.tscn").instantiate()
	root.add_child(g)
	g.set_physics_process(false)
	g.set_process(false)
	a=g.players[0]
	for practice in [false,true]:
		rear_opening(practice,0,KEY_S,KEY_I,.60)
		rear_opening(practice,0,KEY_DOWN,KEY_K,1.25,.117)
		for stroke in [KEY_I,KEY_J,KEY_K,KEY_L,KEY_O]:
			rear_opening(practice,0,KEY_S,stroke,2.10,.140)
		rear_opening(practice,0,KEY_S,KEY_J,2.10,.141)
		for side in [-1,1]:
			var key:=KEY_A if side<0 else KEY_D
			var short_jump=rear_opening(practice,side,key,KEY_I,.461)
			var long_jump=rear_opening(practice,side,key,KEY_I,1.40)
			check(short_jump.x>long_jump.x and short_jump.y<long_jump.y and short_jump.z<long_jump.z,"fixed jump for different landings")
			rear_opening(practice,side,KEY_S,KEY_J,.95,.067)
			rear_opening(practice,side,key,KEY_K,1.50,.067)
			for direction in [KEY_S,KEY_A if side<0 else KEY_D]:
				for stroke in [KEY_J,KEY_K,KEY_L,KEY_I,KEY_O]:
					rear_opening(practice,side,direction,stroke,1.62,.067 if direction==KEY_S else 0.)
			for rate in [1.,.25]:
				rear_opening(practice,side,key,KEY_J,1.10,.139,rate)
				rear_opening(practice,side,KEY_S,KEY_J,1.10,.140,rate)
				rear_opening(practice,side,KEY_S,KEY_I,1.10,.141,rate)
				rear_opening(practice,side,KEY_S,KEY_J,2.25,.139,rate)
				rear_opening(practice,side,KEY_S,KEY_I,2.25,.141,rate)
	for side in [-1,0,1]:
		for late in [false,true]:
			var live:=check_rear_smash(side,late,false)
			check(live==check_rear_smash(side,late,true),"different live and multiball jump plans")
	check_smash_support()
	check_deep_smash()
	close_rear_limits()
	for side in [-1,0,1]:
		var key:=KEY_A if side<0 else (KEY_D if side>0 else KEY_S)
		rear_match(Vector3(.16*side,0.,.15),key,KEY_I,4.)
		rear_match(Vector3(.62*side,0.,.46),KEY_DOWN,KEY_K,4.)
		rear_match(Vector3(1.46*side,0.,2.29),KEY_S,KEY_I,5.48)
		if side!=0: rear_match(Vector3(1.65*side,0.,.12),key,KEY_I,4.)
	rear_match(Vector3.BACK*2.7,KEY_S,KEY_I,5.89)
	china_limits()
	for nearby in [false,true]:
		for space in [false,true]:
			var match_plan:=receive_high(false,nearby,space,false)
			check(match_plan==receive_high(true,nearby,space,false),"practice changed shot or movement")
	check(receive_high(false,false,false,true)==receive_high(true,false,false,true),"reverse chord mismatch")
	for side in [-1,1]:
		for auto_move in [true,false]:
			for gap in [.8,1.49,1.55,2.15,2.70,3.03]:
				feed(Vector3(side*gap,0,0),auto_move)
				var start:Vector3=a.position
				var far:bool=gap>a.reach_radius
				if far and not auto_move: tap(KEY_A if side<0 else KEY_RIGHT)
				var w=a.footwork
				check(g.on_route()==far,"wrong start for "+str(gap))
				tap(KEY_J)
				tap(KEY_F)
				check(w==a.footwork and not g.jump_order,"F overrode route")
				for i in 6: g.tick(DT,DT)
				check(a.position.is_equal_approx(start),"ran before split")
				play()
				check((a.position.distance_to(start)>.01)==far,"wrong movement for "+str(gap))
				trials+=1
	feed(Vector3(2.2,0,0))
	tap(KEY_I)
	tap(KEY_F)
	tap(KEY_SPACE)
	check(not g.jump_order and not g.on_route(),"shot alone ordered a jump")
	for i in 300: g.tick(DT,DT)
	check(a.position.x< -2.1 and g.rally==0,"F bypassed the direction")
	feed(Vector3(2.2,0,0))
	g.receiver=1
	tap(KEY_I)
	tap(KEY_F)
	tap(KEY_SPACE)
	g.receiver=0
	g.plan()
	for i in 180: g.tick(DT,DT)
	check(not g.jump_order and not g.on_route() and a.position.x< -2.1,"queued move at reply")
	a.height_m=1.6
	a.step_ratio=.8
	check(is_equal_approx(a.step_limit(),1.28),"height based limit")
	a.height_m=2.05
	a.step_ratio=1.1
	check(a.step_limit()==1.8,"absolute maximum")
	print("Cases ",trials," contact ",worst_contact)
	print("Step tests failed: ",errors)
	quit(mini(1,errors))
