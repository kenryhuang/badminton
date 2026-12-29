extends SceneTree
const Receive=preload("support/receive.gd")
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
	for gap in [.08,.3,.46,.47,1.2,1.5,1.51]:
		incoming(1.2,1.2)
		player.position=Vector3(game.landing.x-gap,0.,game.landing.z)
		player.pose(0.)
		game.plan()
		Receive.read_ball(game)
		var origin:Vector3=player.position
		key(KEY_D)
		key(KEY_D,false)
		var step=player.adjustment
		for i in 64:
			game.tick(DT,DT)
			if gap<=1.5: check(player.covers(game.landing),"lost close coverage")
		if gap>1.5:
			check(game.on_route(),"outside reach skipped split")
			continue
		check(step!=null and game.close_ball and not game.on_route(),"inside reach forced split")
		var travel:Vector3=player.position-origin
		if gap<.5:
			check(travel.x>.27 and travel.x<.39,"missing right half step "+str(gap))
		else: check(absf(travel.x-.65)<.002,"wide right stride "+str(gap))
		if gap<.5: check(step.overhead_hand==game.FOREHAND and player.pivot<.01,"right step turned away from overhead")
		for i in 2:
			check(shoe("L" if i==0 else "R").distance_to(origin+step.plants[i])<.005,"missed final support")
		key(KEY_J)
		key(KEY_J,false)
		for i in 480:
			if game.receiver==1 or game.phase!=game.PLAY: break
			game.tick(DT,DT)
		check(game.receiver==1 and player.to_global(player.sweet_spot).distance_to(game.start)<.005,"missed adjusted stroke "+str(gap))
		check(player.struck_hand==game.FOREHAND and game.start.y>1.80,"lost right forehand "+str(gap))
		if gap<.15: check(player.around_head,"missing round-the-head contact")

func close_feed(gap:float,depth:=0.):
	incoming(.2,.2)
	player.serving=false
	player.position=Vector3(game.landing.x-gap,0.,game.landing.z+depth)
	player.pose(0.)
	game.plan()
	Receive.read_ball(game)

func right_step_chord():
	close_feed(.12)
	key(KEY_D)
	key(KEY_J)
	key(KEY_J,false)
	key(KEY_D,false)
	for i in 320:
		if game.receiver==1 or game.phase!=game.PLAY: break
		game.tick(DT,DT)
	check(game.receiver==1 and player.struck_hand==game.FOREHAND and player.around_head,"D+J reversed overhead hand")

func heading(bone:String)->float:
	var id:int=player.bones[bone]
	var basis:Basis=player.rig.get_bone_global_pose(id).basis*player.rest[id].transposed()
	return atan2(-basis.x.z,basis.x.x)

func left_overhead_adjustment():
	# Cross the one-metre boundary both from ready and after planting
	# a high backhand. Selecting the shot must not flip the legs.
	for planted in [false,true]:
		for selection in [0,25,68]:
			close_feed(-.85 if planted else -1.32)
			if planted:
				key(KEY_D)
				key(KEY_D,false)
				for i in 64: game.tick(DT,DT)
				check(player.pivot>.99,"missing backhand setup")
			check(game.planned_hand==game.BACKHAND,"expected initial left backhand")
			var hip:=heading("Hip")
			var chest:=heading("Chest")
			var clearance:=INF
			var rotation:=0.
			var twist:=0.
			var neck:=0.
			var grip:Vector3=player.to_global(player.grip_position)
			var swing:=0.
			key(KEY_A)
			key(KEY_A,false)
			var step=player.adjustment
			for i in 320:
				if i==selection:
					var shot:=KEY_L if i==25 else KEY_J
					key(shot)
					key(shot,false)
					check(game.locked_hand==game.FOREHAND and game.round_head,"left adjustment lost overhead")
				game.tick(DT,DT)
				var left:Vector3=player.rig.get_bone_global_pose(player.bones.KneeL).origin
				var right:Vector3=player.rig.get_bone_global_pose(player.bones.KneeR).origin
				clearance=minf(clearance,minf(left.distance_to(right),shoe("L").distance_to(shoe("R"))))
				rotation=maxf(rotation,maxf(absf(angle_difference(hip,heading("Hip"))),absf(angle_difference(chest,heading("Chest")))))
				hip=heading("Hip")
				chest=heading("Chest")
				if planted and step.age<step.duration:
					neck=maxf(neck,absf(angle_difference(chest,heading("Head"))))
					var next_grip:Vector3=player.to_global(player.grip_position)
					swing=maxf(swing,grip.distance_to(next_grip))
					grip=next_grip
					for foot in ["ShoeL","ShoeR"]:
						twist=maxf(twist,absf(angle_difference(hip,heading(foot))))
				if game.receiver!=0 or game.phase!=game.PLAY: break
			check(clearance>.16 and rotation<.24,"legs crossed or torso snapped during left turn")
			check(twist<.85,"shoe turned against the hips")
			check(neck<1.3 and swing<.18,"head or racket snapped during turn %f %f"%[neck,swing])
			check(game.receiver==1 and player.struck_hand==game.FOREHAND,"missed left forehand")
			if selection==25: check(player.struck_kind==F.DRIVE,"lost mid-turn drive")
			else: check(player.around_head,"missed left overhead")
	# A second input just before contact cannot undo a full backhand turn.
	close_feed(-.85)
	key(KEY_D)
	key(KEY_D,false)
	for i in 200: game.tick(DT,DT)
	key(KEY_A)
	key(KEY_A,false)
	key(KEY_J)
	key(KEY_J,false)
	for i in 90:
		game.tick(DT,DT)
		if game.receiver!=0: break
	check(game.receiver==1 and player.struck_hand==game.BACKHAND,"late correction lost planted backhand")

