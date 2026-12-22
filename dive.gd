extends RefCounted
## A low rescue has a single committed contact. All positions except the
## launch mark and shuttle are in the near player's local court frame.
const W=preload("res://footwork.gd")
const Stroke=preload("res://stroke.gd")
const RECOVERY:=1.08
const REACH:=1.51
const RAMP:=.085
const MIN_FLIGHT:=.185
const MAX_FLIGHT:=.44
const CONTACT_RADIUS:=.055
const PUSH_GAIN:=1.32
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
var support:String
var entry:=Vector3.ZERO
var launch:=Vector3.ZERO
var entry_pose:Array[Quaternion]=[]
var entry_hip:Vector3
var plants:Dictionary={}
var entry_flex:Dictionary={}

static func limit(height:float)->float:
	return 2.10*height

static func push_speed(a,rate:float)->float:
	return a.STEP_SPEED*rate/5.58*a.push_strength

# Integrating the push ramp gives half a ramp at each endpoint speed.
static func launch_velocity(motion:Vector3,duration:float,initial:Vector3)->Vector3:
	return (motion-initial*(RAMP*.5))/(duration-RAMP*.5)

# Only a grounded foot under the moving centre of mass can push off.
static func support_foot(a,attempt:=false)->String:
	var w=a.footwork
	if not w.active or w.struck or w.china_jump or w.split_only or w.age<=w.drive_start: return ""
	if w.step_velocity.length()<1. or w.lunge>(.60 if attempt else .5): return ""
	if w.distance<.15 and not (attempt and w.defense): return ""
	var axis:Vector3=w.step_velocity.normalized()
	var hip:Vector3=a.rig.get_bone_global_pose(a.bones.Hip).origin
	var load:=W.flat(hip).lerp(a.weight_offset,.4)
	# In a committed rescue the hip can finish crossing the grounded
	# shoe during toe-off. Never use an airborne leg to make up time.
	var lead:=clampf(w.step_velocity.length()*.02,.035,.11) if attempt else .035
	var trail:=.60 if attempt else .36
	var best:=""
	var score:=INF
	for side in ["L","R"]:
		var index:int=a.bones["Shoe"+side]
		var shoe:Transform3D=a.rig.get_bone_global_pose(index)
		var ankle:=shoe.origin
		var clearance:=ankle.y-W.FLOOR
		# The heel rises during a lateral push, but the forefoot is still
		# loaded. Check the actual sole before ruling out that support.
		if attempt and w.defense:
			var rotation:Basis=shoe.basis*a.rest[index].transposed()
			clearance=minf((ankle+rotation*SOLE[1]).y,(ankle+rotation*SOLE[2]).y)
		if clearance>.008: continue
		var offset:=load-W.flat(ankle)
		# A late push may finish on the trailing foot while it is planted.
		var forward:=offset.dot(axis)
		if forward < -lead or forward>trail or offset.slide(axis).length()>.36: continue
		var cost:=offset.distance_to(axis*.12)+4.*absf(clearance)
		if cost<score:
			score=cost
			best=side
	return best

# Limit the push, not the incoming shuttle. The first half-ramp still
# carries the runner's velocity, including its component across the dive.
static func max_travel(axis:Vector3,duration:float,initial:Vector3,speed:float)->float:
	var drift:=initial*(RAMP*.5)
	var radius:=speed*(duration-RAMP*.5)
	return drift.dot(axis)+sqrt(maxf(0.,radius*radius-drift.slide(axis).length_squared()))

