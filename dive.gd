extends RefCounted
## A low rescue has a single committed contact. All positions except the
## launch mark and shuttle are in the near player's local court frame.
const W=preload("res://footwork.gd")
const Stroke=preload("res://stroke.gd")
const RECOVERY:=1.08
const GRAVITY:=9.81
# Values of the existing hip and trunk animation at contact.
const CONTACT_FALL:=smoothstep(-.04,.19,0.)
const CONTACT_HIP:=.71-.34-.23*CONTACT_FALL
const CONTACT_PITCH:=1.22+.32*CONTACT_FALL
const MIN_FLIGHT:=.185
const CONTACT_RADIUS:=.055
# Use Vector3 precision for the inclusive 22 cm and 88 cm boundaries.
const CONTACT_BAND:=Vector2(.22,.88)
const SOLE:=[Vector3(0,-W.FLOOR,W.HEEL_BACK),Vector3(0,-W.FLOOR,-.16),Vector3(0,-.095,-.218)]
var origin:Vector3
var axis:Vector3
var target:Vector3
var drive:Drive
var offset:Vector3
var extension:float
var push_time:float
var opening:float
var impact:float
var age:=0.
var struck:=false
var slide:float
var brake_time:float
var support:String
var entry:=Vector3.ZERO
var launch:=Vector3.ZERO
var pose_mix:=0.
var contact_roll:=0.
var entry_pose:Array[Quaternion]=[]
var entry_hip:Vector3
var plants:Dictionary={}
var entry_flex:Dictionary={}

