extends SceneTree
const Receive=preload("support/receive.gd")
const F=preload("res://flight.gd")
const W=preload("res://footwork.gd")
const DT:=1./240.
var g
var player
var errors:=0

func _initialize(): call_deferred("run")

func check(ok:bool,message:String):
	if not ok:
		errors+=1
		if errors<=12: push_error(message)

func key(code:int,down:=true):
	var event:=InputEventKey.new()
	event.keycode=code
	event.pressed=down
	g._input(event)

func advance(frames:int):
	for i in frames: g.tick(DT,DT)

func feed(auto_move:bool,s:int,front:bool,read:=true):
	g.reset()
	g.phase=g.PLAY
	g.receiver=0
	g.assist=auto_move
	player.serving=false
	player.position=Vector3(-s*.57,0,3.92) if front else Vector3(0,0,3.12)
	player.pose(0.)
	g.ball=F.shot(Vector3(s*1.42,1.13,-1.26),F.NET,-1,s*.18,0,.34) if front else F.shot(Vector3(s*1.14,2.42,-4.85),F.CLEAR,-1,s*.32,0,.66)
	g.plan()
	if read: Receive.read_ball(g)

func route(auto_move:bool,s:int,front:bool,hold:bool,depth_key:=false)->Vector3:
	feed(auto_move,s,front)
	var start:Vector3=player.position
	var code:=KEY_LEFT if s<0 else KEY_RIGHT
	if depth_key: code=KEY_UP if front else KEY_DOWN
	key(code)
	if not hold: key(code,false)
	var w=player.footwork
	var target:Vector3=g.destination
	check(g.foot_phase==g.FootPhase.SPLIT and w.push==-s,"wrong first press")
	advance(floori(w.split_time/DT))
	check(start.is_equal_approx(player.position) and w.distance==0.,"translated during split")
	advance(14)
	var path:Vector3=player.position-start
	check(path.normalized().dot((target-start).normalized())>.999,"raw key overrode diagonal run")
	check(g.foot_phase==g.FootPhase.TRAVEL and w.distance>0.,"no drive")
	if hold: key(code,false)
	var before:Vector3=player.position
	g.begin_charge(1)
	g.charging=false
	for frame in 540:
		if g.rally or g.phase!=g.PLAY: break
		g.tick(DT,DT)
		check(player.footwork==w,"restarted when selecting shot")
	check(g.rally==1 and g.foot_phase==g.FootPhase.RECOVER,"miss or no recovery")
	check(player.position.distance_to(target)<.12,"did not finish run")
	check(player.struck_hand==(s if front else 1),"changed hands on the way")
	if front:
		check(w.closing and w.lunge>.48 and w.elapsed_close<.77*w.duration,"expected contact during right lunge")
		advance(32)
		check(w.lunge>.9,"missing final right-foot plant")
	return before

# A direct plan() fixture skips the pose at the end of the previous hit.
# Start with a real wind-up so the new split must survive that frame.
func live_start(server:int,seed_value:int,dt:float,auto_move:bool)->Dictionary:
	g.server=server
	g.reset()
	g.assist=auto_move
	g.random.seed=seed_value
	key(KEY_SPACE)
	key(KEY_SPACE,false)
	for i in ceili(4./dt):
		g.tick(dt,dt)
		if g.phase==g.PLAY and g.receiver==0: break
	var tag:=" server %d seed %d assist %s"%[server,seed_value,auto_move]
	check(g.phase==g.PLAY and g.receiver==0,"no live feed"+tag)
	if not auto_move:
		check(g.foot_phase==g.FootPhase.WAIT,"manual launch without a key"+tag)
		var delta:Vector3=g.landing-player.reach_center()
		var code:=KEY_W if delta.z<0. else KEY_S
		key(code)
		key(code,false)
	Receive.read_ball(g)
	var w=player.footwork
	var origin:Vector3=player.position
	check(g.foot_phase==g.FootPhase.SPLIT and w.active and w.age==0.,"split released on contact"+tag)
	var lift:=0.
	for i in floori(w.split_time/dt):
		g.tick(dt,dt)
		var l:float=player.rig.get_bone_global_pose(player.bones["ShoeL"]).origin.y
		var r:float=player.rig.get_bone_global_pose(player.bones["ShoeR"]).origin.y
		lift=maxf(lift,minf(l,r))
	check(player.position.is_equal_approx(origin) and lift>.14,"slid instead of splitting"+tag)
	key(KEY_J)
	key(KEY_J,false)
	for i in roundi(.075/dt): g.tick(dt,dt)
	var travel:=W.flat(player.position-origin).length()
	check(w==player.footwork and g.foot_phase==g.FootPhase.TRAVEL,"lost split during selection"+tag)
	check(travel>.05 and absf(travel-w.travel_at(w.age-w.drive_start))<.001,"ignored stride timing"+tag)
	return {"plan":[w.push,w.pattern,w.split_time,g.destination],"root":player.position,"feet":w.shoes.duplicate()}

