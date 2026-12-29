extends SceneTree
const Receive=preload("support/receive.gd")
const M=preload("res://multiball.gd")
const F=preload("res://flight.gd")
const DT:=1./120.
var g
var errors:=0

func _initialize(): call_deferred("run")
func check(ok:bool,why:String):
	if ok: return
	errors+=1
	if errors<=10: push_error(why)

func tap(k:int,shift:=false):
	var e:=InputEventKey.new()
	e.keycode=k
	e.shift_pressed=shift
	e.pressed=true
	g._input(e)
	e.pressed=false
	g._input(e)

func feed_set(mode:int):
	var m=M.new()
	m.rng.seed=239+mode
	m.mode=mode
	var lanes:={}
	var count:=6 if mode==4 else (4 if mode in [3,6] else 2)
	for i in count:
		m.choose_feed()
		lanes[m.label]=true
		var f=F.new(m.source,m.feed_velocity(m.source))
		var at_mid:=Vector3.ZERO
		for j in 900:
			f.step()
			if f.p.z>3.15 and at_mid==Vector3.ZERO: at_mid=f.p
			if f.landed or f.hit_net: break
		check(f.landed and not f.hit_net and not F.Court.singles_out(f.p),"illegal feed "+m.label)
		if mode in [6,7]:
			check(absf(at_mid.x-m.target.x)<.09,"wrong drive or smash lane")
			if mode==6: check(f.peak<=m.source.y+.01,"rising smash")
		else:
			check(f.p.distance_to(m.target)<.08,"missed feed "+m.label)
		if mode in [1,2,5,8]: check(f.peak>4. and f.p.z>5.5,"short clear")
	check(lanes.size()==count,"missing directions "+str(mode))

func slice_targets():
	var m=g.multi
	for mode in [M.DROPS,M.FOUR,M.SIX]:
		m.mode=mode
		for origin in [Vector3(-1.97,2.4,5.45),Vector3(1.97,2.4,5.45),Vector3(2.,3.1,2.2)]:
			var previous_speed:=0.
			var previous_depth:=INF
			for q in [0.,.25,.5,.75,1.]:
				var target:Vector3=m.control_target(origin,-1.,F.SLICE,q)
				var f=g.stroke_flight(0,origin,F.SLICE,q,-1.,0.,true,1)
				check(f.v.length()>previous_speed,"stronger guided slice lost speed")
				previous_speed=f.v.length()
				while not f.landed and not f.hit_net and f.elapsed<3.: f.step()
				if mode==M.DROPS and q==1.:
					check(f.hit_net,"guided lane erased overhit slice risk")
					continue
				if mode==M.DROPS and q==.75 and f.hit_net: continue
				if mode==M.DROPS and q>.6:
					check(f.landed and -f.p.z<previous_depth,"firm drill slice carried too far")
					continue
				check(f.landed and f.p.distance_to(target)<.05,"slice missed training marker")
				check(Vector2(f.v.x,f.v.z).length()>-.20*f.v.y,"guided slice stalled before landing")
				if mode==M.DROPS: check(-f.p.z<previous_depth,"heavy slice must finish closer to the net")
				else: check(absf(f.p.z+1.36)<.05,"slice moved fixed training target")
				previous_depth=-f.p.z
	m.mode=M.MENU

func session(i:int,first_lane:=-1):
	tap(KEY_1+i-1)
	var m=g.multi
	check(m.mode==i and g.phase==g.READY,"select "+str(i))
	m.rng.seed=873
	if first_lane>=0:
		# The first feed is drawn before the seed is set. Exercise both
		# the straight and cross-court O, then check the following K.
		m.bag.assign([first_lane])
		m.choose_feed()
		m.bag.append(1-first_lane)
	var net:=false
	var returns:=0
	var prev:=0
	var stopped:=false
	for j in 3300:
		g.tick(DT,DT)
		if m.fixed() and g.players[1].position.distance_to(m.station())>.002: stopped=true
		if g.phase==g.PLAY and g.receiver==0 and g.slot==-1:
			check(g.landing.z>.10 and not F.Court.singles_out(g.landing),"bad feed in "+str(i))
			if i==8:
				if m.kind==F.BLOCK: net=true
				check((m.kind==F.BLOCK)==m.net_follow,"combination phase")
			if i==4 and m.kind==F.BLOCK:
				check(g.intercept.z>2.50 and g.intercept.y<1.60,"waist intercepted too early")
			var slot:int=[0,1,2,2,2,4,2,3,2 if m.net_follow else 4][i]
			if (i==2 and returns%2==1) or i==4: slot=5
			tap(g.SLOTS[slot])
			g.power=.64 if i==1 else .5
			if i in [1,7,8]: g.aim=-.55*signf(g.intercept.x)
			if i==2: g.aim=-1. if returns%2==0 else 1.
		if g.phase==g.PLAY and prev!=g.rally and g.receiver==1:
			returns+=1
			if m.fixed(): check(g.landing.distance_to(m.control_target(g.start,0.))<.08,"lost fixed target")
			if i==2:
				var shot:=F.SLICE if returns%2==0 else F.DROP
				check(g.players[0].struck_kind==shot,"K/O selection in drop drill")
				var goal:Vector3=m.control_target(g.start,1. if shot==F.SLICE else -1.,shot,.5)
				check(g.landing.distance_to(goal)<.08,"lost drop lane or depth")
		prev=g.rally
		if m.feeds>=5: break
	check(not stopped,"coach moved off station")
	check(m.feeds>=5 and returns>=2 and m.hits>=2,"failed to continue "+str(i))
	if i==8: check(net,"missing block after smash")
	print("Practice ",i," feeds ",m.feeds," hits ",m.hits," best ",m.longest)

