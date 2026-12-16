extends SceneTree
const Player=preload("res://athlete.gd")
const F=preload("res://flight.gd")
const STEP=1.0/120
var errors:=0
var count:=0

func _initialize():
	call_deferred("run_test")

func check(ok:bool,context:String):
	if not ok:
		errors+=1
		if errors<=6: push_error(context)

func check_guard(player,label:String):
	var rig:Skeleton3D=player.rig
	var grip:=rig.get_bone_global_pose(rig.find_bone("Grip"))
	var head:=grip*Vector3(0,.535,0)
	check(grip.origin.x>0.0 and head.x<grip.origin.x-.12 and head.x>0.0,label+" inward")
	check(head.y>grip.origin.y and head.z<grip.origin.z,label+" up and forward")
	if label=="ready":
		check(absf(rad_to_deg(asin(grip.basis.y.y))-60.)<.5,"neutral guard elevation")

func check_overhead_turn(player,j:int):
	var rig:Skeleton3D=player.rig
	var line:=rig.get_bone_global_pose(player.bones["ArmR"]).origin-rig.get_bone_global_pose(player.bones["ArmL"]).origin
	var angle:=rad_to_deg(atan2(line.z,line.x))
	if j>=-38 and j<=-28:
		var feet:=rig.get_bone_global_pose(player.bones["ShoeR"]).origin-rig.get_bone_global_pose(player.bones["ShoeL"]).origin
		check(feet.z>.28 and line.z>.18,"right foot and shoulder should trail together")
		check(angle>39. and angle<49.,"overhead preparation should be half turned")
	if j in [-48,-42,-40,-38]:
		for side in ["L","R"]:
			# Read the actual ankle-to-toe projection in player space.
			var ankle:=rig.get_bone_global_pose(player.bones["Shoe"+side]).origin
			var toe:=rig.get_bone_global_pose(player.bones["Toe"+side]).origin
			var heading:=rad_to_deg(atan2(toe.x-ankle.x,ankle.z-toe.z))
			var target:=90. if side=="R" else 45.
			check(absf(heading-target)<.5,"overhead foot direction "+side)
	# Measure the actual racket in player space, including the jump lift.
	if j in [-60,-55,-52]:
		var shaft:=rig.get_bone_global_pose(player.bones["Grip"]).basis.y
		check(absf(rad_to_deg(asin(shaft.y))-60.)<1.,"early overhead guard elevation")
	if j in [-26,-25,-24,-23]:
		var grip:=rig.get_bone_global_pose(player.bones["Grip"]).basis
		var pitch:=rad_to_deg(atan2(-grip.y.z,grip.y.y))
		check(absf(pitch-15.)<.5,"overhead racket pitch")
		check(absf(grip.z.x)<.01 and grip.z.z>.96,"strings should face the net")
	if j==-19:
		var hip:int=player.bones["Hip"]
		var axis:Vector3=(rig.get_bone_global_pose(hip).basis*player.rest[hip].transposed()).x
		check(angle>15. and rad_to_deg(atan2(axis.z,axis.x))<angle-12.,"hips should unwind first")
	if j==0: check(line.z<0.,"racket shoulder should lead at contact")