func recover(auto_move:bool,slot:=F.HIGH_CLEAR_SLOT):
	feed(auto_move,-1,false)
	key(KEY_LEFT)
	key(KEY_LEFT,false)
	g.begin_charge(slot)
	g.charging=false
	# A tap lets the opponent kill the shuttle directly at our base.
	# Send the clear deep enough for a return that requires a split.
	if auto_move and slot==F.HIGH_CLEAR_SLOT: g.power=.30
	var pressed:=false
	for frame in ceili(g.meet/DT)+2:
		if g.rally: break
		if not auto_move and not pressed and g.meet-g.ball.elapsed<.025:
			key(KEY_W)
			pressed=true
		advance(1)
	var previous=player.footwork
	var base:Vector3=g.BASE_MARK
	var start:Vector3=player.position
	if auto_move: key(KEY_A)
	for i in 96:
		var age:float=player.strike_age
		advance(1)
		if age<previous.push_at(): check(start.is_equal_approx(player.position),"moved before push-off")
	check(g.receiver==1 and g.foot_phase==g.FootPhase.RECOVER,"not in recovery")
	check(player.footwork==previous and not previous.active,"recovery triggered new split")
	if auto_move:
		check(player.position.distance_to(base)<start.distance_to(base),"did not return to centre")
	else:
		check(player.position.is_equal_approx(start),"aim became recovery without new input")
		key(KEY_W,false)
		pressed=false
	for frame in 550:
		if g.receiver==0 or g.phase!=g.PLAY: break
		if not auto_move and not pressed and g.meet-g.ball.elapsed<.2:
			key(KEY_RIGHT)
			pressed=true
		advance(1)
	check(g.phase==g.PLAY and g.receiver==0,"no opponent return")
	if auto_move:
		# A reply can catch a walk or a quick chasse mid-stride.
		# Allow only the planned brake before the next split.
		if g.waiting_to_land:
			for i in ceili((g.reaction+previous.coast_time)/DT)+2:
				if g.on_route(): break
				advance(1)
		check(g.foot_phase==g.FootPhase.SPLIT and player.footwork!=previous,"auto missed incoming return")
		key(KEY_A,false)
		return
	check(player.position.x>start.x+.24,"late manual return did not start before reply")
	check(g.matches_landing(KEY_RIGHT) and not g.on_route() and player.footwork==previous,"held return started the next shot")
	key(KEY_RIGHT,false)
	key(KEY_RIGHT)
	key(KEY_RIGHT,false)
	# The right tap now also returns forward. This reply goes behind
	# the runner, so the existing reversal brake precedes the split.
	check(previous.coast_time>0. and g.waiting_to_land,"missing diagonal return brake")
	for i in ceili((g.reaction+previous.coast_time)/DT)+2:
		if g.on_route(): break
		advance(1)
	check(g.on_route() and player.footwork!=previous and player.footwork.entry_speed==0.,"fresh reversal did not start from rest")
	var route=player.footwork
	advance(24)
	check(g.on_route() and player.footwork==route,"release cancelled running split")

# Start with weight still on the back foot after a late overhead. Reading
# the reply overlaps recovery, but the new split must wait for both.
func pressured_reply(fast:bool,dt:float,wide:=false):
	g.reset()
	g.random.seed=4
	g.phase=g.PLAY
	g.receiver=1
	var a=g.players[1]
	a.position=Vector3(0,0,-2.50)
	a.serving=false
	a.pose(0.)
	a.strike(a.to_global(Vector3(.35,2.20,1.02)),1,F.CLEAR,.45,Vector3.BACK)
	var old=a.footwork
	a.strike_age=.15
	a.step_balance(dt,false,Vector3.ZERO,Vector3.ZERO,0.)
	var base:Vector3=a.position
	check(old.balance_extra>.25 and a.reach_center().distance_to(base)>.02,"missing rear load")
	var from:=Vector3(0.,2.42,4.50)
	var kind:=F.SMASH if fast else F.CLEAR
	g.ball=F.shot(from,kind,1,0.,0.,.60)
	if wide: g.ball=F.new(from,Vector3(28.,-7.,-55.))
	g.plan(kind)
	var read:float=g.reaction
	check(g.reading_return and g.ai_choice.is_empty(),"planned a reply at contact")
	var restarted:=false
	for i in ceili(3./dt):
		var t:float=a.strike_age
		var elapsed:float=g.ball.elapsed+g.delay
		var support:Vector3=a.reach_center()
		g.tick(dt,dt)
		if g.rally or g.phase!=g.PLAY: break
		if elapsed<read or t<old.restart_at:
			check(a.footwork==old and base.is_equal_approx(a.position) and not a.approaching,"started before regaining support")
			check(g.ai_choice.is_empty(),"selected a shot before recovery")
		elif not restarted:
			restarted=true
			check(not g.waiting_to_land and not g.reading_return,"still waiting after recovery")
			check(support.distance_to(base)<.01,"weight failed to settle")
			check(t-old.restart_at<dt+.001 and g.reaction==read,"charged reaction twice")
			if fast:
				check(g.ai_choice.is_empty() and not a.approaching,"chased a passing smash")
			else:
				check(a.footwork!=old and a.footwork.drive_start==a.footwork.split_time,"split deadline counted twice")
	if wide: check(g.rally==0 and g.phase==g.OVER and g.winner==1 and g.result=="出界","wide smash was steered back in")
	elif fast: check(g.rally==0 and g.phase==g.OVER and g.winner==0 and g.result=="落地","reached a passing smash too soon")
	else: check(restarted and g.rally==1,"failed to use time on the high clear")

