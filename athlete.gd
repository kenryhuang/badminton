extends Node3D
const Stroke=preload("res://stroke.gd")
const F=preload("res://flight.gd")
# Horizontal racket coverage in metres. The feet translate the centre,
# never the radius. All offsets are local, with -Z pointing at the net.
const DEFAULT_REACH:=1.50
const TRANSFER_SPEED:=3.6
const MAX_TRANSFER:=.38
var reach_radius:=DEFAULT_REACH
const STEP_LIMIT:=1.80
const SWING_LEAD:=.19
const STEP_START:=.105
const STEP_SPEED:=6.2
var height_m:=1.80
var step_ratio:=1.0
# One right-foot plant, in the same space as move_to(). The new base
# survives the stroke. Only the leg pose blends back after contact.
var step_from:=Vector3.ZERO
var step_to:=Vector3.ZERO
var step_weight_start:=Vector3.ZERO
var step_time:=0.
var step_duration:=0.
var step_blend:=0.
var step_dir:=Vector3.ZERO
var step_feet:=[Vector3.ZERO,Vector3.ZERO]
var weight_offset:=Vector3.ZERO
var stride:=Vector3.ZERO
var side:int
var model:Node3D
var rig:Skeleton3D
var racket:Node3D
var grip_socket:=BoneAttachment3D.new()
var bones:Dictionary={}
var rest:Array[Basis]=[]
var absolute:Array[Basis]=[]
var gait:=0.0
var run:=0.0
var clock:=0.0
var hand:=1
var serving:=false
var prep:=0.0
var high:=false
var swing:=0.0
var approaching:=false
var time_to:=1.0
var target:=Vector3.ZERO
var kind:=F.CLEAR
var effort:=.5
var hit:=Vector3.ZERO
var struck_hand:=1
var struck_kind:=F.CLEAR
var struck_power:=.5
var planned_direction:=Vector3.ZERO
var struck_direction:=Vector3.ZERO
var strike_age:=10.0
var knee_bend:=0.0
var sweet_spot:=Vector3.ZERO
var grip_position:=Vector3.ZERO
var shoulder_position:=Vector3.ZERO
var elbow_position:=Vector3.ZERO
var current_style:=0
var readiness:=0.0
var path:Array[Vector3]=[]
var upper_frame:=Basis.IDENTITY
var fore_frame:=Basis.IDENTITY
var last_twist:=0.
var stroke_time:=-1.
var stroke_hand:=1
var pivot:=0.
var around_head:=false

func _init(team:int):
	side=team
	rotation.y=0.0 if team==1 else PI
	model=(preload("res://models/ace.glb") if team==1 else preload("res://models/rival.glb")).instantiate()
	add_child(model)
	rig=model.get_node("PlayerRig/Skeleton3D")
	for i in rig.get_bone_count():
		bones[rig.get_bone_name(i)]=i
		rest.append(rig.get_bone_global_rest(i).basis.orthonormalized())
		absolute.append(rest[i])
	rig.add_child(grip_socket)
	grip_socket.bone_name="Grip"
	racket=preload("res://models/racket.glb").instantiate()
	grip_socket.add_child(racket)

func step_limit()->float:
	return clampf(height_m*step_ratio,0.,STEP_LIMIT)

func step_seconds(length_m:float)->float:
	return STEP_START+length_m/STEP_SPEED

func step_budget(seconds:float)->float:
	return maxf(0.,seconds-SWING_LEAD-STEP_START)*STEP_SPEED

func start_step(goal:Vector3):
	step_from=position
	step_weight_start=weight_offset
	step_to=goal
	step_to.y=position.y
	var travel:=goal-reach_center()
	step_dir=global_basis.inverse()*travel.normalized()
	step_duration=step_seconds(travel.length())
	step_time=0.
	step_blend=0.

func advance_step(dt:float):
	if step_time==0.:
		for i in 2:
			var bone:String="ShoeR" if i==1 else "ShoeL"
			step_feet[i]=rig.get_bone_global_pose(bones[bone]).origin
	step_time=minf(step_duration,step_time+dt)
	var progress:=step_time/step_duration
	var transfer:=smoothstep(0.,1.,progress)
	run=0.
	stride=Vector3.ZERO
	position=step_from.lerp(step_to,transfer)
	weight_offset=step_weight_start*(1.-transfer)
	step_blend=smoothstep(0.,.25,progress)

