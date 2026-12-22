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

func shoe(side:String)->Vector3:
	return player.to_global(player.rig.get_bone_global_pose(player.bones["Shoe"+side]).origin)

func close_adjustments():
	for gap in [.3,.46,.47,1.2,1.5,1.51]:
		incoming(1.2,1.2)
		player.position=Vector3(game.landing.x-gap,0.,game.landing.z)
		player.pose(0.)
		game.plan()
		var origin:Vector3=player.position
		var feet:=[shoe("L"),shoe("R")]
		var slip:=0.
		var lift:=Vector2.ZERO
		var handoff:=0.
		key(KEY_D)
		key(KEY_D,false)
		for i in 64:
			game.tick(DT,DT)
			if gap>1.5: continue
			var step=player.adjustment
			if step==null: continue
			# The outside shoe opens. The pushing leg releases just before
			# the catch and neither planted shoe may drift across the floor.
			if step.swing_phase(-1)==0.: slip=maxf(slip,feet[0].distance_to(shoe("L")))
			if step.swing_phase(1)==1.: slip=maxf(slip,(origin+step.plants[1]).distance_to(shoe("R")))
			handoff=maxf(handoff,minf(shoe("L").y,shoe("R").y)-.11)
			lift=lift.max(Vector2(shoe("L").y,shoe("R").y))
		if gap>1.5:
			check(game.on_route(),"outside reach skipped split")
			continue
		check(not game.on_route() and game.close_ball,"inside reach forced split")
		var travel:Vector3=player.position-origin
		check(absf(travel.x-.65)<.002,"wrong standard chasse length "+str(gap))
		check(lift.x>.20 and lift.y>.21 and slip<.005,"shuffle failed to plant")
		check(handoff>.01 and handoff<.045,"missing or exaggerated chasse push")
		check(shoe("L").distance_to(feet[0]+travel)<.025,"trailing foot did not close")
		check(shoe("R").distance_to(feet[1]+travel)<.025,"outside foot did not reopen")
		key(KEY_J)
		key(KEY_J,false)
		for i in 480:
			if game.receiver==1 or game.phase!=game.PLAY: break
			game.tick(DT,DT)
		check(game.receiver==1 and player.to_global(player.sweet_spot).distance_to(game.start)<.005,"missed adjusted stroke "+str(gap))

func shuffle_controls():
	for gap in [.0,.3,.9,1.5]:
		incoming(.2,.2)
		player.position=Vector3(game.landing.x-gap,0.,game.landing.z)
		player.pose(0.)
		game.plan()
		var start:Vector3=player.position
		# A and down choose a position to the left and behind the shuttle.
		key(KEY_A)
		key(KEY_DOWN)
		for i in 58:
			game.tick(DT,DT)
			check(player.covers(game.landing) and game.wrong_step==null,"shuffle left reach")
		var delta:Vector3=player.position-start
		if gap==0.:
			check(delta.x<-.50 and is_equal_approx(-delta.x,delta.z),"held diagonal stride")
		elif gap<1.:
			check(delta.x<-.35 and delta.z>.45,"lost diagonal travel at rim")
		else:
			check(delta.z>.1 and delta.x>=0.,"no tangential movement on rim")
		key(KEY_J)
		key(KEY_J,false)
		for i in 60: game.tick(DT,DT)
		var stop:Vector3=player.position
		for i in 12: game.tick(DT,DT)
		check(stop.is_equal_approx(player.position) and game.aim==0 and game.depth_aim==0,"shuffle leaked into aim")
		key(KEY_A,false)
		key(KEY_DOWN,false)
	# Queue a tap during the leading foot's swing, then release both keys.
	incoming(.2,.2)
	player.position=Vector3(game.landing.x,0.,game.landing.z)
	player.pose(0.)
	game.plan()
	var origin:Vector3=player.position
	key(KEY_LEFT)
	key(KEY_LEFT,false)
	for i in 7: game.tick(DT,DT)
	var first=player.adjustment
	key(KEY_S)
	key(KEY_S,false)
	check(first!=null and first==player.adjustment,"redirected a foot in mid-air")
	for i in 112: game.tick(DT,DT)
	var shift:Vector3=player.position-origin
	check(shift.x<-.50 and shift.z>.78 and shift.length()<1.4,"lost buffered turn or rear stride")
	# A held outward direction should shorten the last stride and stop
	# with the shuttle still covered, including the weight transfer.
	incoming(.2,.2)
	player.position=Vector3(game.landing.x-1.2,0.,game.landing.z)
	player.pose(0.)
	game.plan()
	origin=player.position
	key(KEY_LEFT)
	for i in 90:
		game.tick(DT,DT)
		check(player.covers(game.landing),"stride exceeded the reach circle")
		if i==52: check(player.approach_velocity.length()<.25,"braked too late at rim")
	key(KEY_LEFT,false)
	var gap:=Vector2(game.landing.x-player.position.x,game.landing.z-player.position.z)
	check(origin.x-player.position.x>.2 and absf(gap.length()-1.47)<.002,"held direction pushed past rim")

