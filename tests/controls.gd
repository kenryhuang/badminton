extends SceneTree
const Receive=preload("support/receive.gd")
var game
var errors:=0

func _initialize():
	call_deferred("exercise")

func press(code,down:=true):
	var e:=InputEventKey.new()
	e.keycode=code
	e.pressed=down
	game._input(e)

func court_lens()->bool:
	var cam:Camera3D=game.arena.cam
	return cam.projection==Camera3D.PROJECTION_FRUSTUM and is_equal_approx(cam.size,2.*cam.near*tan(deg_to_rad(22.))/1.30)

func check_baselines():
	var cam:Camera3D=game.arena.cam
	var viewport:=cam.get_viewport().get_visible_rect().size
	# Check the outer doubles lines, including clearance from the drill
	# controls on the left and the view selector on the right.
	for x in [-3.05,3.05]:
		for z in [-6.70,6.70]:
			var corner:=Vector3(x,0,z)
			var uv:=cam.unproject_position(corner)/viewport
			check(cam.is_position_in_frustum(corner) and uv.x>.23 and uv.x<.77,"baseline corner clipped or behind HUD")
			check(uv.y>.18 and uv.y<.95,"baseline needs vertical clearance")
			if z>0.: check(uv.y>.90,"near baseline moved up during clear")

func wait_for_serve():
	check(game.serve_clock>0,"wind-up before serve")
	game._process(.016)
	check(game.pose_view==0 and court_lens(),"restore court at serve")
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
		Receive.read_ball(game)
		hold_space(true)
		hold_space(false)
		check(game.slot<0 and not game.aiming() and game.locked_hand==0,"early Space locked stance")
		check(game.on_route()==assist and not game.close_jump and not game.jump_order,"early Space changed footwork")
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
		check(game.charging and game.slot==4 and game.jump_order,"high attack did not auto jump")
		var when:float=game.meet
		hold_space(false)
		hold_space(true)
		check(game.meet==when and game.players[0].footwork==route,"Space restarted approach")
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
		Receive.read_ball(game)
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
		check(player.position==before,"cancel resumed unplanned travel")
		press(KEY_K)
		press(KEY_D,false)
		press(KEY_W,false)
		press(KEY_I,false)
		check(game.slot==2 and game.charging and game.locked_hand!=0 and game.aim==0. and game.depth_aim==0.,"stale aim on reselection")
		press(KEY_K,false)
		press(KEY_SPACE if assist else KEY_F)
		check(game.jump_order==assist and not game.on_route(),"F or Space changed the feet")
		shift(true)
		shift(false)
		check(not game.jump_order and not game.close_jump,"Shift kept jump or step")
	game.reset()
	game.serve(false)
	hold_space(true)
	hold_space(false)
	check(game.slot<0 and not game.close_jump,"Space preselected the next return")
	press(KEY_J)
	press(KEY_SPACE)
	press(KEY_A)
	shift(true)
	shift(false)
	var x:float=game.players[0].position.x
	for i in 32: game.tick(1./120.)
	check(game.players[0].position.x<x and game.slot<0 and not game.close_jump,"cancel preselection and move")
	press(KEY_A,false)
	press(KEY_J,false)
	for i in 400:
		game.tick(1./120.)
		if game.receiver==0: break
	check(game.receiver==0 and (game.on_route() or game.close_ball) and game.slot<0,"assist did not resume on next return")