func release_step(dt:float):
	if step_duration<=0.: return
	if strike_age<.055: return
	step_blend=move_toward(step_blend,0.,dt*4.7)
	if step_blend<=0.: step_duration=0.

func reset_motion():
	step_duration=0.
	step_blend=0.
	step_time=0.
	weight_offset=Vector3.ZERO
	stride=Vector3.ZERO
	knee_bend=0
	pivot=0.
	around_head=false
	position.y=0
	approaching=false
	strike_age=10.0
	time_to=1.0
	effort=.5
	kind=F.CLEAR
	hit=Vector3.ZERO
	planned_direction=Vector3.ZERO
	struck_direction=Vector3.ZERO
	prep=0
	run=0
	hand=1
	swing=0
	clock=0
	readiness=0.0
	path.clear()

func move_to(mark:Vector3,speed:float,dt:float):
	mark.y=position.y
	var next:=position.move_toward(mark,speed*dt)
	run=lerpf(run,clampf(position.distance_to(next)/maxf(dt*4,.0001),0,1),minf(dt*18,1))
	var step:=next-position
	gait+=step.length()*4.8
	var velocity:=global_basis.inverse()*step/maxf(dt,.0001)
	stride=velocity.limit_length(4.7)*(.022+.008*absf(cos(gait)))
	position=next

func reach_center()->Vector3:
	var c:=to_global(weight_offset)
	return Vector3(c.x,0,c.z)

func inside_radius(local_delta:Vector3)->bool:
	return Vector2(local_delta.x,local_delta.z).length()<=reach_radius+.0001

func covers(p:Vector3)->bool:
	return inside_radius(to_local(p)-weight_offset)

# Plan only a planted step. The arm IK correction must never feed back
# into the next frame's coverage or a distant target could pull us along.
func plant_offset(p:Vector3,landing:Vector3)->Vector3:
	var v:=to_local(p)
	v.y=0.
	# Check eligibility from the supporting stance, before this lunge.
	# A drive can be intercepted in front while its landing is behind us.
	# Testing the moving centre again would cancel the step midway.
	if not inside_radius(to_local(landing)-stride) and not inside_radius(v-stride):
		return stride
	var amount:=smoothstep(.84,1.53,v.length())
	return stride.lerp(v.normalized()*MAX_TRANSFER,amount)

func contact_offset(p:Vector3,landing:Vector3,eta:float)->Vector3:
	var transfer:=weight_offset.move_toward(plant_offset(p,landing),maxf(0.,eta)*TRANSFER_SPEED)
	return to_local(p)-transfer

func can_intercept(p:Vector3,landing:Vector3,eta:float)->bool:
	return inside_radius(contact_offset(p,landing,eta))

func step_balance(dt:float,committed:bool,p:Vector3,landing:Vector3,eta:float):
	var goal:=stride
	if committed and eta<.29:
		goal=goal.lerp(plant_offset(p,landing),1.-smoothstep(.065,.29,eta))
	elif strike_age<.065:
		return
	weight_offset=weight_offset.move_toward(goal,dt*(TRANSFER_SPEED if committed else 2.1))

func prepare(point:Vector3,h:int,until:float,shot:int,strength:float,committed:bool,outgoing:=Vector3.ZERO):
	planned_direction=global_basis.inverse()*outgoing.normalized()
	hand=h
	approaching=true
	target=to_local(point)
	kind=shot
	effort=strength
	high=target.y>1.80
	time_to=maxf(0,until) if committed else maxf(.2,until)
	prep=smoothstep(0,1,clampf((.59-time_to)/.35,0,1))
	if committed: prep=maxf(prep,.42+.25*effort)

func strike(point:Vector3,h:int,shot:int,strength:float,outgoing:=Vector3.ZERO):
	struck_direction=global_basis.inverse()*outgoing.normalized()
	strike_age=0
	hand=h
	struck_hand=h
	struck_kind=shot
	struck_power=strength
	hit=to_local(point)
	prep=0
	approaching=false
	serving=false

# Positional data in the bind pose never changes except for the root.
# Compose world rotations in hierarchy order, then convert to parent space.
func orient(bone:String,delta:Basis):
	var i:int=bones[bone]
	var parent:=rig.get_bone_parent(i)
	var world:=delta*rest[i]
	absolute[i]=world
	var local:=absolute[parent].transposed()*world if parent>=0 else world
	rig.set_bone_pose_rotation(i,local.orthonormalized().get_rotation_quaternion())

