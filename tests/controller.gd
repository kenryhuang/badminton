extends SceneTree
const Receive=preload("support/receive.gd")

var game
var failures:=0
const DT:=1./120.

func _initialize(): call_deferred("run")

func check(ok:bool,label:String):
	if ok: return
	failures+=1
	push_error(label)

func button(index:int,pressed:=true):
	var event:=InputEventJoypadButton.new()
	event.button_index=index
	event.pressed=pressed
	game._input(event)

func tap(index:int):
	button(index)
	button(index,false)

func axis(index:int,value:float):
	var event:=InputEventJoypadMotion.new()
	event.axis=index
	event.axis_value=value
	game._input(event)

func push(index:int,value:float):
	axis(index,value)
	axis(index,0.)

func feed():
	game.reset()
	game.assist=false
	game.phase=game.PLAY
	game.receiver=0
	game.players[0].position=Vector3(0.,0.,3.65)
	game.ball=game.F.shot(Vector3(.15,2.42,-4.5),game.F.CLEAR,-1,.11,0.,.81)
	game.plan()
	Receive.read_ball(game)

func low_ball(side:float):
	game.reset()
	game.phase=game.PLAY
	game.receiver=0
	game.assist=false
	var a=game.players[0]
	a.position=Vector3(-side*2.4,0.,3.4)
	a.serving=false
	a.pose(0.)
	game.ball=game.F.shot(Vector3(0.,2.42,-4.5),game.F.SLICE,-1,0.,0.,.6)
	game.plan(game.F.SLICE)
	for i in roundi(.27/game.F.DT): game.tick(game.F.DT,game.F.DT)

func check_dive():
	low_ball(1.)
	button(JOY_BUTTON_LEFT_SHOULDER)
	tap(JOY_BUTTON_X)
	button(JOY_BUTTON_LEFT_SHOULDER,false)
	check(not game.dive_requested and not game.players[0].dive,"LB + shot without direction")
	low_ball(1.)
	push(JOY_AXIS_LEFT_X,1.)
	tap(JOY_BUTTON_LEFT_STICK)
	tap(JOY_BUTTON_X)
	check(not game.dive_requested and not game.players[0].dive,"no dive without LB")
	for side in [1.,-1.]:
		low_ball(side)
		axis(JOY_AXIS_LEFT_X,side)
		if side<0.: axis(JOY_AXIS_LEFT_X,0.)
		button(JOY_BUTTON_LEFT_SHOULDER)
		check(not game.dive_requested and not game.players[0].dive,"LB alone dived")
		if side>0.: tap(JOY_BUTTON_X)
		else: push(JOY_AXIS_TRIGGER_RIGHT,.9)
		button(JOY_BUTTON_LEFT_SHOULDER,false)
		axis(JOY_AXIS_LEFT_X,0.)
		var rescue=game.players[0].dive
		check(rescue!=null and game.slot==(2 if side>0. else 3),"direction + LB + X/RT")
		for i in 240:
			game.tick(game.F.DT,game.F.DT)
			if game.receiver==1: break
		check(rescue!=null and rescue.struck and game.players[0].struck_kind==(game.F.BLOCK if side>0. else game.F.DRIVE),"dive returned low ball")

