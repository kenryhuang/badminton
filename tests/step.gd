extends SceneTree
const F=preload("res://flight.gd")
const DT:=1./120.
var g
var a
var errors:=0
var trials:=0
var worst_foot:=0.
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

func feed(d:Vector3,auto_move:=false):
	g.reset()
	g.phase=g.PLAY
	g.receiver=0
	g.assist=auto_move
	g.ball=F.shot(Vector3(0,2.42,-5.8),F.CLEAR,-1,0,0,.36)
	g.plan()
	a.position=Vector3(0,0,g.landing.z)-d
	g.plan()
	g.begin_charge(1)
	g.charging=false
	g.power=.55

func take(d:Vector3,auto_move:bool):
	feed(d,auto_move)
	var base:Vector3=a.reach_center()
	var tag:=str(d)+" auto "+str(auto_move)
	var hand:int=g.locked_hand
	tap(KEY_A)
	tap(KEY_F)
	var expected:float=g.step_distance
	var wide:bool=d.length()>a.reach_radius+.0001
	check(g.step_used==wide,"distance decision "+tag+" "+g.step_hint)
	check(expected<=a.step_limit()+.0001,"step too long "+tag)
	tap(KEY_F)
	tap(KEY_UP)
	check(g.aim<0. and g.depth_aim>0. and g.locked_hand==hand and g.power==.55,"lost aim/hand/power "+tag)
	g.update_aim_preview(1.)
	var velocity:Vector3=g.aim_velocity
	var old:Vector3=a.position
	var planted:=false
	var foot_gap:=0.
	for j in 500:
		g.tick(DT,DT)
		check(old.distance_to(a.position)<.085,"teleport "+tag)
		old=a.position
		if wide and g.rally==0 and g.meet-g.ball.elapsed<.18:
			planted=true
			var shoe:Vector3=a.to_global(a.rig.get_bone_global_pose(a.bones["ShoeR"]).origin)
			var relative:Vector3=shoe-a.reach_center()
			foot_gap=maxf(foot_gap,Vector2(relative.x,relative.z).length())
			check(absf(relative.y-.11)<.005,"foot above ground "+tag+" "+str(relative))
		if g.rally or g.phase!=g.PLAY: break
	check(g.rally==1 and a.struck_hand==hand,"miss "+tag)
	if not g.rally: return
	if wide:
		var travel:Vector3=a.reach_center()-base
		check(planted and absf(travel.length()-expected)<.001 and travel.normalized().dot(d.normalized())>.998,"step direction/distance "+tag+" "+str(travel))
		check(foot_gap<.004,"right foot not under centre "+tag)
		worst_foot=maxf(worst_foot,foot_gap)
	else:
		check(a.position.is_equal_approx(base) and not g.step_used,"unnecessary step "+tag)
	var error:float=a.to_global(a.sweet_spot).distance_to(g.start)
	worst_contact=maxf(worst_contact,error)
	check(error<.003,"racket miss "+tag)
	check(velocity.distance_to(g.ball.v)<.05,"preview drift "+tag)
	trials+=1
	for i in 42: g.tick(DT,DT)
	check(a.step_blend==0. and not g.step_chosen,"did not recover "+tag)

func run():
	g=load("res://main.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	g.set_physics_process(false)
	g.server=1
	a=g.players[0]
	for auto_move in [false,true]:
		for length in [.80,1.50,1.55,2.15,2.70,3.03]:
			for j in 8:
				take(Vector3(cos(j*TAU/8.),0,sin(j*TAU/8.))*length,auto_move)
	a.height_m=1.6
	a.step_ratio=.8
	check(is_equal_approx(a.step_limit(),1.28),"height based limit")
	feed(Vector3(2.95,0,0))
	tap(KEY_F)
	check(not g.step_used and g.step_hint!="","out of reach")
	a.height_m=2.05
	a.step_ratio=1.1
	check(a.step_limit()==1.8,"absolute maximum")
	feed(Vector3(2.4,0,0))
	tap(KEY_F)
	tap(KEY_SPACE)
	check(g.step_used and not g.jump_order,"stacked jump")
	tap(KEY_BACKSPACE)
	for j in 50: g.tick(DT,DT)
	check(not g.step_chosen and a.step_blend==0.,"cancel")
	# Exercise a preselected return, actual held shot and cancellation
	# before the foot leaves the floor.
	feed(Vector3(-2.30,0,0))
	g.clear_choice()
	g.receiver=1
	g.begin_charge(4)
	tap(KEY_F)
	check(g.step_queued,"cannot preselect a step")
	g.receiver=0
	g.plan()
	check(g.step_used and not g.step_queued and g.charging,"step at opponent contact")
	tap(KEY_BACKSPACE)
	check(not g.step_used,"unstarted step retained")
	g.begin_charge(2)
	tap(KEY_F)
	var before:float=g.step_distance
	for j in 480:
		g.tick(DT,DT)
		if a.step_time>.05: break
	check(g.charging and g.power>.5 and a.step_blend>0.,"charge interrupted during movement")
	tap(KEY_F)
	check(g.step_distance==before,"double step")
	tap(KEY_BACKSPACE)
	g.begin_charge(1)
	tap(KEY_F)
	check(g.step_distance==0.,"second step after cancel")
	feed(Vector3(2.2,0,0))
	while g.phase==g.PLAY and not g.rally and g.meet-g.ball.elapsed>.1: g.tick(DT,DT)
	tap(KEY_F)
	check(not g.step_used,"late teleport")
	print("Cases ",trials," foot gap ",worst_foot," contact ",worst_contact)
	print("Step tests failed: ",errors)
	quit(mini(1,errors))
