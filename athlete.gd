extends Node3D
const Stroke=preload("res://stroke.gd")
const F=preload("res://flight.gd")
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
var arm_error:=0.0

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

func reset_motion():
	knee_bend=0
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
	gait+=position.distance_to(next)*4.8
	position=next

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

func leg(s:int,top:Vector3,stance:float,jump:float,lead:float,twist:float):
	var key:="R" if s>0 else "L"
	var step_weight:=run*(1-.75*stance)*(1.0-smoothstep(0,.15,position.y))
	var foot:=Vector3(s*(.222+.069*stance),.11+jump,.13*s)
	foot.z+=s*step_weight*cos(gait)*.305-s*lead*.32
	foot.y+=maxf(0,s*sin(gait))*.147*step_weight
	foot.y+=(jump+position.y)*(.36 if s>0 else .08)
	foot.x+=.105*twist*s
	# Feet come off the ground together when pushing off for a high shuttle.
	if top.distance_to(foot)>.839:
		foot=top+(foot-top).normalized()*.839
	var knee:=joint(top,foot,Vector3(.35*s-.41*twist,0,-1),.42,.42)
	orient("Thigh"+key,down_axis(knee-top))
	orient("Calf"+key,down_axis(foot-knee))
	orient("Shoe"+key,Basis(Vector3.UP,-s*.21+twist*.36)*Basis(Vector3.RIGHT,-minf(.52,1.35*(foot.y-.11))))

func arm(s:int,shoulder:Vector3,goal:Vector3,pole:Vector3,roll:float)->Vector3:
	var key:="R" if s>0 else "L"
	var grip:=shoulder+(goal-shoulder).limit_length(Stroke.ARM-.001)
	var elbow:=joint(shoulder,grip,pole,Stroke.UPPER,Stroke.FOREARM)
	var direction:=(grip-elbow).normalized()
	var forearm:=Basis(direction,roll)*down_axis(direction)
	orient("Arm"+key,down_axis(elbow-shoulder))
	orient("Wrist"+key,forearm)
	orient("Hand"+key,forearm)
	if s>0:
		shoulder_position=shoulder
		elbow_position=elbow
		arm_error=goal.distance_to(grip)
	return grip