func balance_load():
	g.reset()
	var a=g.players[1]
	var w=a.footwork
	w.absorb(a,Vector3.ZERO,Vector3(.47,2.37,-.52))
	check(w.balance_extra==0.,"penalised a prepared overhead")
	w.absorb(a,Vector3.ZERO,Vector3(.32,2.15,.53))
	var mild:float=w.push_at()
	w.absorb(a,Vector3.ZERO,Vector3(.32,2.15,.93))
	var deep:float=w.push_at()
	w.absorb(a,Vector3.BACK*3.,Vector3(.32,2.15,.93))
	check(mild>.22 and deep>mild and w.push_at()>deep,"depth and momentum must increase recovery")
	a.braking_strength=1.3
	w.absorb(a,Vector3.ZERO,Vector3(.32,2.15,.93))
	check(w.push_at()<deep,"braking ability did not affect balance")
	a.braking_strength=1.
	a.weight_offset=Vector3.BACK*.30
	w.absorb(a,Vector3.ZERO,Vector3(.2,2.,.30))
	check(w.balance_extra>.06,"rearward centre ignored")
	a.weight_offset=Vector3.ZERO
	w.absorb(a,Vector3.ZERO,Vector3(1.35,1.,0.))
	check(w.balance_extra>.1,"unsupported side reach")
	g.reset()
	check(not g.needs_support(1) and not g.waiting_to_land,"balance carried across points")

# Take a real drive with the right heel still airborne, then send the
# next ball back before the lunge has finished. No new route or plant
# is allowed to take over while charging or steering.
func auto_lunge(dt:float):
	g.reset()
	g.assist=true
	g.phase=g.PLAY
	g.receiver=0
	player.serving=false
	player.position=Vector3(-2.3,0.,3.5)
	player.pose(0.)
	g.ball=F.shot(Vector3(0.,1.68,-4.5),F.DRIVE,-1,0.,0.,.60)
	g.plan(F.DRIVE)
	key(KEY_K)
	key(KEY_K,false)
	for frame in 160:
		g.tick(dt,dt)
		if g.rally: break
	var old=player.footwork
	var at:Vector3=player.position
	check(g.rally==1 and old.defense and old.struck,"missing defensive lunge")
	check(old.push_at()>.30 and old.push_at()<.62,"wide lunge needs braking")
	for frame in floori(.20/dt): g.tick(dt,dt)
	check(at.is_equal_approx(player.position),"started back during heel plant")
	var center:Vector3=player.reach_center()
	old.plan_restart(player,center+old.load_axis*2.)
	var along:float=old.restart_at
	old.plan_restart(player,center-old.load_axis*2.)
	var reverse:float=old.restart_at
	check(reverse>along+.08,"turning off a loaded leg is as fast as following through")
	g.receiver=0
	g.ball=F.shot(Vector3(-1.14,2.42,-4.85),F.CLEAR,-1,-.32,0.,.66)
	g.plan(F.CLEAR)
	Receive.read_ball(g)
	var deadline:float=old.restart_at
	check(g.waiting_to_land and deadline>player.strike_age,"overwrote previous lunge")
	key(KEY_LEFT)
	g.tick(dt,dt)
	key(KEY_LEFT,false)
	key(KEY_J)
	key(KEY_F)
	key(KEY_F,false)
	check(g.waiting_to_land and player.footwork==old,"early F bypassed braking")
	key(KEY_BACKSPACE)
	key(KEY_BACKSPACE,false)
	key(KEY_J,false)
	check(g.waiting_to_land and player.footwork==old,"cancel removed support")
	key(KEY_J)
	var begin:float=player.strike_age
	for frame in 180:
		if player.strike_age>=deadline: break
		g.tick(dt,dt)
		check(old==player.footwork and at.is_equal_approx(player.position),"moved before regaining balance")
		check(old.restart_at==deadline and not player.approaching,"held key refreshed deadline")
	key(KEY_J,false)
	check(absf(g.power-minf(1.,(player.strike_age-begin)/g.CHARGE_SECONDS))<.001,"charge interrupted by balance")
	g.tick(dt,dt)
	check(not g.waiting_to_land and g.on_route() and player.footwork!=old and g.locked_hand!=0,"queued stroke lost on restart")
	check(at.is_equal_approx(player.position),"teleported at restart")
	print("Auto lunge: along %.3f reverse %.3f actual %.3f s"%[along,reverse,deadline])

