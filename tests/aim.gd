extends SceneTree
const Receive=preload("support/receive.gd")
const F=preload("res://flight.gd")
const DT=1.0/120
var g
var errors:=0
func _initialize(): call_deferred("run")

func check(ok:bool,label:String):
	if not ok:
		errors+=1
		push_error(label)

func key(code:int,pressed:=true,shift:=false):
	var event:=InputEventKey.new()
	event.keycode=code
	event.pressed=pressed
	event.shift_pressed=shift
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func tap(code:int):
	key(code)
	key(code,false)

func incoming():
	g.server=1
	g.reset()
	g.random.seed=157
	g.phase=g.PLAY
	g.receiver=0
	g.players[0].position=Vector3(0,0,3.6)
	var p:=Vector3(0,2.42,-4.5)
	g.ball=F.shot(p,F.CLEAR,-1,.07,0,.5)
	g.plan()
	Receive.read_ball(g)

func take_shot(direction:int,high:=false)->Vector3:
	incoming()
	if high: key(KEY_SHIFT,true,true)
	key(KEY_J,true,high)
	if high: key(KEY_SHIFT,false)
	var expected:=F.CLEAR if high else F.FLAT_CLEAR
	check(g.charging and g.selected==expected,"wrong J selection after modifier release")
	for i in 36: g.tick(DT,DT)
	key(KEY_J,false)
	if direction:
		key(direction)
		for i in 56: g.tick(DT,DT)
		key(direction,false)
	g.update_aim_preview(1)
	check(not g.charging and g.aim_kind==expected,"clear preview lost shot or charge")
	check(g.aim_path.size()>2,"missing prediction")
	var preview:Vector3=g.aim_velocity
	var contact:Vector3=g.aim_path[0]
	var predicted:Vector3=g.aim_path[-1]
	for i in 500:
		if g.receiver!=0 or g.phase!=g.PLAY: break
		g.tick(DT,DT)
	check(g.receiver==1 and g.rally==1,"no contact")
	check(g.players[0].struck_kind==expected,"clear changed before contact")
	check(g.slot<0 and g.aim==0 and g.depth_aim==0 and g.steer_keys.is_empty(),"aim leaked")
	check(is_equal_approx(g.last_power,.5),"adjusting aim changed power")
	check(contact.distance_to(g.start)<.04 and predicted.distance_to(g.landing)<.05,"preview geometry differs from actual shot")
	check(preview.is_equal_approx(g.ball.v) and is_equal_approx(g.launch,preview.length()*3.6),"preview velocity")
	print("launch ",direction," yaw %.2f elevation %.2f landing "%[rad_to_deg(atan2(g.ball.v.x,-g.ball.v.z)),g.pitch],g.landing)
	return Vector3(g.landing.x,-g.landing.z,g.launch/3.6)

func check_geometry():
	var point:=Vector3(.3,2.37,4.)
	var player=g.players[0]
	g.reset()
	g.phase=g.PLAY
	g.receiver=0
	g.assist=true
	player.position=Vector3(0.,0.,4.4)
	var normal:Vector3=g.shot_direction(0,point,F.SMASH,.3,0.,false)
	player.position.z=5.1
	var front:Vector3=g.shot_direction(0,point,F.SMASH,.3,0.,false)
	player.position=Vector3(-.9,0.,4.4)
	var wide:Vector3=g.shot_direction(0,point,F.SMASH,.3,0.,false)
	player.position=Vector3(0.,0.,3.)
	var late:Vector3=g.shot_direction(0,point,F.SMASH,.3,0.,false)
	check(front.y<normal.y and normal.y<wide.y and wide.y<late.y and late.y<0.,"contact geometry lost the smash angle")
	check(is_equal_approx(atan2(front.x,-front.z),atan2(late.x,-late.z)),"stance changed horizontal aim")
	g.assist=false
	check(late.is_equal_approx(g.shot_direction(0,point,F.SMASH,.3,0.,false)),"assist changed a real contact")
	var mirror:=Vector3(-1,1,-1)
	g.players[1].position=player.position*mirror
	check(g.shot_direction(1,point*mirror,F.SMASH,-.3,0.,false).is_equal_approx(late*mirror),"AI contact differs from player")

