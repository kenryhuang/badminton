extends SceneTree
const F=preload("res://flight.gd")
const Stroke=preload("res://stroke.gd")
const STEP=1.0/120
var game
var failures:=0
var samples:=0

func _initialize():
	call_deferred("run")

func measure(a,label:String,verbose:=false):
	var rig:Skeleton3D=a.rig
	var shoulder:=rig.get_bone_global_pose(rig.find_bone("ArmR")).origin
	var elbow:=rig.get_bone_global_pose(rig.find_bone("WristR")).origin
	var socket:=rig.get_bone_global_pose(rig.find_bone("Grip"))
	var grip:=socket.origin
	var head:=socket*Vector3(0,Stroke.LENGTH,0)
	var bend:=rad_to_deg((shoulder-elbow).angle_to(grip-elbow))
	var wrist:=rad_to_deg((elbow-grip).angle_to(head-grip))
	var cam:Camera3D=game.arena.cam
	var e:=cam.unproject_position(a.to_global(elbow))
	var g:=cam.unproject_position(a.to_global(grip))
	var r:=cam.unproject_position(a.to_global(head))
	# During a high backhand the torso and the inward guard both turn
	# toward the camera. Check the guard in that rotating frame.
	var turning:bool=label=="set" and a.pivot>0.
	if turning:
		var undo:=Basis(Vector3.UP,-2.94*a.pivot)
		elbow=undo*elbow
		grip=undo*grip
		head=undo*head
	var ok:=bend>=60 and bend<=125 and wrist>=130 and wrist<=150
	var drawing:bool=label=="set" and a.current_style==Stroke.OVERHEAD and a.stroke_hand>0 and a.time_to<.43
	if drawing: ok=ok and bend<=70.
	ok=ok and (drawing or elbow.x>grip.x) and grip.x>head.x and head.y>grip.y
	if drawing and a.time_to<=.22:
		ok=ok and grip.z>shoulder.z+.14 and grip.x>elbow.x and socket.basis.z.z>.96
	if label!="set": ok=ok and grip.z<elbow.z
	if label in ["ready","footwork","recovered"]:
		ok=ok and bend>=110. and bend<=125. and absf(wrist-140.)<1.
		ok=ok and grip.y<shoulder.y-.28
	if label in ["serve","startup"]:
		# The service guard and the mounted racket keep their original geometry.
		ok=ok and absf(bend-65.)<.05 and absf(wrist-140.)<.05
		if label=="startup":
			var actual_head:Vector3=a.racket.to_global(Vector3(0,Stroke.LENGTH,0))
			print("initial mesh offset (m) ",actual_head.distance_to(a.to_global(head)), " actual ",actual_head," expected ",a.to_global(head))
			ok=ok and actual_head.distance_to(a.to_global(head))<.001
			ok=ok and (g.x-r.x)/game.get_viewport().get_visible_rect().size.x>.010
	# Check the silhouette in the match camera too. The far player faces us.
	if not turning: ok=ok and (drawing or a.side*(e.x-g.x)>0) and a.side*(g.x-r.x)>0
	if label=="draw":
		# The high serve opens the arm behind the body. Sample that
		# transition separately from the folded, forward ready guard.
		var u:=smoothstep(-Stroke.SERVE_SWING-Stroke.SERVE_DRAW,-Stroke.SERVE_SWING,-a.time_to)
		ok=absf(wrist-lerpf(140.,118.,u))<1. and head.y>grip.y
		ok=ok and bend>=64. and bend<170. and absf(grip.distance_to(elbow)-Stroke.FOREARM)<.001
		if u>=.99: ok=ok and bend>155. and grip.z>shoulder.z+.52 and head.z>grip.z+.22
	if verbose or (not ok and failures<5):
		print(label," elbow %.2f wrist %.2f screen x %.1f %.1f %.1f"%[bend,wrist,e.x,g.x,r.x])
	samples+=1
	if not ok: failures+=1

func check_side_turn():
	var previous:=-1.
	for degrees in range(-20,86):
		var pose:=Stroke.high_guard(Stroke.guard(Basis.IDENTITY,false,-.33,1.),.6,-.6)
		var grip:=pose.upper*Stroke.UPPER+pose.fore*Stroke.FOREARM
		var shaft:=pose.shaft
		var back:=pose.hand_back()
		var line:=Vector3.RIGHT.rotated(Vector3.UP,-deg_to_rad(degrees))
		Stroke.turn_guard(pose,line,1.)
		var after:=pose.upper*Stroke.UPPER+pose.fore*Stroke.FOREARM
		var face:=pose.hand_back()
		var ok:=grip.distance_to(after)<.00001 and shaft==pose.shaft
		if degrees<=10: ok=ok and face.is_equal_approx(back)
		if degrees<=70: ok=ok and face.z>=previous-.001
		if degrees>=70: ok=ok and face.z>.80
		ok=ok and pose.upper.dot(line)>=-.101
		if not ok:
			print("guard turn ",degrees," face ",face," grip shift ",after-grip)
			failures+=1
		previous=face.z
		samples+=1

func run():
	check_side_turn()
	game=load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process(false)
	measure(game.players[0],"startup",true)
	for a in game.players:
		for serve in [true,false]:
			a.reset_motion()
			a.serving=serve
			for i in 180:
				if serve: a.prep=.65*minf(1.0,i/100.0)
				a.pose(STEP)
				measure(a,"serve" if serve else "ready",i==0)
		a.serving=false
		for dest in [Vector3(-2.4,0,1.3),Vector3(2.4,0,6.2),Vector3(0,0,3.5)]:
			for i in 180:
				a.move_to(dest*a.side,5,STEP)
				a.pose(STEP)
				measure(a,"footwork")
		for h in [1,-1]:
			for k in F.DATA.size():
				if k>=F.SERVE and h<0: continue
				var height:float=[2.42,2.19,1.37,2.38,.89,1.02,.91,2.13,1.23,2.36,2.42,1.62,.89,1.09,1.09][k]
				var p:Vector3=a.to_global(Vector3(h*.47,height,-.51 if height>=1.8 else -.92))
				a.reset_motion()
				a.serving=k>=F.SERVE
				for i in 60:
					a.prepare(p,h,(60-i)*STEP,k,.75,true)
					a.pose(STEP)
					if (60-i)*STEP>=.19:
						var draw:=k==F.SERVE and (60-i)*STEP<Stroke.SERVE_SWING+Stroke.SERVE_DRAW
						measure(a,"draw" if draw else "set")
				a.strike(p,h,k,.75)
				for i in 90:
					a.pose(STEP)
					if i>=63: measure(a,"recovered")
	print("guard samples ",samples," failures ",failures)
	quit(int(failures>0))
