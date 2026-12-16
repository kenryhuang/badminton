extends SceneTree
const F=preload("res://flight.gd")
const DT=1.0/120
var g
var errors:=0
func _initialize(): call_deferred("run")

func check(ok:bool,label:String):
	if not ok:
		errors+=1
		push_error(label)

func key(code:int,pressed:=true):
	var event:=InputEventKey.new()
	event.keycode=code
	event.pressed=pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func tap(code:int):
	key(code)
	key(code,false)

func incoming():
	g.server=1
	g.reset()
	g.random.seed=157
	g.phase=g.PLAY
	g.receiver=0
	g.players[0].position=Vector3(0,0,3.6)
	var p:=Vector3(0,2.42,-4.5)
	g.ball=F.shot(p,F.CLEAR,-1,.07,0,.5)
	g.plan()

func take_shot(direction:int)->Vector3:
	incoming()
	key(KEY_J)
	for i in 36: g.tick(DT,DT)
	key(KEY_J,false)
	if direction:
		key(direction)
		for i in 56: g.tick(DT,DT)
		key(direction,false)
	g.update_aim_preview(1)
	check(g.aim_path.size()>2,"missing prediction")
	var preview:Vector3=g.aim_velocity
	var contact:Vector3=g.aim_path[0]
	var predicted:Vector3=g.aim_path[-1]
	for i in 500:
		if g.receiver!=0 or g.phase!=g.PLAY: break
		g.tick(DT,DT)
	check(g.receiver==1 and g.rally==1,"no contact")
	check(g.slot<0 and g.aim==0 and g.depth_aim==0 and g.steer_keys.is_empty(),"aim leaked")
	check(is_equal_approx(g.last_power,.5),"adjusting aim changed power")
	check(contact.distance_to(g.start)<.04 and predicted.distance_to(g.landing)<.05,"preview geometry differs from actual shot")
	check(preview.is_equal_approx(g.ball.v) and is_equal_approx(g.launch,preview.length()*3.6),"preview velocity")
	print("launch ",direction," yaw %.2f elevation %.2f landing "%[rad_to_deg(atan2(g.ball.v.x,-g.ball.v.z)),g.pitch],g.landing)
	return Vector3(g.landing.x,-g.landing.z,g.launch/3.6)

func run():
	g=load("res://main.tscn").instantiate()
	root.add_child(g)
	g.set_physics_process(false)
	g.set_process(false)
	g.assist=false
	incoming()
	var x:float=g.players[0].position.x
	key(KEY_A)
	g.tick(DT,DT)
	key(KEY_A,false)
	check(g.players[0].position.x<x and g.aim==0,"before selection")
	x=g.players[0].position.x
	tap(KEY_SPACE)
	var hand:int=g.locked_hand
	tap(KEY_D)
	tap(KEY_W)
	check(is_equal_approx(g.aim,.08) and is_equal_approx(g.depth_aim,.08),"fine diagonal tap")
	var first:float=g.aim
	key(KEY_D)
	for i in 26: g.tick(DT,DT)
	key(KEY_D,false)
	check(g.aim>first and g.locked_hand==hand and g.players[0].position.x==x,"steering moved player")
	tap(KEY_BACKSPACE)
	check(not g.aiming() and g.depth_aim==0 and g.aim==0,"cancel")
	# No second key-down is required when switching from feet to aim.
	key(KEY_D)
	key(KEY_W)
	g.tick(DT,DT)
	var before:Vector3=g.players[0].position
	key(KEY_L)
	for i in 24: g.tick(DT,DT)
	check(g.players[0].position==before and g.aim>.25 and g.depth_aim>.25,"held keys did not transfer to aim")
	key(KEY_L,false)
	key(KEY_D,false)
	key(KEY_W,false)
	var held_power:float=g.power
	var held_aim:float=g.aim
	var held_depth_aim:float=g.depth_aim
	tap(KEY_S)
	tap(KEY_A)
	check(g.power==held_power and g.depth_aim<held_depth_aim and g.aim<held_aim,"release must lock power only")
	var line:float=g.aim
	key(KEY_UP)
	for i in 4: g.tick(DT,DT)
	key(KEY_UP,false)
	check(g.aim==line and g.depth_aim>held_depth_aim-.08 and g.players[0].position==before,"arrows should steer without moving after selection")
	tap(KEY_BACKSPACE)
	g.assist=true
	incoming()
	tap(KEY_J)
	tap(KEY_RIGHT)
	tap(KEY_DOWN)
	check(is_equal_approx(g.aim,.08) and is_equal_approx(g.depth_aim,-.08),"arrow tap too coarse")
	g.update_aim_preview(1.)
	check(is_equal_approx(rad_to_deg(atan2(g.aim_velocity.x,-g.aim_velocity.z)),1.28),"clear tap yaw")
	tap(KEY_LEFT)
	tap(KEY_UP)
	check(is_zero_approx(g.aim) and is_zero_approx(g.depth_aim),"tap recovery")
	var center:=take_shot(0)
	var left:=take_shot(KEY_A)
	var right:=take_shot(KEY_D)
	var up:=take_shot(KEY_W)
	var down:=take_shot(KEY_S)
	check(left.x< -1.8 and right.x>1.8,"left/right landing")
	check(up.y>center.y+.18 and down.y<center.y-1,"deep and short targets")
	check(is_equal_approx(up.z,down.z) and is_equal_approx(center.z,right.z),"aim changed launch speed")
	check(take_shot(KEY_LEFT).is_equal_approx(left) and take_shot(KEY_UP).is_equal_approx(up),"arrow steering")
	g.server=0
	g.reset()
	key(KEY_J)
	for i in 36: g.tick(DT,DT)
	tap(KEY_W)
	key(KEY_J,false)
	key(KEY_D)
	for i in 32:
		g.tick(DT,DT)
		if g.phase==g.PLAY: break
	key(KEY_D,false)
	check(-g.landing.z>4.75 and g.ball.v.x>0,"steer through serve windup")
	tap(KEY_K)
	tap(KEY_A)
	for i in 600:
		g.tick(DT,DT)
		if g.receiver==0: break
	check(g.receiver==0 and g.slot==2 and g.aim<0 and g.locked_hand!=0,"preselection lost at AI hit")
	g.reset()
	for kind in F.DATA.size():
		var origin:=Vector3(.3,1.7,1.5 if kind in [F.CROSS,F.NET,F.BLOCK,F.KILL,F.LIFT] else 4.0)
		g.aim=-1
		var v1:Vector3=g.player_flight(origin,kind,.5).v
		g.aim=1
		var v2:Vector3=g.player_flight(origin,kind,.5).v
		check(v1.x<0 and v2.x>0,"steering ignored for "+F.NAMES[kind])
	print("Aim tests failed: ",errors)
	quit(mini(1,errors))