func early_manual_reply(dt:float):
	for choice in [0,KEY_LEFT,KEY_RIGHT]:
		g.reset()
		g.assist=false
		g.phase=g.PLAY
		g.receiver=1
		player.position=g.BASE_MARK
		player.serving=false
		player.strike(player.position+Vector3(.32,2.15,.93),1,F.CLEAR,.6)
		var old=player.footwork
		player.strike_age=.19
		var start:Vector3=player.position
		if choice!=KEY_RIGHT: key(KEY_W)
		g.receiver=0
		g.ball=F.shot(Vector3(-1.14,2.42,-4.85),F.CLEAR,-1,-.32,0.,.66)
		g.plan(F.CLEAR)
		if choice:
			key(choice)
			key(choice,false)
			check(g.waiting_to_land,"early press lost")
		Receive.read_ball(g)
		var deadline:float=old.restart_at if choice else old.push_at()
		while player.strike_age<deadline:
			g.tick(dt,dt)
			check(player.position.is_equal_approx(start) and player.footwork==old,"early reply bypassed balance")
		g.tick(dt,dt)
		if not choice:
			for i in ceili(.15/dt): g.tick(dt,dt)
			check(player.position.is_equal_approx(start) and not g.on_route(),"opposite recovery ran after transfer")
		elif choice==KEY_LEFT:
			check(g.on_route() and g.movement_keys()==Vector3.ZERO,"correct press lost or stale direction")
		else:
			check(g.wrong_step!=null and not g.on_route(),"missed early wrong split")
		key(KEY_W,false)

func manual_reversal(dt:float,early:bool):
	g.reset()
	g.assist=false
	g.phase=g.PLAY
	g.receiver=1
	player.serving=false
	player.position=g.BASE_MARK
	player.strike(player.position+Vector3(.5,1.5,-.4),1,F.DRIVE,.45)
	player.strike_age=.9
	key(KEY_D)
	g.receiver=0
	g.ball=F.shot(Vector3(-1.14,2.42,-4.85),F.CLEAR,-1,-.32,0.,.66)
	g.plan(F.CLEAR)
	Receive.advance_to_read(g)
	player.approach_velocity=Vector3.RIGHT*4.
	g.update_start()
	var old=player.footwork
	var start:Vector3=player.position
	var deadline:float=old.restart_at
	check(g.awaiting_direction and not g.waiting_to_land and old.coast_time>.05,"reverse did not brake immediately")
	var speed:=4.
	for i in 48:
		if player.strike_age>=deadline: break
		if early and i==3:
			key(KEY_LEFT)
			key(KEY_LEFT,false)
			check(g.waiting_to_land and deadline==old.restart_at,"braking restarted on correction")
		var x:float=player.position.x
		g.tick(dt,dt)
		var v:float=(player.position.x-x)/dt
		check(v>=0. and v<=speed+.001 and player.footwork==old,"manual reversal skipped braking")
		speed=v
	check(absf(player.position.x-start.x-2.*old.coast_time)<.001,"wrong manual stopping distance")
	if not early:
		var stop:Vector3=player.position
		for i in 20: g.tick(dt,dt)
		check(g.wrong_step==null and not g.on_route() and player.position.is_equal_approx(stop),"started without correct direction")
		key(KEY_A)
		key(KEY_A,false)
	g.tick(dt,dt)
	check(g.on_route() and not g.waiting_to_land and player.footwork!=old,"missed restart after braking")
	key(KEY_D,false)