func run():
	game=load("res://tour.tscn").instantiate()
	game.settings.file_path=""
	root.add_child(game)
	# Keep the reach and timing of the low-ball fixture independent of local saves.
	game.menu.book.practice_id=-1
	game.set_physics_process(false)
	game.set_process(false)
	game.menu.transition(game.menu.HOME,0)
	tap(JOY_BUTTON_DPAD_DOWN)
	check(game.menu.focus==0,"old D-pad binding retained")
	axis(JOY_AXIS_LEFT_Y,.18)
	check(game.menu.focus==0,"stick drift moved menu")
	axis(JOY_AXIS_LEFT_Y,.75)
	axis(JOY_AXIS_LEFT_Y,.95)
	axis(JOY_AXIS_LEFT_X,.67)
	axis(JOY_AXIS_LEFT_Y,.32)
	axis(JOY_AXIS_LEFT_X,0.)
	axis(JOY_AXIS_LEFT_Y,0.)
	check(game.menu.focus==1,"one choice per stick push")
	tap(JOY_BUTTON_A)
	check(game.menu.page==game.menu.PLAYER,"A confirm")
	tap(JOY_BUTTON_B)
	check(game.menu.page==game.menu.HOME,"B back")
	push(JOY_AXIS_TRIGGER_LEFT,.95)
	check(game.settings.opened,"open settings")
	push(JOY_AXIS_LEFT_Y,1.)
	var guide:bool=game.player_guide
	tap(JOY_BUTTON_A)
	check(game.settings.selected==1 and guide!=game.player_guide,"settings stick and A")
	tap(JOY_BUTTON_B)
	check(not game.settings.opened,"B close settings")
	tap(JOY_BUTTON_BACK)
	check(game.multi!=null and game.menu.visible==false,"open multiball")
	if not game.multi:
		quit(1)
		return
	push(JOY_AXIS_LEFT_X,1.)
	check(game.multi.menu_pick==2,"stick switch columns")
	tap(JOY_BUTTON_B)
	check(game.menu.visible and game.menu.page==game.menu.HOME and not game.multi,"cancel multiball to home")
	game.menu.transition(game.menu.HOME,game.Tour.PRACTICE)
	tap(JOY_BUTTON_A)
	tap(JOY_BUTTON_A)
	check(game.menu.page==game.menu.TUTORIAL,"enter tutorial")
	var lesson=game.menu.guide
	lesson.start(game,lesson.SHOTS,4)
	for i in 1900:
		lesson.advance(game,game.F.DT)
		if lesson.frozen: break
	button(JOY_BUTTON_A)
	check(game.slot==5 and game.charging,"A selects a slice in live tutorial")
	button(JOY_BUTTON_A,false)
	tap(JOY_BUTTON_START)
	check(game.menu.page==game.menu.PRACTICE,"leave tutorial")
	push(JOY_AXIS_LEFT_Y,1.)
	tap(JOY_BUTTON_A)
	tap(JOY_BUTTON_B)
	check(game.menu.page==game.menu.PRACTICE and game.menu.focus==game.menu.Drill.MULTI,"return to practice")
	tap(JOY_BUTTON_A)
	push(JOY_AXIS_LEFT_Y,1.)
	push(JOY_AXIS_LEFT_Y,1.)
	tap(JOY_BUTTON_A)
	check(game.multi.mode==game.MultiBall.ATTACK,"select running smash")
	if game.assist: tap(JOY_BUTTON_DPAD_UP)
	for frame in 240:
		game.tick(DT,DT)
		if game.phase==game.PLAY: break
	check(not game.assist and game.receiver==0 and not game.on_route(),"wait for manual direction")
	Receive.read_ball(game)
	axis(JOY_AXIS_LEFT_X,signf(game.landing.x))
	button(JOY_BUTTON_Y)
	axis(JOY_AXIS_LEFT_X,0.)
	tap(JOY_BUTTON_RIGHT_SHOULDER)
	for frame in 360:
		if frame==20: button(JOY_BUTTON_Y,false)
		game.tick(DT,DT)
		if game.receiver==1: break
	check(game.receiver==1 and game.players[0].struck_kind==game.F.SMASH and game.last_jump,"manual running smash")
	print("Multiball ",game.last," ",game.multi.label)
	tap(JOY_BUTTON_START)
	check(game.pause,"Menu should pause")
	tap(JOY_BUTTON_B)
	check(not game.pause,"B should resume")
	tap(JOY_BUTTON_BACK)
	check(not game.multi,"return to free play")
	tap(JOY_BUTTON_BACK)
	tap(JOY_BUTTON_B)
	check(not game.multi and not game.menu.visible,"cancel multiball to court")
	game.server=0
	game.reset()
	for pair in [[JOY_BUTTON_B,1],[JOY_BUTTON_X,2]]:
		button(pair[0])
		check(game.slot==pair[1] and game.charging,"serve selection")
		for i in 12: game.tick(DT,DT)
		button(pair[0],false)
		check(not game.charging and game.serve_clock>0. and game.serve_short==(pair[1]==2),"release to serve")
		game.reset()
	for pair in [[JOY_BUTTON_A,5],[JOY_BUTTON_B,1],[JOY_BUTTON_X,2],[JOY_BUTTON_Y,4]]:
		feed()
		axis(JOY_AXIS_LEFT_X,1.)
		button(pair[0])
		check(game.on_route() and game.slot==pair[1] and game.charging,"direction and shot")
		axis(JOY_AXIS_LEFT_X,-1.)
		check(game.aim<0.,"steer after selection")
		axis(JOY_AXIS_LEFT_X,0.)
		button(pair[0],false)
		check(not game.charging,"release charge")
		tap(JOY_BUTTON_LEFT_SHOULDER)
		check(game.slot<0,"LB cancel")
	check_dive()
	feed()
	push(JOY_AXIS_LEFT_X,1.)
	var rig:bool=game.show_rig
	axis(JOY_AXIS_TRIGGER_RIGHT,.12)
	check(game.slot<0,"RT drift")
	axis(JOY_AXIS_TRIGGER_RIGHT,.6)
	check(game.slot==3 and game.charging and game.show_rig==rig,"RT selects drive without rig")
	for i in 10: game.tick(DT,DT)
	for pressure in [.9,.48,.66,.39]: axis(JOY_AXIS_TRIGGER_RIGHT,pressure)
	check(game.charging and game.power>.1,"RT jitter interrupted charge")
	axis(JOY_AXIS_TRIGGER_RIGHT,0.)
	check(not game.charging and game.slot==3,"RT release")
	push(JOY_AXIS_TRIGGER_RIGHT,.95)
	check(game.slot==3 and not game.charging and game.power==0.,"RT rearm")
	feed()
	push(JOY_AXIS_LEFT_X,1.)
	button(JOY_BUTTON_LEFT_SHOULDER)
	button(JOY_BUTTON_B)
	check(game.slot==game.F.HIGH_CLEAR_SLOT and game.charging,"LB+B high clear")
	button(JOY_BUTTON_LEFT_SHOULDER,false)
	button(JOY_BUTTON_B,false)
	check(not game.charging,"release high clear after LB")
	feed()
	tap(JOY_BUTTON_RIGHT_SHOULDER)
	check(not game.jump_order and not game.on_route(),"RB bypassed manual start")
	button(JOY_BUTTON_Y)
	push(JOY_AXIS_LEFT_X,.8)
	check(game.slot<0 and game.on_route() and game.rear_direction,"rear shot needs direction first")
	button(JOY_BUTTON_Y,false)
	game.reset()
	game.phase=game.PLAY
	game.receiver=0
	game.players[0].position=Vector3(0.,0.,4.6)
	game.ball=Receive.net_feed(1)
	game.plan(game.F.NET)
	Receive.read_ball(game)
	button(JOY_BUTTON_X)
	push(JOY_AXIS_LEFT_Y,-.8)
	check(game.slot==2 and game.on_route(),"reversed net chord")
	button(JOY_BUTTON_X,false)
	feed()
	game.close_ball=true
	tap(JOY_BUTTON_RIGHT_SHOULDER)
	check(game.close_jump,"RB did not request close jump")
	game.reset()
	game.phase=game.PLAY
	game.receiver=1
	axis(JOY_AXIS_LEFT_X,-.65)
	axis(JOY_AXIS_LEFT_Y,.65)
	check(game.movement_keys()==Vector3(-1,0,1),"diagonal return")
	axis(JOY_AXIS_LEFT_Y,.32)
	check(game.movement_keys()==Vector3(-1,0,1),"threshold jitter")
	axis(JOY_AXIS_LEFT_Y,-.8)
	check(game.movement_keys()==Vector3(-1,0,-1),"direct axis reversal")
	axis(JOY_AXIS_LEFT_Y,0.)
	axis(JOY_AXIS_LEFT_X,.04)
	check(game.movement_keys()==Vector3.ZERO,"stick did not release")
	game.reset()
	game.server=0
	tap(JOY_BUTTON_RIGHT_SHOULDER)
	for frame in 1800:
		game.tick(DT,DT)
		if game.phase==game.OVER: break
	check(game.phase==game.OVER and game.replay.available(),"RB serve and complete a point")
	tap(JOY_BUTTON_X)
	check(game.replay.active,"X starts replay")
	tap(JOY_BUTTON_A)
	tap(JOY_BUTTON_DPAD_RIGHT)
	check(game.replay.paused and game.replay.cursor==1,"pause and step replay")
	tap(JOY_BUTTON_DPAD_LEFT)
	check(game.panels_hidden() and game.replay.cursor==1,"left toggles replay panel")
	tap(JOY_BUTTON_DPAD_LEFT)
	button(JOY_BUTTON_LEFT_SHOULDER)
	tap(JOY_BUTTON_DPAD_RIGHT)
	button(JOY_BUTTON_LEFT_SHOULDER,false)
	check(game.replay.cursor==0,"previous replay frame")
	tap(JOY_BUTTON_B)
	check(not game.replay.active and game.phase==game.OVER,"B returns to result")
	game.timer=.4
	tap(JOY_BUTTON_A)
	check(game.phase==game.READY and not game.charging,"A continue without selecting O")
	tap(JOY_BUTTON_DPAD_UP)
	check(game.assist and game.show_rig==rig and not game.settings.opened,"up only toggles footwork")
	tap(JOY_BUTTON_DPAD_DOWN)
	check(game.assist and game.show_rig!=rig,"down only toggles rig")
	tap(JOY_BUTTON_DPAD_UP)
	tap(JOY_BUTTON_DPAD_DOWN)
	check(not game.assist and game.show_rig==rig,"restore footwork and rig")
	tap(JOY_BUTTON_DPAD_LEFT)
	check(game.panels_hidden(),"left hides panel")
	tap(JOY_BUTTON_DPAD_LEFT)
	check(not game.panels_hidden(),"left restores panel")
	var view=game.arena.current_view(game)
	axis(JOY_AXIS_RIGHT_X,.08)
	game._process(DT)
	check(view.yaw==0.,"stick drift")
	axis(JOY_AXIS_RIGHT_X,.8)
	axis(JOY_AXIS_RIGHT_Y,.45)
	game._process(DT)
	var yaw:float=view.yaw
	game._process(DT)
	check(yaw<0. and view.yaw<yaw and view.tilt>0.,"continuous orbit")
	axis(JOY_AXIS_RIGHT_X,0.)
	axis(JOY_AXIS_RIGHT_Y,0.)
	yaw=view.yaw
	game._process(DT)
	check(view.yaw==yaw,"camera kept rotating")
	game.server=0
	game.reset()
	button(JOY_BUTTON_B)
	axis(JOY_AXIS_RIGHT_X,.9)
	Input.joy_connection_changed.emit(0,false)
	game._process(DT)
	check(not game.charging and game.serve_clock<0. and view.yaw==yaw,"disconnect retained input")
	Input.joy_connection_changed.emit(0,true)
	check(game.controller.in_use,"reconnected pad prompts")
	tap(JOY_BUTTON_START)
	tap(JOY_BUTTON_BACK)
	check(game.menu.visible and game.menu.page==game.menu.HOME,"pause to home after reconnect")
	game.menu.transition(game.menu.PRACTICE,game.menu.Drill.FOOTWORK)
	tap(JOY_BUTTON_A)
	tap(JOY_BUTTON_DPAD_LEFT)
	check(game.drill_number==1 and game.panels_hidden(),"left hides panel without changing drill")
	tap(JOY_BUTTON_DPAD_LEFT)
	button(JOY_BUTTON_LEFT_SHOULDER)
	tap(JOY_BUTTON_DPAD_RIGHT)
	button(JOY_BUTTON_LEFT_SHOULDER,false)
	check(game.drill_number==8,"previous footwork drill")
	tap(JOY_BUTTON_DPAD_RIGHT)
	check(game.drill_number==1,"next footwork drill")
	var e:=InputEventKey.new()
	e.keycode=KEY_U
	e.pressed=true
	game._input(e)
	check(not game.controller.in_use,"keyboard hints")
	push(JOY_AXIS_LEFT_X,-1.)
	check(game.controller.in_use,"restore pad hints")
	check(game.hud.court_hint("J 平高 / Shift+J 高远")=="B 平高 / LB+B 高远","high clear prompt")
	check(game.hud.court_hint("A 或 S → I → 空格")=="← 或 ↓ → Y → RB","jump prompt")
	check(game.hud.court_hint("K / L / O")=="X / RT / A","stroke prompts")
	print("Controller tests failed: ",failures)
	quit(int(failures>0))