# Prefer any reachable grounded contact, including an earlier interception
# or a longer running route. E permits a miss, never an extra-long push.
static func pick(g,running:bool,split:float,attempt:bool)->Array:
	var a=g.players[0]
	var now:float=g.ball.elapsed+g.delay
	if g.candidates.is_empty(): return []
	var remaining:float=g.candidates[-1][2]-now
	if not attempt and remaining-split<MIN_FLIGHT: return []
	var rate:float=g.run_speed(0)
	var push:=push_speed(a,rate)
	var velocity:Vector3=a.footwork.step_velocity if running else Vector3.ZERO
	var pace:float=push if a.footwork.defense else minf(rate,a.footwork.travel_limit)
	var path:=W.flat(g.destination-a.position)
	var center:Vector3=a.reach_center()
	var best:=[]
	var cost:=INF
	var fallback:=[]
	var shortfall:=INF
	var wait_for_run:bool=not running and remaining+a.footwork.age>MAX_FLIGHT
	for sample in g.candidates:
		var p:Vector3=sample[0]
		var eta:float=sample[2]-now
		if eta<=0.: continue
		if not attempt and sample[2]<maxf(g.earliest_hit,g.reaction+.05): continue
		var required:=maxf(0.,W.flat(p-center).length()-a.reach_radius)
		if attempt and a.footwork.defense:
			# A one-step defense transfers its existing weight as the foot
			# lands. It cannot add a running stride beyond the plant.
			var w=a.footwork
			var u:float=w.defense_progress(eta)
			var stance:Vector3=w.origin+w.end_offset*u+w.start_weight*(1.-u)
			if W.flat(p-stance).length()<=a.reach_radius: return []
		elif running or attempt:
			# Include the last stride and weight transfer before ruling out
			# a ground pickup. A runner has already paid for the split.
			var run:=path.limit_length(maxf(0.,eta-split)*pace)
			if required<=run.length(): return []
			var stride:Vector3=a.stride_offset(velocity if running else path.normalized()*pace,run.length())
			var goal:Vector3=a.plant_offset(p-run,g.landing-run,stride)
			var transfer:Vector3=a.weight_offset.move_toward(goal,eta*a.TRANSFER_SPEED)
			if a.inside_radius(a.to_local(p-run)-transfer): return []
		else:
			if required<=minf(a.step_limit(),maxf(0.,eta-split-W.DRIVE_LOSS)*push): return []
			if required>a.step_limit() and eta>=split+g.approach_time(a,required,rate)+W.DRIVE_LOSS: return []
		if p.y>.88 or p.y<.22 or sample[1].y>=0.: continue
		var delta:=W.flat(p-a.position)
		var gap:=delta.length()
		if delta.z>.12 or gap<=REACH: continue
		var flight:=eta-split
		if flight>MAX_FLIGHT: continue
		var axis:=delta/gap
		if running and velocity.normalized().dot(axis)<(0. if attempt else .8): continue
		# When there is still time to run, wait for a real loaded foot
		# before committing to a short dive from outside the player's range.
		if attempt and not wait_for_run:
			var available:=maxf(MIN_FLIGHT,flight)
			var reach:=minf(limit(a.height_m),REACH+max_travel(axis,available,velocity,push*PUSH_GAIN))
			var miss:=maxf(0.,gap-reach)+maxf(0.,MIN_FLIGHT-flight)*push+absf(p.y-.52)*.1
			if miss<shortfall:
				shortfall=miss
				fallback=sample
		if gap<1.95 or gap>limit(a.height_m) or flight<MIN_FLIGHT: continue
		if launch_velocity(axis*(gap-REACH),flight,velocity).length()>push*PUSH_GAIN: continue
		var score:=absf(p.y-.52)+.22*flight
		if score<cost:
			best=sample
			cost=score
	if not best.is_empty(): return best
	# A player can still commit before the shuttle hits the floor, even
	# after it has dropped below the lowest playable contact.
	if attempt and fallback.is_empty() and remaining<MIN_FLIGHT and not g.ball.landed:
		var delta:=W.flat(g.ball.p-a.position)
		if g.ball.p.z>.32 and g.ball.p.y<.22 and delta.z<=.12 and delta.length()>REACH:
			return [g.ball.p,g.ball.v,now]
	return fallback