# Fix the shuttle and vary only the centre of support, including a wide
# reach where using max(lateral, rear) used to hide small changes in depth.
func check_rear_contact():
	g.reset()
	g.phase=g.PLAY
	g.receiver=0
	g.assist=false
	var a=g.players[0]
	var point:=Vector3(.3,2.40,3.)
	for width in [.3,1.1]:
		for aim in [-1.,0.,1.]:
			var peak:=0.
			var distance:=0.
			var pitch:=-90.
			for depth in [0.,.25,.50,.75,1.]:
				a.weight_offset=Vector3(0.,0.,depth*.20)
				a.position=point-Vector3(width,point.y,depth)-a.weight_offset
				var clear=g.stroke_flight(0,point,F.CLEAR,.5,0.,aim,false)
				var smash=g.stroke_flight(0,point,F.SMASH,.5,0.,aim,false)
				var angle:=rad_to_deg(asin(smash.v.normalized().y))
				check(is_equal_approx(clear.v.length(),F.launch_speed(F.CLEAR,.5)) and is_equal_approx(smash.v.length()*3.6,300.),"lean changed launch speed")
				check(angle>pitch and angle<0.,"rear smash did not flatten")
				for shot in [clear,smash]:
					while not (shot.landed or shot.hit_net) and shot.elapsed<5.: shot.step()
				check(clear.peak>peak,"rear clear did not rise")
				check(smash.landed and -smash.p.z>distance,"rear smash could still hit short")
				peak=clear.peak
				distance=-smash.p.z
				pitch=angle
				if width==.3:
					print("Aim %.1f, behind %.2f m, clear apex %.2f m, smash %.2f deg, depth %.2f m"%[aim,depth,peak,pitch,distance])
	g.reset()

func check_swing_time():
	# Use the same clear at half power to isolate swing timing.
	var early:=Vector3.ZERO
	for wait in [0.,2.1,2.4]:
		g.server=1
		g.reset()
		g.assist=false
		g.phase=g.PLAY
		g.receiver=0
		g.players[0].position=Vector3(0,0,5.15)
		var feed=F.shot(Vector3(.3,2.42,-4.5),F.CLEAR,-1,0.,0.,.5)
		g.ball=feed
		g.plan()
		for i in roundi(wait/F.DT): g.tick(F.DT,F.DT)
		Receive.read_ball(g)
		key(KEY_J,true,true)
		key(KEY_J,false,true)
		g.power=.5
		var ready:float=feed.elapsed+g.FORWARD_SWING
		g.update_aim_preview(1.)
		var preview:Vector3=g.aim_velocity
		if wait==2.4: check(g.aim_path.is_empty(),"expired contact still shown")
		for i in 700:
			if g.rally or g.phase!=g.PLAY: break
			g.tick(F.DT,F.DT)
		if wait==2.4:
			check(g.rally==0 and feed.landed,"late swing rescued a landed shuttle")
			continue
		check(g.rally==1 and feed.elapsed>=ready and g.start==feed.p,"strike before swing or away from shuttle")
		var high_kind:=F.CLEAR if wait==0. else F.HIGH_LIFT
		check(g.players[0].struck_kind==high_kind and is_equal_approx(g.launch,F.launch_speed(high_kind,.5)*3.6),"wrong high shot or launch power")
		check(preview.is_equal_approx(g.ball.v),"timed return differs from preview")
		if wait==0.:
			early=g.start
		else:
			check(g.start.y<early.y-.3 and g.start.z>early.z and g.pitch>=46.5,"late low contact did not lift high")

