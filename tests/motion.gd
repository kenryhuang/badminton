extends SceneTree
const Player=preload("res://athlete.gd")
const Replay=preload("res://replay.gd")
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

func check_grip(player,grip:Basis):
	var id:int=player.bones["HandR"]
	var hand:Basis=player.rig.get_bone_global_pose(id).basis*player.rest[id].transposed()
	check(hand.x.dot(grip.z)>.999,"strings must be parallel to the palm")
	var web:=hand.y.slide(grip.y).normalized()
	check(web.dot(-grip.x)>.999,"thumb web should meet the frame edge")

func check_guard(player,label:String):
	var rig:Skeleton3D=player.rig
	var grip:=rig.get_bone_global_pose(rig.find_bone("Grip"))
	var head:=grip*Vector3(0,.535,0)
	check(grip.origin.x>0.0 and head.x<grip.origin.x-.12 and head.x>0.0,label+" inward")
	check(head.y>grip.origin.y and head.z<grip.origin.z,label+" up and forward")
	if label!="service":
		var height:float=grip.origin.y-rig.get_bone_global_pose(player.bones.Hip).origin.y
		check(height>.04 and height<.16,"relaxed grip height")
		check(absf(rad_to_deg(asin(grip.basis.y.y))-32.6)<1.,"neutral guard elevation")
	check(grip.basis.z.x>.9 and absf(grip.basis.z.z)<.15,"guard palm should face inward")
	check_grip(player,grip.basis)