func running_smash(lane:int,late:=false):
	g.assist=false
	tap(KEY_5)
	g.multi.bag.assign([lane])
	g.multi.choose_feed()
	var a=g.players[0]
	for i in 900:
		g.tick(F.DT,F.DT)
		if g.phase==g.PLAY and g.receiver==0: break
	for i in 30: g.tick(F.DT,F.DT)
	tap(KEY_S)
	# Approach from centre first. Request I then Space on the descent,
	# just before or just after the deadline for this same high point.
	var high:Array=g.smash_points.front()
	var rise:=sqrt(2.*(high[0].y-g.jump_base(0))/g.JUMP_G)
	var deadline:float=high[2]-rise+a.LOAD_START
	var at:=deadline+(.03 if late else -.03)
	for i in 450:
		if g.ball.elapsed>=at: break
		g.tick(F.DT,F.DT)
	check(g.ball.v.y<0.,"feed should be descending")
	tap(KEY_I)
	tap(KEY_SPACE)
	var label:String=" "+g.multi.label
	if late:
		check(not g.jump_order,"lowered the smash to force a late jump"+label)
		var peak:=0.
		var low:=1.
		for i in 240:
			g.tick(F.DT,F.DT)
			peak=maxf(peak,a.position.y)
			low=minf(low,a.shape.get_bone_global_pose(a.bones.Grip).basis.y.y)
			if g.receiver==1: break
		check(peak==0. and not g.last_jump and g.receiver==1 and a.struck_kind==F.SMASH,"missing grounded smash"+label)
		check(low<-.8 and a.to_global(a.sweet_spot).distance_to(g.start)<.003,"incomplete grounded swing"+label)
		return
	check(is_equal_approx(g.meet,high[2]),"changed the optimal contact"+label)
	check(g.jump_order and g.locked_hand==1,"missing running jump"+label)
	var lift:=0.
	var dropped:=false
	var lag:=false
	for i in 600:
		g.tick(F.DT,F.DT)
		if g.receiver==1: break
		if a.position.y<=0.: continue
		var upper:Vector3=a.elbow_position-a.shoulder_position
		var fore:Vector3=a.grip_position-a.elbow_position
		var shaft:Vector3=a.shape.get_bone_global_pose(a.bones.Grip).basis.y
		var bend:=rad_to_deg((-upper).angle_to(fore))
		if a.launch_time<F.DT: lift=upper.y
		if absf(a.stroke_time+.2)<.5*F.DT:
			check(upper.y>lift+.05 and shaft.y>.5,"elbow did not lead the drop"+label)
		if a.stroke_time>-.21 and a.stroke_time<-.115:
			check(bend<125.,"arm opened before drop"+label)
		if absf(a.stroke_time+.1125)<.5*F.DT:
			dropped=upper.y>.22 and fore.z>.30 and shaft.y<-.90
		if absf(a.stroke_time+.05)<.5*F.DT:
			lag=dropped and bend<135. and fore.z>.12 and shaft.z>.75
	check(lag and g.last_jump and g.receiver==1 and a.struck_kind==F.SMASH,"missing drop or lag"+label)
	check(a.to_global(a.sweet_spot).distance_to(g.start)<.003,"missed running smash"+label)