func jump_shot(side:int,mode:int,horizontal:int,vertical:=0,radius:=0.,charge:=.62)->Dictionary:
	g.split_only=mode!=0
	if mode:
		g.multi=g.MultiBall.new()
		g.multi.mode=mode
	g.reset()
	g.phase=g.PLAY
	g.receiver=0
	g.assist=false
	var a=g.players[0]
	a.serving=false
	var lane:=1 if side==0 else side
	g.ball=F.shot(Vector3(1.14*lane,2.42,-4.85),F.CLEAR,-1,.11*lane,1.,.20)
	g.plan(F.CLEAR)
	var gap:=Vector3(side*1.22,0,1.06)
	a.position=g.landing.slide(Vector3.UP)-(gap.normalized()*radius if radius>0. else gap)
	a.pose(0.)
	g.plan(F.CLEAR)
	Receive.read_ball(g)
	var start:=KEY_A if side<0 else KEY_D
	if side==0 and radius>0.:
		key(KEY_S)
	elif side!=0:
		key(start)
		key(KEY_S)
	tap(KEY_K if mode==g.MultiBall.DROPS else KEY_I)
	tap(KEY_SPACE)
	g.power=charge
	for frame in 240:
		g.tick(DT,DT)
		if a.position.y>.03 or g.rally: break
	var tag:=" side %d mode %d keys %d %d radius %.2f"%[side,mode,horizontal,vertical,radius]
	check(g.jump_order and a.position.y>.03 and g.aim==0. and g.depth_aim==0.,"launch changed aim"+tag)
	if side!=0 or radius>0.:
		if side!=0: key(start,false)
		key(KEY_S,false)
	if horizontal: key(horizontal)
	if vertical: key(vertical)
	for i in 9: g.tick(DT,DT)
	if horizontal: key(horizontal,false)
	if vertical: key(vertical,false)
	if horizontal: check(absf(g.aim)>.25,"air steering delayed"+tag)
	if vertical: check(absf(g.depth_aim)>.25,"air depth delayed"+tag)
	g.update_aim_preview(1.)
	var preview:Vector3=g.aim_velocity
	for i in 80:
		if g.rally: break
		g.tick(DT,DT)
	check(g.rally==1 and g.last_jump and is_equal_approx(g.last_power,charge),"jump or power changed"+tag)
	check(preview.is_equal_approx(g.ball.v),"jump preview mismatch"+tag)
	if charge==0.:
		var flight=F.new(g.start,g.ball.v)
		while not flight.landed and not flight.hit_net: flight.step()
		check(flight.landed and flight.p.z<0.,"tapped jump did not cross"+tag)
	check(g.aim==0. and g.depth_aim==0. and g.steer_keys.is_empty(),"air aim leaked into recovery"+tag)
	var result:={"contact":g.start,"velocity":g.ball.v,"pitch":g.pitch}
	for i in 75:
		g.tick(DT,DT)
		if a.position.y<.001: break
	result.plant=a.position
	g.split_only=false
	return result

func check_air_aim():
	for mode in [0,g.MultiBall.DROPS]:
		var back:=jump_shot(0,mode,0,0,1.8,0.)
		var angled:=jump_shot(0,mode,KEY_A,KEY_UP,1.8,0.)
		check(is_zero_approx(back.velocity.x) and angled.velocity.x<0. and angled.pitch>back.pitch,"straight rear jump aim")
		check(back.contact==angled.contact and back.plant==angled.plant,"steering displaced rear jump")
	var net:=Vector3(1.,2.8,1.)
	check(F.bearing(net,F.CROSS,0.)<0. and F.bearing(net,F.CROSS,0.,true)==0.,"jump changed ground cross")
	for side in [-1,0,1]:
		if side!=0:
			for radius in [.60,1.25]:
				var shot:=jump_shot(side,0,KEY_A,KEY_UP,radius)
				check(shot.velocity.x<0.,"close jump ignored steering")
		for mode in [0,g.MultiBall.ATTACK,g.MultiBall.DROPS]:
			var straight:=jump_shot(side,mode,0)
			var left:=jump_shot(side,mode,KEY_A,KEY_UP)
			var right:=jump_shot(side,mode,KEY_RIGHT,KEY_S)
			check(is_zero_approx(straight.velocity.x),"jump did not go straight")
			check(left.velocity.x<0. and right.velocity.x>0.,"air steering lost")
			check(left.pitch>straight.pitch and right.pitch<straight.pitch,"air depth reversed")
			for shot in [left,right]:
				check(shot.contact==straight.contact and shot.plant==straight.plant,"steering moved the jump")

