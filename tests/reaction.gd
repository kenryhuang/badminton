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

# Aim through a known lane at the defender's depth, then let the match
# pick the interception, play the return and recover in normal time.
func smash_reply(z:float,power:float,lane:float,loaded:=false)->Dictionary:
	g.random.seed=5
	g.reset()
	g.phase=g.PLAY
	g.receiver=1
	g.rally=3
	var a=g.players[1]
	a.position=-g.BASE_MARK
	a.agility=84.
	a.serving=false
	a.pose(0.)
	if loaded:
		a.strike_age=.16
		a.struck_kind=F.BLOCK
		a.footwork.struck=true
		a.footwork.balance_extra=.16
	var steer:=rad_to_deg(atan(lane/(z+g.BASE_MARK.z)))/18.
	g.ball=F.shot(Vector3(0.,2.65,z),F.SMASH,1,steer,0.,power)
	g.plan(F.SMASH)
	var read:float=g.reaction
	for frame in 280:
		g.tick(F.DT,F.DT)
		if g.receiver==0:
			var reply=F.new(g.ball.p,g.ball.v)
			while not reply.hit_net and not reply.landed and reply.elapsed<4.: reply.step()
			return {"hit":true,"read":read,"speed":g.ball.v.length(),"net":reply.net_height,
				"landed":reply.landed,"ready":a.footwork.push_at(),"step":a.footwork.defense,
				"side":absf(g.ball.v.x),"time":reply.elapsed}
		if g.phase!=g.PLAY: break
	return {"hit":false,"read":read}

func smash_pressure():
	var straight:=smash_reply(4.5,.60,.6)
	var wide:=smash_reply(4.5,.60,1.35)
	var late:=smash_reply(4.5,.60,.6,true)
	check(straight.hit and not wide.hit,"no time cost to reaching across a fast smash")
	check(late.read>straight.read and not late.hit,"unsettled defender read a smash like a planted player")
	var body:=smash_reply(5.5,.60,.6)
	var stretch:=smash_reply(5.5,.60,1.65)
	var beyond:=smash_reply(5.5,.60,2.)
	check(not beyond.hit,"ordinary route bypassed the explosive step budget")
	check(body.hit and stretch.hit,"lost reachable smash")
	if body.hit and stretch.hit:
		check(stretch.step and stretch.ready>body.ready+.22,"explosive save recovered too soon")
		check(stretch.net>2.12 and stretch.time>1.1,"rushed block stayed too tight for a follow-up")
		check(stretch.landed and stretch.net>body.net+.12 and stretch.speed<body.speed and stretch.time>body.time,"stretch produced a clean fast block")
	var slow:=smash_reply(6.3,.38,0.)
	check(slow.hit and slow.side>1.,"settled defender lost the angle on a slow central attack")
	# Hold the contact point and time fixed to isolate speed and angles.
	g.reset()
	g.phase=g.PLAY
	g.receiver=1
	g.players[1].position=-g.BASE_MARK
	g.ball=F.shot(Vector3(0.,2.65,5.5),F.SMASH,1,.4,0.,.6)
	g.plan(F.SMASH)
	Receive.read_ball(g)
	var p:=Vector3(1.,1.2,-2.6)
	var line:=Vector3(0.,-.24,-1.).normalized()
	var basic:Array=g.ai_stroke(p,line*11.)
	for v in [line*14.,Vector3(0.,-.43,-1.).normalized()*11.,line.rotated(Vector3.UP,-.28)*11.]:
		var hard:Array=g.ai_stroke(p,v)
		check(hard[0]==F.BLOCK and hard[1]<basic[1]-.01 and hard[3]>basic[3]+.03,"block ignored speed or angle "+str(v))

func smash_follow_up():
	# Play the next stroke as well. A slower block that dies right at
	# the tape still forces the attacker to pick up below net height.
	g.reset()
	g.random.seed=5
	g.assist=true
	g.phase=g.PLAY
	g.receiver=0
	g.rally=2
	var a=g.players[0]
	a.position=Vector3(-.38,0.,5.9)
	a.serving=false
	a.pose(0.)
	g.players[1].position=-g.BASE_MARK
	g.players[1].serving=false
	g.players[1].pose(0.)
	g.ball=F.new(Vector3(0.,2.60,5.5),Vector3.ZERO)
	g.aim=rad_to_deg(atan(-1.65/(5.5+g.BASE_MARK.z)))/18.
	g.fire(0,F.SMASH,1,.6)
	for frame in 540:
		g.tick(F.DT,F.DT)
		if g.phase!=g.PLAY or g.rally==5: break
		if g.rally==4 and g.slot<0:
			g.begin_charge(4)
			g.charging=false
	check(g.rally==5 and a.struck_kind==F.KILL and g.start.y>=1.95,"could not put away a desperate block")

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
	smash_pressure()
	smash_follow_up()
	print("Reaction tests failed: ",errors)
	quit(int(errors>0))