func check_skin(player):
	var rig:Skeleton3D=player.rig
	var shape:Skeleton3D=player.shape
	var ids:Dictionary=player.bones
	var hip:Basis=rig.get_bone_global_pose(ids.Hip).basis*player.rest[ids.Hip].transposed()
	for side in ["L","R"]:
		var t:int=ids["Thigh"+side]
		var s:int=ids["Seat"+side]
		var thigh:Basis=rig.get_bone_global_pose(t).basis*player.rest[t].transposed()
		var seat:Basis=rig.get_bone_global_pose(s).basis*player.rest[s].transposed()
		check(seat.y.distance_to((hip.y+thigh.y).normalized())<.001,"seat must bisect hip flexion")
		check(shape.get_bone_global_pose(s).origin.distance_to(shape.get_bone_global_pose(t).origin)<.001,"seat lost hip socket")
		for chain in [["Arm","Wrist","Hand","Elbow"],["Thigh","Calf","Shoe","Knee"]]:
			var start:=shape.get_bone_global_pose(ids[chain[0]+side]).origin
			var joint:=shape.get_bone_global_pose(ids[chain[1]+side]).origin
			var end:=shape.get_bone_global_pose(ids[chain[2]+side]).origin
			var helper:=shape.get_bone_global_pose(ids[chain[3]+side])
			var inside:=(start-joint).normalized()+(end-joint).normalized()
			var shift:=helper.origin-joint
			check(helper.basis.determinant()>0. and shift.length()<.07,"invalid bend correction")
			if inside.length()>1.:
				check(shift.dot(inside.normalized())>.004,"bend must fill the inside of the joint")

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
		var grip:=rig.get_bone_global_pose(player.bones["Grip"]).basis
		var phase:=smoothstep(-.62,-player.Stroke.GUARD_LEAD,j*STEP)
		if player.kind==F.SMASH and player.launch_time>-.29: phase=1.
		check(absf(rad_to_deg(asin(grip.y.y))-lerpf(32.6,60.,phase))<3.,"progressive overhead guard elevation")
		check_grip(player,grip)
	# A jump completes the raised guard 30 ms sooner so the racket
	# can start dropping while the player is still rising.
	var guard_frames:=[-30,-29,-28,-27] if player.position.y>0. else [-26,-25,-24,-23]
	if j in guard_frames:
		var grip:=rig.get_bone_global_pose(player.bones["Grip"]).basis
		var pitch:=rad_to_deg(atan2(-grip.y.z,grip.y.y))
		check(absf(pitch-15.)<.5,"overhead racket pitch")
		check(absf(grip.z.x)<.01 and grip.z.z>.96,"strings should face the net")
		check(player.grip_position.z>player.shoulder_position.z+.14,"hand should draw behind shoulder")
		check_grip(player,grip)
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
	var last_elbow:=Quaternion.IDENTITY
	var last_face:=Basis.IDENTITY
	var previous_tip:=Vector3.ZERO
	var previous_bend:=0.
	var drop_normal:=Vector3.ZERO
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
		var bend:float=(player.shoulder_position-player.elbow_position).angle_to(f)
		var elbow:Quaternion=player.rig.get_bone_global_pose(player.bones["ElbowR"]).basis.get_rotation_quaternion()
		if j> -84: check(elbow.angle_to(last_elbow)<deg_to_rad(34.),"elbow hinge flipped %s %s %s %s %.1f"%[shot,around,jump,j,rad_to_deg(elbow.angle_to(last_elbow))])
		last_elbow=elbow
		if j in [-13,-12,-11]:
			var head:Vector3=player.rig.get_bone_global_pose(player.bones["Head"]).origin
			check(palm.dot((head-player.grip_position).normalized())>.5 and palm.x<-.9,"palm must face head on drop")
			check(minf(player.elbow_position.x,player.grip_position.x)>head.x+.12,"forearm crossed head on drop")
			check(grip.y.y<-.5,"head of racket should drop")
			check(grip.z.x>.99 and player.sweet_spot.x>head.x+.12 and player.sweet_spot.z>head.z,"drop should be edge-on behind right shoulder")
		if j==-12: drop_normal=grip.z
		if j==0:
			check(absf(rad_to_deg(drop_normal.angle_to(grip.z))-90.)<.5,"quarter turn from drop to hit")
			check(grip.z.z>.999,"strings must square up at contact")
		# The elbow and forearm move together. Measure the quarter turn
		# from the drop, not just the final 50 ms of the rising stroke.
		if j> -12 and j<=0:
			check(grip.z.z>last_face.z.z,"strings did not turn during extension")
			if j in [-8,-6,-4]:
				check(bend>previous_bend and grip.z.z>.03,"late pronation during elbow extension")
		if j> -9 and j<=6:
			var axial:=rad_to_deg((Quaternion(-previous.y,f)*previous.x).signed_angle_to(hand.x,f))
			check(axial<0.,"pronation stopped or reversed")
		if j>=1 and j<=6:
			check(player.sweet_spot.distance_to(previous_tip)>.12,"racket stopped after contact")
			if j<=3: check(player.sweet_spot.z<previous_tip.z,"racket should drive forward")
			var head:Vector3=player.rig.get_bone_global_pose(player.bones["Head"]).origin
			check(player.grip_position.x>head.x+.18,"hand crossed body before palm faced out")
			if j==6:
				check(palm.x>.98,"palm should turn fully out on follow-through")
				check(player.sweet_spot.x>head.x+.25,"racket swept left before pronation finished")
		if j==16: check(player.grip_position.x<0.,"missing cross-body recovery")
		if j> -84:
			check(previous.get_rotation_quaternion().angle_to(hand.get_rotation_quaternion())<deg_to_rad(34.),"wrist snapped")
			if j>6: check(last_face.get_rotation_quaternion().angle_to(grip.get_rotation_quaternion())<deg_to_rad(32.),"strings snapped during recovery")
		previous=hand
		last_face=grip
		previous_bend=bend
		previous_tip=player.sweet_spot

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
	var last_elbow_x:=0.
	var release_height:=0.
	var last_head_y:=0.
	var last_turn:=0.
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
		if j>=10 and j<=15: check(elbow<last_elbow,"jump smash elbow should descend through release")
		var elbow_x:float=player.elbow_position.x-pose.call("Hip").origin.x
		if j>=10 and j<=13: check(elbow_x<last_elbow_x,"jump smash elbow should sweep left")
		var shoulders:Vector3=player.shoulder_position-pose.call("ArmL").origin
		var turn:=atan2(-shoulders.z,shoulders.x)
		if j==14: release_height=player.shoulder_position.y-hip_y
		if j>=15 and j<=34:
			check(turn<=last_turn+.006,"jump smash shoulder turned past release")
			check(player.shoulder_position.y-hip_y>release_height-.05,"racket shoulder sank after release")
			check(shoulders.y>-.01,"right shoulder dipped below left")
		var head_y:float=player.sweet_spot.y-hip_y
		if j>=17 and j<=35: check(head_y>last_head_y,"racket did not start returning after release")
		last_head_y=head_y
		last_turn=turn
		last_elbow_x=elbow_x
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
		if j>=6 and j<=12:
			var palm:Vector3=-(pose.call("HandR").basis*player.rest[player.bones["HandR"]].transposed()).x
			check(palm.x>(.85 if j<=9 else .60),"palm rolled back in during turnover")
		if j==9:
			check(player.elbow_position.y>player.shoulder_position.y+.15,"elbow dropped too early")
			check(player.elbow_position.y>grip.origin.y+.15,"forearm did not drop")
		if j>=9 and j<=22:
			var upper:Vector3=(player.elbow_position-player.shoulder_position).normalized()
			var fore:Vector3=(player.grip_position-player.elbow_position).normalized()
			var outside:Vector3=(upper-fore).normalized()
			var elbow_frame:Basis=pose.call("ElbowR").basis*player.rest[player.bones["ElbowR"]].transposed()
			check(elbow_frame.z.dot(outside)>.999,"elbow tip rotated into crease")
		if j==16:
			var knee:Vector3=pose.call("CalfL").origin
			check(absf(player.sweet_spot.y-knee.y)<.10,"smash should finish near knee height")
			check(player.sweet_spot.x<knee.x and player.sweet_spot.x>knee.x-.24,"smash missed outside of left knee")
		if j>=14 and j<=30:
			check(grip.origin.y>hip_y+.06,"hand dropped to the thigh")
			check(player.sweet_spot.y>pose.call("CalfL").origin.y-.09,"racket dropped below knee")
			check(player.elbow_position.y<player.shoulder_position.y,"elbow lifted during recovery")
		if j>=30 and j<=57:
			check(player.to_global(grip*Vector3(0,.68,0)).y>0.,"racket clipped floor during landing")
		if j==20: check(left.origin.z>right.origin.z+.32,"legs did not exchange")
		if j==40:
			check(grip.basis.y.y>.35,"late jump smash recovery")
			first_hip=pose.call("Hip").origin.x
			check(left.origin.y<.112 and right.origin.y>.14 and right.origin.z<left.origin.z-.30,"no staggered landing")
		if j==48:
			check(player.position.y==0. and player.knee_bend>.08,"missing landing cushion")
			check(pose.call("Hip").origin.x>first_hip+.09,"no weight shift")
		if j==57: check(absf(grip.basis.y.y-.539)<.02,"racket did not return to low guard")
		if j==66:
			check(absf(right.origin.y-.11)<.001 and absf(left.origin.y-.11)<.001,"feet did not settle")
			check(absf(pose.call("ToeR").origin.y-.041)<.001,"toe did not settle")

