extends SceneTree
const F=preload("res://flight.gd")
const DT=1.0/120
var game
var player
var errors:=0

func _initialize():
	call_deferred("exercise")

func check(ok:bool,label:String):
	if not ok:
		push_error(label)
		errors+=1

func key(code,down:=true):
	var e:=InputEventKey.new()
	e.keycode=code
	e.pressed=down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func incoming(x:float,from_x:float=0):
	game.reset()
	game.phase=game.PLAY
	game.receiver=0
	game.assist=false
	player.position=Vector3(0,0,3.5)
	var origin:=Vector3(from_x,2.45,-4.8)
	game.ball=F.shot(origin,F.CLEAR,-1,rad_to_deg(asin((x-from_x)/10.0))/16.,0,.5)
	game.plan()

func close_adjustments():
	for gap in [.3,.46,.47,1.2,1.5,1.51]:
		incoming(1.2,1.2)
		player.position=Vector3(game.landing.x-gap,0.,game.landing.z)
		player.pose(0.)
		game.plan()
		var origin:Vector3=player.position
		var center:Vector3=player.reach_center()
		var support:Vector3=player.to_global(player.rig.get_bone_global_pose(player.bones["ShoeL"]).origin)
		var slip:=0.
		var lift:=0.
		key(KEY_D)
		key(KEY_D,false)
		for i in 45:
			game.tick(DT,DT)
			slip=maxf(slip,support.distance_to(player.to_global(player.rig.get_bone_global_pose(player.bones["ShoeL"]).origin)))
			lift=maxf(lift,player.rig.get_bone_global_pose(player.bones["ShoeR"]).origin.y)
		if gap>1.5:
			check(game.on_route(),"outside reach skipped split")
			continue
		check(not game.on_route() and game.close_ball,"inside reach forced split")
		if gap<=.46:
			check(player.position.is_equal_approx(origin) and player.reach_center().x>center.x+.03,"no weight shift "+str(gap))
		else:
			check(player.position.x>origin.x+.06 and player.position.x<origin.x+.5,"missing adjustment "+str(gap))
			check(lift>.14 and slip<.005,"adjustment failed to plant")
		key(KEY_J)
		key(KEY_J,false)
		for i in 480:
			if game.receiver==1 or game.phase!=game.PLAY: break
			game.tick(DT,DT)
		check(game.receiver==1 and player.to_global(player.sweet_spot).distance_to(game.start)<.005,"missed adjusted stroke "+str(gap))

