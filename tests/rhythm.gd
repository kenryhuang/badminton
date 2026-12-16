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

func recover(auto_move:bool):
	feed(auto_move,-1,false)
	key(KEY_LEFT)
	key(KEY_LEFT,false)
	g.begin_charge(1)
	g.charging=false
	for frame in 520:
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
	print("Rhythm tests failed: ",errors)
	quit(int(errors>0))
