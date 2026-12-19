extends SceneTree
var game
var errors:=0

func _initialize():
	call_deferred("exercise")

func press(code,down:=true):
	var e:=InputEventKey.new()
	e.keycode=code
	e.pressed=down
	game._input(e)

func wait_for_serve():
	check(game.serve_clock>0,"wind-up before serve")
	game._process(.016)
	check(game.pose_view==0 and game.arena.cam.fov==44,"restore court at serve")
	for j in 48:
		game._physics_process(1.0/120)
		if game.phase==1: break

func check(test:bool,message:String):
	if not test:
		errors+=1
		push_error(message)

func hold_space(down:bool):
	var e:=InputEventKey.new()
	e.keycode=KEY_SPACE
	e.pressed=down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func shift(down:bool,right:=false):
	var event:=InputEventKey.new()
	event.keycode=KEY_SHIFT
	event.location=KEY_LOCATION_RIGHT if right else KEY_LOCATION_LEFT
	event.pressed=down
	event.shift_pressed=down
	game._input(event)

func check_space_before_selection():
	for assist in [false,true]:
		game.reset()
		game.phase=game.PLAY
		game.receiver=0
		game.assist=assist
		var player=game.players[0]
		player.position=Vector3(0.,0.,3.65)
		game.ball=game.F.shot(Vector3(.15,2.42,-4.5),game.F.CLEAR,-1,.11,0.,.81)
		game.plan()
		hold_space(true)
		hold_space(false)
		check(game.slot<0 and not game.aiming() and game.locked_hand==0,"early Space locked stance")
		check(game.on_route()==assist and not game.jump_queued and not game.jump_order,"early Space changed footwork")
		hold_space(true)
		if not assist:
			for i in 10: game.tick(1./120.)
			check(not game.on_route() and game.slot<0,"held Space started approach")
			press(KEY_D)
			press(KEY_D,false)
		var route=player.footwork
		var start:Vector3=player.position
		for i in 36: game.tick(1./120.)
		check(game.on_route() and player.position.distance_to(start)>.05 and game.slot<0 and game.aim==0.,"Space blocked movement")
		press(KEY_I)
		game.tick(1./120.)
		check(game.charging and game.slot==4 and not game.jump_order and not game.jump_queued,"held Space became a jump on selection")
		hold_space(false)
		check(not game.jump_order,"Space release triggered a jump")
		hold_space(true)
		check(game.jump_order and game.slot==4 and player.footwork==route,"new Space press failed to jump on existing route")
		shift(true)
		shift(false)
		game.tick(1./120.)
		check(game.slot<0 and not game.jump_order and game.locked_hand==0,"held Space reselected cancelled shot")
		hold_space(false)
		press(KEY_I,false)