func exercise():
	game=load("res://main.tscn").instantiate()
	root.add_child(game)
	game.random.seed=12
	player=game.players[0]
	close_adjustments()
	for h in [-1,1]:
		incoming(h*1.32,h*1.32)
		player.position.z=game.landing.z
		game.plan()
		game.assist=false
		var towards=KEY_RIGHT if h==1 else KEY_LEFT
		key(KEY_J)
		check(game.locked_hand==h,"wrong side at key down")
		var boundary:float=game.destination.x
		check(game.close_ball and not game.on_route(),"incorrect stance offset")
		key(KEY_J,false)
		key(KEY_K)
		key(KEY_K,false)
		check(game.locked_hand==h,"key switch reset the lock")
		key(towards)
		for i in 95: game.tick(DT)
		key(towards,false)
		check(is_zero_approx(player.position.x) and game.aim*h>0,"manual aim moved body")
		var old_z:float=player.position.z
		key(KEY_UP)
		for i in 6: game.tick(DT)
		key(KEY_UP,false)
		check(player.position.z==old_z and game.depth_aim>0,"vertical aim moved body")
		key(KEY_M)
		for i in 600:
			if game.receiver==1 or game.phase!=game.PLAY: break
			check((player.position.x-boundary)*h<=.0001,"assisted lateral overshoot")
			game.tick(DT)
		check(game.receiver==1 and player.hand==h,"incorrect hand at contact")
		check(game.last.begins_with("正手" if h==1 else "反手"),"wrong stroke label")
		check(game.locked_hand==0,"still locked after hit")
	# Precisely straight on, just to the left, and just to the right.
	for dx in [0.0,-.001,.001]:
		incoming(.79,.79)
		player.position.x=game.landing.x-dx
		player.position.z=game.landing.z
		game.plan()
		var at_press:float=player.position.x
		key(KEY_L)
		var h:=1 if dx>=-1. else -1
		check(game.locked_hand==h,"midline error at %f"%dx)
		key(KEY_L,false)
		game.assist=false
		var towards=KEY_RIGHT if h==1 else KEY_LEFT
		key(towards)
		game.tick(DT)
		check(is_equal_approx(player.position.x,at_press),"snapped when already inside stance offset")
		key(KEY_BACKSPACE)
		key(KEY_BACKSPACE,false)
		game.tick(DT)
		key(towards,false)
		check(game.locked_hand==0 and player.position.x==at_press,"cancel consumed old aim as movement")
	# Crossing the one-metre threshold before pressing must change the preview.
	incoming(.1,.1)
	player.position.z=game.landing.z-.24
	game.plan()
	key(KEY_D)
	# The wrong-way hop starts stationary. Wait for the actual crossing.
	for i in 80:
		game.tick(DT)
		if player.reach_center().x>game.landing.x+1.85: break
	check(player.reach_center().x>game.landing.x+1.,"never crossed the hand boundary")
	key(KEY_D,false)
	key(KEY_A)
	key(KEY_A,false)
	for i in 100:
		game.tick(DT)
		if game.on_route(): break
	check(game.planned_hand==-1 and game.locked_hand==0,"stale preview after moving")
	key(KEY_I)
	key(KEY_I,false)
	check(game.locked_hand==-1,"used original position instead of key-down position")
	game.finish(false,"落地")
	check(game.locked_hand==0,"still locked after point")
	# Diagonal shuttle still left of the body at interception but lands right.
	incoming(.03,-2.35)
	check(game.intercept.x<0 and game.landing.x>0,"invalid diagonal fixture")
	key(KEY_O)
	check(game.locked_hand==1,"used intercept instead of predicted landing")
	key(KEY_O,false)
	game.assist=true
	for i in 480:
		if game.receiver==1 or game.phase!=game.PLAY: break
		game.tick(DT)
	check(game.receiver==1 and player.hand==1,"diagonal did not keep forehand")
	check(player.struck_kind==F.BLOCK and game.start.y<1.95,"low O should still block")
	incoming(.03,-2.35)
	key(KEY_S)
	key(KEY_S,false)
	key(KEY_O)
	key(KEY_O,false)
	for i in 480:
		if game.receiver==1 or game.phase!=game.PLAY: break
		game.tick(DT,DT)
	check(game.receiver==1 and player.hand==1 and player.position.z>3.6,"step and select lost forehand")
	# A separate high contact uses the new cut, including the charge
	# actually held, the aiming preview, and the receiver's prediction.
	incoming(1.87,1.87)
	key(KEY_RIGHT)
	key(KEY_RIGHT,false)
	key(KEY_O)
	for i in 36: game.tick(DT,DT)
	key(KEY_O,false)
	game.preview_wait=0.
	game.update_aim_preview(DT)
	check(game.aim_kind==F.SLICE and absf(game.power-.5)<.02,"slice preview or charge")
	var preview:Vector3=game.aim_path[-1]
	for i in 480:
		if game.receiver==1 or game.phase!=game.PLAY: break
		game.tick(DT,DT)
	check(game.receiver==1 and player.struck_kind==F.SLICE,"O lost slice at contact")
	check(absf(game.ball.cut-.5)<.02 and preview.distance_to(game.landing)<.1,"slice preview lost cut")
	var projected:=F.new(game.ball.p,game.ball.v,game.ball.cut)
	while not projected.landed and not projected.hit_net and projected.elapsed<4.: projected.step()
	check(projected.p.distance_to(game.landing)<.003,"AI planned against a different trajectory")
	game.server=0
	game.reset()
	game.serve(false)
	key(KEY_J)
	check(game.locked_hand==0,"locked on outgoing shuttle")
	for i in 480:
		if game.receiver==0: break
		game.tick(DT)
	check(game.receiver==0 and game.locked_hand==game.stance_for(player),"early preparation failed")
	key(KEY_J,false)
	key(KEY_R)
	key(KEY_R,false)
	check(game.locked_hand==0,"still locked after reset")
	print("Stance tests failed: ",errors)
	quit(errors)
