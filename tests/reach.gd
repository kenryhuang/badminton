extends SceneTree
const Receive=preload("support/receive.gd")
const F=preload("res://flight.gd")
const DT=1./120
var g
var errors:=0
var count:=0
var worst:=0.
func _initialize(): call_deferred("run")
func check(ok:bool,label:String):
	if not ok:
		errors+=1
		if errors<12: push_error(label)

func feed(delta:Vector3,slot:int,kind:=F.CLEAR,steer:=0.):
	g.reset()
	g.phase=g.PLAY
	g.receiver=0
	g.assist=false
	# Keep the entire test circle inside the playable footwork bounds.
	var origin_z:=-6.25 if kind==F.SMASH and absf(steer)>.01 else -4.5
	g.ball=F.shot(Vector3(0,2.42,origin_z),kind,-1,steer,0,.5)
	g.plan(kind)
	g.players[0].position=Vector3(g.landing.x,0,g.landing.z)-delta
	g.plan(kind)
	Receive.read_ball(g)
	g.begin_charge(slot)
	g.charging=false
	g.power=.5

func take(delta:Vector3,slot:int,kind:=F.CLEAR,steer:=0.):
	feed(delta,slot,kind,steer)
	var a=g.players[0]
	var base:Vector3=a.position
	var hand:int=g.locked_hand
	var overhead_left:bool=g.round_head
	g.update_aim_preview(1.)
	var expected:Vector3=g.aim_velocity
	for i in 600:
		if g.receiver!=0 or g.phase!=g.PLAY: break
		g.tick(DT,DT)
	var label:="%s slot %d feed %d"%[delta,slot,kind]
	check(g.rally==1 and g.receiver==1,"miss "+label)
	if g.rally!=1: return
	count+=1
	check(hand==a.struck_hand and hand==(-1 if delta.x<-.0001 and not overhead_left else 1),"changed hands "+label)
	if overhead_left: check(delta.x>=-1. and g.start.y>1.80,"invalid round-head "+label)
	var tip:Vector3=a.to_global(a.rig.get_bone_global_pose(a.bones["Grip"])*Vector3(0,.535,0))
	var dist:=tip.distance_to(g.start)
	worst=maxf(worst,dist)
	check(dist<.005,"off centre %.3f "%dist+label)
	check(a.covers(g.start),"contact outside moving circle "+label)
	check(a.position.is_equal_approx(base),"moved feet root "+label)
	check(expected.distance_to(g.ball.v)<.05,"wrong preview "+label)
	check(absf(a.shoulder_position.distance_to(a.elbow_position)-.34)<.001,"upper arm")
	check(absf(a.grip_position.distance_to(a.elbow_position)-.345)<.001,"forearm")
	if absf(delta.x)<.01 and slot in [1,F.HIGH_CLEAR_SLOT] and kind==F.CLEAR:
		var high:=slot==F.HIGH_CLEAR_SLOT
		check(a.struck_kind==(F.HIGH_LIFT if high else F.FLAT_CLEAR),"low reach selected wrong clear")
		var lean:float=a.rig.get_bone_global_pose(a.bones["Chest"]).basis.y.z
		print("z %.2f offset "%delta.z,g.start-base," pitch %.2f lean %.2f"%[g.pitch,lean])
		if delta.z>1.25:
			check(g.start.z>base.z+.5 and g.pitch>(F.elevation(g.start,a.struck_kind,0.)) and lean>.10,"late clear should lean back and arc higher")
		if delta.z< -1.25: check(g.start.z<base.z-1. and lean<-.15,"reach forward")
		check(is_equal_approx(g.launch,F.launch_speed(a.struck_kind,.5)*3.6),"posture changed power")

