extends SceneTree
const F=preload("res://flight.gd")
const DT:=1./120.
var g
var a
var errors:=0
var trials:=0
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

func feed(delta:Vector3,auto_move:=false):
	g.reset()
	g.phase=g.PLAY
	g.receiver=0
	g.assist=auto_move
	g.ball=F.shot(Vector3(0,2.42,-5.8),F.CLEAR,-1,0,0,.36)
	g.plan()
	a.position=Vector3(0,0,g.landing.z)-delta
	g.plan()

func play():
	for i in 500:
		if g.phase!=g.PLAY or g.rally: break
		g.tick(DT,DT)
	check(g.rally==1,"missing return")
	if g.rally:
		var error:float=a.to_global(a.sweet_spot).distance_to(g.start)
		worst_contact=maxf(worst_contact,error)
		check(error<.005,"racket missed the shuttle")

# Play the same flight using the live match and the multiball receiver.
# Record the plan before moving, and verify the real strings at contact.
func receive_high(practice:bool,nearby:bool,space:bool,reverse:bool)->Array:
	g.split_only=practice
	if practice:
		g.multi=g.MultiBall.new()
		g.multi.mode=g.MultiBall.ATTACK
	g.reset()
	g.assist=false
	g.phase=g.PLAY
	g.receiver=0
	a.serving=false
	a.position=g.BASE_MARK
	g.ball=F.shot(Vector3(1.14,2.42,-4.85),F.CLEAR,-1,.11,1.,.20)
	g.plan(F.CLEAR)
	if nearby:
		a.position=g.landing.slide(Vector3.UP)-Vector3(.5,0.,0.)
		g.plan(F.CLEAR)
	a.pose(0.)
	if space: tap(KEY_SPACE)
	var key:=InputEventKey.new()
	key.keycode=KEY_I
	key.pressed=true
	if not nearby and not reverse: tap(KEY_D)
	g._input(key)
	if not nearby and reverse:
		check(not g.on_route() and not g.jump_order and g.locked_hand==0,"shot took over the start")
		g.tick(DT,DT)
		tap(KEY_D)
	key.pressed=false
	g._input(key)
	g.power=.56
	check(g.on_route()!=nearby and g.aim==0.,"start or aim mismatch")
	check(g.jump_order==(space if nearby else true),"incorrect jump choice")
	if not nearby:
		check(a.footwork.china_jump and a.footwork.drive_start>0.,"no automatic split to China jump")
	var plan:=[g.meet,g.intercept,g.planned_hand,g.destination,a.footwork.pattern,a.footwork.split_time]
	play()
	check(g.last_jump==(space if nearby else true),"wrong contact mode")
	g.split_only=false
	return plan

func run():
	g=load("res://main.tscn").instantiate()
	root.add_child(g)
	g.set_physics_process(false)
	g.set_process(false)
	a=g.players[0]
	for nearby in [false,true]:
		for space in [false,true]:
			var match_plan:=receive_high(false,nearby,space,false)
			check(match_plan==receive_high(true,nearby,space,false),"practice changed shot or movement")
	check(receive_high(false,false,false,true)==receive_high(true,false,false,true),"reverse chord mismatch")
	for side in [-1,1]:
		for auto_move in [true,false]:
			for gap in [.8,1.49,1.55,2.15,2.70,3.03]:
				feed(Vector3(side*gap,0,0),auto_move)
				var start:Vector3=a.position
				var far:bool=gap>a.reach_radius
				if far and not auto_move: tap(KEY_A if side<0 else KEY_RIGHT)
				var w=a.footwork
				check(g.on_route()==far,"wrong start for "+str(gap))
				tap(KEY_J)
				tap(KEY_F)
				check(w==a.footwork and not g.jump_order,"F overrode route")
				for i in 6: g.tick(DT,DT)
				check(a.position.is_equal_approx(start),"ran before split")
				play()
				check((a.position.distance_to(start)>.01)==far,"wrong movement for "+str(gap))
				trials+=1
	feed(Vector3(2.2,0,0))
	tap(KEY_I)
	tap(KEY_F)
	tap(KEY_SPACE)
	check(not g.jump_order and not g.on_route(),"shot alone ordered a jump")
	for i in 300: g.tick(DT,DT)
	check(a.position.x< -2.1 and g.rally==0,"F bypassed the direction")
	feed(Vector3(2.2,0,0))
	g.receiver=1
	tap(KEY_I)
	tap(KEY_F)
	tap(KEY_SPACE)
	g.receiver=0
	g.plan()
	for i in 180: g.tick(DT,DT)
	check(not g.jump_order and not g.on_route() and a.position.x< -2.1,"queued move at reply")
	a.height_m=1.6
	a.step_ratio=.8
	check(is_equal_approx(a.step_limit(),1.28),"height based limit")
	a.height_m=2.05
	a.step_ratio=1.1
	check(a.step_limit()==1.8,"absolute maximum")
	print("Cases ",trials," contact ",worst_contact)
	print("Step tests failed: ",errors)
	quit(mini(1,errors))