func check_model(player):
	var triangles:=0
	var surfaces:=0
	var skin_found:=false
	for part in player.model.find_children("*","MeshInstance3D",true,false):
		if part.skin==null: continue
		var mesh:Mesh=part.mesh
		surfaces+=mesh.get_surface_count()
		for i in mesh.get_surface_count():
			triangles+=mesh.surface_get_array_index_len(i)/3
			var arrays:=mesh.surface_get_arrays(i)
			var weights:PackedFloat32Array=arrays[Mesh.ARRAY_WEIGHTS]
			check(weights.size()==4*mesh.surface_get_array_len(i),"athlete skinning budget")
			for j in range(0,weights.size(),4):
				var total:=weights[j]+weights[j+1]+weights[j+2]+weights[j+3]
				if not is_finite(total) or absf(total-1.)>.001:
					check(false,"invalid athlete skin weights")
					break
			var mat:=part.get_surface_override_material(i) as ShaderMaterial
			var skin:bool=mesh.surface_get_material(i).resource_name=="Skin"
			var print_layer:bool=mat!=null and mat==player.print_surface
			if not skin and not print_layer and mat not in player.kit_surfaces.values(): continue
			var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
			var tangents:PackedFloat32Array=arrays[Mesh.ARRAY_TANGENT]
			check(uv.size()==mesh.surface_get_array_len(i) and tangents.size()==4*uv.size(),"missing detail UV or tangent")
			var mapped:=false
			for p in uv:
				if not p.is_finite():
					check(false,"invalid athlete UV")
					break
				if print_layer:
					if p.is_equal_approx(Vector2.ONE): mapped=true
				elif p.y>.01 and p.y<.97: mapped=true
			check(mapped,"empty detail UVs")
			var detail:Texture2D=mat.get_shader_parameter("detail") if mat else null
			check(detail==(Player.SkinDetail if skin else Player.JerseyDetail),"wrong athlete detail map")
			if not skin: continue
			skin_found=mat!=null and mat.get_shader_parameter("skin")==true
			var colors:PackedColorArray=arrays[Mesh.ARRAY_COLOR]
			check(colors.size()==mesh.surface_get_array_len(i),"missing skin vertex colours")
	check(skin_found,"missing athlete skin shader")
	check(surfaces==10,"athlete surfaces: %d"%surfaces)
	check(triangles>0 and triangles<=60000,"athlete triangles: %d"%triangles)
	check(player.kit_surfaces.size()==3,"missing uniform colours")
	check(player.print_surface!=null,"missing kit print")
	if player.kit_surfaces.size()==3 and player.print_surface!=null:
		player.uniform("ebeee3","bcff49")
		check(player.print_surface.get_shader_parameter("ink")==Color("11203b"),"dark print on light shirt")
		player.uniform("00ac8e","bcff49")
		check(player.print_surface.get_shader_parameter("ink")==Color("f3fbff"),"restore light print")
		check(player.kit_surfaces.base.get_shader_parameter("tint")==Color("00ac8e"),"kit base")
		check(player.kit_surfaces.trim.get_shader_parameter("tint")==Color("bcff49"),"kit trim")

