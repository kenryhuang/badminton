extends SceneTree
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
	g.ball=F.shot(Vector3(0,2.42,-4.5),kind,-1,steer,0,.5)
	g.plan()
	g.players[0].position=Vector3(g.landing.x,0,g.landing.z)-delta
	g.plan()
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
	check(a.position.is_equal_approx(base),"moved feet root "+label)
	check(expected.distance_to(g.ball.v)<.05,"wrong preview "+label)
	check(absf(a.shoulder_position.distance_to(a.elbow_position)-.34)<.001,"upper arm")
	check(absf(a.grip_position.distance_to(a.elbow_position)-.345)<.001,"forearm")
	if absf(delta.x)<.01 and slot==1 and kind==F.CLEAR:
		var lean:float=a.rig.get_bone_global_pose(a.bones["Chest"]).basis.y.z
		print("z %.2f offset "%delta.z,g.start-base," pitch %.2f lean %.2f"%[g.pitch,lean])
		if delta.z>1.25:
			check(g.start.z>base.z+.5 and g.pitch>44. and lean>.10,"late clear should lean back and arc higher")
		if delta.z< -1.25: check(g.start.z<base.z-1. and lean<-.15,"reach forward")
		check(is_equal_approx(g.launch,158.4),"posture changed power")

func run():
	g=load("res://main.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	g.set_physics_process(false)
	for i in 16:
		var x:=snappedf(cos(TAU*i/16.),.000001)
		var z:=snappedf(sin(TAU*i/16.),.000001)
		var delta:=Vector3(x,0,z).normalized()*1.5
		take(delta,1)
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
	# Manual footwork after locking must retime the swing without changing hands.
	feed(Vector3(1.95,0,0),1)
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
	for i in 500:
		if g.receiver!=0 or g.phase!=g.PLAY: break
		g.tick(DT,DT)
	check(g.rally==1 and g.players[0].struck_hand==1,"failed to replan after moving into range")
	print("Contacts ",count," worst error ",worst)
	print("Reach tests failed: ",errors)
	quit(mini(1,errors))