func check_views():
	var arena=game.arena
	var cam:Camera3D=arena.cam
	var old:Vector3=game.ball.p
	var clock:float=game.timer
	var route=game.players[0].footwork
	# Compare projected spans to the original 44 degree broadcast lens.
	var original:=Camera3D.new()
	game.add_child(original)
	original.global_transform=cam.global_transform
	original.fov=44.
	for segment in [[Vector3(-3.05,0,-6.7),Vector3(3.05,0,-6.7)],
			[Vector3(-3.05,1.55,0),Vector3(3.05,1.55,0)],
			[game.players[0].position,game.players[0].position+Vector3.UP*1.8],
			[game.players[1].position,game.players[1].position+Vector3.UP*1.8]]:
		var before:=original.unproject_position(segment[0]).distance_to(original.unproject_position(segment[1]))
		var after:=cam.unproject_position(segment[0]).distance_to(cam.unproject_position(segment[1]))
		check(is_equal_approx(after/before,1.30),"court, net and athletes scale together")
	original.free()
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
	var size:=cam.size
	event.button_index=MOUSE_BUTTON_WHEEL_UP
	game._input(event)
	check(cam.size<size and cam.basis.is_equal_approx(basis),"wheel zoom")
	press(KEY_Q)
	press(KEY_C)
	game._input(drag)
	check(cam.basis.is_equal_approx(basis) and arena.match_view.mode==arena.CORNER,"view input behind settings")
	press(KEY_ESCAPE)
	press(KEY_HOME)
	check(arena.match_view.mode==0 and court_lens() and cam.near<.06,"restore default lens")
	check_baselines()
	check(game.ball.p==old and game.timer==clock and route==game.players[0].footwork,"view changed rally")

func check_clear_framing():
	var arena=game.arena
	var cam:Camera3D=arena.cam
	var y:float=arena.focus_y
	var ball:Vector3=game.ball.p
	# Sample the broadcast anchor near the top of a full-length clear.
	game.ball.p=Vector3(-1,8.94,-.18)
	arena.focus_y=5.1
	for i in 5:
		arena.match_view.select(i)
		arena.place_camera(game)
		if i==arena.BASELINE: check_baselines()
		check(cam.is_position_in_frustum(game.ball.p),"clear cropped in preset %d"%i)
		check(cam.is_position_in_frustum(game.players[0].position),"player cropped in preset %d"%i)
	arena.focus_y=y
	game.ball.p=ball
	press(KEY_HOME)

func joint(a,bone:String)->Vector3:
	return a.shape.get_bone_global_pose(a.bones[bone]).origin

func check_ready_legs(a):
	var hip:=joint(a,"Hip")
	var trunk:=joint(a,"Neck")-hip
	check(hip.z<0. and hip.y>.86 and trunk.z<0. and trunk.z>-.11,"ready pelvis and trunk")
	for side in ["L","R"]:
		var thigh:=joint(a,"Thigh"+side)
		var knee:=joint(a,"Calf"+side)
		var angle:=rad_to_deg((thigh-knee).angle_to(joint(a,"Shoe"+side)-knee))
		check(angle>132. and angle<158.,"ready knees should stay soft")
		check(rad_to_deg(trunk.angle_to(thigh-knee))<40.,"deep hip fold while waiting")

func check_service_ready():
	var dt:float=game.F.DT
	for server in 2:
		game.server=server
		game.reset()
		game.assist=false
		var a=game.players[server]
		var b=game.players[1-server]
		check_ready_legs(b)
		b.pose(0.)
		check_ready_legs(b)
		b.pose(0.,false,1.)
		var left:=joint(b,"ShoeL")
		var right:=joint(b,"ShoeR")
		var hip:=joint(b,"Hip")
		check(left.z<right.z-.30 and hip.x<-.035 and hip.z<-.06 and joint(b,"Chest").z<hip.z-.02,"receive over left leg")
		check(absf(left.y-.11)<.002 and right.y>left.y+.025 and absf(joint(b,"ToeR").y-.041)<.002,"receive on right forefoot")
		check(joint(a,"ShoeL").z<joint(a,"ShoeR").z-.35,"default forehand lead")
		if server==0:
			press(KEY_K)
			for n in 64: game.tick(dt,dt)
			check(joint(a,"ShoeR").z<joint(a,"ShoeL").z-.35,"short serve lead during charge")
			press(KEY_K,false)
		else:
			game.wind_up(false)
		var short_serve:bool=game.serve_short
		for n in 120:
			game.tick(dt,dt)
			if game.phase==game.PLAY: break
		var front:=joint(a,"ShoeR" if short_serve else "ShoeL")
		var rear:=joint(a,"ShoeL" if short_serve else "ShoeR")
		check(front.z<rear.z-.33 and front.distance_to(rear)<.52,"staggered service feet")
		check(game.phase==game.PLAY and (server!=0 or short_serve),"serve selection")
		for n in 12: game.tick(dt,dt)
		check(joint(b,"ShoeL").distance_to(left)<.002 and joint(b,"ShoeR").distance_to(right)<.002,"receiver moved before reacting")