# Freeze support, conditioning and proportions when the push starts. Planning
# and animation must use the same impulse, even after the stroke costs energy.
class Drive:
	var entry:=Vector3.ZERO
	var push_time:=.085
	var push:float
	var delta_speed:float
	var duration:float
	var torso:float
	var half_width:float
	var upper:float
	var fore:float
	var hip_scale:float
	var radius:float

	func _init(a,foot:String,rate:float):
		push=a.STEP_SPEED*rate/a.PRACTICE_SPEED*a.push_strength
		var shape=a.shape
		torso=.424*shape.trunk
		half_width=shape.SHOULDER*shape.shoulders
		upper=shape.UPPER*shape.arm_scale
		fore=shape.LOWER*shape.arm_scale+.055 # wrist to grip
		hip_scale=shape.leg_scale
		# Keep the elbow flexed and the shaft at an angle to the arm.
		var arm:=.97*(upper+fore)
		radius=sqrt(arm*arm+Stroke.LENGTH*Stroke.LENGTH+2.*arm*Stroke.LENGTH*cos(deg_to_rad(20.)))
		var load:=1.
		var loaded_hip:=.71
		if foot.is_empty():
			# A split step has already loaded both legs. Its impulse is
			# calibrated to the existing stationary smash defence.
			delta_speed=push*1.32
		else:
			entry=a.footwork.step_velocity
			push_time=.12
			var hip:Vector3=a.rig.get_bone_global_pose(a.bones.Hip).origin
			var ankle:Vector3=a.rig.get_bone_global_pose(a.bones["Shoe"+foot]).origin
			loaded_hip=hip.y
			var base:=W.flat(hip).lerp(a.weight_offset,.4)-W.flat(ankle)
			var across:=base.slide(entry.normalized()).length()
			var alignment:=1.-.35*smoothstep(.10,.36,across)
			var support:=1.-.25*smoothstep(.30,.60,base.dot(entry.normalized()))
			load=alignment*support
			var strength:float=a.base_push*(a.power_rating/84.)*(1.-.20*a.fatigue)
			# Calibrated against the running four-corner feed. At 72 kg
			# a fully loaded foot adds 4.25 m/s over the 120 ms push.
			var force:=2550.*strength*load
			delta_speed=force*push_time/a.weight_kg
		# Time until the hip reaches the low contact pose under gravity.
		# Vertical motion is a bound, not a replacement for the animation.
		var drop:=maxf(0.,hip_y(loaded_hip)-hip_y(CONTACT_HIP))
		var lift:=.38*load
		duration=push_time+(lift+sqrt(lift*lift+2.*GRAVITY*drop))/GRAVITY

	func hip_y(y:float)->float:
		return .11+(y-.11)*hip_scale

	func extension(y:float)->float:
		var dy:=y-hip_y(CONTACT_HIP)-cos(CONTACT_PITCH)*torso
		return sin(CONTACT_PITCH)*torso+sqrt(maxf(0.,radius*radius-half_width*half_width-dy*dy))

	# Rotate the forearm and shaft together about the elbow-to-shuttle
	# line. The bend, reach and sweet spot stay fixed for every grip.
	func touch(line:Vector3,outside:Vector3,roll:=0.)->Stroke.Chain:
		var d:=line.length()
		var axis:=line/d
		# At full reach keep the upper arm nearly on the reach axis.
		# The elbow then stays flexed on both sides of the wrist roll.
		var span:=fore+Stroke.LENGTH-.0012-.16*(radius-d)
		span=lerpf(span,d-upper+.00055,smoothstep(radius-.12,radius,d))
		span=clampf(span,maxf(absf(d-upper),absf(fore-Stroke.LENGTH))+.0001,minf(d+upper,fore+Stroke.LENGTH)-.0001)
		var c:=clampf((d*d+upper*upper-span*span)/(2.*d*upper),-1.,1.)
		var u:=axis*c+outside.slide(axis).normalized()*sqrt(maxf(0.,1.-c*c))
		var ray:=line-u*upper
		var along:=(span*span+fore*fore-Stroke.LENGTH*Stroke.LENGTH)/(2.*span)
		var bend:=ray.cross(Vector3.UP).normalized().rotated(ray.normalized(),roll)
		var f:=ray.normalized()*along+bend*sqrt(maxf(0.,fore*fore-along*along))
		return Stroke.Chain.new(u,f,ray-f,0.)

	# A late dive rolls off the planted toe earlier. Only integrate
	# the force while that foot is still in contact with the floor.
	func push_span(t:float)->float:
		return minf(push_time,.46*t)

	# Uniform acceleration until toe-off, then constant horizontal speed.
	# Steering spends part of the impulse cancelling sideways momentum.
	func displacement(goal:Vector3,t:float)->Vector3:
		var coast:=entry*t
		var span:=push_span(t)
		return coast+(goal-coast).limit_length(delta_speed*(span/push_time)*(t-.5*span))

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

# Prefer any reachable grounded contact, including an earlier interception
# or a longer running route. E permits a miss, never an extra-long push.
static func pick(g,running:bool,split:float,attempt:bool,drive:Drive)->Array:
	var a=g.players[0]
	var now:float=g.ball.elapsed+g.delay
	if g.candidates.is_empty(): return []
	var remaining:float=g.candidates[-1][2]-now
	if not attempt and remaining-split<MIN_FLIGHT: return []
	var rate:float=g.run_speed(0)
	var push:=drive.push
	var velocity:=drive.entry
	var pace:float=push if a.footwork.defense else minf(rate,a.footwork.travel_limit)
	var path:=W.flat(g.destination-a.position)
	var center:Vector3=a.reach_center()
	var best:=[]
	var cost:=INF
	var fallback:=[]
	var shortfall:=INF
	var wait_for_run:bool=not running and remaining-split>drive.duration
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
		if p.y>CONTACT_BAND.y or p.y<CONTACT_BAND.x or sample[1].y>=0.: continue
		var delta:=W.flat(p-a.position)
		var gap:=delta.length()
		var reach:=drive.extension(p.y)
		if delta.z>.12 or gap<=reach: continue
		var flight:=eta-split
		if flight>drive.duration: continue
		var axis:=delta/gap
		if running and velocity.normalized().dot(axis)<(0. if attempt else .8): continue
		var available:=maxf(MIN_FLIGHT,flight)
		var goal:=axis*(gap-reach)
		var error:=drive.displacement(goal,available).distance_to(goal)
		# A manual attempt may fall short, but it cannot buy more time.
		if attempt and not wait_for_run:
			var miss:=error+maxf(0.,MIN_FLIGHT-flight)*push+absf(p.y-.52)*.1
			if miss<shortfall:
				shortfall=miss
				fallback=sample
		if gap<1.95 or flight<MIN_FLIGHT or error>.0001: continue
		var score:=absf(p.y-.52)+.22*flight
		if score<cost:
			best=sample
			cost=score
	if not best.is_empty(): return best
	# A player can still commit before the shuttle hits the floor, even
	# after it has dropped below the lowest playable contact.
	if attempt and fallback.is_empty() and remaining<MIN_FLIGHT and not g.ball.landed:
		var delta:=W.flat(g.ball.p-a.position)
		if g.ball.p.z>.32 and g.ball.p.y<CONTACT_BAND.x and delta.z<=.12 and delta.length()>drive.extension(CONTACT_BAND.x):
			return [g.ball.p,g.ball.v,now]
	return fallback