func down_axis(v:Vector3)->Basis:
	return Basis(Quaternion(Vector3.DOWN,v.normalized()))

func joint(a:Vector3,b:Vector3,bend:Vector3,upper:float,lower:float)->Vector3:
	var dir:=(b-a).normalized()
	var d:=clampf(a.distance_to(b),absf(upper-lower)+.0001,upper+lower-.0001)
	var along:=(upper*upper-lower*lower+d*d)/(2*d)
	var normal:=bend.slide(dir)
	if normal.length_squared()<.00001: normal=Vector3.BACK.slide(dir)
	return a+dir*along+normal.normalized()*sqrt(maxf(0,upper*upper-along*along))

func leg(s:int,top:Vector3,stance:float,jump:float,lead:float,twist:float,lunge:Vector3):
	var key:="R" if s>0 else "L"
	var step_weight:=run*(1-.75*stance)*(1.0-smoothstep(0,.15,position.y))
	var foot:=Vector3(s*(.222+.069*stance),.11+jump,.13*s)
	foot.z+=s*step_weight*cos(gait)*.305-s*lead*.32
	foot.y+=maxf(0,s*sin(gait))*.147*step_weight
	foot.y+=(jump+position.y)*(.36 if s>0 else .08)
	foot.x+=.105*twist*s
	# Plant the leading foot under a long reach, leaving the other as support.
	var lead_side:=signf(lunge.x) if absf(lunge.x)>.16 else signf(lunge.z*(.13-lead*.32))
	var leading:=s*lead_side>0
	foot+=lunge*(1.28 if leading else .42)
	# Turn on the left forefoot. Sweep the right foot around the outside,
	# plant it toward the rear corner, then reverse the step on recovery.
	var shoe_yaw:=-s*.21+twist*.36
	var bend:=Vector3(.35*s-.41*twist,0,-1)
	if pivot>0.:
		var arc:=sin(PI*pivot)
		var plant:=Vector3(-.44,.11+jump,.26) if s>0 else Vector3(.10,.11+jump,-.155)
		plant+=lunge*(1.06 if s>0 else .47)
		foot=foot.lerp(plant,pivot)
		if s>0: foot+=Vector3(-.10,.18,-.64)*arc
		else: foot+=Vector3(-.045,.046,.24)*arc
		var turning:=pivot*(2.62 if s>0 else 2.18)
		shoe_yaw=lerpf(-s*.21,2.62 if s>0 else 2.18,pivot)
		bend=Basis(Vector3.UP,turning)*Vector3(.26*s,0,-1)
	if step_blend>0.:
		var progress:=step_time/step_duration
		var travel:=global_basis.inverse()*(step_to-step_from)
		var moved:=global_basis.inverse()*(position-step_from)
		var original:Vector3=step_feet[1 if s>0 else 0]
		var landing:=travel+Vector3.UP*.11
		var target:=landing
		if s>0:
			# Racket foot passes the support foot and lands before the pelvis.
			var swing:=smoothstep(0.,.84,progress)
			target=original.lerp(landing,swing)-moved
			target.y+=sin(PI*swing)*.18
			target.z-=maxf(0.,-step_dir.x)*.34*sin(PI*swing)
		else:
			# Push off on the left. For a long stride let the trailing leg
			# follow, keeping its ankle inside the fixed two-bone span.
			var follow:=smoothstep(.24,.96,progress)
			var trail:=step_dir*clampf(travel.length()*.62,.36,.55)
			target=original.lerp(landing-trail,follow)-moved
			target.y+=sin(PI*follow)*.075
		var heading:=atan2(-step_dir.x,-step_dir.z)
		# Backpedalling does not require either knee to turn backwards.
		if step_dir.z>.5 and pivot<.1: heading=-1.3 if step_dir.x>=-.01 else 1.3
		var toe:=twist+clampf(wrapf(heading-twist,-PI,PI),-1.12,1.12)
		foot=foot.lerp(target,step_blend)
		shoe_yaw=lerp_angle(shoe_yaw,toe if s>0 else lerp_angle(twist,toe,.5)+.24,step_blend)
		bend=bend.lerp(Basis(Vector3.UP,shoe_yaw)*Vector3(.18*s,0,-1.),step_blend)
	# Feet come off the ground together when pushing off for a high shuttle.
	if top.distance_to(foot)>.839:
		foot=top+(foot-top).normalized()*.839
	var knee:=joint(top,foot,bend,.42,.42)
	orient("Thigh"+key,down_axis(knee-top))
	orient("Calf"+key,down_axis(foot-knee))
	orient("Shoe"+key,Basis(Vector3.UP,shoe_yaw)*Basis(Vector3.RIGHT,-minf(.52,1.35*(foot.y-.11))))

