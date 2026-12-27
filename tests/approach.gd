extends SceneTree
const Receive=preload("support/receive.gd")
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
	Receive.read_ball(g)
	while g.ball.elapsed<wait: g.tick(DT,DT)
	if not auto_move:
		check(g.foot_phase==g.FootPhase.WAIT and a.position==g.BASE_MARK,"manual wait")
		tap(KEY_LEFT)
	check(g.foot_phase==g.FootPhase.SPLIT and a.footwork.push==1,"first press")

func ankle(side:String)->Vector3:
	return a.to_global(a.rig.get_bone_global_pose(a.bones["Shoe"+side]).origin)

func displayed(name:String)->Vector3:
	return a.shape.get_bone_global_pose(a.bones[name]).origin

func lateral_cross(side:int,offset:float,dt:float):
	g.reset()
	g.phase=g.PLAY
	g.receiver=0
	g.assist=true
	a.serving=false
	g.ball=F.shot(Vector3(1.14*side,2.42,-4.85),F.CLEAR,-1,.32*side,0.,.66)
	a.position=Vector3(-offset*side,0.,3.12)
	g.plan()
	a.position.z=g.landing.z
	a.pose(0.)
	g.plan()
	Receive.read_ball(g)
	var w=a.footwork
	var tag:=" lateral %d %.2f"%[side,offset]
	check(w.lateral_pass,"missing lateral pass"+tag)
	var over:=0.
	var low:=INF
	var high:=-INF
	var clearance:=INF
	var turn:=0.
	for frame in ceili(2./dt):
		g.tick(dt,dt)
		if w.finish>.5: break
		if w.distance<.35: continue
		var l:=displayed("ShoeL")
		var r:=displayed("ShoeR")
		var hip:=displayed("Hip")
		var axis:=displayed("ThighR")-displayed("ThighL")
		var near:=Geometry3D.get_closest_points_between_segments(l,displayed("CalfL"),r,displayed("CalfR"))
		clearance=minf(clearance,near[0].distance_to(near[1]))
		turn=maxf(turn,absf(atan2(axis.z,axis.x)))
		low=minf(low,hip.y)
		high=maxf(high,hip.y)
		var pass_by:=(l-r)*side
		over=maxf(over,pass_by.dot(w.route))
		if pass_by.dot(w.route)>.04: check(pass_by.z>.19,"pass crossed in front"+tag)
	check(over>.12 and over<.39 and clearance>.10,"excessive crossover or shin collision"+tag)
	check(high-low>.02 and high-low<.08 and turn<.16,"lateral hip motion"+tag)

# Measure the visible pass along the retreat, independently of the
# distance between two successive landings of the same foot.
func rear_pass(side:int,extra:float,dt:float):
	g.reset()
	g.assist=true
	g.receiver=0
	g.phase=g.PLAY
	a.position=Vector3(-extra*side,0.,3.12-.5*extra)
	a.serving=false
	a.pose(0.)
	g.ball=F.shot(Vector3(1.14*side,2.42,-4.85),F.CLEAR,-1,.32*side,0.,.66)
	g.plan()
	Receive.read_ball(g)
	tap(KEY_J)
	var w=a.footwork
	var label:=" side %d offset %.2f dt %.4f"%[side,extra,dt]
	check(w.long_cross if side>0 else w.left_cross,"missing rear route"+label)
	check(w.passes==(1 if extra==0. else 2),"changed pass count"+label)
	var anchor:=Vector3.ZERO
	var peak:=0.
	var trough:=1.
	var rebound:=0.
	var overtake:=0.
	var width:=0.
	var clearance:=INF
	var lane:=W.across(w.route)
	var head_min:=INF
	var head_max:=-INF
	var heel:=0.
	var origin:Vector3=a.position
	for frame in ceili(2./dt):
		g.tick(dt,dt)
		if w.distance<w.pad_mark+.35: continue
		var left:=displayed("ShoeL")
		var right:=displayed("ShoeR")
		var hip:=displayed("Hip").y
		# Measure across the line of travel at the pass, not at the
		# intentionally wider stance for the overhead shot.
		var lead:float=(left-right).dot(w.route)
		if lead>overtake:
			overtake=lead
			width=absf((left-right).dot(lane))
		var near:=Geometry3D.get_closest_points_between_segments(left,displayed("CalfL"),right,displayed("CalfR"))
		clearance=minf(clearance,near[0].distance_to(near[1]))
		if w.finish<.30:
			var head:=displayed("Head").dot(lane)
			head_min=minf(head_min,head)
			head_max=maxf(head_max,head)
		if w.distance<w.cross_mark-w.rear_lead(): peak=maxf(peak,hip)
		elif w.distance<w.rear_release(w.cross_mark):
			var toe:Vector3=a.to_global(displayed("ToeR"))
			if anchor==Vector3.ZERO: anchor=toe
			check(anchor.distance_to(toe)<.003,"forefoot moved under load"+label)
			heel=maxf(heel,right.y-W.FLOOR)
			trough=minf(trough,hip)
		else: rebound=maxf(rebound,hip)
		if w.distance>=w.length-.001: break
	check(overtake>.14 and overtake<.30,"rear overtake %.3f"%overtake+label)
	check(width>.18 and width<.32 and clearance>.09,"rear lane or shin clearance "+str([width,clearance])+label)
	check(head_max-head_min<.055 and maxf(peak,rebound)-trough<.07,"excessive upper body movement"+label)
	check(trough>.81 and peak<.94,"sitting or locking the hips during the passing stride"+label)
	check(heel>.012 and minf(peak,rebound)>trough+.045,"missing heel release or load"+label)
	var finish:Vector3=a.to_global(displayed("ShoeR"))-origin
	check(finish.distance_to(w.route*w.length+W.REAR_STANCE)<.005,"shortened right plant"+label)

