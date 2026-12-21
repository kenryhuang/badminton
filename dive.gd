extends RefCounted
## A low rescue has a single committed contact. All positions except the
## launch mark and shuttle are in the near player's local court frame.
const W=preload("res://footwork.gd")
const Stroke=preload("res://stroke.gd")
const RECOVERY:=1.08
const REACH:=1.51
const RAMP:=.085
const SOLE:=[Vector3(0,-W.FLOOR,W.HEEL_BACK),Vector3(0,-W.FLOOR,-.16),Vector3(0,-.095,-.218)]
var origin:Vector3
var axis:Vector3
var target:Vector3
var travel:float
var opening:float
var impact:float
var age:=0.
var struck:=false
var slide:float
var brake_time:float

static func limit(height:float)->float:
	return 2.10*height

# Prefer any reachable grounded contact, including an earlier interception
# or a longer running route. Never dive backwards or through the net.
static func pick(g)->Array:
	var a=g.players[0]
	var now:float=g.ball.elapsed+g.delay
	var split:float=g.defense_opening(0)
	var rate:float=g.run_speed(0)
	var push:float=a.STEP_SPEED*rate/5.58*a.push_strength
	var best:=[]
	var cost:=INF
	for sample in g.candidates:
		var p:Vector3=sample[0]
		var eta:float=sample[2]-now
		if eta<=0. or sample[2]<maxf(g.earliest_hit,g.reaction+.05): continue
		var required:=maxf(0.,W.flat(p-a.reach_center()).length()-a.reach_radius)
		if required<=minf(a.step_limit(),maxf(0.,eta-split-W.DRIVE_LOSS)*push): return []
		if required>a.step_limit() and eta>=split+g.approach_time(a,required,rate)+W.DRIVE_LOSS: return []
		if p.y>.88 or p.y<.22 or sample[1].y>=0.: continue
		var delta:=W.flat(p-a.position)
		var gap:=delta.length()
		if delta.z>.12 or gap<1.95 or gap>limit(a.height_m): continue
		var flight:=eta-split
		if flight<.185 or flight>.44 or gap-REACH>(flight-RAMP*.5)*push*1.32: continue
		var score:=absf(p.y-.52)+.22*flight
		if score<cost:
			best=sample
			cost=score
	return best

func _init(a,point:Vector3,eta:float,split:float):
	origin=a.position
	target=point
	axis=W.flat(target-origin).normalized()
	travel=W.flat(target-origin).length()-REACH
	impact=eta
	opening=split
	var speed:=travel/(impact-opening-RAMP*.5)
	# Enter the slide at the same horizontal speed as the dive. A faster
	# approach needs stronger braking to stop within half a metre.
	brake_time=minf(.21,.98/speed)
	slide=speed*brake_time*.5
	a.adjustment=null
	a.recovery=a.Recovery.new()
	a.footwork=W.new()
	a.footwork.split_only=true
	a.footwork.begin_split(a,point)
	a.footwork.split_time=split
	a.footwork.drive_start=split
	a.approaching=true
	a.target=axis+Vector3.UP
	a.time_to=.55
	a.prep=0.
	a.run=0.

func advance(a,dt:float):
	var previous:=age
	age+=dt
	# Keep one exact impact pose even when a render tick spans multiple
	# shuttle samples. The outgoing shot must start at the strings.
	if previous<impact and age>=impact-.000001: age=impact
	if previous<opening:
		a.footwork.update(a,dt,target,origin,impact-age,0.)
		a.weight_offset=a.weight_offset.move_toward(Vector3.ZERO,dt*3.6)
	if age<opening: return
	if a.footwork.split_only and age>=opening+.64*(impact-opening):
		a.footwork=W.new()
		a.approaching=false
		a.stride=Vector3.ZERO
		a.weight_offset=Vector3.ZERO
		a.approach_velocity=Vector3.ZERO
	var t:=clampf(age-opening,0.,impact-opening)
	var ramp:=minf(t,RAMP)
	var forward:=travel*(t-ramp+.5*ramp*ramp/RAMP)/(impact-opening-RAMP*.5)
	var brake:=clampf((age-impact)/brake_time,0.,1.)
	a.position=origin+axis*(forward+slide*brake*(2.-brake))
	if age>=impact+RECOVERY:
		a.dive=null