func check_short_j():
	var a=g.players[0]
	g.reset()
	for z in [.45,.8,1.4,2.17,2.18,2.6,3.1,3.4,3.65,5.]:
		for y in [.55,1.15,1.85]:
			var p:=Vector3(.4,y,z)
			var kind:=F.choose(1,p,Vector3.DOWN)
			var last:=0.
			for q in [0.,.05,.10,.15,.20,.30,.40,.60,.80,1.]:
				var speed:float=g.stroke_speed(0,kind,q,1,p)
				check(speed>last,"lost J power control "+str([p,q]))
				last=speed
				if z>=3.65 or q==1.:
					check(is_equal_approx(speed,F.launch_speed(kind,q)),"rear or maximum J speed changed")
	# Exercise actual key presses and compare the preview to the live stroke.
	for trial in [[F.DROP,.0,F.LIFT],[F.DRIVE,.14,F.LIFT],[F.DROP,.46,F.PUSH],[F.DROP,.0,F.HIGH_LIFT]]:
		var feed:int=trial[0]
		var high:bool=trial[2]==F.HIGH_LIFT
		for side in [-1,1]:
			g.reset()
			g.assist=false
			g.receiver=0
			g.phase=g.PLAY
			a.serving=false
			a.position=Vector3((-.55 if trial[2]==F.PUSH else -1.65)*side,0.,3.70)
			a.pose(0.)
			if trial[1]==0.:
				g.ball=F.shot(Vector3(0.,2.42,-4.5),feed,-1,0.,0.,.60)
			else:
				var source:=Vector3(.2,1.4,-1.6)
				var v:=preload("res://multiball.gd").arc(source,Vector3(0.,.02,3.65),trial[1])
				g.ball=F.new(source,v)
			g.plan(feed)
			Receive.read_ball(g)
			if not g.close_ball: tap(KEY_W)
			key(KEY_J,true,high)
			for i in 14: g.tick(F.DT,F.DT)
			key(KEY_J,false,high)
			g.update_aim_preview(1.)
			var velocity:Vector3=g.aim_velocity
			var predicted:Vector3=g.aim_path[-1]
			for i in 520:
				if g.rally or g.phase!=g.PLAY: break
				g.tick(F.DT,F.DT)
			var tag:=" "+str([trial,side,g.start,F.NAMES[a.struck_kind],g.landing])
			check(g.rally==1 and a.struck_kind==trial[2],"wrong J return"+tag)
			if trial[2]==F.LIFT: check(-g.landing.z>5.1 and -g.landing.z<6.6,"short J depth"+tag)
			if trial[2]==F.PUSH: check(g.pitch<15. and -g.landing.z>3.5,"short push"+tag)
			if high: check(g.pitch>46.5 and -g.landing.z>3.5,"underhand clear"+tag)
			check(velocity.is_equal_approx(g.ball.v),"J launch differs from preview"+tag)
			check(predicted.distance_to(g.landing)<.05,"short J prediction"+tag)
			check(is_equal_approx(g.last_power,14.*F.DT/g.CHARGE_SECONDS),"charge clock"+tag)

func check_lift_clearance():
	g.reset()
	var rating:float=g.players[0].power_rating
	g.energy[0]=0.
	g.players[0].power_rating=54
	for slot in [1,F.HIGH_CLEAR_SLOT]:
		g.slot=slot
		for z in [.02,.45,1.97,6.68]:
			if slot==1 and z>2.: continue
			for y in [.08,1.20,1.81]:
				var p:=Vector3(1.3,y,z)
				var kind:=F.choose(slot,p,Vector3.DOWN)
				for depth in [-1.,1.]:
					for power in [0.,.1,1.]:
						var b=g.stroke_flight(0,p,kind,power,-1.,depth,true,-1)
						var net_x:float=p.x-p.z*b.v.x/b.v.z
						while b.net_height<0. and not b.landed and b.elapsed<5.: b.step()
						check(not b.hit_net and b.net_height>=F.tape(net_x)+.05,"low pickup into tape "+str([p,kind,power,depth]))
	g.players[0].power_rating=rating
	g.reset()