func check_cancel():
	game.server=0
	game.reset()
	press(KEY_J)
	press(KEY_E)
	press(KEY_UP)
	check(game.slot==1 and game.charging and game.depth_aim>0.,"serve aiming or unbound E cancelled serve")
	press(KEY_UP,false)
	shift(true)
	shift(false)
	press(KEY_J,false)
	check(game.serve_clock<0. and game.slot<0,"cancelled serve fired on release")
	for assist in [false,true]:
		game.reset()
		game.phase=game.PLAY
		game.receiver=0
		game.assist=assist
		var player=game.players[0]
		player.position=Vector3(0,0,4.9)
		game.ball=game.F.shot(Vector3(.3,2.42,-4.5),game.F.CLEAR,-1,0.,0.,.5)
		game.plan()
		press(KEY_I)
		press(KEY_2)
		press(KEY_D)
		press(KEY_W)
		for i in 8: game.tick(1./120.)
		if assist: press(KEY_I,false)
		game.update_aim_preview(1.)
		check(game.aim>0 and game.depth_aim>0 and not game.aim_path.is_empty(),"missing aim before cancel")
		var before:Vector3=player.position
		press(KEY_E)
		shift(true,true)
		shift(false,true)
		check(game.slot==4,"E or right Shift cancelled a shot")
		shift(true)
		shift(false)
		check(game.slot<0 and not game.charging and game.locked_hand==0 and not game.aiming(),"left Shift did not cancel")
		check(game.timing_points.is_empty() and game.aim_path.is_empty() and game.aim==0 and game.depth_aim==0,"stale timing or aim")
		check(not game.on_route() and game.assist==assist and player.position==before,"cancel moved feet or changed assist")
		game.tick(1./120.)
		check(player.position.x>before.x and player.position.z<before.z,"held WASD did not resume diagonal movement")
		press(KEY_K)
		press(KEY_D,false)
		press(KEY_W,false)
		press(KEY_I,false)
		check(game.slot==2 and game.charging and game.locked_hand!=0 and game.aim>0. and game.depth_aim>0.,"reselection while moving")
		press(KEY_K,false)
		press(KEY_SPACE if assist else KEY_F)
		check(game.jump_order if assist else game.step_chosen,"missing jump or step before cancel")
		shift(true)
		shift(false)
		check(not game.jump_order and not game.step_chosen and not game.step_queued,"Shift kept jump or step")
	game.reset()
	game.serve(false)
	hold_space(true)
	hold_space(false)
	check(game.slot<0 and not game.jump_queued,"Space preselected the next return")
	press(KEY_J)
	press(KEY_SPACE)
	press(KEY_A)
	shift(true)
	shift(false)
	var x:float=game.players[0].position.x
	for i in 32: game.tick(1./120.)
	check(game.players[0].position.x<x and game.slot<0 and not game.jump_queued,"cancel preselection and move")
	press(KEY_A,false)
	press(KEY_J,false)
	for i in 400:
		game.tick(1./120.)
		if game.receiver==0: break
	check(game.receiver==0 and game.on_route() and game.slot<0,"assist did not resume on next return")

func check_views():
	var arena=game.arena
	var cam:Camera3D=arena.cam
	var old:Vector3=game.ball.p
	var clock:float=game.timer
	var route=game.players[0].footwork
	for i in range(1,6):
		press(KEY_C)
		check(arena.match_view.mode==i%5,"view cycle")
		check((cam.projection==Camera3D.PROJECTION_ORTHOGONAL)==(i in [2,3]),"projection switch")
		if i in [1,2,3]:
			for x in [-3.05,3.05]:
				for z in [-6.7,6.7]:
					check(cam.is_position_in_frustum(Vector3(x,0,z)),"court cropped in preset %d"%i)
	var event:=InputEventMouseButton.new()
	event.button_index=MOUSE_BUTTON_LEFT
	event.position=arena.VIEW_BUTTON.get_center()
	event.pressed=true
	game._input(event)
	check(arena.match_view.mode==arena.CORNER,"view button")
	var basis:=cam.basis
	var drag:=InputEventMouseMotion.new()
	drag.button_mask=MOUSE_BUTTON_MASK_RIGHT
	drag.relative=Vector2(108,55)
	game._input(drag)
	check(not cam.basis.is_equal_approx(basis),"orbit input")
	basis=cam.basis
	var fov:=cam.fov
	event.button_index=MOUSE_BUTTON_WHEEL_UP
	game._input(event)
	check(cam.fov<fov and cam.basis.is_equal_approx(basis),"wheel zoom")
	press(KEY_Q)
	press(KEY_C)
	game._input(drag)
	check(cam.basis.is_equal_approx(basis) and arena.match_view.mode==arena.CORNER,"view input behind settings")
	press(KEY_ESCAPE)
	press(KEY_HOME)
	check(arena.match_view.mode==0 and cam.fov==44. and cam.near<.06,"restore default lens")
	check(game.ball.p==old and game.timer==clock and route==game.players[0].footwork,"view changed rally")

