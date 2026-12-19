extends SceneTree
const F=preload("res://flight.gd")
const W=preload("res://footwork.gd")
const DT:=1./240.
var g
var a
var errors:=0

func _initialize(): call_deferred("run")

func check(ok:bool,why:String):
	if ok: return
	errors+=1
	if errors<12: push_error(why)

func tap(code:int):
	var e:=InputEventKey.new()
	e.keycode=code
	e.pressed=true
	g._input(e)
	e.pressed=false
	g._input(e)

func feed(auto_move:bool,wait:=0.,height:=1.80):
	g.reset()
	g.assist=auto_move
	g.receiver=0
	g.phase=g.PLAY
	a.height_m=height
	a.position=g.BASE_MARK
	a.serving=false
	a.pose(0.)
	g.ball=F.shot(Vector3(-1.14,2.42,-4.85),F.CLEAR,-1,-.32,0.,.66)
	g.plan()
	for frame in roundi(wait/DT): g.tick(DT,DT)
	if not auto_move:
		check(g.foot_phase==g.FootPhase.WAIT and a.position==g.BASE_MARK,"manual wait")
		tap(KEY_LEFT)
	check(g.foot_phase==g.FootPhase.SPLIT and a.footwork.push==1,"first press")

func ankle(side:String)->Vector3:
	return a.to_global(a.rig.get_bone_global_pose(a.bones["Shoe"+side]).origin)

func exercise(wait:float,mode:int,jump:=false,height:=1.80):
	feed(wait==0.,wait,height)
	var w=a.footwork
	var target:Vector3=g.destination
	var point:Vector3=g.intercept
	print("start ",wait," ",g.route_name," target ",target," contact ",point," jump ",jump)
	check(g.approach_options.size()==3 and g.approach_options[mode].get("chosen",false),"wrong route")
	check((target.x<point.x)==(mode==0) and (g.planned_hand>0)==(mode!=2),"wrong hand space")
	if mode<2:
		check(absf(point.y-g.jump_base(0))<.08,"lost high point")
		check(w.left_cross and w.gather_finish==(mode==1),"passing or gathering stride")
	else: check(not w.left_cross,"backhand took the overhead route")
	tap(KEY_I if jump else KEY_J)
	if jump:
		var win:Dictionary=g.jump_window()
		check(win.remaining>0. and win.remaining<g.seconds_to_contact(),"jump deadline")
		tap(KEY_SPACE)
		check(g.jump_order and is_equal_approx(g.jump_height,g.intercept.y-g.jump_base(0)),"height-dependent jump")
	elif wait>0.:
		check(g.jump_window().reason=="来不及站稳","late jump explanation")
		tap(KEY_SPACE)
		check(not g.jump_order and g.slot==1,"preserve ground stroke")
	var lead:=false
	for frame in 620:
		g.tick(DT,DT)
		if w.hip_turn>w.shoulder_turn+.15: lead=true
		if g.rally or g.phase!=g.PLAY: break
	check(g.rally==1 and g.last_jump==jump and a.footwork==w,"contact or duplicate split")
	check(a.to_global(a.sweet_spot).distance_to(g.start)<.004,"off strings")
	if mode==2: return
	check(lead and w.exchange and ankle("R").z>ankle("L").z,"hip lead or right support")
	if jump:
		check(w.push_at()>=w.support_at+.055 and w.push_at()<=w.support_at+.075,"balanced smash landing cushion")
		check(w.return_gain(w.support_at+.055)==0.,"ran on touchdown")
	var at:Vector3=a.position.slide(Vector3.UP)
	var anchor:=Vector3.ZERO
	for i in 125:
		var t:float=a.strike_age
		g.tick(DT,DT)
		if t<w.support_at:
			check(a.position.slide(Vector3.UP).distance_to(at)<.001,"moved before landing")
		elif t<w.support_at+.058:
			var p:=ankle("L")
			if anchor==Vector3.ZERO: anchor=p
			check(absf(p.y-W.FLOOR)<.009 and p.distance_to(anchor)<.009,"support foot slipped")
		elif t>w.support_at+.065:
			check(ankle("R").z<ankle("L").z,"feet did not exchange")
			break