func net_chord(side:int,code:int,order:int):
	g.reset()
	g.assist=false
	g.phase=g.PLAY
	g.receiver=1
	player.serving=false
	player.position=Vector3(0.,0.,4.6)
	player.pose(0.)
	var start:Vector3=player.position
	if order==2:
		player.strike(start+Vector3(.4,2.35,-.55),1,F.CLEAR,.5)
		player.strike_age=.9
		key(KEY_UP)
	g.receiver=0
	g.ball=F.shot(Vector3(side*1.42,1.13,-1.26),F.NET,-1,side*.18,0.,.34)
	g.plan(F.NET)
	Receive.advance_to_read(g)
	if order==2: player.approach_velocity=Vector3.FORWARD*4.
	g.update_start()
	if order==2:
		check(not g.on_route(),"held recovery auto-started")
		key(KEY_UP,false)
	if order!=1: key(KEY_UP)
	key(code)
	if order==1: key(KEY_UP)
	key(code,false)
	key(KEY_UP,false)
	var w=player.footwork
	var line:Vector3=(g.destination-start).normalized()
	check(g.on_route() and w.net and g.depth_aim==0.,"missing net start or direction leaked into aim")
	if order==2: check(w.entry_speed>2. and w.drive_start==0.,"matching recovery stopped")
	advance(24)
	# A running recovery is already pushing. From rest, check the low
	# hand first and measure the same 100 ms of reach after the split.
	var split_ticks:=roundi(w.drive_start/DT)
	if split_ticks>0:
		var hip:Vector3=player.rig.get_bone_global_pose(player.bones.Hip).origin
		check(absf(player.grip_position.y-hip.y)<.14,"raised racket before the net push")
		check((player.grip_position-player.shoulder_position).dot(line)>.40,"hand trailed the net push")
		advance(split_ticks)
	check((player.grip_position-player.shoulder_position).dot(line)>.46 and player.sweet_spot.dot(line)>.98,"racket did not lead net approach")
	advance(48-split_ticks)
	var gap:=start.distance_to(player.position)
	var expected:float=(.30-w.drive_start-.5*w.ramp)*g.run_speed(0)+.5*w.ramp*w.entry_speed
	check(gap>1.10 and absf(gap-expected)<.015 and gap<=.30*g.run_speed(0)+.001,"slow or over-speed approach")
	for i in 240:
		if g.rally or g.phase!=g.PLAY: break
		advance(1)
	check(g.rally==1 and player.to_global(player.sweet_spot).distance_to(g.start)<.005,"net chord missed contact")

func reverse_run(dt:float):
	g.reset()
	g.assist=true
	g.phase=g.PLAY
	g.receiver=0
	player.serving=false
	player.position=g.BASE_MARK
	player.strike(player.position+Vector3(.5,1.5,-.4),1,F.DRIVE,.45)
	player.strike_age=.9
	player.approach_velocity=Vector3.RIGHT*4.
	player.recovery.plan(player,g.BASE_MARK,1.)
	var old=player.footwork
	old.plan_restart(player,player.position+Vector3.RIGHT*2.)
	check(not g.needs_support(0),"charged expired recovery on a slow reply")
	g.ball=F.shot(Vector3(-1.14,2.42,-4.85),F.CLEAR,-1,-.32,0.,.66)
	g.plan(F.CLEAR)
	Receive.advance_to_read(g)
	player.approach_velocity=Vector3.RIGHT*4.
	g.update_start()
	var start:Vector3=player.position
	var speed:=4.
	check(g.waiting_to_land and old.coast_time>.05,"instant reversal during return run")
	for frame in 40:
		if player.strike_age>=old.restart_at: break
		var before:float=player.position.x
		g.tick(dt,dt)
		var v:float=(player.position.x-before)/dt
		check(v>=0. and v<=speed+.001 and player.footwork==old,"return did not slow progressively")
		speed=v
	g.tick(dt,dt)
	check(absf(player.position.x-start.x-2.*old.coast_time)<.001 and g.on_route(),"incorrect stopping distance")

# Keep the same 3.1 m route and vary only the deadline. Check the actual
# movement integral, support sequence and heel time, not just the label.
func tempo_trial(eta:float,dt:float)->Dictionary:
	g.reset()
	var origin:=Vector3(0.,0.,5.4)
	var axis:=Vector3(.36,0.,-.933).normalized()
	var mark:=origin+axis*3.1
	var point:=mark+axis*1.1+Vector3.UP*.85
	player.position=origin
	player.pose(0.)
	var w:=W.new()
	w.begin(player,point,point,mark,0.,eta,5.58,8.)
	var energy:=0.
	var heel:=INF
	var first:=INF
	var up:=false
	for i in ceili((eta+.12)/dt):
		var before:Vector3=player.position
		var remaining:=before.distance_to(mark)
		var step:=w.travel_dt(dt,eta-w.age,remaining,5.58)*5.58
		player.position=before.move_toward(mark,step)
		var delta:Vector3=player.position-before
		if delta.length()>.000001: energy+=g.Stamina.movement_cost(delta,dt,w.cadence)
		w.update(player,dt,point,mark,eta-w.age-dt,5.58)
		if not w.closing and w.age>w.drive_start:
			if w.shoes[1].y>.15: up=true
			if up and w.shoes[1].y<.115: first=minf(first,w.age)
		if w.closing and w.elapsed_close>=w.duration*.77:
			heel=w.age
			break
	check(w.pattern==W.CROSSOVER and w.front_passes==3 and first<heel,"unnecessary gather or missing pass")
	print("Net ETA %.3f cadence %.3f first %.3f heel offset %.3f energy %.3f"%[eta,w.cadence,first,heel-eta,energy])
	return {"cadence":w.cadence,"heel":heel-eta,"first":first,"cost":energy}