func check_high_serve():
	game.server=0
	game.reset()
	game.assist=false
	var a=game.players[0]
	var dt:float=game.F.DT
	press(KEY_J)
	for j in 72: game.tick(dt,dt)
	var palm:Vector3=a.shape.get_bone_global_pose(a.bones.HandL).origin
	check(a.to_local(game.ball.p).distance_to(palm)<.12 and game.ball.p.y>1.25,"high serve left hand")
	check(a.grip_position.z>.65 and a.sweet_spot.y>a.grip_position.y,"missing high serve backswing")
	var front:Vector3=a.rig.get_bone_global_pose(a.bones.ShoeL).origin
	var rear:Vector3=a.rig.get_bone_global_pose(a.bones.ShoeR).origin
	check(front.z<rear.z-.38,"high serve lead foot")
	check(absf(front.distance_to(rear)-joint(a,"ArmL").distance_to(joint(a,"ArmR")))<.06,"shoulder-width service stance")
	for side in ["L","R"]:
		var knee:=joint(a,"Calf"+side)
		var angle:=rad_to_deg((joint(a,"Thigh"+side)-knee).angle_to(joint(a,"Shoe"+side)-knee))
		check(angle>135. and angle<170.,"slightly bent service knee")
	game.update_aim_preview(dt)
	var contact:Vector3=game.aim_path[0]
	var predicted:Vector3=game.aim_path[-1]
	press(KEY_J,false)
	var lowest:=INF
	var bottom_at:=0.
	var previous:float=game.ball.p.y
	var lag:=false
	for j in 100:
		game.tick(dt,dt)
		check(game.ball.p.y<=previous+.001,"shuttle rose before contact")
		previous=game.ball.p.y
		if a.sweet_spot.y<lowest:
			lowest=a.sweet_spot.y
			bottom_at=a.stroke_time
		if a.grip_position.z<-.12 and a.sweet_spot.z>.08: lag=true
		if game.phase==game.PLAY: break
	check(lag and bottom_at<0. and bottom_at>-.06 and lowest<contact.y-.04,"missing low-to-high racket sweep")
	check(a.rig.get_bone_global_pose(a.bones.ShoeL).origin.distance_to(front)<.004,"high serve front foot slipped")
	check(a.rig.get_bone_global_pose(a.bones.ShoeR).origin.y>rear.y+.035,"missing heel lift")
	check(a.to_global(a.sweet_spot).distance_to(contact)<.002 and game.start.distance_to(contact)<.002,"high serve contact")
	check(predicted.distance_to(game.landing)<.01,"high serve preview diverged")
	for j in 45: game.tick(dt,dt)
	check(a.grip_position.x<-.14 and a.grip_position.y>1.4,"missing follow-through across left shoulder")

func exercise():
	game=load("res://main.tscn").instantiate()
	root.add_child(game)
	game.random.seed=234
	check(game.phase==0,"Ready")
	check_baselines()
	for view in [1,2,0,1]:
		press(KEY_Z)
		game._process(.016)
		check(game.pose_view==view,"pose camera cycle")
		check(court_lens() if view==0 else game.arena.cam.fov==36.0,"pose camera fov")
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
	check_clear_framing()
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
	check(game.rally==3 and game.players[0].struck_kind==game.F.SMASH,"smash")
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
	check_service_ready()
	check_high_serve()
	print("Input tests failed: ",errors)
	quit(errors)