static func shoe_height(rotation:Basis)->float:
	var height:=0.
	for point:Vector3 in SOLE:
		height=maxf(height,-(rotation*point).y)
	return height

func can_hit(point:Vector3)->bool:
	return not struck and absf(age-impact)<=.012 and point.distance_to(target)<.055

# The racket leads. The free palm catches the body, then one knee folds
# under the hips before the player pushes back into the ready stance.
func apply(a):
	if age<=opening: return
	var t:=age-impact
	var u:=clampf((age-opening)/(impact-opening),0.,1.)
	var fall:=smoothstep(-.04,.19,t)
	var brace:=smoothstep(.28,.62,t)
	var stand:=smoothstep(.59,RECOVERY,t)
	var blend:=smoothstep(0.,.64,u)*(1.-smoothstep(.73,RECOVERY,t))
	var rig:Skeleton3D=a.rig
	var baseline:Array[Quaternion]=[]
	var rest_hip:=rig.get_bone_pose_position(a.bones["Hip"])
	if blend<1.:
		for i in rig.get_bone_count(): baseline.append(rig.get_bone_pose_rotation(i))
	var turn:=Basis(Vector3.UP,W.yaw(axis))
	var side:=turn.x
	var extend:=smoothstep(.08,1.,u)
	var pitch:=lerpf(.48,1.22,extend)+.32*fall-.70*brace-.66*stand
	var height:=.71-.34*u*u-.23*fall+.30*brace+.43*stand
	var hip:=Vector3.UP*height
	var trunk:=turn*Basis(Vector3.RIGHT,-pitch)
	var waist:=turn*Basis(Vector3.RIGHT,-pitch*.68)
	var shoulders:=hip+trunk.y*.424
	rig.set_bone_pose_position(a.bones["Hip"],hip)
	a.orient("Hip",waist)
	for bone in ["Spine","Lumbar","Chest","Thorax","CollarR","CollarL","ScapulaR","ScapulaL"]:
		a.orient(bone,trunk)
	a.orient("Neck",turn*Basis(Vector3.RIGHT,-pitch*.69))
	a.orient("Head",turn*Basis(Vector3.RIGHT,-pitch*.42))
	for s:int in [-1,1]:
		var suffix:="R" if s==1 else "L"
		var tuck:=smoothstep(.27 if s==1 else .43,.68 if s==1 else .86,t)
		var top:=hip+side*.109*s
		var trail:=lerpf(.42,.79,extend)-(.98 if s==1 else .54)*tuck
		var ankle:=side*(.21*s)-axis*lerpf(trail,0.,stand)
		# The toe drops under the shin as the body goes horizontal.
		# Keep enough room for the full shoe through the push and tuck.
		var lift:=(.12 if s==1 else .08)*sin(PI*u)
		ankle.y=W.FLOOR+.11*extend*(1.-tuck)+lift
		var pole:=axis+side*s*(.25+.9*brace)
		var knee:Vector3
		var toe_down:=0.
		# Solve the shin and the height of the rotating sole together.
		for i in 5:
			ankle=top+(ankle-top).limit_length(.837)
			knee=a.joint(top,ankle,pole,.42,.42)
			var calf_angle:=atan2((knee-ankle).dot(axis),knee.y-ankle.y)
			# A relaxed ankle is perpendicular to the shin. Flex it to
			# bring the sole down only when the knee comes underneath.
			toe_down=clampf(calf_angle-deg_to_rad(24.)*tuck,0.,PI*.5)
			var support:=shoe_height(Basis(Vector3.RIGHT,-toe_down))+lift
			if absf(ankle.y-support)<.0001 or i==4: break
			ankle.y=support
		var thigh:Basis=a.down_axis(knee-top)*turn
		var shin:Basis=a.down_axis(ankle-knee)*turn
		a.orient("Thigh"+suffix,thigh)
		a.orient("Knee"+suffix,a.bend_frame(thigh,shin))
		a.orient("Calf"+suffix,shin)
		var shoe:=turn*Basis(Vector3.RIGHT,-toe_down)
		a.orient("Shoe"+suffix,shoe)
		a.orient("Toe"+suffix,shoe)
	var left:=shoulders-side*.231
	var palm:=side*(-.42)+axis*(.57-.29*brace)
	palm.y=lerpf(.54,.085,smoothstep(-.12,.09,t))+.42*stand
	var elbow:Vector3=a.joint(left,palm,-side-axis*.35,Stroke.UPPER,Stroke.FOREARM)
	a.skin_arm("L",a.down_axis(elbow-left),a.down_axis(palm-elbow))
	var right:=shoulders+side*.231
	var point:=target-origin-axis*travel
	var reach:=smoothstep(.04,.88,u)
	var tip:=Vector3(0,1.02,0)+axis*.94+side*.30
	tip=tip.lerp(point,reach)
	tip+=Vector3.UP*.10*sin(PI*clampf(t/.16,0.,1.))
	tip=tip.lerp(axis*1.36+side*.52+Vector3.UP*.15,smoothstep(.05,.28,t))
	tip=tip.lerp(axis*.74+side*.60+Vector3.UP*.65,brace)
	var line:=(tip-right).limit_length(Stroke.ARM+Stroke.LENGTH-.003)
	var key:=Stroke.impact(line,1,Stroke.TOUCH)
	# The ordinary underhand elbow hangs below the wrist. Roll that
	# triangle out to the side as the chest comes down onto the court.
	var ray:=line.normalized()
	var pole:=key.upper.slide(ray)
	var outside:=(side+Vector3.UP*.12).slide(ray)
	var roll:=pole.signed_angle_to(outside,ray)
	key.upper=key.upper.rotated(ray,roll)
	key.fore=key.fore.rotated(ray,roll)
	key.shaft=key.shaft.rotated(ray,roll)
	Stroke.align_contact(key,Vector3.UP)
	var back:=key.hand_back()
	a.skin_arm("R",a.down_axis(key.upper),Basis(back,-key.fore,back.cross(-key.fore)))
	var racket_basis:=Basis(key.shaft.cross(back),key.shaft,back)
	a.orient("Grip",racket_basis*a.rest[a.bones["Grip"]].transposed())
	if blend<1.:
		rig.set_bone_pose_position(a.bones["Hip"],rest_hip.lerp(hip,blend))
		for i in baseline.size():
			rig.set_bone_pose_rotation(i,baseline[i].slerp(rig.get_bone_pose_rotation(i),blend))
		# Interpolating the hip and knee rotations can otherwise arc a
		# shoe below its support surface during toe-off or the last step.
		var lift:=0.
		for bone in ["ShoeL","ShoeR"]:
			var shoe_index:int=a.bones[bone]
			var pose:=rig.get_bone_global_pose(shoe_index)
			var rotation:Basis=pose.basis*a.rest[shoe_index].transposed()
			lift=maxf(lift,shoe_height(rotation)-pose.origin.y)
		if lift>0.:
			var index:int=a.bones["Hip"]
			rig.set_bone_pose_position(index,rig.get_bone_pose_position(index)+Vector3.UP*lift)
	var grip:=rig.get_bone_global_pose(a.bones["Grip"])
	a.grip_socket.transform=grip
	a.grip_position=grip.origin
	a.sweet_spot=grip*Vector3(0,Stroke.LENGTH,0)
	a.shoulder_position=rig.get_bone_global_pose(a.bones["ArmR"]).origin
	a.elbow_position=rig.get_bone_global_pose(a.bones["WristR"]).origin