# Compare the actual advancing shoe plants (not the same-foot cycle)
# across the court. The split and the final stance are separate actions.
func crossover_checks(dt:float):
	var axis:=Vector3(.38,0.,-1.).normalized()
	for side in [-1,1]:
		for front in [true,false]:
			for limited in [false,true]:
				g.reset()
				player.step_ratio=.60 if limited else 1.
				g.apply_stride(player,{"max_step_hz":3. if limited else 6.})
				player.hand=1
				var line:=axis*Vector3(side,1.,1. if front else -1.)
				var mark:=Vector3(1.6*side,0.,1.8 if front else 6.1)
				var origin:=mark-line*5.60
				var point:=mark+Vector3(.14*side,1.11,-.9) if front else mark+Vector3(.42,2.35,-.52)
				player.position=origin
				player.pose(0.)
				var w:=W.new()
				var eta:=1.15 if front else 1.85
				w.begin(player,point,point,mark,.08,eta,5.58)
				check(w.step_hz>0. and w.step_hz<=player.max_step_hz+.001,"cadence outside profile")
				if limited:
					check(w.lead_time>eta-w.drive_start,"forced arrival above cadence limit")
					check(is_equal_approx(w.step_cap,1.08),"ignored character step ratio")
				elif front:
					check(w.front_stride>1.45 and w.front_passes<=5,"fragmented long crossover")
					if side>0: check(w.front_pad>.0 and w.front_pad<.7,"missing quick pad")
				else:
					check(w.passes==2,"excess rear passing steps")
				var last_time:=-1.
				var last_mark:=0.
				var up:=[false,false]
				var plants:=0
				for tick in ceili(eta/dt):
					var remaining:float=player.position.distance_to(mark)
					var step:=w.travel_dt(dt,eta-w.age,remaining,5.58)*5.58
					check(step<=w.travel_limit*dt+.00001,"deadline bypassed stride limit")
					player.position=player.position.move_toward(mark,step)
					w.update(player,dt,point,mark,eta-w.age-dt,5.58)
					if w.age<=w.drive_start: continue
					if w.closing or w.finish>.8: break
					for j in 2:
						var foot:=w.shoes[j]
						if foot.y>W.FLOOR+.035: up[j]=true
						if not up[j] or foot.y>W.FLOOR+.00001: continue
						up[j]=false
						var along:float=(player.position-origin+foot).dot(line)
						if last_time>0.:
							check(along-last_mark<=w.step_cap+.003,"overlong passing step")
							check(w.age-last_time+dt+.001>=1./player.max_step_hz,"foot planted too early side %d front %s limited %s dt %.4f interval %.4f d %.3f prev %.3f"%[side,front,limited,dt,w.age-last_time,along,last_mark])
						last_time=w.age
						last_mark=along
						plants+=1
				check(plants>=2,"missing crossover plants")
				if limited:
					check(player.position.distance_to(mark)>.1,"unreachable mark reached")
					check(w.travel_dt(dt,.001,8.,7.)*7.<=w.travel_limit*dt+.00001,"retarget broke cap")
	player.step_ratio=1.
	g.apply_stride(player,{})

func tempo_checks():
	for dt in [DT,DT*2.]:
		crossover_checks(dt)
		var sprint:=tempo_trial(.70,dt)
		var timed:=tempo_trial(.83,dt)
		var easy:=tempo_trial(1.28,dt)
		check(sprint.cadence>timed.cadence and timed.cadence>easy.cadence,"unchanged tempo")
		check(sprint.first<easy.first and sprint.cost>easy.cost*1.25,"slow approach did not save energy")
		check(sprint.heel>.015 and absf(timed.heel)<.018 and easy.heel<-.18,"contact and heel order")
	var delta:=Vector3.FORWARD*.04
	check(g.Stamina.movement_cost(delta,.01,1.16)>g.Stamina.movement_cost(delta,.01,.90),"turnover cost at equal speed")
	var w:=W.new()
	w.plant_speed=3.4
	w.cadence=.87
	w.absorb(player,Vector3.FORWARD*2.)
	var easy:=w.push_at()
	w.cadence=1.16
	w.absorb(player,Vector3.FORWARD*2.)
	var quick:=w.push_at()
	w.plant_speed=5.5
	w.absorb(player,Vector3.FORWARD*2.)
	check(quick>easy+.03 and w.push_at()>quick+.03,"cadence and plant velocity must both delay recovery")