func check_muscles(player):
	var shape:Skeleton3D=player.shape
	var ids:Dictionary=player.bones
	player.reset_motion()
	player.serving=false
	var contact:=Vector3(.47,2.68,-.51)
	var point:Vector3=player.to_global(contact)
	var outgoing:=F.direction(point,F.SMASH,player.side,0.,0.,true)
	var loaded:=0.
	var folded:=0.
	var calf:=0.
	var knee_peak:=0.
	var knee_time:=0.
	var calf_time:=0.
	var push:Replay.Pose
	var impact:Replay.Pose
	var saved_calf:Transform3D
	var saved_drape:Vector4
	var bend_peak:=0.
	var arm_peak:=0.
	var last:Dictionary={}
	for j in range(-166,110):
		var t:=j/240.
		player.jump_pose(.29,t)
		if j<0: player.prepare(point,1,-t,F.SMASH,.82,true,outgoing)
		if j==0: player.strike(point,1,F.SMASH,.82,outgoing)
		player.pose(1./240)
		var cloth:Vector4=player.shape.drape
		check(cloth.is_finite() and cloth==cloth.clamp(Vector4.ZERO,Vector4.ONE),"cloth tension bounds")
		check(player.shape.clothing.get_instance_shader_parameter(&"drape")==cloth,"cloth on posed mesh")
		if j>60: bend_peak=maxf(bend_peak,cloth.w)
		arm_peak=maxf(arm_peak,cloth.y-cloth.x)
		for side in ["L","R"]:
			for group in Player.Shape.MUSCLES:
				var id:int=ids[group+side]
				var p:=shape.get_bone_pose(id)
				check(p.is_finite() and absf(p.origin.z)<=.0061 and is_equal_approx(p.basis.determinant(),1.),"muscle volume "+group)
				if group in ["Forearm","Gastroc"]:
					check(p.basis.z.length()<1.057,"excessive muscle depth "+group)
				check(absf(p.origin.z-last.get(id,p.origin.z))<.003,"abrupt contraction "+group)
				last[id]=p.origin.z
		if j< -60: folded=maxf(folded,last[ids.UpperMuscleR])
		if player.launch_time<0.:
			if last[ids.QuadR]>knee_peak:
				knee_peak=last[ids.QuadR]
				knee_time=player.launch_time
			if -last[ids.GastrocR]>calf:
				calf=-last[ids.GastrocR]
				calf_time=player.launch_time
				push=Replay.Pose.new(player)
				saved_calf=shape.get_bone_global_pose(ids.GastrocR)
				saved_drape=cloth
		if j==0:
			impact=Replay.Pose.new(player)
			check(folded>.004 and last[ids.UpperMuscleR]<-.001,"elbow flexion to extension")
			check(last[ids.TricepsR]<-.003 and last[ids.ForearmR]>.0005 and last[ids.ForearmR]<.001,"racket arm extension and soft grip")
			check(last[ids.ForearmR]>last[ids.ForearmL],"grip load on free arm")
			check(last[ids.QuadR]<0. and last[ids.HamstringR]<0.,"airborne knee fold")
			check(shape.get_bone_pose_scale(ids.DeltoidR).x>shape.get_bone_pose_scale(ids.ArmR).x,"shoulder cap")
		if j>60: loaded=maxf(loaded,last[ids.QuadR])
	check(loaded>.003 and knee_peak>.004 and calf>.0018 and calf<.0022,"landing and soft push-off")
	check(arm_peak>.65 and bend_peak>.5 and saved_drape.w<.1,"independent sleeve pull and shorts compression")
	check(knee_time<calf_time-.025 and calf_time>-.03,"knee drive before toe-off")
	var planted:=shape.get_bone_pose_position(ids.QuadR).z
	player.position.y+=.4
	player.shape.follow()
	check(shape.get_bone_pose_position(ids.QuadR).z<planted*.5,"airborne leg still bearing weight")
	if push!=null:
		push.apply(player,impact,.5)
		check(player.shape.activation.is_equal_approx(push.activation.lerp(impact.activation,.5)),"replay effort interpolation")
		push.apply(player,impact,0.)
		check(shape.get_bone_global_pose(ids.GastrocR).is_equal_approx(saved_calf),"rewind to push-off")
		check(player.shape.drape.is_equal_approx(saved_drape),"cloth after rewind")