func exercise():
	game=load("res://main.tscn").instantiate()
	root.add_child(game)
	game.random.seed=234
	check(game.phase==0,"Ready")
	for view in [1,2,0,1]:
		press(KEY_Z)
		game._process(.016)
		check(game.pose_view==view,"pose camera cycle")
		check(game.arena.cam.fov==(44.0 if view==0 else 36.0),"pose camera fov")
	press(KEY_P)
	check(game.pause,"pause")
	press(KEY_ESCAPE)
	press(KEY_M)
	check(not game.assist,"manual mode")
	press(KEY_M)
	press(KEY_TAB)
	check(not game.guide,"guide")
	check(game.speed==1,"default speed")
	hold_space(true)
	wait_for_serve()
	check(game.phase==1 and game.last=="高发球","serve")
	check_views()
	for j in 480:
		game.tick(1.0/120)
		if game.receiver==0: break
	check(game.receiver==0 and game.rally==2,"AI return")
	check(game.slot<0 and game.locked_hand==0 and not game.aiming(),"holding serve key selected a return")
	hold_space(false)
	press(KEY_J)
	check(game.slot==1 and game.charging,"clear")
	for j in 36: game._physics_process(1.0/120)
	check(is_equal_approx(game.power,.5),"0.30s at 1x")
	press(KEY_U)
	check(game.panels_hidden() and game.charging and game.slot==1 and is_equal_approx(game.power,.5),"U interfered with charge")
	press(KEY_U)
	press(KEY_J,false)
	for j in 8: game._physics_process(1.0/120)
	check(not game.charging and is_equal_approx(game.power,.5),"locked charge")
	press(KEY_BACKSPACE)
	check(game.slot==-1 and not game.charging,"withdraw")
	press(KEY_I)
	check(game.charging and game.power==0,"restart when switching")
	for j in 480:
		game.tick(1.0/120)
		if game.rally>=3: break
	check(game.rally==3 and game.last.ends_with("杀球"),"smash")
	check(game.last_power==1.0 and not game.charging,"full at contact")
	check(is_equal_approx(game.launch,350.),"full charge launch speed")
	press(KEY_I,false)
	press(KEY_R)
	press(KEY_T)
	check(game.speed==.82,"slow practice toggle")
	press(KEY_J)
	for j in 36: game._physics_process(1.0/120)
	check(is_equal_approx(game.power,.5),"0.30s at 0.82x")
	press(KEY_ESCAPE)
	for j in 30: game._physics_process(1.0/120)
	check(is_equal_approx(game.power,.5),"pause freezes charge")
	press(KEY_ESCAPE)
	press(KEY_J,false)
	wait_for_serve()
	check(game.phase==1 and game.last=="高发球" and is_equal_approx(game.last_power,.5),"charged serve")
	press(KEY_R)
	press(KEY_J)
	press(KEY_K)
	press(KEY_J,false)
	check(game.phase==0 and game.charging and game.slot==2,"ignore release of previous key")
	for j in 12: game._physics_process(1.0/120)
	press(KEY_K,false)
	wait_for_serve()
	check(game.phase==1 and game.last=="短发球","short serve")
	for j in 1200:
		game.tick(1.0/120)
		if game.phase==2: break
	check(game.phase==2 and game.scores[0]+game.scores[1]==1,"score")
	for j in 60: game.tick(1.0/120)
	press(KEY_SPACE)
	check(game.phase==0 and game.server==game.winner,"new point")
	press(KEY_R)
	check(game.phase==0 and game.scores==[0,0],"reset")
	press(KEY_V)
	press(KEY_J)
	for j in 36: game._physics_process(1.0/120)
	check(is_equal_approx(game.power,.5),"review wall time")
	press(KEY_J,false)
	for j in 20: game._physics_process(1.0/120)
	check(game.playback_rate()<.4 and game.phase==0,"windup slow motion")
	for j in 150:
		game._physics_process(1.0/120)
		if game.phase==1: break
	check(game.phase==1 and is_equal_approx(game.playback_rate(),.25),"contact slow motion")
	press(KEY_V)
	check(game.playback_rate()==game.speed,"normal playback restored")
	press(KEY_T)
	check(game.speed==1.,"normal speed restored")
	press(KEY_R)
	press(KEY_J)
	for j in 7: game._physics_process(1./120.)
	press(KEY_J,false)
	game._process(.016)
	var predicted:float=game.aim_velocity.length()*3.6
	wait_for_serve()
	check(roundi(game.last_power*100)==10 and roundi(game.launch)==100,"short hold launch speed")
	check(is_equal_approx(predicted,game.launch),"short hold preview")
	check_space_before_selection()
	check_cancel()
	print("Input tests failed: ",errors)
	quit(errors)