func _init(a,point:Vector3,eta:float,split:float,foot:String,impulse:Drive):
	drive=impulse
	origin=a.position
	var delta:=W.flat(point-origin)
	axis=delta.normalized()
	impact=split+clampf(eta-split,MIN_FLIGHT,drive.duration)
	opening=split
	support=foot
	if not support.is_empty():
		entry=drive.entry
		entry_hip=a.rig.get_bone_pose_position(a.bones.Hip)
		for side in ["L","R"]:
			var index:int=a.bones["Shoe"+side]
			var shoe:Transform3D=a.rig.get_bone_global_pose(index)
			plants[side]=Transform3D(shoe.basis*a.rest[index].transposed(),shoe.origin)
			var knee:Vector3=a.rig.get_bone_global_pose(a.bones["Calf"+side]).origin
			entry_flex[side]=(knee-shoe.origin).angle_to(-plants[side].basis.z)
		for i in a.rig.get_bone_count(): entry_pose.append(a.rig.get_bone_pose_rotation(i))
	# The racket animation must aim at the physically reachable endpoint.
	var duration:=impact-opening
	extension=drive.extension(maxf(CONTACT_BAND.x,point.y))
	offset=drive.displacement(delta-axis*extension,duration)
	target=origin+offset+axis*extension
	target.y=maxf(CONTACT_BAND.x,point.y)
	push_time=drive.push_span(duration)
	launch=entry+(offset-entry*duration)/(duration-.5*push_time)
	var speed:=launch.length()
	# Braking starts after contact. Preserve the incoming speed, with a
	# bounded stopping time so the slide finishes before the hands brace.
	brake_time=clampf(speed/76.,.065,.145)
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

# Solve once at the planned contact, before the rally switches to the
# outgoing shuttle. Grip +Z is the back of the hand, so a forehand
# presents -Z and a backhand presents +Z to the oncoming cork.
func face_incoming(velocity:Vector3,hand:int):
	var turn:=Basis(Vector3.UP,W.yaw(axis))
	var trunk:=turn*Basis(Vector3.RIGHT,-CONTACT_PITCH)
	var shoulder:=Vector3.UP*drive.hip_y(CONTACT_HIP)+trunk.y*drive.torso+turn.x*drive.half_width
	var line:=(target-origin-offset-shoulder).limit_length(drive.radius)
	var key:=drive.touch(line,turn.x+Vector3.UP*.12)
	var ray:=(line-key.upper*drive.upper).normalized()
	var back:=(velocity.normalized()*hand).slide(ray)
	if back.length_squared()<.000001: back=Vector3.DOWN.slide(ray)*hand
	contact_roll=key.hand_back().signed_angle_to(back,ray)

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
	var ramp:=minf(t,push_time)
	# Integrate from the actual approach velocity to the launch velocity,
	# accounting for both the lateral component and the exact contact.
	var forward:=entry*t+(launch-entry)*(t-ramp+.5*ramp*ramp/push_time)
	var brake:=clampf((age-impact)/brake_time,0.,1.)
	a.position=origin+forward+launch.normalized()*(slide*brake*(2.-brake))
	# Collision runs before the normal end-of-tick pose pass. Solve this
	# frame's strings now, including the arm and racket extension limits.
	if age==impact: apply(a)
	if age>=impact+RECOVERY:
		a.rig.set_bone_pose_position(a.bones.HandR,a.rig.get_bone_rest(a.bones.HandR).origin)
		a.dive=null