func _init(a,point:Vector3,eta:float,split:float,foot:String,max_speed:float):
	origin=a.position
	var delta:=W.flat(point-origin)
	axis=delta.normalized()
	impact=maxf(eta,split+MIN_FLIGHT)
	opening=split
	support=foot
	if not support.is_empty():
		entry=a.footwork.step_velocity
		entry_hip=a.rig.get_bone_pose_position(a.bones.Hip)
		for side in ["L","R"]:
			var index:int=a.bones["Shoe"+side]
			var shoe:Transform3D=a.rig.get_bone_global_pose(index)
			plants[side]=Transform3D(shoe.basis*a.rest[index].transposed(),shoe.origin)
			var knee:Vector3=a.rig.get_bone_global_pose(a.bones["Calf"+side]).origin
			entry_flex[side]=(knee-shoe.origin).angle_to(-plants[side].basis.z)
		for i in a.rig.get_bone_count(): entry_pose.append(a.rig.get_bone_pose_rotation(i))
	# The racket animation must aim at the physically reachable endpoint.
	var reach:=minf(delta.length(),limit(a.height_m))
	travel=minf(reach-REACH,max_travel(axis,impact-opening,entry,max_speed))
	target=origin+axis*(travel+REACH)
	target.y=maxf(.22,point.y)
	launch=launch_velocity(axis*travel,impact-opening,entry)
	var speed:=launch.length()
	# Enter the slide at the same horizontal speed as the dive. A faster
	# approach needs stronger braking to stop within half a metre.
	brake_time=minf(.21,.98/maxf(speed,.001))
	slide=speed*brake_time*.5
	a.adjustment=null
	a.recovery=a.Recovery.new()
	a.prep=0.
	a.run=0.
	if not support.is_empty():
		a.footwork=W.new()
		a.approaching=false
		a.stride=Vector3.ZERO
		a.approach_velocity=Vector3.ZERO
		a.weight_offset=Vector3.ZERO
		return
	if not a.footwork.active or a.footwork.age==0. or a.footwork.struck:
		a.footwork=W.new()
		a.footwork.split_only=true
		a.footwork.begin_split(a,point)
	else:
		# E arrived during the opening. Keep the original ankle marks and clock.
		a.footwork.defense=false
		a.footwork.split_only=true
	a.footwork.split_time=a.footwork.age+split
	a.footwork.drive_start=a.footwork.split_time
	a.approaching=true
	a.target=axis+Vector3.UP
	a.time_to=.55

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
	# Integrate from the actual approach velocity to the launch velocity,
	# accounting for both the lateral component and the exact contact.
	var forward:=launch*(t-ramp+.5*ramp*ramp/RAMP)
	forward+=entry*(ramp-.5*ramp*ramp/RAMP)
	var brake:=clampf((age-impact)/brake_time,0.,1.)
	a.position=origin+forward+launch.normalized()*(slide*brake*(2.-brake))
	# Collision runs before the normal end-of-tick pose pass. Solve this
	# frame's strings now, including the arm and racket extension limits.
	if age==impact: apply(a)
	if age>=impact+RECOVERY:
		a.dive=null

static func shoe_height(rotation:Basis)->float:
	var height:=0.
	for point:Vector3 in SOLE:
		height=maxf(height,-(rotation*point).y)
	return height

func can_hit(a,point:Vector3)->bool:
	if struck or age!=impact or point.y<.22 or point.y>.88: return false
	if W.flat(point-origin).length()>limit(a.height_m): return false
	return point.distance_to(a.to_global(a.sweet_spot))<CONTACT_RADIUS