func smash_balance():
	g.reset()
	a.struck_kind=F.SMASH
	a.landing_span=sqrt(2.*.52/g.JUMP_G)
	a.weight_offset=Vector3.ZERO
	a.strike_age=0.
	var w:=W.new()
	w.struck=true
	var front:Vector3=a.position+Vector3.FORWARD*2.
	w.absorb(a,Vector3.ZERO,Vector3(.47,2.37,-.59))
	var balanced:=w.push_at()
	a.strike_age=balanced
	check(w.landing_credit(a,front)>.95,"landing should replace second hop")
	check(w.landing_credit(a,a.position+Vector3.BACK*2.)==0.,"reused landing for a clear")
	a.strike_age+=.15
	check(w.landing_credit(a,front)==0.,"stale landing")
	a.strike_age=0.
	w.absorb(a,Vector3.ZERO,Vector3(.47,2.37,.48))
	var late:=w.push_at()
	w.absorb(a,Vector3.ZERO,Vector3(.47,2.37,.95))
	w.plan_restart(a,front)
	check(late>balanced+.05 and w.push_at()>late+.05,"backward reach did not delay recovery")
	check(w.restart_at>w.push_at() and w.smash_drive==0.,"passive smash skipped rebalancing")
	print("Smash support deadlines ",balanced," / ",late," / ",w.push_at()," reversal ",w.restart_at)
	# An opponent can still block after the player has started running in.
	a.jump_velocity=Vector3.FORWARD*.9
	w.absorb(a,Vector3.ZERO,Vector3(.47,2.37,-.75))
	a.strike_age=w.push_at()+.15
	a.approach_velocity=Vector3.FORWARD*2.
	check(w.landing_credit(a,front)==1.,"lost a running follow-up")
	check(w.landing_credit(a,a.position+Vector3.BACK*2.)==0.,"carried forward into a clear")
	a.approach_velocity=Vector3.BACK
	check(w.landing_credit(a,front)==0.,"used momentum after reversing")
	a.approach_velocity=Vector3.FORWARD*2.
	a.footwork=w
	a.plan_footwork(front,front+Vector3.UP,front+Vector3.BACK*.6,.095,.49,5.58)
	var run=a.footwork
	check(run.drive_start==0. and run.entry_speed>1.9,"stopped during a forward run")
	check(run.travel_at(.005)>.009 and absf(run.travel_at(run.lead_time-.0001)-run.length)<.001,"discontinuous run")
	g.reset()

func run():
	g=load("res://main.tscn").instantiate()
	root.add_child(g)
	g.set_physics_process(false)
	g.set_process(false)
	g.random.seed=33
	a=g.players[0]
	smash_balance()
	for scale in [.85,1.,1.16]:
		for pair in [[1.,W.DIRECT],[1.9,W.CHASSE],[2.36,W.CROSSOVER],[3.4,W.CHASSE_CROSS]]:
			check(W.choose_pattern(pair[0]*scale,2.,5.58,scale)==pair[1],"height scaling")
	check(W.choose_pattern(2.3,.57,5.58,1.,W.preparation(2.4,21.))==W.CHASSE,"fast feed")
	exercise(0.,0)
	# Start late on the higher clear to force the overhead and backhand routes.
	exercise(1.32,1)
	exercise(1.41,2)
	exercise(1.645,2)
	for height in [1.72,1.80,1.88]: exercise(0.,0,true,height)
	feed(true)
	g.tactical_return=true
	g.begin_charge(1)
	g.charging=false
	for i in ceili(g.meet/DT)+2:
		g.tick(DT,DT)
		if g.rally: break
	check(g.rally==1 and g.return_mark.distance_to(g.BASE_MARK)>.05,"directional return")
	g.tactical_return=false
	for i in 39: g.tick(DT,DT)
	# A fast reply interrupts the transfer before the player is back at base.
	var before:Vector3=a.position
	var left:=ankle("L")
	var right:=ankle("R")
	g.receiver=0
	g.ball=F.shot(Vector3(1.42,1.13,-1.26),F.NET,-1,.18,0.,.34)
	var previous=a.footwork
	g.plan()
	check(g.waiting_to_land and previous==a.footwork,"early reply cut off the support leg")
	for frame in 140:
		if a.strike_age>=previous.restart_at: break
		g.tick(DT,DT)
		check(a.footwork==previous and before.distance_to(a.position)<.001,"moved during landing")
	left=ankle("L")
	right=ankle("R")
	g.tick(DT,DT)
	check(not g.waiting_to_land and a.footwork!=previous,"missing split after transfer")
	check(a.to_global(a.footwork.initial[0]).distance_to(left)<.001 and a.to_global(a.footwork.initial[1]).distance_to(right)<.001,"lost landing pose")
	g.tick(DT,DT)
	check(before.distance_to(a.position)<.001 and ankle("L").distance_to(left)<.06 and ankle("R").distance_to(right)<.06,"interrupted landing snapped")
	feed(true)
	var w=a.footwork
	tap(KEY_J)
	tap(KEY_BACKSPACE)
	check(a.footwork==w and g.on_route() and g.slot<0,"cancel interrupted approach")
	g.settings.apply_options(true,true,false)
	check(a.footwork==w and g.on_route(),"mode change reset approach")
	g.reset()
	g.phase=g.PLAY
	g.receiver=0
	g.ball=F.shot(Vector3(1.14,2.42,-4.85),F.CLEAR,-1,.32,0.,.66)
	g.plan()
	g.settings.apply_options(true,true,true)
	check(g.foot_phase==g.FootPhase.SPLIT,"mode change did not start")
	g.reset()
	g.speed=.82
	tap(KEY_V)
	check(g.playback_rate()==.25,"serve speed")
	tap(KEY_V)
	check(g.playback_rate()==.82,"restore T speed")
	print("Approach tests failed: ",errors)
	quit(int(errors>0))