func straight_pass(z:float,manual:bool):
	g.reset()
	g.assist=not manual
	g.receiver=0
	g.phase=g.PLAY
	a.position=Vector3(0.,0.,z)
	a.serving=false
	a.pose(0.)
	g.ball=F.shot(Vector3(0.,2.42,-4.85),F.CLEAR,-1,0.,0.,.66)
	g.plan()
	Receive.read_ball(g)
	if manual: tap(KEY_S)
	tap(KEY_J)
	var w=a.footwork
	var tag:=" straight retreat z=%.2f"%z
	check(w.long_cross and not w.china_jump and absf(w.route.x)<.16,"missing side-on pass"+tag)
	var origin:Vector3=a.position
	var right_first:=false
	var opening:=0.
	var over:=0.
	for frame in ceili(2./DT):
		g.tick(DT,DT)
		if w.distance<=0.: continue
		var left:=displayed("ShoeL")
		var right:=displayed("ShoeR")
		var gap:float=(left-right).dot(w.route)
		if w.distance<.11 and right.y>W.FLOOR+.004 and left.y<W.FLOOR+.003:
			right_first=true
		if w.distance<.54: check(gap<0.,"left gather led right"+tag)
		if w.distance<w.cross_mark: opening=maxf(opening,-gap)
		over=maxf(over,gap)
		if w.distance>=w.length-.001: break
	check(right_first and opening>.65,"missing right opening stride"+tag)
	check(over>.03 and over<.16,"left foot overtake %.3f"%over+tag)
	var finish:Vector3=a.to_global(displayed("ShoeR"))-origin
	check(finish.distance_to(w.route*w.length+W.REAR_STANCE)<.005,"changed final plant"+tag)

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
		check(g.jump_order,"attack did not choose jump")
		var schedule:float=g.meet
		tap(KEY_SPACE)
		check(g.meet==schedule,"Space replaced auto jump")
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
	a.strike_age=0.
	w.absorb(a,Vector3.ZERO,Vector3(.47,2.37,.48))
	var late:=w.push_at()
	w.absorb(a,Vector3.ZERO,Vector3(.47,2.37,.95))
	w.plan_restart(a,front)
	check(late>balanced+.05 and w.push_at()>late+.05,"backward reach did not delay recovery")
	check(w.restart_at>w.push_at() and w.smash_drive==0.,"passive smash skipped rebalancing")
	print("Smash support deadlines ",balanced," / ",late," / ",w.push_at()," reversal ",w.restart_at)
	# Landing alone gives no credit. Only a fresh press while actually
	# walking in the same direction can preserve entry speed.
	a.jump_velocity=Vector3.FORWARD*.9
	w.absorb(a,Vector3.ZERO,Vector3(.47,2.37,-.75))
	a.strike_age=w.push_at()+.15
	a.footwork=w
	a.plan_footwork(front,front+Vector3.UP,front+Vector3.BACK*.6,.095,.49,5.58)
	check(a.footwork.drive_start>0. and a.footwork.entry_speed==0.,"landing replaced split")
	a.approach_velocity=Vector3.FORWARD*2.
	a.plan_footwork(front,front+Vector3.UP,front+Vector3.BACK*.6,.095,.49,5.58,0.,false,true)
	var run=a.footwork
	check(run.drive_start==0. and run.entry_speed>1.9,"stopped during a forward run")
	check(run.travel_at(.005)>.009 and absf(run.travel_at(run.lead_time-.0001)-run.length)<.001,"discontinuous run")
	g.reset()