func check_roll(player,shot:int,around:bool,jump:bool):
	player.reset_motion()
	player.serving=false
	var point:Vector3=player.to_global(Vector3(-.4 if around else .47,2.89 if jump else 2.38,-.51))
	var direction:=F.direction(point,shot,player.side,0.,0.,jump)
	var previous:=Basis.IDENTITY
	var last_face:=Basis.IDENTITY
	var roll:=0.
	for j in range(-84,60):
		if jump: player.jump_pose(.52,j*STEP)
		if j<0: player.prepare(point,1,-j*STEP,shot,.8,true,direction)
		if j==0: player.strike(point,1,shot,.8,direction)
		player.pose(STEP)
		var id:int=player.bones["HandR"]
		var hand:Basis=player.rig.get_bone_global_pose(id).basis*player.rest[id].transposed()
		var grip:Basis=player.rig.get_bone_global_pose(player.bones["Grip"]).basis
		var palm:=-hand.x
		var f:=-hand.y
		if j in [-13,-12,-11]:
			var head:Vector3=player.rig.get_bone_global_pose(player.bones["Head"]).origin
			check(palm.dot((head-player.grip_position).normalized())>.5 and palm.x<-.9,"palm must face head on drop")
			check(-grip.z.x<-.7,"wrong side of strings on drop")
		if j==0: check(palm.z<-.60,"hand must turn through net at contact")
		if j in [8,9,10]: check(palm.x>.66 and -grip.z.x>.55,"missing outward turn")
		if j> -9 and j<=9:
			var axial:=rad_to_deg((Quaternion(-previous.y,f)*previous.x).signed_angle_to(hand.x,f))
			if absi(j)<6: check(axial<.2,"reversed pronation")
			roll+=axial
		if j> -22:
			check(previous.get_rotation_quaternion().angle_to(hand.get_rotation_quaternion())<deg_to_rad(34.),"wrist snapped")
			if j>6: check(last_face.get_rotation_quaternion().angle_to(grip.get_rotation_quaternion())<deg_to_rad(32.),"strings snapped during recovery")
		previous=hand
		last_face=grip
	check(roll< -140. and roll> -210.,"incomplete forearm turn %.1f"%roll)