func pose(dt:float):
	clock+=dt
	# Preserve the exact contact pose for the physics step which hit the ball.
	var follow:=strike_age<.515 and not (approaching and time_to<.22)
	var t:float=strike_age if follow else (-time_to if approaching else -1.0)
	var h:=struck_hand if follow else hand
	var point:=hit if follow else target
	var shot:=struck_kind if follow else (F.SERVE if serving else kind)
	var power:=struck_power if follow else effort
	var style:=Stroke.family(point,shot)
	current_style=style
	var overhead:=style==Stroke.OVERHEAD
	var under:=style==Stroke.UNDER or style==Stroke.TOUCH
	var service:=style==Stroke.SERVICE
	readiness=move_toward(readiness,prep,dt*5.4)
	var weight:=1.0-smoothstep(.16,.46,t) if follow else readiness
	var release:=smoothstep(-.146,.049,t)
	var drive:=smoothstep(-.17,-.014,t)*(1.0-smoothstep(.02,.225,t))
	var strength:=.77+.23*power
	var twist:=(-1.03 if h==1 else 1.83) if overhead else (-.57 if h==1 else 1.12)
	if service: twist=-.46
	var final_yaw:=.77 if h==1 else .83
	if under: final_yaw=.33 if h==1 else 1.16
	var yaw:=lerpf(twist,final_yaw,release)*weight
	var pelvis_yaw:=lerpf(twist*.52,final_yaw*.64,smoothstep(-.215,.012,t))*weight
	var roll:=(-.115*weight+.43*drive) if overhead else -.07*weight
	var lean:=lerpf(-.15,.095-.31*release,weight) if overhead else -.16-.24*weight
	if service: lean=-.14
	var low:=clampf(1.1-point.y,0,.91)*drive if under else 0.0
	lean-=low*.43
	var jump:=maxf(0,point.y-2.24)*drive if overhead and side<0 else 0.0
	var hip:=Vector3(.064*h*weight,.808+.013*sin(3.9*clock)+.036*run*absf(cos(gait)),0)
	hip.y+=jump-knee_bend+.099*drive-.078*weight-.285*low
	hip.z+=weight*(.072-.176*release)
	hip.x+=drive*clampf(point.x*.21,-.23,.23)
	if overhead: hip.y+=.049*drive
	if under: hip.z-=.098*drive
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
		var shift:=extra.normalized()*clampf(extra.length()-1.208,0,.23)*drive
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
	orient("Neck",chest.slerp(gaze,.52))
	orient("Head",gaze)
	var lead:=weight*(.98 if h<0 or under else lerpf(-.49,1.0,release))
	for s in [-1,1]: leg(s,hip+waist.x*s*.109,weight,jump,lead,pelvis_yaw)
	# The free arm points on the forehand and pulls in during rotation.
	var left:=shoulders-chest.x*.231
	var balance:=Vector3(-.39,.99,-.43+cos(gait)*run*.18)
	var guide:=Vector3(-.21,1.77,-.52) if overhead and h==1 else Vector3(-.53,1.05,.22)
	if h<0: guide=Vector3(.33,1.09,.31)
	if service: guide=Vector3(.206,1.09,-.575)
	var retract:=Vector3(-.38,1.03,-.21) if h>0 else Vector3(.52,1.14,.18)
	balance=balance.lerp(guide.lerp(retract,release),weight if not service else maxf(weight,1.0-release))
	arm(-1,left,balance,Vector3(-.78,-.88,.56),0)
	var impact:=Stroke.impact(right,point,h,style)
	# Turn the strings about the shaft during the strike. Leave both the
	# sweet spot and the shoulder-relative guard exactly where they are.
	var outgoing:=struck_direction if follow else planned_direction
	if t>-.19 and t<.26 and not outgoing.is_zero_approx():
		var shaft:Vector3=impact[1]
		var face:=(-outgoing).slide(shaft)
		var rest_face:=Vector3.BACK.slide(shaft)
		if face.length_squared()>.04 and rest_face.length_squared()>.04:
			if face.dot(rest_face)<0.: face=-face
			impact[2]=clampf(rest_face.signed_angle_to(face,shaft),-.78,.78)
	var load_weight:=weight if t<0 else 0.0
	var frame:=Stroke.guard_frame(style,h,load_weight)
	var wrist_roll:=lerpf(-.52 if service and t<0 else -.33,.64 if h<0 else -.55,load_weight)
	var ready:=Stroke.guard_pose(right,frame,service and t<0,wrist_roll)
	var pose_key:=Stroke.sample(style,h,t,ready,impact,power,shot)
	var axis:Vector3=pose_key[1].normalized()
	var pole:=Vector3(.78,-1,.48)
	if overhead:
		var cocked:=Vector3(1,.02,.25) if h>0 else Vector3(-.97,.46,-.42)
		pole=pole.lerp(cocked,weight*(1.0-smoothstep(-.04,.15,t)))
	elif h<0: pole=Vector3(.02,-1,-.28)
	# Use the same elbow plane as the shoulder-relative guard. Release
	# into the stroke-specific IK target as the player turns to hit.
	var guard:=1.0-smoothstep(-.19,-.11,t) if t<0 else smoothstep(.24,.49,t)
	pole=pole.lerp(frame*Stroke.GUARD_UPPER,guard)
	grip_position=arm(1,right,pose_key[0],pole,pose_key[2])
	var normal:=Vector3.BACK.slide(axis)
	if normal.length_squared()<.001: normal=Vector3.UP.slide(axis)
	normal=normal.normalized().rotated(axis,pose_key[2])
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