func smash_follow(side:int,manual:bool):
	tap(KEY_8)
	g.assist=true
	g.random.seed=37
	g.multi.rng.seed=982
	g.multi.bag.assign([1 if side>0 else 0])
	g.multi.choose_feed()
	for i in 1600:
		g.tick(F.DT,F.DT)
		if g.phase==g.PLAY and g.receiver==0 and g.slot==-1:
			tap(KEY_I)
			tap(KEY_SPACE)
			# Give the coach time to read the faster straight smash.
			g.power=.90 if side>0 else 1.
		if g.phase==g.PLAY and g.receiver==1 and g.rally>=2: break
	var a=g.players[0]
	check(g.last_jump and a.struck_kind==F.SMASH,"missing jump smash")
	var start:Vector3=a.position.slide(Vector3.UP)
	var block:=-1.
	var left:=-1.
	var right:=-1.
	var move:=-1.
	var reached:=false
	g.assist=not manual
	for i in 420:
		g.tick(F.DT,F.DT)
		var t:float=(i+1)*F.DT
		if g.receiver==0 and block<0.:
			block=t
			if manual: tap(KEY_UP)
			tap(KEY_K)
		if block>=0. and g.reading_return: check(not g.on_route(),"split started before reading the block")
		if left<0. and a.to_global(a.rig.get_bone_global_pose(a.bones["ShoeL"]).origin).y<=.113: left=t
		if right<0. and a.to_global(a.rig.get_bone_global_pose(a.bones["ShoeR"]).origin).y<=.113: right=t
		if move<0. and start.distance_to(a.position.slide(Vector3.UP))>.01:
			move=t
			check(a.footwork.drive_start>0. and a.footwork.age>=a.footwork.split_time,"landing replaced the split")
		if block>=0. and g.on_route() and a.footwork.age<=.11 and a.shoulder_position.z-a.grip_position.z>.44:
			reached=true
		if g.rally>=4 or g.phase!=g.PLAY: break
	check(reached,"racket waited for smash follow-through to end")
	check(block>0. and block<right and left<right and right<move,"incorrect smash landing order")
	check(move>=left+.06 and move<left+.26 and g.rally>=4,"slow or missed net follow-up")
	g.assist=true

func check_feed_delay():
	var delays:=[]
	for assisted in [true,false]:
		g.assist=assisted
		g.start_multi(M.FOUR)
		g.players[0].position=Vector3(-2.,0.,5.6)
		g.multi.queue_feed(g)
		delays.append(g.multi.delay)
	check(delays[0]>1.4 and is_equal_approx(delays[0],delays[1]),"manual feed shortened recovery")

func keyboard(code:int,down:=true):
	var event:=InputEventKey.new()
	event.keycode=code
	event.physical_keycode=code
	event.pressed=down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func manual_smash_step():
	var a=g.players[0]
	for lane in 4:
		for lag in [0,12]:
			tap(KEY_6)
			g.multi.bag.assign([lane])
			g.multi.queue_feed(g,true)
			for i in 300:
				if g.phase==g.PLAY: break
				g._physics_process(DT)
			var side:=signf(g.landing.x)
			var code:=KEY_LEFT if side<0. else KEY_RIGHT
			# Opposite-corner feeds can cross the old standing reach
			# circle before reaching their lane.
			a.position=Vector3(.222*side,0.,2.89)
			a.pose(0.)
			g.plan(F.SMASH)
			var pos:Vector3=a.position
			for i in 12: g._physics_process(DT)
			check(a.position==pos and not g.on_route(),"started before the direction")
			keyboard(code)
			for i in lag: g._physics_process(DT)
			keyboard(KEY_K)
			if lag:
				for i in 5: g._physics_process(DT)
				keyboard(KEY_K,false)
			Receive.read_ball(g)
			check(g.slot==2 and g.aim==0. and a.footwork.defense,"lost manual smash keys")
			if lag: check(not g.charging and is_equal_approx(g.power,5.*DT/g.CHARGE_SECONDS),"released block kept charging")
			for i in 18: g._physics_process(DT)
			keyboard(code,false)
			keyboard(KEY_K,false)
			check((a.position.x-pos.x)*side>.08,"manual smash remained stationary "+g.multi.label)
	# A direction immediately after a close block steers without stepping.
	tap(KEY_6)
	for i in 300:
		if g.phase==g.PLAY: break
		g._physics_process(DT)
	a.position=Vector3(g.landing.x-.85,0.,g.landing.z)
	a.pose(0.)
	g.plan(F.SMASH)
	var x:float=a.position.x
	keyboard(KEY_K)
	for i in 12: g._physics_process(DT)
	keyboard(KEY_D)
	keyboard(KEY_D,false)
	keyboard(KEY_K,false)
	for i in 18: g._physics_process(DT)
	check(g.aim>0. and is_equal_approx(a.position.x,x) and a.adjustment==null,"aim moved the defender")
	# The lane is in front of the landing. Stepping away from it and
	# reaching forward to block must still keep the landing in reach.
	for lane in 4:
		tap(KEY_6)
		g.multi.bag.assign([lane])
		g.multi.queue_feed(g,true)
		for i in 300:
			if g.phase==g.PLAY: break
			g._physics_process(DT)
		var side:=signf(g.landing.x)
		a.position=Vector3(g.landing.x+.35*side,0.,g.landing.z-1.34)
		a.pose(0.)
		g.plan(F.SMASH)
		var start:Vector3=a.position
		for i in 14: g._physics_process(DT)
		tap(KEY_D if side>0 else KEY_A)
		tap(KEY_K)
		check(g.close_ball and g.wrong_step==null,"near block counted as misread")
		for i in 90:
			if g.receiver!=0 or g.phase!=g.PLAY: break
			check(a.covers(g.landing),"block weight transfer escaped reach")
			g._physics_process(DT)
		check((a.position.x-start.x)*side>.05 and g.rally==2,"missed adjusted block "+str(lane))