func deep_to_net(side:int,dt:float):
	g.reset()
	g.assist=false
	g.receiver=0
	g.phase=g.PLAY
	player.serving=false
	player.position=Vector3(0.,0.,5.9)
	player.pose(0.)
	g.ball=F.shot(Vector3(side*1.42,1.13,-1.26),F.NET,-1,side*.18,0.,.34)
	g.plan(F.NET)
	Receive.read_ball(g)
	key(KEY_UP)
	key(KEY_UP,false)
	var w=player.footwork
	key(KEY_J)
	key(KEY_J,false)
	var ready:=false
	var feet:=[Vector3.ZERO,Vector3.ZERO]
	for i in ceili(1./dt):
		g.tick(dt,dt)
		if w.closing and player.prep>.75 and not g.rally: ready=true
		for j in 2:
			var ankle:Vector3=player.rig.get_bone_global_pose(player.bones["ShoeR" if j else "ShoeL"]).origin
			if i: check(ankle.distance_to(feet[j])<dt*19.,"broken crossover to lunge")
			feet[j]=ankle
		if g.rally or g.phase!=g.PLAY: break
	check(w==player.footwork and w.front_passes>0 and w.cadence>1.08,"long net rescue did not cross")
	check(ready and g.rally==1 and w.plant_delay>.015 and w.push_at()>.40,"early racket and late plant")
	check(player.to_global(player.sweet_spot).distance_to(g.start)<.005,"net rescue missed the strings")
	for i in ceili(.12/dt): g.tick(dt,dt)
	check(absf(w.shoes[1].y-W.FLOOR)<.002,"right foot never landed")

func check_support(w):
	check(w.planted and w.stop_age>=w.stop_span+w.settle_span and w.side_load<.001,"turned with the braking leg still loaded")
	check(player.approach_velocity.length()<.001 and player.run<.001,"carried running speed into a new split")
	var left:Vector3=player.rig.get_bone_global_pose(player.bones.ShoeL).origin
	var right:Vector3=player.rig.get_bone_global_pose(player.bones.ShoeR).origin
	var hip:Vector3=player.rig.get_bone_global_pose(player.bones.Hip).origin
	check(absf(left.y-W.FLOOR)<.002 and absf(right.y-W.FLOOR)<.002,"turned before both feet touched down")
	check(left.x<hip.x-.15 and right.x>hip.x+.15 and W.flat(hip-(left+right)*.5).length()<.07,"stopped outside support")

func wrong_step_balance():
	for frames in [1,81,112]:
		for keys in [[KEY_D],[KEY_A],[KEY_W],[KEY_S],[KEY_A,KEY_W],[KEY_A,KEY_S],[KEY_D,KEY_W],[KEY_D,KEY_S]]:
			feed(false,-1,false)
			var axis:=Vector3.ZERO
			for code in keys: axis+=g.MOVE_AXIS[code]
			g.landing=player.position-axis*2.
			for code in keys: key(code)
			var w=g.wrong_step
			advance(frames)
			for code in keys: key(code,false)
			var clearance:=INF
			for i in 160:
				advance(1)
				if w.stop_span>0.: clearance=minf(clearance,w.shoes[0].distance_to(w.shoes[1]))
				if g.wrong_step==null: break
			check(g.wrong_step==null and not g.on_route() and clearance>.19,"incomplete stop or colliding ankles")
			check_support(w)
			var at:Vector3=player.position
			advance(16)
			check(player.position.is_equal_approx(at),"drift after settling")
			check_support(w)
	# Right, then forward (also wrong), then left. Each new direction
	# must inherit a balanced stance even when the key was released.
	feed(false,-1,false)
	key(KEY_D)
	advance(81)
	key(KEY_D,false)
	for code in [KEY_W,KEY_A]:
		var w=g.wrong_step
		key(code)
		key(code,false)
		for i in 150:
			if player.footwork!=w: break
			advance(1)
		check(player.footwork!=w and player.footwork.replant,"lost a buffered change of direction")
		check_support(w)
		if code==KEY_W:
			check(g.wrong_step!=null and player.footwork.direction.z<0.,"skipped second wrong direction")
			if g.wrong_step==null: return
			advance(32)
	check(g.on_route(),"never restarted toward the landing")

