extends SceneTree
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

func feed(auto_move:bool,s:int,front:bool):
	g.reset()
	g.phase=g.PLAY
	g.receiver=0
	g.assist=auto_move
	player.serving=false
	player.position=Vector3(-s*.57,0,3.92) if front else Vector3(0,0,3.12)
	player.pose(0.)
	g.ball=F.shot(Vector3(s*1.42,1.13,-1.26),F.NET,-1,s*.18,0,.34) if front else F.shot(Vector3(s*1.14,2.42,-4.85),F.CLEAR,-1,s*.32,0,.66)
	g.plan()

func route(auto_move:bool,s:int,front:bool,hold:bool)->Vector3:
	feed(auto_move,s,front)
	var start:Vector3=player.position
	var code:=KEY_LEFT if s<0 else KEY_RIGHT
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
	if front: check(w.lunge>.9,"missing final right-foot lunge")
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
		var lane:=W.start_direction(g.landing-player.reach_center())
		var code:int=g.MOVE_AXIS.find_key(lane)
		key(code)
		key(code,false)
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

func recover(auto_move:bool):
	feed(auto_move,-1,false)
	key(KEY_LEFT)
	key(KEY_LEFT,false)
	g.begin_charge(1)
	g.charging=false
	for frame in ceili(g.meet/DT)+2:
		if g.rally: break
		advance(1)
	var previous=player.footwork
	var base:Vector3=g.BASE_MARK
	var start:Vector3=player.position
	key(KEY_A)
	advance(96)
	check(g.receiver==1 and g.foot_phase==g.FootPhase.RECOVER,"not in recovery")
	check(player.footwork==previous and not previous.active,"recovery triggered new split")
	if auto_move:
		check(player.position.distance_to(base)<start.distance_to(base),"did not return to centre")
	else:
		check(player.position.x<start.x-.3 and is_equal_approx(player.position.z,start.z),"manual recovery")
	for frame in 550:
		if g.receiver==0 or g.phase!=g.PLAY: break
		advance(1)
	check(g.phase==g.PLAY and g.receiver==0,"no opponent return")
	if auto_move:
		check(g.foot_phase==g.FootPhase.SPLIT and player.footwork!=previous,"auto missed incoming return")
		key(KEY_A,false)
		return
	var prior:Vector3=player.position
	advance(32)
	check(g.foot_phase==g.FootPhase.WAIT and prior.is_equal_approx(player.position),"held recovery key carried over")
	key(KEY_A,false)
	var delta:Vector3=g.landing-player.reach_center()
	var code:=KEY_RIGHT if delta.x>0 else KEY_LEFT
	if absf(delta.x)<=W.CENTRAL_HALF_WIDTH and not is_zero_approx(delta.z): code=KEY_DOWN if delta.z>0 else KEY_UP
	key(code)
	check(g.foot_phase==g.FootPhase.SPLIT and player.footwork!=previous,"new press ignored")
	key(code,false)

# A fast drive catches the stationary opponent behind the shoulder.
# Both replies use the normal swing, flight, interception and scoring path.
func pressured_reply(fast:bool,dt:float,wide:=false):
	g.reset()
	g.random.seed=4
	g.phase=g.PLAY
	g.assist=false
	g.receiver=1
	var a=g.players[1]
	a.position=Vector3(0,0,-2.50)
	a.pose(0.)
	player.position=Vector3(0,0,3.75)
	player.serving=false
	player.pose(0.)
	# Keep the drive just within reach behind the stationary opponent.
	g.ball=F.shot(Vector3(.4,1.95,3.),F.DRIVE,1,.32,.0,.54)
	g.plan()
	for i in 350:
		g.tick(dt,dt)
		if g.rally or g.phase!=g.PLAY: break
	var old=a.footwork
	check(g.rally==1 and a.hit.z>1. and old.balance_extra>.25,"late contact needs balance even without a run")
	var base:Vector3=a.position
	g.begin_charge(3 if fast else 1)
	g.charging=false
	g.power=.47 if fast else .25
	g.aim=-.70 if wide else (-.65 if fast else -.62)
	g.depth_aim=.01
	for i in 480:
		g.tick(dt,dt)
		if g.rally>1 or g.phase!=g.PLAY: break
	check(g.rally==2 and g.waiting_to_land and a.footwork==old,"reply replaced the loaded feet")
	var wait:float=old.push_at()-a.strike_age
	var read:float=g.reaction
	var center:Vector3=a.reach_center()
	var restarted:=false
	for i in 560:
		var t:float=a.strike_age
		g.tick(dt,dt)
		if g.rally>2 or g.phase!=g.PLAY: break
		if t<old.push_at():
			check(a.footwork==old and base.is_equal_approx(a.position) and not a.approaching,"started before regaining support")
		elif not restarted:
			restarted=true
			check(not g.waiting_to_land and a.footwork!=old,"lost the incoming shot")
			check(a.reach_center().distance_to(base)<.01 and center.distance_to(base)>.02,"weight failed to settle")
			check(absf(g.reaction-maxf(wait+.075,read))<=dt+.001,"charged reaction twice")
			check(absf(g.ball.elapsed-dt+a.footwork.drive_start-g.reaction)<.002,"split deadline counted twice")
	check(restarted,"did not restart after recovery")
	if wide: check(g.rally==2 and g.phase==g.OVER and g.winner==1 and g.result=="出界","wide drive was steered back in")
	elif fast: check(g.rally==2 and g.phase==g.OVER and g.winner==0 and g.result=="落地","reached a passing drive too soon")
	else: check(g.rally==3,"failed to use time on the high clear")
	print("AI support %.3f s, remaining %.3f s, fast "%[old.push_at(),wait],fast," contacts ",g.rally)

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
	check(not g.ai_needs_support() and not g.waiting_to_land,"balance carried across points")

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
		if auto_move:
			recover(true)
			continue
		feed(auto_move,-1,false)
		key(KEY_D)
		advance(14)
		key(KEY_D,false)
		advance(25)
		check(not player.footwork.active and g.foot_phase==g.FootPhase.WAIT,"wrong way started approach")
		key(KEY_LEFT)
		check(g.foot_phase==g.FootPhase.SPLIT and player.footwork.push==1,"correction ignored")
		key(KEY_LEFT,false)
		recover(auto_move)
	balance_load()
	for dt in [DT,DT*2.]:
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
		live_start(0,157,dt,true)
	print("Rhythm tests failed: ",errors)
	quit(int(errors>0))