# Roll over the planted forefoot as the pelvis moves past it. Keep the
# knee plane from the blended gait and release the toe into the flight.
func push_off(a,rig:Skeleton3D,side:String):
	var plant:Transform3D=plants[side]
	var ti:int=a.bones["Thigh"+side]
	var ci:int=a.bones["Calf"+side]
	var si:int=a.bones["Shoe"+side]
	var top:=rig.get_bone_global_pose(ti).origin
	var knee:=rig.get_bone_global_pose(ci).origin
	var ankle:=rig.get_bone_global_pose(si).origin
	var release:=smoothstep(.036 if side==support else 0.,minf(.135,impact*.46),age)
	var roll:=plant.basis*Basis(Vector3.RIGHT,-.51*smoothstep(0.,.066,age))
	var pivot:Vector3=plant*SOLE[1]+origin-a.position-roll*SOLE[1]
	var goal:=pivot.lerp(ankle,release)
	var shoe:Basis=roll.slerp(rig.get_bone_global_pose(si).basis*a.rest[si].transposed(),release)
	if side!=support and plant.origin.y>W.FLOOR+.008:
		# An airborne foot continues its swing instead of planting again.
		goal=ankle
		shoe=rig.get_bone_global_pose(si).basis*a.rest[si].transposed()
	var min_flex:=lerpf(minf(entry_flex[side],deg_to_rad(62.)),deg_to_rad(62.),smoothstep(0.,.042,age))
	var joint:Vector3
	for i in 4:
		goal.y=maxf(goal.y,shoe_height(shoe))
		goal=top+(goal-top).limit_length(.837)
		joint=a.joint(top,goal,knee-top,.42,.42)
		var shin_axis:=(joint-goal).normalized()
		var flex:=(-shoe.z).angle_to(shin_axis)
		if flex>=min_flex: break
		shoe=Basis(shin_axis.cross(-shoe.z).normalized(),min_flex-flex)*shoe
	var thigh:Basis=rig.get_bone_global_pose(ti).basis*a.rest[ti].transposed()
	var shin:Basis=rig.get_bone_global_pose(ci).basis*a.rest[ci].transposed()
	thigh=Basis(Quaternion((knee-top).normalized(),(joint-top).normalized()))*thigh
	shin=Basis(Quaternion((ankle-knee).normalized(),(goal-joint).normalized()))*shin
	a.absolute[a.bones.Hip]=rig.get_bone_global_pose(a.bones.Hip).basis
	a.orient("Thigh"+side,thigh)
	a.orient("Knee"+side,a.bend_frame(thigh,shin))
	a.orient("Calf"+side,shin)
	a.orient("Shoe"+side,shoe)
	a.orient("Toe"+side,shoe)

# The racket leads. The free palm catches the body, then one knee folds
# under the hips before the player pushes back into the ready stance.
func apply(a):
	if age<=opening: return
	var t:=age-impact
	var u:=clampf((age-opening)/(impact-opening),0.,1.)
	var fall:=smoothstep(-.04,.19,t)
	var brace:=smoothstep(.28,.62,t)
	var stand:=smoothstep(.59,RECOVERY,t)
	var blend:=smoothstep(0.,.64 if support.is_empty() else .5,u)*(1.-smoothstep(.73,RECOVERY,t))
	var rig:Skeleton3D=a.rig
	var baseline:Array[Quaternion]=[]
	var rest_hip:=rig.get_bone_pose_position(a.bones["Hip"])
	if not entry_pose.is_empty() and t<0.:
		baseline=entry_pose
		rest_hip=entry_hip
	elif blend<1.:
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
	# Near full extension the two arm segments can become collinear.
	# Keep the elbow on the same side as the racket face turns upward.
	a.skin_arm("R",a.down_axis(key.upper),Basis(back,-key.fore,back.cross(-key.fore)),outside)
	var racket_basis:=Basis(key.shaft.cross(back),key.shaft,back)
	a.orient("Grip",racket_basis*a.rest[a.bones["Grip"]].transposed())
	if blend<1.:
		rig.set_bone_pose_position(a.bones["Hip"],rest_hip.lerp(hip,blend))
		for i in baseline.size():
			rig.set_bone_pose_rotation(i,baseline[i].slerp(rig.get_bone_pose_rotation(i),blend))
		if not support.is_empty() and t<0.:
			push_off(a,rig,"L")
			push_off(a,rig,"R")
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