func check_circle():
	for index in 2:
		var a=g.players[index]
		a.reset_motion()
		a.position=Vector3(0,0,a.side*4.)
		var radius:float=a.reach_radius
		for j in 36:
			var direction:=Vector3(cos(TAU*j/36.),0,sin(TAU*j/36.))
			for height in [.25,1.5,2.39]:
				var origin:Vector3=a.reach_center()+Vector3.UP*height
				check(g.in_reach(index,origin+direction*radius,0.),"hole at circle edge")
				check(not g.in_reach(index,origin+direction*(radius+.01),0.),"outside circle")
		var goal:Vector3=a.to_global(Vector3(radius,1.2,0))
		var outside:Vector3=goal+Vector3.RIGHT*a.side*.1
		var rear:Vector3=goal-Vector3.RIGHT*a.side*radius*2.
		check(not a.covers(outside) and a.covers(rear),"initial radius")
		for i in 30:
			a.step_balance(DT,true,goal,goal,(29-i)*DT)
		check(a.covers(outside) and not a.covers(rear),"lunge must translate, not enlarge the circle")
		check(a.weight_offset.length()<=a.MAX_TRANSFER+.0001,"unbounded lunge")
		for i in 36: a.step_balance(DT,false,goal,goal,0.)
		check(a.weight_offset.is_zero_approx() and not a.covers(outside),"weight did not recover")

func check_visible_reach():
	var a=g.players[0]
	for id in 4:
		g.practice_profiles(g.Tour.hero(id))
		for j in 16:
			var delta:Vector3=Vector3(cos(TAU*j/16.),0,sin(TAU*j/16.))*(a.reach_radius-.001)
			feed(delta,1)
			for k in 680:
				if g.receiver!=0 or g.phase!=g.PLAY: break
				g.tick(DT,DT)
			check(g.rally==1,"profile %d missed direction %d"%[id,j])
			var tip:Vector3=a.to_global(a.shape.get_bone_global_pose(a.bones.Grip)*Vector3(0,.535,0))
			check(tip.distance_to(g.start)<.001,"visible racket off centre")
			for key in ["ArmR","WristR"]:
				var scale_y:float=a.shape.get_bone_global_pose(a.bones[key]).basis.y.length()
				check(absf(scale_y-a.shape.arm_scale)<.001,"arm length at impact "+key)

func run():
	g=load("res://main.tscn").instantiate()
	g.opponent_reach=1.28
	root.add_child(g)
	check(g.players[0].reach_radius==1.5 and is_equal_approx(g.players[1].reach_radius,1.28),"individual reach")
	check_circle()
	g.set_process(false)
	g.set_physics_process(false)
	for i in 16:
		var x:=snappedf(cos(TAU*i/16.),.000001)
		var z:=snappedf(sin(TAU*i/16.),.000001)
		var delta:=Vector3(x,0,z).normalized()*1.5
		take(delta,1)
		take(delta,F.HIGH_CLEAR_SLOT)
		take(delta,3)
		take(delta,4)
	take(Vector3(0,0,-1.50),1,F.DROP)
	take(Vector3(0,0,-1.25),1,F.SMASH)
	for s in [-1,1]:
		take(Vector3(1.42*s,0,0),2,F.DROP)
		take(Vector3(.12*s,0,1.32),1,F.CLEAR,s*.4)
		feed(Vector3(s*2.1,0,0),1)
		for i in 500:
			g.tick(DT,DT)
			if g.phase==g.OVER: break
		check(g.rally==0,"unreachable shuttle")
	# Normal movement before the shot retimes the reachable contact.
	feed(Vector3(1.95,0,0),1)
	g.clear_choice()
	var step:=InputEventKey.new()
	step.keycode=KEY_RIGHT
	step.pressed=true
	Input.parse_input_event(step)
	Input.flush_buffered_events()
	for i in 20: g.tick(DT,DT)
	step=step.duplicate()
	step.pressed=false
	Input.parse_input_event(step)
	Input.flush_buffered_events()
	g.begin_charge(1)
	for i in 500:
		if g.receiver!=0 or g.phase!=g.PLAY: break
		g.tick(DT,DT)
	check(g.rally==1 and g.players[0].struck_hand==1,"failed to replan after moving into range")
	# Optional dense landing sweep across the full circumference.
	if OS.get_cmdline_user_args().has("--sweep"):
		for radius in [1.20,1.50,1.75]:
			g.players[0].reach_radius=radius
			for kind in [F.CLEAR,F.DROP,F.SMASH,F.DRIVE]:
				for steer in [-.38,.38]:
					for j in 36:
						var delta:Vector3=Vector3(cos(TAU*j/36.),0,sin(TAU*j/36.))*radius
						take(delta,1,kind,steer)
	check_visible_reach()
	print("Contacts ",count," worst error ",worst)
	print("Reach tests failed: ",errors)
	quit(mini(1,errors))