static func shoe_height(rotation:Basis)->float:
	var height:=0.
	for point:Vector3 in SOLE:
		height=maxf(height,-(rotation*point).y)
	return height

func can_hit(a,point:Vector3)->bool:
	if struck or age!=impact or point.y<CONTACT_BAND.x or point.y>CONTACT_BAND.y: return false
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
	var release:=smoothstep(.036 if side==support else 0.,push_time,age)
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
	a.skin_leg(side,thigh,shin)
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
	pose_mix=blend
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
		a.skin_leg(suffix,thigh,shin)
		var shoe:=turn*Basis(Vector3.RIGHT,-toe_down)
		a.orient("Shoe"+suffix,shoe)
		a.orient("Toe"+suffix,shoe)
	var left:=shoulders-side*.231
	var palm:=side*(-.42)+axis*(.57-.29*brace)
	palm.y=lerpf(.54,.085,smoothstep(-.12,.09,t))+.42*stand
	var elbow:Vector3=a.joint(left,palm,-side-axis*.35,Stroke.UPPER,Stroke.FOREARM)
	a.skin_arm("L",a.down_axis(elbow-left),a.down_axis(palm-elbow))
	var right:=shoulders+side*.231
	var point:=target-origin-offset
	var reach:=smoothstep(.04,.88,u)
	var tip:=Vector3(0,1.02,0)+axis*.94+side*.30
	tip=tip.lerp(point,reach)
	tip+=Vector3.UP*.10*sin(PI*clampf(t/.16,0.,1.))
	tip=tip.lerp(axis*1.36+side*.52+Vector3.UP*.15,smoothstep(.05,.28,t))
	tip=tip.lerp(axis*.74+side*.60+Vector3.UP*.65,brace)
	var shoulder:=Vector3.UP*drive.hip_y(height)+trunk.y*drive.torso+side*drive.half_width
	var line:=(tip-shoulder).limit_length(drive.radius)
	var outside:=(side+Vector3.UP*.12).slide(line.normalized())
	# Blend into the facing grip with the reach. Hold it through impact,
	# then relax the wrist as the free hand takes the landing.
	var key:=drive.touch(line,outside,contact_roll*(1.-smoothstep(.055,.38,t)))
	var back:=key.hand_back()
	# Near full extension the two arm segments can become collinear.
	# Keep the elbow on the same side as the wrist rolls.
	a.skin_arm("R",a.down_axis(key.upper),Basis(back,-key.fore,back.cross(-key.fore)),outside)
	var racket_basis:=Basis(key.shaft.cross(back),key.shaft,back)
	a.orient("Grip",racket_basis*a.rest[a.bones["Grip"]].transposed())
	# The reference rig uses fixed limb lengths. Move its wrist anchor by
	# the difference to the solved grip. The visible arm follows that anchor.
	var correction:=shoulder-right+key.upper*(drive.upper-Stroke.UPPER)+key.fore*(drive.fore-Stroke.FOREARM)
	var hand:int=a.bones.HandR
	var local:Vector3=a.absolute[a.bones.WristR].transposed()*correction
	rig.set_bone_pose_position(hand,rig.get_bone_rest(hand).origin+local*blend)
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