func run_test():
	for tex in [Player.SkinDetail,Player.JerseyDetail]:
		var image:Image=tex.get_image()
		check(image.has_mipmaps() and image.get_format()==Image.FORMAT_RGBA8,"filtered linear detail map")
	for team in [1,-1]:
		var player=Player.new(team)
		root.add_child(player)
		check_model(player)
		var rig:Skeleton3D=player.rig
		check(rig.get_bone_count()==52 and player.shape.motion_ids.size()==40,"motion and deform bone counts")
		for side in ["L","R"]:
			for joint in ["Elbow","Knee","ForeTwist","UpperTwist","Deltoid","Pronator","Toe","Scapula","Seat"]:
				check(rig.find_bone(joint+side)>=0,"missing deform bone "+joint+side)
		for service in [false,true]:
			player.reset_motion()
			player.serving=service
			player.pose(STEP)
			check_guard(player,"service" if service else "ready")
		for h in [1,-1]:
			for shot in F.DATA.size():
				if shot>=F.SERVE and h<0: continue
				var height:float=[2.42,2.19,1.37,2.38,.89,1.02,.91,2.13,1.23,2.36,2.42,1.62,.89,1.09,1.09][shot]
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
				var last_hand:=Quaternion.IDENTITY
				var loaded_roll:=0.
				for j in range(-65,70):
					if j<0: player.prepare(world,h,-STEP*j,shot,.78,true,outgoing)
					if j==0: player.strike(world,h,shot,.78,outgoing)
					player.pose(STEP)
					if j in [-35,0,30]: check_skin(player)
					if h==1 and shot in [F.CLEAR,F.FLAT_CLEAR,F.SMASH]: check_overhead_turn(player,j)
					var socket:=rig.get_bone_global_pose(rig.find_bone("Grip"))
					var id:int=player.bones["HandR"]
					var hand:Basis=rig.get_bone_global_pose(id).basis*player.rest[id].transposed()
					var fore:Vector3=(player.grip_position-player.elbow_position).normalized()
					check_grip(player,socket.basis)
					check(-hand.y.dot(fore)>.999 and absf(fore.dot(socket.basis.z))<.001,"bent wrist")
					var rotation:=hand.get_rotation_quaternion()
					if j> -65: check(rotation.angle_to(last_hand)<deg_to_rad(34.),"grip flipped team %d hand %d kind %d frame %d angle %.1f"%[team,h,shot,j,rad_to_deg(rotation.angle_to(last_hand))])
					last_hand=rotation
					var tip:=socket*Vector3(0,.535,0)
					check(tip.is_finite(),"invalid pose")
					check(absf(player.shoulder_position.distance_to(player.elbow_position)-.34)<.0002,"upper arm length")
					check(absf(player.elbow_position.distance_to(player.grip_position)-.345)<.0002,"forearm length")
					if j in [-6,0] and shot==F.SMASH:
						var twist:=rig.get_bone_global_pose(player.bones["ForeTwistR"])
						var wrist:=rig.get_bone_global_pose(player.bones["WristR"])
						check(twist.origin.distance_to(wrist.origin)<.0001,"forearm origin")
						check(twist.basis.y.dot(wrist.basis.y)>.999,"forearm axis")
						var roll:=twist.basis.x.signed_angle_to(wrist.basis.x,wrist.basis.y)
						if j==-6: loaded_roll=roll
						else: check(absf(angle_difference(loaded_roll,roll))>deg_to_rad(20.),"missing forearm roll")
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
		for shot in [F.CLEAR,F.FLAT_CLEAR,F.DROP,F.SMASH]:
			for around in [false,true]:
				check_roll(player,shot,around,false)
				if shot==F.SMASH: check_roll(player,shot,around,true)
		check_jump(player)
		check_muscles(player)
		player.free()
	print("Rig contacts checked: ",count,"  failed: ",errors)
	quit(mini(1,errors))