func continuous_steps():
	for code in [KEY_D,KEY_A,KEY_S,KEY_W]:
		incoming(.2,.2)
		player.position=Vector3(game.landing.x,0.,game.landing.z)
		player.pose(0.)
		game.plan()
		key(code)
		var previous:Vector3=player.position
		var speed:=0.
		var minimum:=INF
		var crossed:=false
		var heights:=Vector2(INF,-INF)
		var previous_hip:Vector3=player.to_global(player.rig.get_bone_global_pose(player.bones.Hip).origin)
		var slowest_hip:=INF
		var turn:=0.
		for i in 150:
			if i==86: key(code,false)
			game.tick(DT,DT)
			var step=player.adjustment
			var now:Vector3=player.position
			speed=(now-previous).dot(game.MOVE_AXIS[code])/DT
			previous=now
			var hip:Vector3=player.to_global(player.rig.get_bone_global_pose(player.bones.Hip).origin)
			if i>9 and i<86:
				minimum=minf(minimum,speed)
				slowest_hip=minf(slowest_hip,(hip-previous_hip).dot(game.MOVE_AXIS[code])/DT)
			previous_hip=hip
			heights=Vector2(minf(heights.x,hip.y),maxf(heights.y,hip.y))
			var chest:int=player.bones.Thorax
			var torso:Basis=player.rig.get_bone_global_pose(chest).basis*player.rest[chest].transposed()
			turn=maxf(turn,absf(torso.get_euler().y))
			if step!=null and step.pattern==player.Footwork.CROSSOVER:
				if shoe("L").z>shoe("R").z+.025: crossed=true
			check(shoe("L").distance_to(shoe("R"))>.19,"colliding adjustment feet")
		check(minimum>.3 and absf(speed)<.001,"stop between strides or drift after release")
		check(heights.y-heights.x>.022,"missing leg compression")
		check(slowest_hip>.35 and turn>.07,"stalled pelvis or rigid chest")
		check(crossed==(code==KEY_S),"unexpected passing step")

func close_stances():
	for code in [KEY_A,KEY_S,KEY_D,KEY_W]:
		for chord in [false,true]:
			incoming(.1,.1)
			player.serving=false
			player.position=Vector3(game.landing.x,0.,game.landing.z+(1.1 if code==KEY_W else 0.))
			player.pose(0.)
			game.plan()
			var origin:Vector3=player.position
			key(code)
			key(code,false)
			var step=player.adjustment
			if step==null:
				check(false,"no close step "+char(code))
				continue
			var hand:int=game.BACKHAND if code==KEY_D else game.FOREHAND
			var planted:=0
			var after_selection:=0
			var before_selection:=0
			for frame in 450:
				if frame==(0 if chord else 68):
					key(KEY_J)
					key(KEY_J,false)
					check(game.locked_hand==hand,"incorrect hand on "+char(code))
				game.tick(DT,DT)
				if game.phase!=game.PLAY or game.receiver!=0: break
				if code in [KEY_A,KEY_S] and player.stroke_time<-.44:
					var line:Vector3=player.shoulder_position-player.rig.get_bone_global_pose(player.bones.ArmL).origin
					if atan2(line.z,line.x)>deg_to_rad(55.):
						var grip:Basis=player.rig.get_bone_global_pose(player.bones.Grip).basis
						var id:int=player.bones.HandR
						var hand_frame:Basis=player.rig.get_bone_global_pose(id).basis*player.rest[id].transposed()
						check(grip.z.z>.70 and hand_frame.x.dot(grip.z)>.999,"close guard lost the net "+char(code))
						if game.slot<0: before_selection+=1
						else: after_selection+=1
				if step.age<step.duration:
					check(player.covers(game.landing),"lost coverage during "+char(code))
					if step.path.left_pivot and step.path.distance>step.path.pad_end and step.path.distance<step.path.pivot_end:
						var toe:Vector3=player.Footwork.BALL_OF_FOOT.rotated(Vector3.RIGHT,-step.path.heel_lift[0])
						toe=shoe("L")+toe.rotated(Vector3.UP,step.heading(-1))
						check(toe.distance_to(origin+step.path.pivot_toe)<.004,"sliding left forefoot")
						planted+=1
			var relative:Vector3=game.start-player.position
			check(game.receiver==1 and player.hand==hand,"missed adjusted shot "+char(code))
			if code in [KEY_A,KEY_S]:
				check(after_selection>5 and (chord or before_selection>5),"missing close turn samples "+char(code))
				check(planted>3 and step.path.hip_turn>.99 and step.path.shoulder_turn>.99,"missing Malay pivot")
				check(relative.x>.25 and relative.z<-.2,"ball not in front of racket shoulder")
			elif code==KEY_D:
				check(player.position.x>origin.x+.5 and relative.x<-.25,"right step did not clear the backhand")
			else:
				check(step.forward!=null and step.forward.progress>.99 and player.position.z<origin.z-.5,"missing forward recovery stride")

func exercise():
	game=load("res://main.tscn").instantiate()
	root.add_child(game)
	game.random.seed=12
	player=game.players[0]
	close_adjustments()
	shuffle_controls()
	continuous_steps()
	close_stances()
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
	player.position.x=game.landing.x+.8
	player.position.z=game.landing.z-.24
	game.plan()
	key(KEY_D)
	for i in 80:
		game.tick(DT)
		check(player.covers(game.landing),"held direction escaped reach")
	check(player.reach_center().x>game.landing.x+1.,"never crossed the hand boundary")
	key(KEY_D,false)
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