func free_arm(shoulder:Vector3,goal:Vector3):
	var grip:=shoulder+(goal-shoulder).limit_length(Stroke.ARM-.001)
	var elbow:=joint(shoulder,grip,Vector3(-.78,-.88,.56),Stroke.UPPER,Stroke.FOREARM)
	var forearm:=down_axis(grip-elbow)
	orient("ArmL",down_axis(elbow-shoulder))
	orient("WristL",forearm)
	orient("HandL",forearm)

# Parallel transport instead of rebuilding a rotation from DOWN to a
# nearly vertical UP each frame. This removes the half-turn singularity.
func transport(previous:Basis,direction:Vector3,spin:float)->Basis:
	var swing:=Basis(Quaternion(-previous.y,direction))
	return (Basis(direction,spin)*swing*previous).orthonormalized()

func pose(dt:float):
	clock+=dt
	# Preserve the exact contact pose for the physics step which hit the ball.
	var follow:=strike_age<.515 and not (approaching and time_to<.22)
	var t:float=strike_age if follow else (-time_to if approaching else -1.0)
	var h:=struck_hand if follow else hand
	stroke_time=t
	stroke_hand=h
	var point:=hit if follow else target
	var shot:=struck_kind if follow else (F.SERVE if serving else kind)
	var power:=struck_power if follow else effort
	var style:=Stroke.family(point,shot)
	current_style=style
	var overhead:=style==Stroke.OVERHEAD
	var high_back:=overhead and h<0
	around_head=overhead and h>0 and point.x<-.001 and (approaching or follow)
	var under:=style==Stroke.UNDER or style==Stroke.TOUCH
	var service:=style==Stroke.SERVICE
	readiness=move_toward(readiness,prep,dt*5.4)
	var weight:=1.0-smoothstep(.16,.46,t) if follow else readiness
	# Hip leads the shoulder. Settle the torso before the forearm release.
	var release:=.72*smoothstep(-.173,-.051,t)+.28*smoothstep(.02,.145,t)
	var drive:=smoothstep(-.17,-.052,t)*(1.0-smoothstep(.02,.225,t))
	var twist:=(-1.03 if h==1 else 0.) if overhead else (-.57 if h==1 else 1.12)
	if service: twist=-.46
	var final_yaw:=.77 if h==1 else (0. if high_back else .83)
	if under: final_yaw=.33 if h==1 else 1.16
	var yaw:=lerpf(twist,final_yaw,release)*weight
	var pelvis_yaw:=lerpf(twist*.52,final_yaw*.64,smoothstep(-.215,-.062,t))*weight
	var roll:=(-.115*weight+.43*drive) if overhead else -.07*weight
	var lean:=lerpf(-.15,.095-.31*release,weight) if overhead else -.16-.24*weight
	var rear:=smoothstep(.02,1.15,point.z)*drive if not service else 0.
	var stretch:=smoothstep(.82,1.5,Vector2(point.x,point.z).length())*drive if not service else 0.
	var reach_weight:=maxf(rear,stretch)
	if reach_weight>0:
		# Rotate the hitting shoulder toward a wide ball. Positive pitch
		# brings the chest back for a late overhead contact.
		var turn:=atan2(-point.z,point.x)
		yaw=lerp_angle(yaw,turn,reach_weight*.71)
		roll=lerpf(roll,-.31*point.x,stretch)
		lean=lerpf(lean,clampf(.53*point.z,-.74,.65),reach_weight)
	# A high backhand is played with the back to the net. Keep player
	# coordinates fixed so the contact, footwork and camera agree.
	var turn_in:=smoothstep(-.54,-.195,t) if high_back else 0.
	var turn_out:=smoothstep(.038,.375,t)
	var desired:=turn_in*(1.-turn_out)
	pivot=move_toward(pivot,desired,dt*7.5)
	if high_back and t>=-.052: pivot=desired
	if pivot>0.:
		yaw=lerpf(yaw,3.03-.23*drive,pivot)
		pelvis_yaw=lerpf(pelvis_yaw,2.62,pivot)
		lean=lerpf(lean,-.095+.25*drive,pivot)
		roll=lerpf(roll,.12*drive,pivot)
	if around_head:
		var across:=smoothstep(.0,.72,-point.x)*drive
		yaw=lerp_angle(yaw,.20,across)
		roll=lerpf(roll,.81,across)
		lean=lerpf(lean,clampf(point.z*.38,-.47,.42),across)
	if service: lean=-.14
	var low:=clampf(1.1-point.y,0,.91)*drive if under else 0.0
	lean-=low*.43*(1.-rear)
	var jump:=maxf(0,point.y-2.24)*drive if overhead and side<0 else 0.0
	var hip:=Vector3(.064*h*weight,.808+.013*sin(3.9*clock)+.036*run*absf(cos(gait)),0)
	hip.y+=jump-knee_bend+.099*drive-.078*weight-.285*low
	hip.z+=weight*(.072-.134*release)
	hip.x+=drive*clampf(point.x*.21,-.23,.23)
	if overhead: hip.y+=.014*drive
	if overhead and not service: hip.z+=.035*drive
	if under and not service: hip.z+=.048*drive*(1.-stretch)
	# The support foot stays behind as the pelvis travels toward the
	# planted foot. Use the same transfer as the horizontal reach test.
	var lunge:=weight_offset
	hip+=weight_offset
	hip.y-=.075*stretch
	if pivot>0.:
		hip.z=lerpf(hip.z,.052,pivot)
		hip.x-=.055*pivot
		hip.y-=.016*pivot
		hip.z+=weight_offset.z*pivot
	if around_head: hip.x-=.12*drive*smoothstep(.0,.86,-point.x)
	# For a planted lunge the step already accounts for the weight shift.
	# Fade the normal torso sway instead of translating the hips twice.
	var plant:=smoothstep(.05,.34,weight_offset.length())
	hip.x=lerpf(hip.x,weight_offset.x,plant)
	hip.z=lerpf(hip.z,weight_offset.z,plant)
	if step_blend>0.:
		hip.x=lerpf(hip.x,weight_offset.x,step_blend)
		hip.z=lerpf(hip.z,weight_offset.z,step_blend)
		hip.y-=step_blend*(.044+.065*sin(PI*step_time/step_duration))
	var waist:=Basis(Vector3.UP,pelvis_yaw)
	var spine:=Basis.from_euler(Vector3(lean*.57,lerpf(pelvis_yaw,yaw,.3),roll*.46))
	var chest:=Basis.from_euler(Vector3(lean,yaw,roll))
	var chest_base:=hip+spine.y*.20
	var shoulders:=chest_base+chest.y*.224
	var collar:=chest*Basis(Vector3.BACK,.20*drive if overhead else .015)
	var right:=shoulders+collar.x*.231
	if drive>.01:
		# Shift weight into a lunge instead of stretching the arm.
		var extra:=(point-right)
		var shift:=extra.normalized()*clampf(extra.length()-1.208,0,.23+.65*reach_weight)*drive
		lunge+=Vector3(shift.x,0,shift.z)*reach_weight
		hip+=shift
		shoulders+=shift
		right+=shift
	rig.set_bone_pose_position(bones["Hip"],hip)
	orient("Hip",waist)
	orient("Spine",spine)
	orient("Chest",chest)
	orient("CollarR",collar)
	orient("CollarL",chest)
	var gaze:=Basis.from_euler(Vector3(.37*weight if overhead else -.16*weight,-h*.29*weight,roll*.12))
	if reach_weight>0:
		var toward:=point-shoulders
		var look_pitch:=clampf(atan2(toward.y,Vector2(toward.x,toward.z).length()),-.65,.85)
		var look_yaw:=yaw+clampf(wrapf(atan2(-toward.x,-toward.z)-yaw,-PI,PI),-1.1,1.1)
		gaze=gaze.slerp(Basis.from_euler(Vector3(look_pitch,look_yaw,roll*.24)),reach_weight)
	if pivot>0.:
		# Track over the racket shoulder, without twisting the neck through 180°.
		gaze=Basis.from_euler(Vector3(.65*pivot,lerpf(.29*weight,2.23,pivot),roll*.14))
	orient("Neck",chest.slerp(gaze,.52))
	orient("Head",gaze)
	var lead:=weight*(.98 if h<0 or under else lerpf(-.49,1.0,release))
	if high_back: lead=0.
	for s in [-1,1]: leg(s,hip+waist.x*s*.109,weight,jump,lead,pelvis_yaw,lunge)
	# The free arm points on the forehand and pulls in during rotation.
	var left:=shoulders-chest.x*.231
	var balance:=Vector3(-.39,.99,-.43+cos(gait)*run*.18)
	var guide:=Vector3(-.21,1.77,-.52) if overhead and h==1 else Vector3(-.53,1.05,.22)
	if h<0: guide=Vector3(.33,1.09,.31)
	if service: guide=Vector3(.206,1.09,-.575)
	var retract:=Vector3(-.38,1.03,-.21) if h>0 else Vector3(.52,1.14,.18)
	balance=balance.lerp(guide.lerp(retract,release),weight if not service else maxf(weight,1.0-release))
	if pivot>0.: balance=balance.lerp(left+chest*Vector3(-.30,-.34,-.24),pivot)
	free_arm(left,balance)
	var load_weight:=weight if t<0 else 0.0
	var frame:=Stroke.guard_frame(style,h,load_weight)
	if high_back:
		frame=Basis(Vector3.UP,2.94*pivot)*Basis(Vector3.RIGHT,.26*pivot)
	var wrist_roll:=lerpf(-.52 if service and t<0 else -.33,.64 if h<0 else -.55,load_weight)
	var ready:=Stroke.guard(frame,service and t<0,wrist_roll)
	var key:=ready
	if t>-.19 and t<.49:
		var outgoing:=struck_direction if follow else planned_direction
		var impact:=Stroke.impact(point-right,h,style,outgoing)
		key=Stroke.sample(style,h,t,ready,impact,power,shot)
	shoulder_position=right
	elbow_position=right+key.upper*Stroke.UPPER
	grip_position=elbow_position+key.fore*Stroke.FOREARM
	if t<=-.19:
		upper_frame=down_axis(key.upper)
		fore_frame=Basis(key.fore,key.twist)*down_axis(key.fore)
	else:
		upper_frame=transport(upper_frame,key.upper,0.)
		fore_frame=transport(fore_frame,key.fore,key.twist-last_twist)
		if t>.25:
			var reset:=smoothstep(.25,.49,t)
			upper_frame=upper_frame.slerp(down_axis(key.upper),reset)
			fore_frame=fore_frame.slerp(Basis(key.fore,key.twist)*down_axis(key.fore),reset)
	last_twist=key.twist
	orient("ArmR",upper_frame)
	orient("WristR",fore_frame)
	orient("HandR",fore_frame)
	var axis:=key.shaft
	var normal:=key.normal
	var racket_basis:=Basis(axis.cross(normal).normalized(),axis,normal)
	orient("Grip",racket_basis*rest[bones["Grip"]].transposed())
	# The attachment otherwise retains the imported rest pose until the
	# skeleton's deferred update. Sync immediately on startup and reset.
	if dt==0.0:
		grip_socket.transform=rig.get_bone_global_pose(bones["Grip"])
	sweet_spot=grip_position+axis*Stroke.LENGTH
	swing=weight
	if t>=-.12 and t<=.145:
		path.push_front(to_global(sweet_spot))
		if path.size()>9: path.pop_back()
	elif not path.is_empty(): path.pop_back()
	strike_age+=dt


func uniform(base:String,trim:String):
	# Preserve the original Blender surfaces for practice and subsequent selections.
	for part in model.find_children("*","MeshInstance3D",true,false):
		for i in part.mesh.get_surface_count():
			var mat=part.mesh.surface_get_material(i)
			if mat==null or not mat.resource_name in ["0988FC","50F5FF","0948B8","FF483D","FFCC56","B22246"]: continue
			var kit=mat.duplicate()
			kit.albedo_color=Color(trim) if mat.resource_name in ["50F5FF","FFCC56"] else Color(base)
			if mat.resource_name in ["0948B8","B22246"]: kit.albedo_color=Color(base).darkened(.46)
			part.set_surface_override_material(i,kit)