func run():
	g=load("res://main.tscn").instantiate()
	root.add_child(g)
	g.set_physics_process(false)
	g.set_process(false)
	g.assist=false
	incoming()
	var x:float=g.players[0].position.x
	key(KEY_A)
	g.tick(DT,DT)
	key(KEY_A,false)
	check(g.wrong_step!=null and g.players[0].position.x==x,"wrong read must split before moving")
	for i in 65:
		if g.wrong_step==null: break
		g.tick(DT,DT)
	check(g.players[0].position.x<x and g.aim==0,"before selection")
	# Isolate aim on a ball covered without a step.
	g.players[0].position=g.landing.slide(Vector3.UP)
	g.plan()
	Receive.read_ball(g)
	x=g.players[0].position.x
	tap(KEY_J)
	var hand:int=g.locked_hand
	tap(KEY_D)
	tap(KEY_W)
	check(is_equal_approx(g.aim,.08) and is_equal_approx(g.depth_aim,.08),"fine diagonal tap")
	var first:float=g.aim
	key(KEY_D)
	for i in 26: g.tick(DT,DT)
	key(KEY_D,false)
	check(g.aim>first and g.locked_hand==hand and g.players[0].position.x==x,"steering moved player")
	tap(KEY_BACKSPACE)
	check(not g.aiming() and g.depth_aim==0 and g.aim==0,"cancel")
	# Cancellation must release the old aim, including held directions.
	tap(KEY_J)
	tap(KEY_SHIFT)
	check(g.foot_phase==g.FootPhase.WAIT,"cancel did not reset start")
	var before:Vector3=g.players[0].position
	key(KEY_L)
	key(KEY_D)
	key(KEY_W)
	for i in 24: g.tick(DT,DT)
	check(g.players[0].position==before and g.aim>.25 and g.depth_aim>.25,"held keys did not transfer to aim")
	key(KEY_L,false)
	key(KEY_D,false)
	key(KEY_W,false)
	var held_power:float=g.power
	var held_aim:float=g.aim
	var held_depth_aim:float=g.depth_aim
	tap(KEY_S)
	tap(KEY_A)
	check(g.power==held_power and g.depth_aim<held_depth_aim and g.aim<held_aim,"release must lock power only")
	var line:float=g.aim
	key(KEY_UP)
	for i in 4: g.tick(DT,DT)
	key(KEY_UP,false)
	check(g.aim==line and g.depth_aim>held_depth_aim-.08 and g.players[0].position==before,"arrows should steer without moving after selection")
	tap(KEY_BACKSPACE)
	g.assist=true
	incoming()
	tap(KEY_J)
	tap(KEY_RIGHT)
	tap(KEY_DOWN)
	check(is_equal_approx(g.aim,.08) and is_equal_approx(g.depth_aim,-.08),"arrow tap too coarse")
	g.update_aim_preview(1.)
	check(is_equal_approx(rad_to_deg(atan2(g.aim_velocity.x,-g.aim_velocity.z)),1.28),"clear tap yaw")
	tap(KEY_LEFT)
	tap(KEY_UP)
	check(is_zero_approx(g.aim) and is_zero_approx(g.depth_aim),"tap recovery")
	var center:=take_shot(0)
	var high:=take_shot(0,true)
	check(center.y>high.y+.7 and center.z<high.z,"flat clear should carry further at lower speed")
	var left:=take_shot(KEY_A)
	var right:=take_shot(KEY_D)
	var up:=take_shot(KEY_W)
	var down:=take_shot(KEY_S)
	check(left.x< -1.8 and right.x>1.8,"left/right landing")
	check(up.y>center.y+.18 and down.y<center.y-1,"deep and short targets")
	check(is_equal_approx(up.z,down.z) and is_equal_approx(center.z,right.z),"aim changed launch speed")
	check(take_shot(KEY_LEFT).is_equal_approx(left) and take_shot(KEY_UP).is_equal_approx(up),"arrow steering")
	g.server=0
	g.reset()
	key(KEY_J)
	for i in 36: g.tick(DT,DT)
	tap(KEY_W)
	key(KEY_J,false)
	key(KEY_D)
	for i in 32:
		g.tick(DT,DT)
		if g.phase==g.PLAY: break
	key(KEY_D,false)
	check(-g.landing.z>4.75 and g.ball.v.x>0,"steer through serve windup")
	tap(KEY_K)
	tap(KEY_A)
	for i in 600:
		g.tick(DT,DT)
		if g.receiver==0: break
	Receive.read_ball(g)
	check(g.receiver==0 and g.slot==2 and g.aim<0 and g.locked_hand!=0,"preselection lost at AI hit")
	g.reset()
	for kind in F.DATA.size():
		var origin:=Vector3(.3,1.7,1.5 if kind in [F.CROSS,F.NET,F.BLOCK,F.KILL,F.LIFT] else 4.0)
		g.aim=-1
		var v1:Vector3=g.player_flight(origin,kind,.5).v
		g.aim=1
		var v2:Vector3=g.player_flight(origin,kind,.5).v
		check(v1.x<0 and v2.x>0,"steering ignored for "+F.NAMES[kind])
	check_geometry()
	check_rear_contact()
	check_swing_time()
	check_air_aim()
	check_short_j()
	check_lift_clearance()
	print("Aim tests failed: ",errors)
	quit(mini(1,errors))