func attacking_clear(side:int,kind:=F.FLAT_CLEAR):
	g.reset()
	g.assist=false
	g.receiver=0
	g.phase=g.PLAY
	a.serving=false
	a.position=g.BASE_MARK
	a.pose(0.)
	g.ball=F.shot(Vector3(side*1.2,2.37,-5.25),kind,-1,.3*side,.91 if kind==F.FLAT_CLEAR else .40,.50)
	g.plan(kind)
	Receive.read_ball(g)
	for i in 44: g.tick(DT,DT)
	tap(KEY_S)
	if kind==F.CLEAR:
		for i in 38: g.tick(DT,DT)
	tap(KEY_J)
	var w=a.footwork
	var moving:=false
	var plant:=-1.
	var low:=INF
	var knee_shift:=0.
	for i in 480:
		g.tick(DT,DT)
		if g.phase!=g.PLAY or g.rally: break
		if w.distance>.08 and w.distance<w.length-.25:
			low=minf(low,displayed("Hip").y)
			var knee:Vector3=a.rig.get_bone_global_pose(a.bones.CalfR).origin
			knee_shift=maxf(knee_shift,knee.distance_to(displayed("CalfR")))
		if a.stroke_time>-.18 and a.stroke_time<-.08 and w.distance<w.length-.08:
			moving=true
		if w.distance>=w.length-.003 and plant<0.: plant=g.meet-g.ball.elapsed
	check(g.rally==1 and (w.left_cross or w.long_cross),"missing rear pass and hit")
	check(moving and low>.78,"crouch or stopped before the swing")
	check(knee_shift<.07,"rear pass twisted the support knee "+str(knee_shift))
	check(plant>=0. and plant<.04,"early final step "+str(plant))
	check(a.to_global(a.sweet_spot).distance_to(g.start)<.004,"moving contact missed the strings")

func run():
	g=load("res://main.tscn").instantiate()
	root.add_child(g)
	g.set_physics_process(false)
	g.set_process(false)
	g.random.seed=33
	a=g.players[0]
	smash_balance()
	straight_pass(3.5,false)
	straight_pass(3.,true)
	straight_pass(1.56,false)
	straight_pass(1.3,true)
	for side in [-1,1]:
		lateral_cross(side,1.9,DT)
		lateral_cross(side,2.49,2.*DT)
		rear_pass(side,0.,DT)
		rear_pass(side,1.24,2.*DT)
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
	# Interrupt before support, including after a balanced ground stroke.
	while a.strike_age+3.*DT<a.footwork.push_at(): g.tick(DT,DT)
	var before:Vector3=a.position
	var left:=ankle("L")
	var right:=ankle("R")
	g.receiver=0
	g.ball=F.shot(Vector3(1.42,1.13,-1.26),F.NET,-1,.18,0.,.34)
	var previous=a.footwork
	g.plan()
	check(g.waiting_to_land and previous==a.footwork,"early reply cut off the support leg")
	for frame in 140:
		if g.ball.elapsed+g.delay>=g.reaction and a.strike_age>=previous.restart_at: break
		g.tick(DT,DT)
		if a.strike_age<previous.push_at(): check(a.footwork==previous and before.distance_to(a.position)<.001,"moved during landing")
	before=a.position
	left=ankle("L")
	right=ankle("R")
	g.update_start()
	check(not g.waiting_to_land and a.footwork!=previous,"missing split after transfer")
	check(a.to_global(a.footwork.initial[0]).distance_to(left)<.001 and a.to_global(a.footwork.initial[1]).distance_to(right)<.001,"lost landing pose")
	g.tick(DT,DT)
	var carry:float=a.footwork.travel_at(maxf(0.,DT-a.footwork.drive_start))
	check(absf(before.distance_to(a.position)-carry)<.001 and ankle("L").distance_to(left)<.06 and ankle("R").distance_to(right)<.06,"interrupted landing snapped")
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
	Receive.read_ball(g)
	g.settings.apply_options(true,true,true)
	check(g.foot_phase==g.FootPhase.SPLIT,"mode change did not start")
	g.reset()
	g.speed=.82
	tap(KEY_V)
	check(g.playback_rate()==.25,"serve speed")
	tap(KEY_V)
	check(g.playback_rate()==.82,"restore T speed")
	for side in [-1,1]:
		attacking_clear(side)
		attacking_clear(side,F.CLEAR)
	print("Approach tests failed: ",errors)
	quit(int(errors>0))