func shuffle_controls():
	# A single diagonal input must be combined before lift-off, then
	# stay planted until another key press, even at the reach boundary.
	for gap in [.0,.3,.9,1.5]:
		close_feed(gap)
		var start:Vector3=player.position
		key(KEY_A)
		key(KEY_DOWN)
		var step=player.adjustment
		for i in 100:
			game.tick(DT,DT)
			check(player.covers(game.landing) and game.wrong_step==null,"shuffle left reach")
			check(player.adjustment==step,"held diagonal triggered another step")
		var delta:Vector3=player.position-start
		if gap==0.: check(delta.x<-.4 and delta.z>.2,"did not set behind the contact")
		key(KEY_J)
		key(KEY_J,false)
		for i in 30: game.tick(DT,DT)
		check(game.aim==0 and game.depth_aim==0,"shuffle leaked into aim")
		key(KEY_A,false)
		key(KEY_DOWN,false)
	# A fresh key press can be buffered without redirecting an airborne foot.
	close_feed(0.)
	key(KEY_LEFT)
	key(KEY_LEFT,false)
	for i in 7: game.tick(DT,DT)
	var first=player.adjustment
	key(KEY_D)
	key(KEY_D,false)
	check(first!=null and first==player.adjustment,"redirected a foot in mid-air")
	for i in 112: game.tick(DT,DT)
	check(player.adjustment!=first and player.adjustment.right_step,"lost fresh buffered press")

func one_step():
	for code in [KEY_D,KEY_A,KEY_S,KEY_W]:
		close_feed(.0,1.1 if code==KEY_W else 0.)
		var origin:Vector3=player.position
		key(code)
		var step=player.adjustment
		var up:=[false,false]
		var lifts:=[0,0]
		var feet:=[shoe("L"),shoe("R")]
		var min_gap:=INF
		var turn:=0.
		for i in 130:
			game.tick(DT,DT)
			check(player.adjustment==step,"held input repeated "+char(code))
			var line:Vector3=player.shoulder_position-player.rig.get_bone_global_pose(player.bones.ArmL).origin
			var yaw:=atan2(line.z,line.x)
			min_gap=minf(min_gap,shoe("L").distance_to(shoe("R")))
			for j in 2:
				var ankle:=shoe("L" if j==0 else "R")
				if ankle.y>.134 and not up[j]:
					up[j]=true
					lifts[j]+=1
				if ankle.y<.119: up[j]=false
				if i==60: feet[j]=ankle
				if i>60: check(ankle.distance_to(feet[j])<.002,"drift after landing")
			if i==60: turn=yaw
			if i>60: check(absf(angle_difference(turn,yaw))<.02,"re-turned after plant")
		key(code,false)
		check(min_gap>.19 and lifts.max()<=1,"colliding or repeated lifts "+char(code)+str(lifts))
		check(player.position.distance_to(origin+step.offset)<.002,"missed planned base")
		if code in [KEY_A,KEY_S]:
			check(turn>.95 and player.grip_position.y>1.4,"late turn or guard")
		if code==KEY_D: check(turn<-2.7,"late backhand pivot")
	# On either side of the centre the same high ball can already
	# have room for the overhead. Pivot without displacing the base.
	for gap in [-.35,.35]:
		close_feed(gap)
		var origin:Vector3=player.position
		key(KEY_A)
		key(KEY_A,false)
		var step=player.adjustment
		for i in 85:
			game.tick(DT,DT)
			var toe:Vector3=player.Footwork.BALL_OF_FOOT.rotated(Vector3.RIGHT,-step.path.heel_lift[0])
			check((shoe("L")+toe.rotated(Vector3.UP,step.heading(-1))).distance_to(origin+step.path.pivot_toe)<.004,"pivot toe slipped")
		check(player.position.distance_to(origin)<.001 and step.path.shoulder_turn>.99,"unneeded shuffle")