func second_start():
	for keys in [[KEY_S],[KEY_D],[KEY_S,KEY_D]]:
		feed(false,-1,true,false)
		g.ball=Receive.net_feed(-1)
		player.position=Vector3(0.,0.,4.6)
		player.pose(0.)
		g.plan()
		Receive.read_ball(g)
		for code in keys: key(code)
		var w=g.wrong_step
		if w==null:
			check(false,"wrong read skipped opening")
			continue
		check(w.pattern==(W.CHASSE if keys==[KEY_D] else W.CROSSOVER),"wrong read lacks a travel pattern")
		var last:=[Vector3.ZERO,Vector3.ZERO]
		var lifts:=[0.,0.]
		var drift:=0.
		for i in 120:
			advance(1)
			if i<26: continue
			for j in 2:
				var ankle:Vector3=player.to_global(player.rig.get_bone_global_pose(player.bones["ShoeL" if j==0 else "ShoeR"]).origin)
				lifts[j]=maxf(lifts[j],ankle.y)
				if i>26 and ankle.y<.1101 and last[j].y<.1101: drift=maxf(drift,last[j].distance_to(ankle))
				last[j]=ankle
		check(minf(lifts[0],lifts[1])>.19 and drift<.003,"slid instead of stepping on a wrong read")
		if keys.size()==2: check(player.position.x>.5 and player.position.z>5.1,"lost diagonal misread")
		key(KEY_A)
		key(KEY_A,false)
		for code in keys: key(code,false)
		var at:Vector3=player.position
		var load:=0.
		for i in 110:
			if g.on_route(): break
			advance(1)
			load=maxf(load,w.side_load)
		check((player.position-at).dot(w.direction)>.1 and load>.5,"instant reversal")
		check(w.stop_age>=w.stop_span+w.settle_span and g.on_route() and player.footwork.replant,"missing second start")
		check_support(w)
	# Just outside reach in the central lane, only forward starts the run.
	# A sideways misread can bring the ball inside before the correction.
	for frames in [8,65]:
		feed(false,-1,true,false)
		player.position=Vector3(g.landing.x+.34,0.,g.landing.z+1.47)
		player.pose(0.)
		g.plan()
		Receive.read_ball(g)
		key(KEY_A)
		check(g.wrong_step!=null,"outside misread treated as a shuffle")
		advance(frames)
		key(KEY_A,false)
		key(KEY_W)
		key(KEY_W,false)
		for i in 110:
			var before:=[Vector3.ZERO,Vector3.ZERO]
			for j in 2:
				before[j]=player.rig.get_bone_global_pose(player.bones["ShoeL" if j==0 else "ShoeR"]).origin
			advance(1)
			if g.wrong_step!=null: continue
			for j in 2:
				var shoe:Vector3=player.rig.get_bone_global_pose(player.bones["ShoeL" if j==0 else "ShoeR"]).origin
				check(shoe.distance_to(before[j])<.005,"close correction reset a planted ankle")
			break
		check(g.close_ball and player.adjustment!=null,"missing close correction")

func run():
	g=load("res://main.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	g.set_physics_process(false)
	g.random.seed=178
	player=g.players[0]
	for auto_move in [false,true]:
		for s in [-1,1]:
			for front in [false,true]:
				var tap:=route(auto_move,s,front,false)
				check(tap.is_equal_approx(route(auto_move,s,front,true)),"tap and hold differ")
				if not auto_move:
					check(tap.is_equal_approx(route(false,s,front,false,true)),"vertical and lateral routes differ")
		if auto_move:
			recover(true)
			recover(true,1)
			continue
		feed(auto_move,-1,false)
		key(KEY_D)
		advance(14)
		key(KEY_D,false)
		advance(25)
		check(player.footwork.active and not g.on_route() and player.position.x>0.,"missing wrong-way push")
		key(KEY_LEFT)
		check(g.wrong_step!=null and not g.on_route(),"instantaneous reversal")
		key(KEY_LEFT,false)
		var when:float=g.ball.elapsed
		for i in 120:
			advance(1)
			if g.on_route(): break
		check(g.ball.elapsed>when+.07 and g.on_route() and player.footwork.push==1,"correction ignored or clock frozen")
		recover(auto_move)
	wrong_step_balance()
	second_start()
	balance_load()
	for dt in [DT,DT*2.]:
		auto_lunge(dt)
		early_manual_reply(dt)
		for early in [false,true]: manual_reversal(dt,early)
		reverse_run(dt)
		pressured_reply(true,dt)
		pressured_reply(true,dt,true)
		pressured_reply(false,dt)
	for dt in [DT,DT*2.]:
		for seed_value in [157,4]:
			var auto_run:=live_start(1,seed_value,dt,true)
			var manual_run:=live_start(1,seed_value,dt,false)
			check(auto_run.plan==manual_run.plan,"assist and manual plans differ")
			check(auto_run.root.is_equal_approx(manual_run.root),"assist and manual travel differ")
			for i in 2:
				check(auto_run.feet[i].is_equal_approx(manual_run.feet[i]),"assist and manual steps differ")
		live_start(0,4,dt,true)
	for side in [-1,1]:
		for code in [KEY_K,KEY_L]:
			for order in 3: net_chord(side,code,order)
	tempo_checks()
	for dt in [DT,DT*2.]:
		for side in [-1,1]: deep_to_net(side,dt)
	print("Rhythm tests failed: ",errors)
	quit(int(errors>0))