func check_jump(player):
	player.reset_motion()
	player.serving=false
	var point:Vector3=player.to_global(Vector3(.47,2.89,-.51))
	var direction:=F.direction(point,F.SMASH,player.side,0.,0.,true)
	var pose:=func(name:String)->Transform3D: return player.rig.get_bone_global_pose(player.bones[name])
	var previous:=Vector3.ZERO
	var first_hip:=0.
	var crouch:=0.
	var last_elbow:=0.
	var last_rotation:={}
	for j in range(-83,67):
		player.jump_pose(.52,j*STEP)
		if j<0: player.prepare(point,1,-j*STEP,F.SMASH,.82,true,direction)
		if j==0: player.strike(point,1,F.SMASH,.82,direction)
		player.pose(STEP)
		check_overhead_turn(player,j)
		var right:Transform3D=pose.call("ShoeR")
		var left:Transform3D=pose.call("ShoeL")
		var grip:Transform3D=pose.call("Grip")
		var tip:Vector3=player.to_global(grip*Vector3(0,.535,0))
		check(tip.is_finite() and (j==-83 or tip.distance_to(previous)<.45),"discontinuous jump")
		if j>=3 and j<=13:
			check(tip.y<previous.y and previous.distance_to(tip)>.055,"interrupted follow-through")
		if j>=-8 and j<=0:
			check(tip.distance_to(previous)/STEP>8.,"stalled transition from racket drop to release")
		previous=tip
		check(player.shoulder_position.distance_to(pose.call("ArmR").origin)<.0001,"shoulder chain")
		for bone in ["ArmL","ShoeR"]:
			var rot:Quaternion=pose.call(bone).basis.get_rotation_quaternion()
			if j> -65:
				var limit:=18. if bone=="ArmL" else 8.
				check(rot.angle_to(last_rotation[bone])<deg_to_rad(limit),"jump rotation spike "+bone)
			last_rotation[bone]=rot
		var hip_y:float=pose.call("Hip").origin.y
		var elbow:float=player.elbow_position.y-hip_y
		if j==-48: crouch=hip_y
		if j>=-48 and j<=-40:
			check(right.origin.z-left.origin.z>.35,"right foot should start behind left")
			check(absf(right.origin.y-.11)<.001 and absf(left.origin.y-.11)<.001,"both feet planted")
			check(elbow>.04 and elbow<.14,"start at waist height")
		if j==-40: check(hip_y-crouch>.03 and hip_y-crouch<.10,"shallow knee bend")
		if j in [-39,-38]:
			check(left.origin.y>.11 and absf(left.origin.y-right.origin.y)<.001,"simultaneous takeoff")
		if j>=-38 and j<=-16: check(elbow>last_elbow,"elbow should rise with jump")
		last_elbow=elbow
		if j==-30: check(right.origin.z>left.origin.z+.32,"jump preparation")
		if j==-21:
			for side in ["L","R"]:
				var shin:Vector3=pose.call("Shoe"+side).origin-pose.call("Calf"+side).origin
				check(shin.z>.32 and absf(shin.y)<.13,"heels should fold behind the knees")
			check(grip.origin.y>pose.call("ArmR").origin.y and tip.y>player.to_global(grip.origin).y,"early drop")
		if j==-18:
			check(right.origin.y>left.origin.y+.05,"left shin should unfold first")
			check(pose.call("HandL").origin.y>pose.call("Head").origin.y,"missing guide hand")
			check(pose.call("Thorax").basis.y.z>pose.call("Spine").basis.y.z+.13,"missing arch")
		if j in [-13,-12]:
			var trunk:Vector3=pose.call("Neck").origin-pose.call("Hip").origin
			check(trunk.angle_to(Vector3.UP)<deg_to_rad(5.),"body bent during elbow lead")
			for side in ["L","R"]:
				var length:float=pose.call("Thigh"+side).origin.distance_to(pose.call("Shoe"+side).origin)
				check(length>.812,"leg tucked during racket drop")
			check(player.elbow_position.y>player.shoulder_position.y+.20 and
				player.sweet_spot.y<player.grip_position.y-.30,"elbow lead and racket drop")
		if j==-12:
			check(pose.call("HandL").origin.y<pose.call("ArmL").origin.y,"late free-arm recovery")
			check(player.sweet_spot.y<player.grip_position.y-.45,"shallow racket drop")
		if j==0:
			check(tip.distance_to(point)<.002,"jump contact")
			check((-grip.basis.z).dot(Vector3.FORWARD)>.999,"jump face not square")
			check(pose.call("HandL").origin.y<pose.call("ArmL").origin.y,"free arm did not fold")
		if j>=7 and j<=25:
			var palm:Vector3=-(pose.call("HandR").basis*player.rest[player.bones["HandR"]].transposed()).x
			check(palm.x>.60 and palm.y<0.,"palm rolled back in")
			check((-grip.basis.z).x>.75,"racket face reversed during pronation")
		if j==9:
			check(player.elbow_position.y>player.shoulder_position.y+.15,"elbow dropped too early")
			check(player.elbow_position.y>grip.origin.y+.15,"forearm did not drop")
		if j>=9 and j<=22:
			var upper:Vector3=(player.elbow_position-player.shoulder_position).normalized()
			var fore:Vector3=(player.grip_position-player.elbow_position).normalized()
			var outside:Vector3=(upper-fore).normalized()
			var elbow_frame:Basis=pose.call("ElbowR").basis*player.rest[player.bones["ElbowR"]].transposed()
			check(elbow_frame.z.dot(outside)>.999,"elbow tip rotated into crease")
			check(outside.x>.29 and outside.y>.74,"elbow should lead up and out")
			check(player.elbow_position.y>player.shoulder_position.y+.075,"elbow dropped during follow-through")
		if j>=22 and j<=40:
			check(player.sweet_spot.y>pose.call("Hip").origin.y-.31,"racket sank during recovery")
		if j==22:
			var hip:Vector3=pose.call("Hip").origin
			check(grip.basis.y.y<-.92,"racket head not down")
			check(grip.origin.x<hip.x-.33 and grip.origin.y>hip.y+.18,"missing compact left finish")
			check(player.sweet_spot.y<hip.y-.10,"racket did not finish below hip")
		if j==28: check(player.sweet_spot.y>pose.call("Hip").origin.y-.05,"late racket recovery")
		if j==20: check(left.origin.z>right.origin.z+.32,"legs did not exchange")
		if j==40:
			first_hip=pose.call("Hip").origin.x
			check(left.origin.y<.112 and right.origin.y>.14 and right.origin.z<left.origin.z-.30,"no staggered landing")
		if j==48:
			check(grip.basis.y.y>.8,"racket did not return to guard")
			check(player.position.y==0. and player.knee_bend>.08,"missing landing cushion")
			check(pose.call("Hip").origin.x>first_hip+.09,"no weight shift")
		if j==66:
			check(absf(right.origin.y-.11)<.001 and absf(left.origin.y-.11)<.001,"feet did not settle")
			check(absf(pose.call("ToeR").origin.y-.041)<.001,"toe did not settle")