func missed_smash_step():
	tap(KEY_6)
	g.multi.rng.seed=34
	var player=g.players[0]
	var lines:={}
	for i in 4:
		for j in 320:
			if g.phase==g.PLAY: break
			g.tick(DT,DT)
		lines[g.multi.label]=true
		var start:float=player.position.x
		var side:=signf(start-g.landing.x)
		for j in 34: g.tick(DT,DT)
		tap(KEY_A if side<0. else KEY_D)
		tap(KEY_K)
		var w=g.wrong_step
		check(w!=null and g.slot==2 and g.aim==0.,"missed wrong-way smash start")
		if w==null: return
		for j in 120:
			g.tick(DT,DT)
			if g.phase==g.READY and not w.finishing_step: break
		check(g.phase==g.READY and g.multi.hits==0,"wrong step altered feed result")
		check((player.position.x-start)*side>.15 and w.stop_age>0. and not w.finishing_step,"refeed cut the step short")
	check(lines.size()==4,"missed smash line")

func run():
	g=load("res://tour.tscn").instantiate()
	g.settings.file_path=""
	root.add_child(g)
	g.set_process(false)
	g.set_physics_process(false)
	var m=g.menu
	m.transition(m.HOME,g.Tour.PRACTICE)
	for key in [KEY_H,KEY_C,KEY_G]: tap(key)
	tap(KEY_G,true)
	check(m.visible and m.page==m.HOME and m.focus==g.Tour.PRACTICE,"obsolete home shortcuts")
	tap(KEY_ENTER)
	check(m.page==m.PRACTICE and m.focus==m.Drill.GUIDE,"practice submenu")
	tap(KEY_DOWN)
	tap(KEY_ENTER)
	check(g.multi!=null and g.multi.mode==M.MENU and not m.visible,"multiball menu")
	tap(KEY_R)
	tap(KEY_G,true)
	check(g.multi!=null,"obsolete footwork shortcut in selector")
	tap(KEY_ESCAPE)
	check(m.visible and m.page==m.PRACTICE and m.focus==m.Drill.MULTI and not g.split_only,"return to practice")
	tap(KEY_ENTER)
	check_feed_delay()
	slice_targets()
	var click:=InputEventMouseButton.new()
	click.position=g.hud.training_rect(5).get_center()
	click.button_index=MOUSE_BUTTON_LEFT
	click.pressed=true
	g._input(click)
	check(g.multi.mode==6,"click to select")
	g.scores=[4,7]
	var energy:Array=g.energy.duplicate()
	g.assist=true
	for i in range(1,9):
		feed_set(i)
		if i==M.DROPS:
			session(i,0)
			session(i,1)
		else: session(i)
	for lane in 2:
		running_smash(lane)
		running_smash(lane,true)
	smash_follow(-1,false)
	smash_follow(1,true)
	tap(KEY_3)
	tap(KEY_N)
	check(g.multi.fixed_side==1 and g.players[1].position.x>0.,"switch station")
	tap(KEY_P)
	var delay:float=g.multi.delay
	g._physics_process(.1)
	check(delay==g.multi.delay,"pause advanced feed")
	tap(KEY_P)
	tap(KEY_5)
	g.assist=false
	for j in 900:
		g.tick(DT,DT)
		if g.multi.feeds>=2: break
	check(g.multi.feeds==2 and g.multi.hits==0,"miss must refeed")
	check(not g.on_route(),"automatic start in manual mode")
	tap(KEY_DOWN)
	Receive.read_ball(g)
	check(g.on_route(),"manual start missed")
	tap(KEY_R)
	check(g.multi.mode==5 and g.multi.feeds==0,"reset")
	manual_smash_step()
	missed_smash_step()
	tap(KEY_G)
	check(g.multi==null and not g.split_only and g.scores==[4,7] and g.energy==energy,"drill leaked into match")
	tap(KEY_G,true)
	check(g.inspecting_split() and g.multi==null,"single feed shortcut")
	print("Multiball tests failed: ",errors)
	quit(mini(1,errors))

