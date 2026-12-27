extends SceneTree
const Receive=preload("support/receive.gd")
const F=preload("res://flight.gd")
const W=preload("res://footwork.gd")
var g
var errors:=0

func _initialize(): call_deferred("run")

func check(ok:bool,label:String):
	if ok: return
	errors+=1
	if errors<20: push_error(label)

func receive(team:int,auto_move:bool,agility:float,dt:float,wrong:=false)->float:
	g.reset()
	g.phase=g.PLAY
	g.receiver=team
	g.assist=auto_move
	var a=g.players[team]
	a.agility=agility
	a.position=g.BASE_MARK*a.side
	a.serving=false
	a.pose(0.)
	var previous=a.footwork
	var start:Vector3=a.position
	g.ball=F.shot(Vector3(-1.14,2.42,-4.85*a.side),F.CLEAR,-a.side,-.32,0.,.66)
	g.plan(F.CLEAR)
	if team==0 and not auto_move:
		var key:=InputEventKey.new()
		key.keycode=KEY_D if wrong else KEY_A
		key.pressed=true
		g._input(key)
		key.pressed=false
		g._input(key)
	var read:float=g.reaction
	var early:=false
	for frame in ceili(.5/dt):
		var t:float=g.ball.elapsed+g.delay
		if t>=read: break
		g.tick(dt,dt)
		if a.footwork!=previous or a.approaching or not a.position.is_equal_approx(start) or g.wrong_step!=null:
			early=true
	check(not early,"split or directional movement before read, team %d assist %s"%[team,auto_move])
	g.tick(dt,dt)
	check(g.wrong_step!=null if wrong else (a.footwork!=previous and a.footwork.active),"missing first step after read")
	return read

func transfer(team:int):
	g.reset()
	var a=g.players[team]
	a.agility=84.
	a.conditioning(0.)
	a.position=Vector3(0,0,5.9)*a.side
	a.pose(0.)
	var w=W.new()
	var high:=Vector3(.43,2.35,.34)
	w.absorb(a,Vector3.FORWARD*4.,high)
	var inward:float=w.push_at()
	w.absorb(a,Vector3.BACK*4.,high)
	var outward:float=w.push_at()
	a.position=g.BASE_MARK*a.side
	w.absorb(a,Vector3.BACK*4.,high)
	check(outward>inward and outward>w.push_at(),"outward momentum in rear court ignored")
	a.position=Vector3(0.,0.,1.25)*a.side
	a.footwork=W.new()
	a.footwork.lunge=1.
	a.approach_velocity=Vector3.FORWARD*3.
	a.strike(a.to_global(Vector3(.38,.64,-1.19)),1,F.NET,.4)
	w=a.footwork
	a.recovery.plan(a,g.BASE_MARK*a.side,1.)
	w.plan_restart(a,g.BASE_MARK*a.side)
	check(w.restart_at>w.push_at()+.06,"deep net push lacks turn")
	a.strike_age=w.push_at()+.02
	var start:Vector3=a.position
	g.receiver=1-team
	g.assist=true
	g.foot_phase=g.FootPhase.RECOVER
	g.move_return(team,Vector3.ZERO,1./120.)
	check(a.position.is_equal_approx(start),"returned before turning off front leg")
	a.position=Vector3(0.,0.,5.9)*a.side
	a.strike(a.to_global(Vector3(-.45,2.23,-.28)),-1,F.CLEAR,.4)
	check(a.footwork.push_at()>=.32,"left while still facing the baseline")
	w=W.new()
	w.defense=true
	w.absorb(a,Vector3.ZERO,Vector3(-.73,1.,-.32))
	w.plan_restart(a,a.reach_center()+Vector3.RIGHT*2.*a.side)
	check(w.restart_at-w.push_at()>.08,"defensive counter skipped hip turn")
	print("team ",team," rear inward/outward ",inward," / ",outward," defense turn ",w.restart_at-w.push_at())
	w=W.new()
	a.struck_hand=1
	w.closing=true
	w.duration=.3
	w.elapsed_close=.19
	w.lunge=.65
	w.absorb(a,Vector3.FORWARD*3.,Vector3(.38,.64,-1.19))
	var deadline:float=w.push_at()
	w.lunge=1.
	check(is_equal_approx(deadline,w.push_at()),"heel touchdown moved the recovery deadline")
	w=W.new()
	w.absorb(a,Vector3.RIGHT*4.,Vector3(.5,1.35,-.4))
	check(w.recovery_offset(w.push_at()).is_zero_approx(),"residual sideways load at push-off")

	a.strike_age=1.
	a.approach_velocity=Vector3.RIGHT*4.
	var center:Vector3=a.reach_center()
	w.plan_restart(a,center+Vector3.RIGHT*2.*a.side)
	var straight:float=w.coast_time
	w.plan_restart(a,center+Vector3.BACK*2.*a.side)
	var cross:float=w.coast_time
	w.plan_restart(a,center+Vector3.LEFT*2.*a.side)
	check(straight<cross and cross<w.coast_time,"running turn ignored angle")
	a.approach_velocity=Vector3.RIGHT*2.
	var fast_turn:float=w.coast_time
	w.plan_restart(a,center+Vector3.LEFT*2.*a.side)
	check(w.coast_time<fast_turn,"running turn ignored speed")

func fast_read(team:int):
	g.reset()
	g.phase=g.PLAY
	g.receiver=team
	g.assist=true
	var a=g.players[team]
	a.agility=84.
	a.position=g.BASE_MARK*a.side
	g.ball=F.shot(Vector3(0.,2.42,-4.5*a.side),F.SMASH,-a.side,0.,0.,.60)
	g.plan(F.SMASH)
	check(is_equal_approx(g.reaction,g.FAST_READ),"fast read differed by team")
	if team==0:
		g.settings.apply_options(true,true,false)
		check(not g.waiting_to_land,"assist queued a split after being switched off")
		g.begin_charge(2)
	Receive.advance_to_read(g)
	check(g.ai_choice.is_empty() and g.locked_hand==0 and not a.approaching,"committed a block during perception")

func run():
	g=load("res://main.tscn").instantiate()
	g.settings.file_path=""
	root.add_child(g)
	g.set_process(false)
	g.set_physics_process(false)
	for dt in [1./60.,1./120.,1./240.]:
		var slow:=receive(0,false,60.,dt)
		var quick:=receive(0,true,96.,dt)
		check(quick>0. and slow>quick,"agility did not shorten read")
		check(is_equal_approx(slow,receive(1,true,60.,dt)),"different clocks for AI")
		receive(0,false,84.,dt,true)
	for team in 2:
		fast_read(team)
		transfer(team)
	print("Reaction tests failed: ",errors)
	quit(int(errors>0))