func run_test():
	for team in [1,-1]:
		var player=Player.new(team)
		root.add_child(player)
		var rig:Skeleton3D=player.rig
		check(rig.get_bone_count()==38,"rig size")
		for side in ["L","R"]:
			for joint in ["Elbow","Knee","ForeTwist","UpperTwist","Deltoid","Pronator","Toe","Scapula"]:
				check(rig.find_bone(joint+side)>=0,"missing deform bone "+joint+side)
		for service in [false,true]:
			player.reset_motion()
			player.serving=service
			player.pose(STEP)
			check_guard(player,"service" if service else "ready")
		for h in [1,-1]:
			for shot in F.DATA.size():
				if shot>=F.SERVE and h<0: continue
				var height:float=[2.42,2.19,1.37,2.38,.89,1.02,.91,2.13,1.23,1.09,1.09][shot]
				var point:=Vector3(h*.47,height,-.51 if height>1.8 else -.92)
				if shot>=F.SERVE: point=Vector3(.206,1.09,-.575)
				var world:Vector3=player.to_global(point)
				var outgoing:=F.direction(world,shot,team,.6,-.4)
				player.reset_motion()
				player.serving=shot>=F.SERVE
				var path:=0.0
				var post:=0.0
				var last:=Vector3.ZERO
				var largest:=0.0
				for j in range(-65,70):
					if j<0: player.prepare(world,h,-STEP*j,shot,.78,true,outgoing)
					if j==0: player.strike(world,h,shot,.78,outgoing)
					player.pose(STEP)
					if h==1 and shot in [F.CLEAR,F.SMASH]: check_overhead_turn(player,j)
					var socket:=rig.get_bone_global_pose(rig.find_bone("Grip"))
					var tip:=socket*Vector3(0,.535,0)
					check(tip.is_finite(),"invalid pose")
					check(absf(player.shoulder_position.distance_to(player.elbow_position)-.34)<.0002,"upper arm length")
					check(absf(player.elbow_position.distance_to(player.grip_position)-.345)<.0002,"forearm length")
					if j==-6 and shot==F.SMASH:
						var twist:=rig.get_bone_global_pose(player.bones["ForeTwistR"])
						var wrist:=rig.get_bone_global_pose(player.bones["WristR"])
						check(twist.origin.distance_to(wrist.origin)<.0001,"forearm origin")
						check(twist.basis.y.dot(wrist.basis.y)>.999,"forearm axis")
						check(twist.basis.x.dot(wrist.basis.x)<.92,"missing forearm roll")
					if j==0:
						check(tip.distance_to(point)<.002,"contact %s %s %s"%[team,h,shot])
						count+=1
					if j>-23 and j<=0: path+=tip.distance_to(last)
					if j>0 and j<=27: post+=tip.distance_to(last)
					if j>-65: largest=maxf(largest,tip.distance_to(last))
					last=tip
				check_guard(player,"recovery")
				check(path>.12 and post>.06,"static stroke %s %s"%[h,shot])
				check(largest<.45,"snap %s %s %.3f"%[h,shot,largest])
		for shot in [F.CLEAR,F.DROP,F.SMASH]:
			for around in [false,true]:
				check_roll(player,shot,around,false)
				if shot==F.SMASH: check_roll(player,shot,around,true)
		check_jump(player)
		player.free()
	print("Rig contacts checked: ",count,"  failed: ",errors)
	quit(mini(1,errors))