# Select late enough for the last plant and forward swing to overlap.
func moving_contact():
	for gap in [.0,.35]:
		close_feed(gap)
		while game.ball.elapsed<192*DT: game.tick(DT,DT)
		key(KEY_A)
		key(KEY_J)
		key(KEY_A,false)
		key(KEY_J,false)
		var schedule:float=game.meet
		var step=player.adjustment
		var ready:=false
		for i in 90:
			game.tick(DT,DT)
			if game.receiver!=0 or game.phase!=game.PLAY: break
			check(is_equal_approx(schedule,game.meet),"replanned contact after step")
			if player.stroke_time<-.2 and step.path.hip_turn>.8:
				if player.grip_position.y>1.30 and step.age<step.duration: ready=true
		check(ready and game.receiver==1,"failed to load on the step or hit")
		check(player.to_global(player.sweet_spot).distance_to(game.start)<.005,"late adjustment missed strings")

func lateral_plant():
	close_feed(-1.98)
	while game.ball.elapsed<177*DT: game.tick(DT,DT)
	key(KEY_A)
	key(KEY_A,false)
	key(KEY_J)
	key(KEY_J,false)
	var w=player.footwork
	check(w.lateral_chasse(),"expected lateral chasse")
	var anchors:=[]
	var clearance:=INF
	var slip:=0.
	for i in 100:
		game.tick(DT,DT)
		if game.receiver!=0: break
		var l:=shoe("L")
		var r:=shoe("R")
		clearance=minf(clearance,l.distance_to(r))
		if player.pivot<.999 or player.time_to<.21: continue
		if anchors.is_empty(): anchors=[l,r]
		slip=maxf(slip,maxf(l.distance_to(anchors[0]),r.distance_to(anchors[1])))
	check(not anchors.is_empty() and slip<.005 and clearance>.19,"sliding or overlapping backhand plant")
	check(game.receiver==1 and player.to_global(player.sweet_spot).distance_to(game.start)<.005,"lateral contact")

func close_stances():
	for code in [KEY_A,KEY_S,KEY_D,KEY_W]:
		for chord in [false,true]:
			incoming(.1,.1)
			player.serving=false
			player.position=Vector3(game.landing.x,0.,game.landing.z+(1.1 if code==KEY_W else 0.))
			player.pose(0.)
			game.plan()
			Receive.read_ball(game)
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
					if step.path.left_pivot and step.path.hip_turn>.95: planted+=1
			var relative:Vector3=game.start-player.position
			check(game.receiver==1 and player.hand==hand,"missed adjusted shot "+char(code))
			if code in [KEY_A,KEY_S]:
				check(after_selection>5 and (chord or before_selection>5),"missing close turn samples "+char(code))
				check(planted>3 and step.path.hip_turn>.99 and step.path.shoulder_turn>.99,"missing Malay pivot")
				check(relative.x>.25 and relative.z<-.2,"ball not in front of racket shoulder")
			elif code==KEY_D:
				check(player.position.x>origin.x+.4 and relative.x<-.25,"right step did not clear the backhand")
			else:
				check(step.forward!=null and step.forward.progress>.99 and player.position.z<origin.z-.5,"missing forward recovery stride")

func exercise():
	game=load("res://main.tscn").instantiate()
	root.add_child(game)
	game.random.seed=12
	player=game.players[0]
	close_adjustments()
	right_step_chord()
	left_overhead_adjustment()
	shuffle_controls()
	one_step()
	moving_contact()
	lateral_plant()
	close_stances()
	for h in [-1,1]:
		incoming(h*1.32,h*1.32)
		player.position.z=game.landing.z
		game.plan()
		Receive.read_ball(game)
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
		Receive.read_ball(game)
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
	# A ball already to the left needs a turn, not another full right step.
	incoming(.1,.1)
	player.position.x=game.landing.x+.8
	player.position.z=game.landing.z-.24
	game.plan()
	Receive.read_ball(game)
	key(KEY_D)
	for i in 80:
		game.tick(DT)
		check(player.covers(game.landing),"held direction escaped reach")
	check(absf(player.position.x-game.landing.x-.8)<.01,"unnecessary backhand travel")
	key(KEY_D,false)
	check(game.planned_hand==-1 and game.locked_hand==0,"stale preview after moving")
	key(KEY_I)
	key(KEY_I,false)
	check(game.locked_hand==-1,"used original position instead of key-down position")
	game.finish(false,"落地")
	check(game.locked_hand==0,"still locked after point")
	# Diagonal shuttle still left of the body at interception but lands right.
	incoming(.015,-2.35)
	Receive.read_ball(game)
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
	incoming(.015,-2.35)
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
	Receive.read_ball(game)
	check(game.receiver==0 and game.locked_hand==game.stance_for(player),"early preparation failed")
	key(KEY_J,false)
	key(KEY_R)
	key(KEY_R,false)
	check(game.locked_hand==0,"still locked after reset")
	print("Stance tests failed: ",errors)
	quit(errors)
