extends Node3D
const Footwork=preload("res://footwork.gd")
const Dive=preload("res://dive.gd")
var dive:Dive
var missed_reach:=false
var footwork:=Footwork.new()
var adjustment:Footwork.Adjustment
var adjustment_weight:=0.
const Recovery=preload("res://recovery.gd")
var recovery:=Recovery.new()
var foot_mix:=0.
const Stroke=preload("res://stroke.gd")
const F=preload("res://flight.gd")
# Horizontal racket coverage in metres. The feet translate the centre,
# never the radius. All offsets are local, with -Z pointing at the net.
const DEFAULT_REACH:=1.50
const INNER_RADIUS:=.46
const TRANSFER_SPEED:=3.6
const MAX_TRANSFER:=.38
var reach_radius:=DEFAULT_REACH
const STEP_LIMIT:=1.80
const SWING_LEAD:=.19
const PRACTICE_SPEED:=5.58
const STEP_SPEED:=6.2
var height_m:=1.80
var weight_kg:=72.
var wingspan_m:=1.84
var leg_m:=.95
var power_rating:=84.
var agility:=84.
var technique:=84.
var pace:=PRACTICE_SPEED
var fatigue:=0.
var cadence_limit:=6.
var base_push:=1.
var base_brake:=1.

# The split, braking and footfall limits use current rather than peak
# performance. Never rescale the mesh or move the racket socket.
func conditioning(loss:float):
	fatigue=loss
	var muscle:=power_rating*(1.-.20*loss)
	var quick:=agility*(1.-.32*loss)
	var inertia:=sqrt(72./weight_kg)
	push_strength=base_push*clampf((1.+.006*(muscle-84.))*inertia,.60,1.35)
	braking_strength=base_brake*clampf((1.+.004*(muscle-84.)+.005*(quick-84.))*inertia,.58,1.4)
	max_step_hz=cadence_limit*clampf((1.+.16*(pace-PRACTICE_SPEED))*(1.-.28*loss),.50,1.25)

func reaction_scale()->float:
	return clampf(1.+.009*(84.-agility*(1.-.32*fatigue)),.80,1.75)

func precision_step()->float:
	return clampf(1.+.021*(84.-technique*(1.-.25*fatigue)),.60,2.)

func stride_scale()->float:
	return .25*height_m/1.80+.75*leg_m/.95
var chasse_frequency:=1.
var crossover_length:=1.
var max_step_hz:=6.0
var push_strength:=1.
var braking_strength:=1.
var step_ratio:=1.0
var weight_offset:=Vector3.ZERO
var stride:=Vector3.ZERO
var approach_velocity:=Vector3.ZERO

# Estimate horizontal approach speed in the player's own court frame.
func track_speed(delta:Vector3,dt:float):
	if dt<=0.: return
	var sample:=Footwork.flat(global_basis.inverse()*delta)/dt
	approach_velocity=approach_velocity.lerp(sample,1.-exp(-dt/.092))

var side:int
var model:Node3D
var rig:Skeleton3D
const Shape=preload("res://athlete_shape.gd")
const Surface=preload("res://athlete_surface.gdshader")
const SkinDetail=preload("res://models/skin_detail.png")
const JerseyDetail=preload("res://models/jersey_detail.png")
var kit_surfaces:Dictionary[String,ShaderMaterial]={}
var print_surface:ShaderMaterial
var shape:Shape
var racket:Node3D
var grip_socket:=BoneAttachment3D.new()
var bones:Dictionary={}
var rest:Array[Basis]=[]
var absolute:Array[Basis]=[]
var gait:=0.0
var travel_axis:=Vector3.FORWARD
var run:=0.0
var clock:=0.0
var hand:=1
var serving:=false
var serve_draw:=0.
var short_step:=0.
var prep:=0.0
var windup_load:=0.
var high:=false
var swing:=0.0
var approaching:=false
var time_to:=1.0
var pickup_age:=0.
var pickup_follow:=false
var smash_lead:=SWING_LEAD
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
var forehand_contact:Stroke.Chain
var china_carry:Stroke.Chain
var china_carry_time:=0.
var china_carry_yaw:=0.
var elbow_hold:=0.
var prepared_drive:=false
var net_reach_time:=0.
var reaching_net:=false
var struck_drive:=false
var landing_span:=0.
var split_stance:=0.
var knee_bend:=0.0
var sweet_spot:=Vector3.ZERO
var grip_position:=Vector3.ZERO
var shoulder_position:=Vector3.ZERO
var elbow_position:=Vector3.ZERO
var current_style:=0
var readiness:=0.0
var path:Array[Vector3]=[]
var last_twist:=0.
var stroke_time:=-1.
var stroke_hand:=1
var overhead_plant:=0.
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
	shape=Shape.new(rig,bones)
	setup_materials()
	fit_model()
	rig.add_child(grip_socket)
	grip_socket.bone_name="Grip"
	racket=preload("res://models/racket.glb").instantiate()
	grip_socket.add_child(racket)

func fit_model():
	shape.configure(height_m,weight_kg,wingspan_m,leg_m)

# Shared by live play, the Blender sampler and the slow-motion preview.
const JUMP_G:=9.81
const SMASH_BEHIND:=.08 # Horizontal tolerance behind the hips at the apex.
# Relative to toe-off. Leave time for a shallow countermovement and
# accelerate through the last part of the push, before ballistic flight.
const LOAD_START:=-.240
const PUSH_START:=-.100
const LOAD_DEPTH:=.083
const LEFT_LANDING_FLEX:=5.4
const RIGHT_LANDING_FLEX:=9.
const BACKHAND_TURN:=.32
const BACKHAND_PLANT:=.095
var launch_time:=-1.
var launch_weight:=0.
var jump_active:=false
var jump_origin:=Vector3.ZERO
var jump_velocity:=Vector3.ZERO
var jump_duration:=0.
var jump_brake:=0.
var vertical_smash:=false

func vertical_smash_reach(point:Vector3,base:Vector3)->bool:
	var gap:=(point-base)*side
	return absf(gap.x)<=.68 and gap.z>=-.62 and gap.z<=SMASH_BEHIND

# In the player's frame -Z is toward the net. A comfortable overhead
# contact leaves room for the racket in front of a vertical jump.
func takeoff_velocity(point:Vector3,base:Vector3,rise:float,smash:=false)->Vector3:
	if footwork.active and not footwork.struck and footwork.malay_jump:
		return footwork.malay_velocity
	if smash and hand>0 and vertical_smash_reach(point,base): return Vector3.ZERO
	var reach:=(point.z-base.z)*side
	var push:=reach-clampf(reach,-.62,-.18)
	# A planned smash reserves a full plant before the push. Do not
	# project the speed from the start of the run into the later flight.
	var carry:=Vector3.ZERO if smash else approach_velocity.move_toward(Vector3.ZERO,.22)*.32
	var lateral:=(point.x-base.x)*side
	var shift:=lateral-clampf(lateral,-.68,.68)
	var velocity:=(carry+Vector3(1.15*shift,0.,1.55*push)).limit_length(1.55)*side
	if smash and reach>0.:
		# A rearward push has to cover the gap by the apex. Keep the
		# lateral component and reserve the whole descent and braking run.
		var speed:=minf(.60*STEP_SPEED*push_strength,step_limit()/(2.*rise))
		var rear_gap:=reach-velocity.z*side*rise
		var push_mix:=smoothstep(-.12,SMASH_BEHIND,rear_gap)
		velocity.z=lerpf(velocity.z,side*minf((reach+.18)/rise,speed),push_mix)
	# Limit the push on the floor, never clamp a trajectory in midair.
	var duration:=2.*rise+Footwork.landing_brake(velocity.length(),braking_strength)*(1. if velocity.z*side<0. else .5)
	var end:=base+velocity*duration
	end.x=clampf(end.x,-3.23,3.23)
	end.z=side*clampf(end.z*side,.36,7.21)
	return Footwork.flat(end-base)/duration

# The horizontal clock starts at toe-off and survives contact, a change of
# possession and the end of the rally. Only ground contact can slow it down.
func advance_jump(point:Vector3,rise:float,smash:=false):
	if launch_time<0.: return
	if not jump_active:
		if launch_time>=2.*rise: return
		jump_active=true
		jump_duration=2.*rise
		jump_origin=Footwork.flat(position)
		jump_velocity=takeoff_velocity(point,jump_origin,rise,smash)
		vertical_smash=smash and hand>0 and jump_velocity.is_zero_approx() and .5*JUMP_G*rise*rise>=.45
		jump_brake=Footwork.landing_brake(jump_velocity.length(),braking_strength)
		approach_velocity=Vector3.ZERO
		stride=Vector3.ZERO
		run=0.
	var land:=launch_time-jump_duration
	var brake:=clampf(land,0.,jump_brake)
	var elapsed:=minf(launch_time,jump_duration)+brake*(1.-.5*brake/jump_brake)
	position=jump_origin+jump_velocity*elapsed+Vector3.UP*position.y
	if land>=jump_brake: jump_active=false

func jump_pose(height:float,time_from_apex:float)->float:
	var span:=sqrt(2.*height/JUMP_G)
	launch_time=time_from_apex+span
	position.y=maxf(0.,height-.5*JUMP_G*time_from_apex*time_from_apex)
	if launch_time<0.:
		var push:=clampf((launch_time-PUSH_START)/-PUSH_START,0.,1.)
		knee_bend=LOAD_DEPTH*smoothstep(LOAD_START,PUSH_START,launch_time)*(1.-push*push)
	else:
		var landing:=clampf((time_from_apex-span)/.145,0.,1.)
		knee_bend=.105*sin(PI*landing) if landing<1. else 0.
	return span

# Approach and takeoff share one compression, even when a high clear
# leaves a long wait between the right shoe landing and the upward drive.
func planted_jump_height()->float:
	var entry:=footwork.jump_plant_height
	var settle:=smoothstep(0.,.32,footwork.age-footwork.jump_plant_age)
	# As the pelvis turns off the right leg, keep that knee loaded.
	var start:=entry-.005*settle-.017*launch_weight
	# A late order can start from an already flexed leg. Shorten the
	# dip there rather than rising to the height of an early plant.
	var bottom:=start-lerpf(.022,.068,smoothstep(.76,.85,entry))
	var loaded:=lerpf(start,bottom,smoothstep(LOAD_START,PUSH_START,launch_time))
	if footwork.malay_jump:
		# A late pivot may plant partway through the normal load window.
		loaded=lerpf(entry,loaded,smoothstep(0.,.07,footwork.age-footwork.jump_plant_age))
	var push:=clampf((launch_time-PUSH_START)/-PUSH_START,0.,1.)
	return lerpf(loaded,.909,push*push*(1.5-.5*push))

# Forward projection between consecutive alternating crossover plants.
func crossover_limit()->float:
	return minf(step_limit(),1.75*stride_scale()*crossover_length)

func step_limit()->float:
	return clampf(minf(height_m,1.80*stride_scale())*step_ratio,0.,STEP_LIMIT)

func plan_footwork(landing:Vector3,point:Vector3,mark:Vector3,reaction:float,eta:float,speed:float,incoming:=0.,pad:=false,running_return:=false):
	var carry:=0.
	if running_return and approach_velocity.length()>.6:
		var axis:=Footwork.flat(to_local(mark)).normalized()
		carry=clampf(approach_velocity.dot(axis),0.,speed)
	footwork=Footwork.new()
	footwork.entry_speed=carry
	footwork.malay_pad=pad
	footwork.begin(self,landing,point,mark,reaction,eta,speed,incoming)
	# The opponent's contact frame still poses both players before the
	# first movement tick. Do not release this new split as old recovery.
	approaching=footwork.active
	if approaching:
		target=to_local(point)
		time_to=maxf(.2,eta)

func reset_motion():
	china_carry=null
	pickup_age=0.
	pickup_follow=false
	serve_draw=0.
	short_step=0.
	if dive!=null: rig.set_bone_pose_position(bones.HandR,rig.get_bone_rest(bones.HandR).origin)
	dive=null
	missed_reach=false
	adjustment=null
	recovery=Recovery.new()
	net_reach_time=0.
	reaching_net=false
	jump_active=false
	vertical_smash=false
	jump_velocity=Vector3.ZERO
	jump_duration=0.
	jump_brake=0.
	prepared_drive=false
	struck_drive=false
	approach_velocity=Vector3.ZERO
	footwork=Footwork.new()
	foot_mix=0.
	weight_offset=Vector3.ZERO
	stride=Vector3.ZERO
	gait=0.
	travel_axis=Vector3.FORWARD
	knee_bend=0
	launch_time=-1.
	launch_weight=0.
	pivot=0.
	around_head=false
	position.y=0
	approaching=false
	strike_age=10.0
	forehand_contact=null
	landing_span=0.
	split_stance=0.
	time_to=1.0
	smash_lead=SWING_LEAD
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
	overhead_plant=0.
	path.clear()

func stride_offset(velocity:Vector3,remaining:=0.)->Vector3:
	var phase:=gait+remaining*TAU/lerpf(1.82,1.53,absf(travel_axis.x))
	return velocity.limit_length(4.7)*(.022+.008*absf(cos(phase)))

func move_to(mark:Vector3,speed:float,dt:float):
	mark.y=position.y
	var next:=position.move_toward(mark,speed*dt)
	run=lerpf(run,clampf(position.distance_to(next)/maxf(dt*4,.0001),0,1),minf(dt*18,1))
	var step:=next-position
	track_speed(step,dt)
	# Keep steps long enough that the higher court speed does not
	# turn recovery into a rapid shuffle.
	gait+=step.length()*TAU/lerpf(1.82,1.53,absf(travel_axis.x))
	var velocity:=global_basis.inverse()*step/maxf(dt,.0001)
	if velocity.length_squared()>.001:
		var heading:=atan2(-velocity.x,-velocity.z)
		var angle:=atan2(-travel_axis.x,-travel_axis.z)
		travel_axis=Vector3.FORWARD.rotated(Vector3.UP,lerp_angle(angle,heading,minf(1.,dt*22)))
	stride=stride_offset(velocity)
	position=next

func reach_center()->Vector3:
	var c:=to_global(weight_offset)
	return Vector3(c.x,0,c.z)

func inside_radius(local_delta:Vector3)->bool:
	return Vector2(local_delta.x,local_delta.z).length()<=reach_radius+.0001

func covers(p:Vector3)->bool:
	return inside_radius(to_local(p)-weight_offset)

# Earliest time the current support can take a new load. Work in player
# space, from the actual shoes, including a step interrupted by a chord.
func smash_support_time(travel:Vector3)->float:
	var left:Vector3=rig.get_bone_global_pose(bones.ShoeL).origin
	var right:Vector3=rig.get_bone_global_pose(bones.ShoeR).origin
	var floor_y:=Footwork.FLOOR+.026
	var airborne:=maxf(0.,minf(left.y,right.y)-floor_y)
	var base:=Footwork.flat(left if left.y<right.y else right)
	if absf(left.y-right.y)<.05:
		base=Geometry3D.get_closest_point_to_segment(weight_offset,Footwork.flat(left),Footwork.flat(right))
	var transfer:=maxf(0.,weight_offset.distance_to(base)-.10)/TRANSFER_SPEED
	var opposite:=maxf(0.,-approach_velocity.dot(travel.normalized()))
	var brake:=.10*clampf(opposite/STEP_SPEED,0.,1.)/braking_strength
	return maxf(sqrt(2.*airborne/JUMP_G),maxf(transfer,brake))

# On a close block the contact can be in front and the landing behind.
# Use the same support limit for choosing a sample and playing it.
func adjustment_support(goal:Vector3,landing:Vector3)->Vector3:
	var gap:=Footwork.flat(to_local(landing))
	return gap+(goal-gap).limit_length(reach_radius)

# Project a comfortably bent arm and the racket onto the court. A low
# pickup uses part of that reach vertically. This is a spacing preference,
# independent of the radius used to decide whether contact is possible.
func net_arm_space(height:float)->float:
	# Use the motion skeleton here. The display rig fits each player's
	# proportions to the same wrist and preserves the elbow bend.
	var low:=clampf(1.10-height,0.,.91)
	var span:=Stroke.LENGTH+(.82+.055*low)*Stroke.ARM
	var vertical:=height-(1.02-.16*low)
	return sqrt(maxf(0.,span*span-vertical*vertical))

# Plan only a planted step. The arm IK correction must never feed back
# into the next frame's coverage or a distant target could pull us along.
func plant_offset(p:Vector3,landing:Vector3,support:Vector3=stride)->Vector3:
	var v:=to_local(p)
	v.y=0.
	# Check eligibility from the supporting stance, before this lunge.
	# A drive can be intercepted in front while its landing is behind us.
	# Testing the moving centre again would cancel the step midway.
	if not inside_radius(to_local(landing)-support) and not inside_radius(v-support):
		return support
	var amount:=smoothstep(.84,1.53,v.length())
	# On a pickup from the current stance the weight shift itself moves
	# the leading shoe. Leave room for the shoulder ahead of the hips.
	if (not footwork.active or footwork.struck or footwork.planted) and p.y>=.05 and p.y<1.80 and Footwork.net_pickup(p,v):
		var space:=minf(reach_radius,net_arm_space(p.y)+.35)
		amount=minf(amount,maxf(0.,v.length()-space)/MAX_TRANSFER)
	return support.lerp(v.normalized()*MAX_TRANSFER,amount)

func contact_offset(p:Vector3,landing:Vector3,eta:float,travel:=Vector3.ZERO)->Vector3:
	# A completed run no longer carries the current stride into the swing.
	var support:=Vector3.ZERO if not travel.is_zero_approx() else stride
	var goal:=plant_offset(p-travel,landing-travel,support)
	if adjustment!=null and not jump_active: goal=adjustment_support(goal,landing-travel)
	var transfer:=weight_offset.move_toward(goal,maxf(0.,eta)*TRANSFER_SPEED)
	return to_local(p-travel)-transfer

func can_intercept(p:Vector3,landing:Vector3,eta:float,travel:=Vector3.ZERO)->bool:
	return inside_radius(contact_offset(p,landing,eta,travel))

func step_balance(dt:float,committed:bool,p:Vector3,landing:Vector3,eta:float):
	var goal:=stride
	if adjustment!=null and not jump_active: goal=stride*.42+adjustment.transfer
	if committed and eta<.29:
		goal=goal.lerp(plant_offset(p,landing),1.-smoothstep(.065,.29,eta))
	elif not committed and footwork.struck and strike_age<footwork.transfer_end():
		weight_offset=footwork.recovery_offset(strike_age)
		return
	elif strike_age<.065:
		return
	if adjustment!=null and not jump_active: goal=adjustment_support(goal,landing)
	weight_offset=weight_offset.move_toward(goal,dt*(TRANSFER_SPEED if committed else 2.1))

# Keep the shorter swing for shots at the body, low digs and reaches
# far in front. Once the backswing starts, moving under the shuttle
# must not switch to another arm path midway through the stroke.
func lateral_drive(p:Vector3)->bool:
	return p.x>.38 and p.y>=1.18 and absf(p.z)<.66

func prepare(point:Vector3,h:int,until:float,shot:int,strength:float,committed:bool,outgoing:=Vector3.ZERO,smash_jump:=false):
	missed_reach=false
	var choose_drive:=not approaching or time_to>=.19 or kind!=shot or hand!=h
	if shot==F.SMASH and (not approaching or kind!=shot or hand!=h):
		# Remember the actual window on a last-moment standing smash.
		# Keep the contact deadline fixed as the clock counts down.
		smash_lead=clampf(until,.001,SWING_LEAD)
	planned_direction=global_basis.inverse()*outgoing.normalized()
	hand=h
	approaching=true
	target=to_local(point)
	if footwork.defense and footwork.active and not footwork.struck:
		# Prepare relative to the reaching stance. A distant future point
		# would pull the shoulders ahead of the push-off.
		target=global_basis.inverse()*(point-footwork.origin-footwork.end_offset)
	if choose_drive: prepared_drive=shot==F.DRIVE and h>0 and lateral_drive(target)
	reaching_net=committed and footwork.active and not footwork.struck and (footwork.net or (footwork.defense and target.z<-.35)) and shot in [F.NET,F.BLOCK,F.DRIVE]
	kind=shot
	effort=strength
	high=target.y>1.80
	time_to=maxf(0,until) if committed else maxf(.2,until)
	if not smash_jump and footwork.active and not footwork.struck and not jump_active and not footwork.china_jump:
		# A late contact cannot drag the trunk past the split. Prepare the
		# arm, but only release the stroke as the legs close the distance.
		var gap:=Footwork.flat(to_local(point)-weight_offset)
		if gap.length()>reach_radius:
			var remaining:float=(gap.length()-reach_radius)/STEP_SPEED
			time_to=maxf(time_to,remaining+maxf(0.,footwork.drive_start-footwork.age))
	# The guard may start during the split. A loaded overhead needs
	# more preparation than a compact interception; preserve the final
	# 100 ms release and shorten the setup on a late, moving contact.
	var attacking:=high and shot in [F.CLEAR,F.FLAT_CLEAR,F.SMASH,F.SLICE,F.DROP]
	var angle:=absf(planned_direction.x)
	var extra:=(.038*strength+.026*angle) if attacking else 0.
	var unsettled:=footwork.active and not footwork.struck and not footwork.planted
	if unsettled and attacking:
		extra+=.022*(1.-footwork.finish)
	var lead:=.59+extra if attacking else (.48 if reaching_net else .54)
	prep=smoothstep(0.,1.,(lead-time_to)/.35)
	if choose_drive:
		windup_load=clampf(extra/.086,0.,1.) if attacking else 0.
	if footwork.active and (footwork.net or footwork.defense):
		# Prepare during the push, independently of the confirmation foot.
		prep=maxf(prep,smoothstep(.025,.135,footwork.age)*(1.-smoothstep(.34,.55,time_to)))
	if committed: prep=maxf(prep,.42+.25*effort)

# A high interception over the forecourt keeps the kill's outgoing flight,
# but both hands need the existing overhead swing and landing in the air.
static func jump_stroke(shot:int)->int:
	return F.SMASH if shot==F.KILL else shot

func strike(point:Vector3,h:int,shot:int,strength:float,outgoing:=Vector3.ZERO):
	pickup_follow=dive==null and approaching and point.y<1.95 and not jump_active and (pickup_age>0. or (footwork.net and not footwork.defense))
	adjustment=null
	# A stationary manual reply may follow the previous recovery without
	# a new split. Do not reuse the old stride, landing or sprint effort.
	if footwork.struck:
		footwork=Footwork.new()
	recovery=Recovery.new()
	struck_direction=global_basis.inverse()*outgoing.normalized()
	strike_age=0
	hand=h
	struck_hand=h
	struck_kind=shot
	footwork.struck=true
	hit=to_local(point)
	struck_drive=shot==F.DRIVE and h>0 and (prepared_drive if approaching and kind==shot else lateral_drive(hit))
	forehand_contact=null
	landing_span=0.
	vertical_smash=vertical_smash and jump_active and h>0 and jump_stroke(shot)==F.SMASH
	var back_jump:=h<0 and Stroke.family(hit,jump_stroke(shot))==Stroke.OVERHEAD
	if (h>0 or back_jump) and position.y>.12 and (shot==F.SMASH or launch_time>=0.):
		# Contact can fall between physics ticks or just after the apex.
		landing_span=jump_duration-launch_time if jump_active else sqrt(2.*position.y/JUMP_G)
		split_stance=0. if back_jump or footwork.china_jump else 1.
		if vertical_smash: split_stance=.60
	if h>0 and (shot in [F.CLEAR,F.FLAT_CLEAR,F.SMASH,F.DROP,F.SLICE] or footwork.malay_jump or vertical_smash): footwork.begin_exchange(self)
	footwork.absorb(self,approach_velocity if shot<F.SERVE else Vector3.ZERO,hit if shot<F.SERVE else Vector3.ZERO)
	approach_velocity=Vector3.ZERO
	struck_power=strength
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

# The flex bones bisect the bend without rolling the elbow or kneecap
# with the distal segment. Twist is spread down the forearm to the cuff.
func bend_frame(proximal:Basis,distal:Basis)->Basis:
	var swing:=Quaternion(proximal.y,distal.y)
	return Basis(Quaternion.IDENTITY.slerp(swing,.5))*proximal

func skin_leg(suffix:String,thigh:Basis,shin:Basis):
	var pelvis:=absolute[bones.Hip]*rest[bones.Hip].transposed()
	orient("Seat"+suffix,bend_frame(pelvis,thigh))
	orient("Thigh"+suffix,thigh)
	orient("Knee"+suffix,bend_frame(thigh,shin))
	orient("Calf"+suffix,shin)

func skin_arm(suffix:String,upper:Basis,lower:Basis,elbow_pole:=Vector3.ZERO):
	# The back of the elbow (+Z) points out of the bend. A rolling wrist
	# must never drag the olecranon into the elbow crease.
	var u:=-upper.y
	var f:=-lower.y
	var hinge:=u.cross(f) if elbow_pole.is_zero_approx() else elbow_pole.cross(f)
	var fore:=lower
	if hinge.length_squared()>.000001:
		var x:=hinge.normalized()
		fore=Basis(x,-f,x.cross(-f))
	var arm:=Basis(Quaternion(f,u))*fore
	orient("Arm"+suffix,arm)
	orient("Elbow"+suffix,bend_frame(fore,arm))
	orient("Wrist"+suffix,lower)
	orient("ForeTwist"+suffix,fore)
	# Keep the muscle belly on the ulna side while the distal radius
	# turns with the hand. The wristband covers their sliding seam.
	var roll:=f.dot(fore.x.cross(lower.x))
	orient("Pronator"+suffix,Basis(f,.82*roll)*fore)
	orient("Hand"+suffix,lower)
	# The sleeve is sewn to the shoulder girdle. Bend it from the
	# lateral seam towards the humerus independently of wrist roll.
	var girdle:int=bones["Scapula"+suffix]
	var base:=absolute[girdle]*rest[girdle].transposed()
	var side:=1. if suffix=="R" else -1.
	var swing:=Quaternion(side*base.x,u)
	var seam:=base*Basis(Vector3.BACK,side*PI*.25)
	var lift:=smoothstep(-.35,.55,base.y.dot(u))
	orient("Deltoid"+suffix,Basis(Quaternion.IDENTITY.slerp(swing,.50-.16*lift))*seam)
	orient("UpperTwist"+suffix,Basis(swing)*seam*Basis(Vector3.BACK,side*PI*.25))

# Local -Z faces the net at either end. Scale the diagonal to the fitted
# shoulder girdle, with most of the separation along the court.
func service_ankle(s:int,change:=0.)->Vector3:
	var half_width:=Shape.SHOULDER*shape.shoulders
	return Vector3(.54*half_width*s,Footwork.FLOOR+.035*sin(PI*change),(1.-2.*change)*half_width*s)

# Two 42 cm segments. Keep some margin for different leg lengths when
# fitting the visible skeleton, and soften the knees slightly on descent.
static func vertical_drop(offset:Vector3,flex_degrees:=LEFT_LANDING_FLEX)->float:
	var length:=.84*cos(deg_to_rad(flex_degrees)*.5)
	return sqrt(maxf(0.,length*length-Footwork.flat(offset).length_squared()))

func leg(s:int,top:Vector3,stance:float,jump:float,lead:float,twist:float,lunge:Vector3,jump_legs:float,side_plant:float,back_jump:bool,clear:float,serve_stance:float,receive:float,single_push:float,standing_smash:float):
	var grounded:=clear+standing_smash
	var key:="R" if s>0 else "L"
	var step_weight:=run*(1-.75*stance)*(1.0-smoothstep(0,.15,position.y))
	var foot:=Vector3(s*(.222+.069*stance),.11+jump,.13*s)
	# During free movement, fold the shin on recovery and send the
	# heel through after the thigh. Keep the support half-cycle flat.
	if approaching and footwork.active: step_weight=0.
	var lateral:=absf(travel_axis.x)
	var stride_phase:=fposmod(gait/TAU+(.5 if s<0 else 0.),1.)
	var heel_tuck:=smoothstep(.0,.17,stride_phase)*(1.-smoothstep(.17,.45,stride_phase))
	var rise:=smoothstep(.0,.20,stride_phase)*(1.-smoothstep(.20,.50,stride_phase))
	var stride_length:=lerpf(.29,.15,lateral)
	var cycle:=-cos(TAU*stride_phase)*stride_length
	foot+=travel_axis*(cycle-.074*heel_tuck*(1.-lateral))*step_weight
	foot.z-=s*lead*.32
	if lead>1.:
		foot.z-=.072*(lead-1.)
		if s<0: foot.y+=.060*(lead-1.)
	foot.y+=rise*lerpf(.155,.102,lateral)*step_weight
	foot.y+=(jump+position.y)*(.36 if s>0 else .08)
	if not back_jump: foot.x+=.105*twist*s
	var airborne:=smoothstep(.0,.21,position.y)
	if current_style==Stroke.OVERHEAD and stroke_hand>0 and jump_legs<1.:
		# Unweight the racket foot before exchanging the stance.
		var exchange:=smoothstep(.03,.24,stroke_time)
		var lift:=.115*sin(PI*exchange) if s>0 else .067*sin(PI*smoothstep(.10,.29,stroke_time))
		foot.y+=lift*(1.-airborne)*(1.-grounded)
		# Tuck the racket leg first. The other heel kicks back as the
		# racket leg comes through, then both legs extend for landing.
		var swap:=smoothstep(-.14,.11,stroke_time)
		var tuck:=(1.-swap) if s>0 else swap
		foot.z+=airborne*(.17*tuck-.095*(1.-tuck))
		foot.y+=airborne*(.23*tuck+.032)
		foot.x-=airborne*s*.068
	# During the elbow lead the two ankles lengthen away from the
	# pelvis. Separate the feet only after the strings accelerate.
	if jump_legs>0.:
		var t:=strike_age if landing_span>0. and strike_age<.515 else stroke_time
		# The ankles first trail the pelvis, then the heels sweep back.
		# Left shin starts unfolding first while the right heel is still high.
		var phase:=launch_time/maxf(.20,launch_time-t)
		var trail:=smoothstep(.012,.09,launch_time)
		var curl:=smoothstep(.105 if s>0 else .14,.52 if s>0 else .54,phase)
		var extend:=smoothstep(-.178 if s>0 else -.190,-.093 if s>0 else -.103,t)
		var planted_start:=Vector3(s*.178,.11+.003*smoothstep(0.,.012,launch_time),s*.204)
		var trailing:=top+Vector3(s*.058,-.824,.113+s*.157)
		var tucked:=top+Vector3(s*.084,-.388 if s>0 else -.438,.531 if s>0 else .418)
		var rear:=planted_start.lerp(trailing,trail).lerp(tucked,curl)
		var long_leg:=top+Vector3(s*.045,-.837,.053+s*.084)
		var split:=Vector3(s*.208,.11+(.12 if s>0 else .078),-s*.265)
		if vertical_smash: split=Footwork.vertical_ankle(s)
		var flight:=rear.lerp(long_leg,extend).lerp(split,smoothstep(-.021,.173,t))
		if footwork.malay_jump:
			# Unweight the free leg over the right forefoot. Pass through
			# a bent knee and open the scissor by contact.
			var knee:=smoothstep(-.105,.045,launch_time)
			var free:=planted_start+Vector3(-.09,.157,-.082)*knee
			var open:=smoothstep(-.186 if s<0 else -.161,-.013,t)
			# Lengthen from the actual hip joint, so the flexed trunk
			# cannot pull both knees up at the top of the jump.
			var wide:=smoothstep(.25,1.45,-footwork.malay_velocity.x)
			var span:=lerpf(.18,.365,wide)
			var leg:=Vector3(s*span,-.76,-s*.155).normalized()*.854
			flight=(free if s<0 else planted_start).lerp(top+leg,open)
		if landing_span>0. and strike_age<.515 and not vertical_smash:
			var land:=strike_age-landing_span
			var plant_time:=.082 if s>0 else 0.
			var settle:=0. if footwork.malay_jump else smoothstep(-.105,plant_time,land)
			var planted:=Vector3(s*.225,.11,-s*.195)
			flight=flight.lerp(planted,settle)
		foot=foot.lerp(flight,jump_legs)
	if split_stance>0.:
		foot.z-=s*.325*split_stance*(1.-jump_legs)
	# Plant the leading foot under a long reach, leaving the other as support.
	var lead_side:=signf(lunge.x) if absf(lunge.x)>.16 else signf(lunge.z*(.13-lead*.32))
	var leading:=s*lead_side>0
	foot+=lunge*lerpf(1.28 if leading else .42,1.,jump_legs)
	# Turn on the left forefoot. Sweep the right foot around the outside,
	# plant it toward the rear corner, then reverse the step on recovery.
	var shoe_yaw:=-s*.21+twist*.36
	var bend:=Vector3(.35*s-.41*twist,0,-1)
	# Both feet point to the player's right. The knee pole follows the
	# shoe through the load and release, before step and pivot overrides.
	if side_plant>0.:
		var heading:=-PI/2 if s>0 else -PI/4
		shoe_yaw=lerp_angle(shoe_yaw,heading,side_plant)
		# The left ankle is forward of the hip. Keep the pole a little
		# farther forward so the knee tracks over the instep.
		var pole:=heading if s>0 else -deg_to_rad(16.)
		var knee_weight:=side_plant*(1.-jump_legs*smoothstep(.01,.14,launch_time))
		bend=bend.normalized().slerp(Vector3.FORWARD.rotated(Vector3.UP,pole),knee_weight)
	if vertical_smash:
		# Fold the heels behind the hips without flaring the knees out.
		var tuck:=smoothstep(.055,.135,launch_time)*(1.-smoothstep(-.17,-.095,stroke_time))
		bend.x*=1.-.72*tuck
	if pivot>0.:
		var plant:=Vector3(-.44,.11+jump,.26) if s>0 else Vector3(.10,.11+jump,-.155)
		plant+=lunge*(1.06 if s>0 else .47)
		var sweep:=clampf((pivot-.2)/.8,0.,1.) if back_jump else pivot
		var place:=minf(1.,pivot/.2) if back_jump and s<0 else sweep
		shoe_yaw=lerpf(-s*.21,2.62 if s>0 else 2.18,sweep)
		if back_jump:
			# Plant the left forefoot before sweeping R around it. Reverse
			# the step after landing, keeping one support throughout the turn.
			if s<0:
				var toe:=Footwork.flat(Footwork.BALL_OF_FOOT)
				plant+=toe.rotated(Vector3.UP,2.18)-toe.rotated(Vector3.UP,shoe_yaw)
			plant+=Vector3(0.,.09 if s>0 else .13,-.07)*airborne
			if recovering_backhand() and strike_age>=landing_span:
				plant-=Footwork.flat(position-footwork.back_plant)*side
		foot=foot.lerp(plant,place)
		var arc:=sin(PI*place)
		if approaching and not back_jump and footwork.lateral_chasse():
			# The backhand can finish turning before the root finishes
			# braking. Plant in court space, not under the moving pelvis.
			var remaining:=maxf(0.,footwork.length-footwork.distance)
			var reach:=lunge*(1.06 if s>0 else .47)*smoothstep(.09,.21,time_to)
			foot+=(footwork.route*remaining-reach)*smoothstep(.64,1.,place)
			foot+=(Vector3(-.04,.098,-.51) if s>0 else Vector3(.025,.046,.24))*arc
		elif s>0: foot+=Vector3(-.10,.18,-.64)*arc
		elif back_jump: foot.y+=.04*arc
		else: foot+=Vector3(-.045,.046,.24)*arc
		var turning:=sweep*(2.62 if s>0 else 2.18)
		bend=Basis(Vector3.UP,turning)*Vector3(.26*s,0,-1)
	var planted_heel:=0.
	if receive>0.:
		var planted:=service_ankle(s)
		var direction:=-.28 if s>0 else .04
		if s>0:
			# Rotate the rear shoe about the forefoot, keeping its pad flat.
			var toe:=Footwork.BALL_OF_FOOT
			planted_heel=.31*receive
			planted+=(toe-toe.rotated(Vector3.RIGHT,-.31)).rotated(Vector3.UP,direction)
		foot=foot.lerp(planted,receive)
		shoe_yaw=lerp_angle(shoe_yaw,direction,receive)
		bend=bend.normalized().slerp(Vector3.FORWARD.rotated(Vector3.UP,direction),receive)
	# Free the left knee during the push. Keep the right support on
	# its actual footprint until the body leaves the floor.
	var support_mix:=foot_mix
	var gathering:=footwork.struck and footwork.close_at_hit>=0. and not recovery.active
	if gathering:
		# A manual player may stay at the net. Settle one foot at a
		# time instead of snapping both ankles back to the idle stance.
		var after:=strike_age-footwork.push_at()
		var settle:=smoothstep(.0,.14,after) if s>0 else smoothstep(.12,.27,after)
		support_mix=1.-settle
		planted_heel=footwork.heel_lift[1 if s>0 else 0]*support_mix
	if footwork.malay_jump and footwork.active and not footwork.struck:
		var release:=smoothstep(-.105,-.015,launch_time) if s<0 else smoothstep(0.,.095,launch_time)
		support_mix=footwork.amount*(1.-release)
	if support_mix>0.:
		var i:=1 if s>0 else 0
		foot=foot.lerp(footwork.shoes[i],support_mix)
		if gathering:
			foot.y+=.035*sin(PI*support_mix)
		else:
			var retreat:=smoothstep(.36 if s>0 else .04,.95 if s>0 else .83,footwork.recovery)
			foot.y+=sin(PI*retreat)*footwork.lunge*(.116 if s>0 else .059)
		shoe_yaw=lerp_angle(shoe_yaw,footwork.angles[i],support_mix)
		var pole:=Vector3.FORWARD.rotated(Vector3.UP,footwork.knee_yaw[i])
		bend=bend.normalized().slerp(pole,support_mix)
	if grounded>0. and not recovery.active:
		var i:=1 if s>0 else 0
		var step:=Footwork.clear_progress(stroke_time) if s>0 else 0.
		var direction:=-PI/2 if s>0 else -PI/4
		var pole:=-PI/2 if s>0 else -deg_to_rad(16.)
		var planted:=Footwork.flat(Footwork.REAR_STANCE)*s+Vector3.UP*Footwork.FLOOR
		if s>0: planted.z-=.075*standing_smash
		var exchanged:=footwork.exchange and stroke_time>=0.
		if footwork.rear_forehand and (footwork.active or exchanged):
			planted=footwork.shoes[i]
			direction=footwork.angles[i]
			pole=footwork.knee_yaw[i]
		if s>0:
			var lift:=.55*smoothstep(-.195,-.092,stroke_time)
			planted_heel=lift*(1.-step)*grounded
			if not exchanged:
				# Roll off the ball of the foot without sliding it.
				var toe:=Footwork.BALL_OF_FOOT
				planted+=(toe-toe.rotated(Vector3.RIGHT,-lift)).rotated(Vector3.UP,direction)
				planted=Footwork.clear_step(planted,stroke_time)
				direction=lerp_angle(direction,-.19,step)
				pole=lerp_angle(pole,-.12,step)
		foot=foot.lerp(planted,grounded)
		shoe_yaw=lerp_angle(shoe_yaw,direction,grounded)
		bend=bend.normalized().slerp(Vector3.FORWARD.rotated(Vector3.UP,pole),grounded)
	if serve_stance>0.:
		# Change the lead in two small steps for a short serve.
		var change:=smoothstep(.48,1.,short_step) if s>0 else smoothstep(0.,.52,short_step)
		var planted:=service_ankle(s,change)
		var direction:=lerpf(-1.03,-.09,change) if s>0 else lerpf(-.12,.57,change)
		if s>0 and short_step==0.:
			var push:=smoothstep(-.222,-.081,stroke_time)
			direction=lerpf(-1.03,-.41,push)
			var lift:=.53*push
			var toe:=Footwork.BALL_OF_FOOT
			var anchor:=toe.rotated(Vector3.UP,-1.03)
			planted+=anchor-toe.rotated(Vector3.RIGHT,-lift).rotated(Vector3.UP,direction)
			planted_heel=lift*serve_stance
		foot=foot.lerp(planted,serve_stance)
		shoe_yaw=lerp_angle(shoe_yaw,direction,serve_stance)
		bend=bend.normalized().slerp(Vector3.FORWARD.rotated(Vector3.UP,direction),serve_stance)
	if recovery.active:
		var i:=1 if s>0 else 0
		foot=recovery.shoes[i]
		shoe_yaw=recovery.headings[i]
		planted_heel=maxf(planted_heel,recovery.heel_lift[i]*(1.-recovery.settle))
		bend=Vector3(.24*s,0.,-1.).rotated(Vector3.UP,shoe_yaw)
	if adjustment_weight>0.:
		foot=foot.lerp(adjustment.ankle(s,position),adjustment_weight)
		shoe_yaw=lerp_angle(shoe_yaw,adjustment.heading(s),adjustment_weight)
		bend=bend.normalized().slerp(Vector3.FORWARD.rotated(Vector3.UP,shoe_yaw),adjustment_weight)
	if single_push>0.:
		# Free the left knee before the right forefoot releases. Let the
		# long push leg pass the other knee only as the elbow comes up.
		var release:=smoothstep(0.,.104,launch_time)
		var swap:=smoothstep(-.182,-.025,stroke_time)
		var start:=Footwork.flat(Footwork.REAR_STANCE)*s+Vector3.UP*Footwork.FLOOR
		if s<0:
			start=start.lerp(Vector3(-.115,.285,-.135),smoothstep(-.165,-.022,launch_time))
		else:
			var roll:=.27*smoothstep(-.065,0.,launch_time)
			var toe:=Footwork.BALL_OF_FOOT
			start+=(toe-toe.rotated(Vector3.RIGHT,-roll)).rotated(Vector3.UP,-PI/2)
			planted_heel=roll*single_push*(1.-release)
		var trail:=Vector3(.052,-.803,.20) if s>0 else Vector3(-.05,-.77,.035)
		var through:=Vector3(.054,-.693,.061) if s>0 else Vector3(-.053,-.785,.243)
		foot=foot.lerp(start.lerp(top+trail.lerp(through,swap),release),single_push)
		var heading:=lerpf(-PI/2 if s>0 else -.68,-.14*s,release)
		shoe_yaw=lerp_angle(shoe_yaw,heading,single_push)
		bend=bend.normalized().slerp(Vector3.FORWARD.rotated(Vector3.UP,heading),single_push)
	# Ease the last few centimetres of leg extension around toe-off.
	var span:=top.distance_to(foot)
	var china:=footwork.active and footwork.china_jump and not footwork.straight_jump
	var leg_flight:=smoothstep(.0,.12,position.y) if china else jump_legs
	if vertical_smash and position.y==0.:
		# Keep the trailing shoe in reach as the left foot takes the load.
		foot.y=maxf(foot.y,top.y-vertical_drop(top-foot,RIGHT_LANDING_FLEX if s>0 else LEFT_LANDING_FLEX))
	elif leg_flight>0. and span>.812:
		# Ease toward extension to keep the two-bone IK away from its
		# straight-leg singularity as the knees unfold.
		var soft:=.812+.027*(1.-exp(-maxf(0.,span-.812)/.027))
		var soften:=leg_flight*smoothstep(.012,.050,launch_time)
		foot=top+(foot-top).normalized()*lerpf(minf(.839,span),soft,soften)
	elif span>.839:
		foot=top+(foot-top).normalized()*.839
	if vertical_smash and position.y>0. and stroke_time>-.105:
		# Preserve the horizontal exchange while keeping the shins extended.
		var flex:=lerpf(4.,LEFT_LANDING_FLEX,smoothstep(.02,.24,stroke_time))
		if s>0 and landing_span>0.:
			flex=lerpf(flex,RIGHT_LANDING_FLEX,smoothstep(-.16,-.025,stroke_time-landing_span))
		foot.y=lerpf(foot.y,top.y-vertical_drop(top-foot,flex),smoothstep(-.105,-.045,stroke_time))
	var knee:=joint(top,foot,bend,.42,.42)
	var facing:=Basis(Vector3.UP,shoe_yaw)
	var thigh:=down_axis(knee-top)*facing
	var calf:=down_axis(foot-knee)*facing
	# Use one hinge for both leg bones. Yawing each segment with the
	# shoe independently would also twist the knee during heel recovery.
	var leg_mix:=maxf(support_mix,step_weight*(1.-jump_legs))
	if leg_mix>0.:
		var hinge:=(foot-top).cross(bend).normalized()
		if hinge.length_squared()>.99:
			thigh=thigh.slerp(Basis(hinge,thigh.y,hinge.cross(thigh.y)).orthonormalized(),leg_mix)
			calf=calf.slerp(Basis(hinge,calf.y,hinge.cross(calf.y)).orthonormalized(),leg_mix)
	skin_leg(key,thigh,calf)
	# Rotate about the ball of the foot on push-off. Only point the
	# whole shoe once there is room below the toes.
	var elevation:=maxf(0.,foot.y-.11)
	var extend_toe:=smoothstep(.0,.193,launch_time)
	var toe_hold:=1.-smoothstep(-.183,-.045,stroke_time)
	var point_toes:=jump_legs*extend_toe*((.65 if s>0 else .49)+1.18*toe_hold)
	point_toes*=smoothstep(.0,.26,position.y) if strike_age<.515 else 1.
	if china:
		# Point the trailing toes through the split. Square the landing
		# shoe a little earlier, ready to accept the sideways momentum.
		point_toes=(.55 if s>0 else .68)*smoothstep(.02,.24,position.y)
	if jump_legs>0. and strike_age>=.515:
		# Do not rotate the shoe twice as the legs fold and the ankle rises.
		elevation*=1.-jump_legs
	var heel:=maxf(point_toes,minf(.57,elevation*5.2))
	heel=maxf(heel,planted_heel)
	if adjustment_weight>0. and adjustment.malay:
		heel=maxf(heel,adjustment.path.heel_lift[1 if s>0 else 0]*adjustment_weight)
	if (footwork.left_pivot or footwork.long_cross) and support_mix>0.:
		var lift:=footwork.heel_lift[1 if s>0 else 0]
		if footwork.exchange: lift*=1.-smoothstep(0.,.052,strike_age)
		heel=maxf(heel,lift*support_mix)
	var toe:=maxf(point_toes,minf(heel,maxf(0.,elevation-.068)*2.8))
	if s>0 and foot_mix>0.:
		var rock:=footwork.heel_roll*foot_mix
		heel=lerpf(heel,-Footwork.HEEL_PITCH,rock)
		toe=lerpf(toe,-Footwork.HEEL_PITCH,rock)
	if recovery.active and recovery.walk_steps>0:
		var rock:=recovery.heel_roll[1 if s>0 else 0]*(1.-recovery.settle)
		heel=lerpf(heel,-Footwork.HEEL_PITCH,rock)
		toe=lerpf(toe,-Footwork.HEEL_PITCH,rock)
	orient("Shoe"+key,facing*Basis(Vector3.RIGHT,-heel))
	orient("Toe"+key,facing*Basis(Vector3.RIGHT,-toe))

func free_arm(shoulder:Vector3,goal:Vector3,ribs:Basis,support:float,guide:float,lift:float,fold:float):
	var reach_to:=goal-shoulder
	var extra:=reach_to.length()-(Stroke.ARM-.031)
	if extra>0.:
		reach_to=reach_to.normalized()*(Stroke.ARM-.001-.03*exp(-extra/.03))
	var grip:=shoulder+reach_to
	var elbow:=joint(shoulder,grip,Vector3(-.78,-.88,.56),Stroke.UPPER,Stroke.FOREARM)
	var arm:=(elbow-shoulder).normalized()
	var fore:=(grip-elbow).normalized()
	var wrist_frame:=Basis.IDENTITY
	if guide>0.:
		# Carry a relaxed bend on the open side of the chest. The
		# confirmation step and the wait for a shot share this pose.
		var heading:=Basis(Vector3.UP,atan2(-ribs.x.z,ribs.x.x))
		if china_carry!=null:
			heading=Basis(Vector3.UP,china_carry_yaw)
		var sway:=.08*sin(gait)*run
		var upper:=heading*Vector3(-.69,-.72,.02+sway).normalized()
		var lower:=heading*Vector3(-.14,.38+sway,-.91).normalized()
		# Raise the two segments separately, leaving about 140 degrees
		# at the elbow. Pull the elbow down first, then tuck the hand.
		upper=upper.slerp(Vector3(-.33,.45,-.83).normalized(),lift)
		lower=lower.slerp(Vector3(.20,.83,-.52).normalized(),lift)
		upper=upper.slerp(heading*Vector3(-.39,-.90,-.18).normalized(),fold)
		lower=lower.slerp(heading*Vector3(.74,.29,-.60).normalized(),fold*fold)
		arm=arm.slerp(upper,guide)
		fore=fore.slerp(lower,guide)
		# Turn the palm in towards the ribs as the elbow comes down.
		wrist_frame=Basis(Vector3.UP,-1.15*fold*guide)
	if support>0.:
		# Use the chest's horizontal axes, so a low reach does not swing
		# the free hand across the spine. Flex the elbow toward the front.
		var angle:=atan2(-ribs.x.z,ribs.x.x)
		var heading:=Basis(Vector3.UP,angle)
		var reach:=footwork.lunge*foot_mix
		var sway:=sin(gait)*run*(1.-reach)
		var open:=deg_to_rad(33.+29.*reach+4.*sway)
		var upper:=Vector3(-sin(open),-cos(open),.09+.10*reach+.10*sway).normalized()
		var inside:=Vector3(0,.27,-1.).slide(upper).normalized()
		var flex:=deg_to_rad(64.-33.*reach-5.*sway)
		var lower:=upper*cos(flex)+inside*sin(flex)
		arm=arm.slerp(heading*upper,support)
		fore=fore.slerp(heading*lower,support)
		# Transport the wrist with the forearm instead of rolling it
		# around a fixed court axis as the player changes direction.
		wrist_frame=Basis(Vector3.UP,angle*support)
	skin_arm("L",down_axis(arm),wrist_frame*down_axis(wrist_frame.transposed()*fore))

func recovering_backhand()->bool:
	return footwork.back_turn_at>0. and strike_age<footwork.landing_ready

func pose(dt:float,jump_planned:=false,receive:=0.):
	elbow_hold=0.
	standing_pose(dt,jump_planned,receive)
	if dive!=null: dive.apply(self)
	# Use the motion clocks so pausing, slow motion and different render
	# rates all sample the same release. No pose history or per-vertex work.
	var power:=struck_power if stroke_time>=0. and strike_age<.515 else effort
	var swing_load:=smoothstep(-.19,-.054,stroke_time)*(1.-smoothstep(.021,.158,stroke_time))
	swing_load*=.24+.76*clampf(power,0.,1.)
	var knee_drive:=smoothstep(-.173,-.065,launch_time)*(1.-smoothstep(-.046,.043,launch_time))
	var toe_drive:=smoothstep(PUSH_START,-.010,launch_time)*(1.-smoothstep(.0,.069,launch_time))
	var extension:=0.
	if vertical_smash:
		extension=smoothstep(-.105,-.045,stroke_time)
		if landing_span>0.: extension*=1.-smoothstep(0.,.045,stroke_time-landing_span)
	shape.follow(true,dive.pose_mix if dive!=null else 0.,Shape.Crossover.sample(self),elbow_hold,
			Vector3(swing_load,knee_drive,toe_drive),extension)

func standing_pose(dt:float,jump_planned:bool,receive:float):
	clock+=dt
	# Preserve the exact contact pose for the physics step which hit the ball.
	var back_landing:=recovering_backhand()
	var timed_smash:=approaching and kind in [F.SMASH,F.KILL] and (jump_planned or (footwork.china_jump and not footwork.struck))
	var follow:=back_landing or (strike_age<.515 and not timed_smash and not (approaching and time_to<.22))
	var t:float=strike_age if follow else (-time_to if approaching else -1.0)
	if missed_reach and not follow:
		# A miss still has momentum. Unload the reaching arm and hips
		# while the final step settles, even after scoring has stopped.
		t=-time_to
		time_to+=dt*1.6
	# The first frame of a second split still belongs to the balanced
	# plant. Blend into a late pickup instead of snapping the hips forward.
	if approaching and not follow and not timed_smash and footwork.replant and footwork.age<footwork.split_time:
		t=lerpf(minf(t,-.34),t,smoothstep(0.,footwork.split_time,footwork.age))
	# Start a late pickup from the actual guard. A short contact clock
	# alone must not put the hips and chest at full extension on key-down.
	var step_load:=1.
	var pickup:=approaching and not follow and not footwork.active and target.y<1.95 and dive==null and not jump_active and not jump_planned
	pickup_age=pickup_age+dt if pickup else 0.
	if pickup:
		var load_time:=clampf(pickup_age+time_to,.001,.15)
		step_load=smoothstep(.0,load_time,pickup_age)
		t=minf(t,lerpf(-.36,0.,step_load))
	var h:=struck_hand if follow else hand
	var shot:=struck_kind if follow else (F.SERVE if serving and not approaching else kind)
	if (landing_span>0. if follow else jump_planned):
		shot=jump_stroke(shot)
	if not follow and approaching and shot==F.SMASH and not jump_planned and not jump_active and -t<=smash_lead and smash_lead<SWING_LEAD:
		t*=SWING_LEAD/smash_lead
	var high_clear:=shot==F.CLEAR
	# Remember the high clear before mapping the shared overhead phases.
	if shot==F.FLAT_CLEAR: shot=F.CLEAR
	if shot==F.HIGH_LIFT: shot=F.LIFT
	# A late block starts at the guard. Fit the chest turn and arm reach
	# into the available time without cutting into the last wrist turn.
	var short_block:=approaching and not follow and shot==F.BLOCK and footwork.active and (side<0 or footwork.defense)
	if short_block and t<-.047:
		var window:float=footwork.age-t
		if window<.33:
			t=lerpf(-.33,-.047,footwork.age/(window-.047))
	stroke_time=t
	stroke_hand=h
	var point:=hit if follow else target
	if (approaching or missed_reach) and not follow and footwork.active and not footwork.china_jump:
		var bounded:=Footwork.flat(point-weight_offset).limit_length(reach_radius)+weight_offset
		point.x=bounded.x
		point.z=bounded.z
	var power:=struck_power if follow else effort
	var style:=Stroke.family(point,shot)
	if shot==F.DRIVE and footwork.malay_jump and (follow or (approaching and not footwork.struck)):
		style=Stroke.OVERHEAD
	current_style=style
	var overhead:=style==Stroke.OVERHEAD
	var close_load:=0.
	if adjustment!=null and adjustment.overhead_hand!=0 and not follow and not jump_planned and not jump_active:
		close_load=smoothstep(.06,.92,adjustment.age/adjustment.duration)
		if not approaching:
			h=adjustment.overhead_hand
			overhead=true
	var lateral_chasse:=approaching and footwork.lateral_chasse()
	var lateral_load:=0.
	if lateral_chasse and not follow and overhead and not jump_planned:
		lateral_load=smoothstep(.16,.92,footwork.distance/maxf(.01,footwork.length))
	var high_back:=overhead and h<0
	var back_takeoff:=high_back and approaching and not follow and (jump_planned or launch_time>-.5)
	around_head=overhead and h>0 and point.x<-.001 and (approaching or follow)
	var under:=style==Stroke.UNDER or style==Stroke.TOUCH
	var service:=style==Stroke.SERVICE
	var serve_stance:=0.
	if service and (serving or follow):
		serve_stance=1.-smoothstep(.18,.47,t) if follow else 1.
	var high_serve:=shot==F.SERVE and (serving or approaching or follow)
	var serve_mix:=0.
	if high_serve:
		serve_mix=1.-smoothstep(.18,.47,t) if follow else smoothstep(0.,1.,serve_draw)
		if approaching: serve_mix=maxf(serve_mix,smoothstep(-Stroke.SERVE_SWING-Stroke.SERVE_DRAW,-Stroke.SERVE_SWING,t))
	# Keep the hitting shoulder planted through the axial release.
	# Feet, shuttle and arm retain their own real clocks.
	var smash:=shot==F.SMASH and overhead and h>0
	if not follow and not jump_active: vertical_smash=false
	var shoulder_time:=t
	if follow and not service:
		var hold:=.042 if h<0 else .056
		var resume:=.175
		if smash and landing_span>0.:
			shoulder_time=minf(t,Stroke.JUMP_SMASH_RELEASE)
		shoulder_time*=smoothstep(hold,resume,shoulder_time)
		t*=smoothstep(hold,resume,t)
	readiness=move_toward(readiness,prep,dt*5.4)
	var half_side:=overhead and h>0 and shot in [F.CLEAR,F.SMASH,F.SLICE]
	var land:=strike_age-landing_span
	# Jump clears and smashes share the leg drive. Keep the last stride
	# until the rear foot arrives, and leave China jump footwork intact.
	var taking_off:=launch_time>-.39 and (launch_time<0. or position.y>0.)
	var raising:=overhead and h>0 and not follow and approaching and t<0. and taking_off
	var goal:=smoothstep(-.39,LOAD_START,launch_time) if raising else 0.
	var rear_step:=footwork.active and footwork.rear_forehand and not footwork.planted and not footwork.china_jump
	var jump_step:=rear_step and jump_planned and approaching and not follow and launch_time<0.
	if jump_step and footwork.jump_plant_height==0.:
		goal=0. # Let the stride finish placing the right shoe.
	elif rear_step:
		goal=minf(goal,footwork.finish)
	var set_smash:=smash and jump_planned and not follow and not footwork.china_jump
	var standing_load:=set_smash and not rear_step and raising and launch_time<0.
	if standing_load and footwork.jump_plant_height==0.:
		# A stationary jump starts at the current hip height, even when
		# the command arrives after the racket has already been raised.
		footwork.jump_plant_height=rig.get_bone_pose_position(bones["Hip"]).y
		footwork.jump_plant_age=footwork.age
	if not jump_step and not standing_load: footwork.jump_plant_height=0.
	launch_weight=move_toward(launch_weight,goal,dt*10.)
	var jump_legs:=launch_weight
	if follow: jump_legs=1.-smoothstep(.42,.51,strike_age) if landing_span>0. and h>0 else 0.
	var smash_air:=jump_legs if smash else 0.
	var lateral_jump:=footwork.china_jump and footwork.active
	var china:=lateral_jump and not footwork.straight_jump
	var setting:=overhead and h>0 and t<0. and (approaching or not footwork.struck)
	# Space retimes contact mid-stride. Carry both shoulders and the
	# bent arm into the draw without returning to the neutral guard.
	if not china or not setting:
		china_carry=null
	elif china_carry==null:
		var thorax:int=bones.Thorax
		var previous:=rig.get_bone_global_pose(thorax).basis*rest[thorax].transposed()
		china_carry_yaw=previous.get_euler().y
		china_carry=Stroke.Chain.new(elbow_position-shoulder_position,grip_position-elbow_position,sweet_spot-grip_position,last_twist)
		china_carry_time=t-dt
	if split_stance>0. and (strike_age>.43 or landing_span==0.) and (run>.02 or approaching):
		split_stance=move_toward(split_stance,0.,dt*5.)
	var weight:=1.0-smoothstep(.16,.46,t) if follow else readiness
	# Hip leads the shoulder. Settle the torso before the forearm release.
	var unwind_chest:=smoothstep(-.173,-.051,t)
	var release:=.72*unwind_chest+.28*smoothstep(.02,.145,t)
	var drive:=smoothstep(-.17,-.052,t)*(1.0-smoothstep(.02,.225,t))
	var twist:=(-1.03 if h==1 else 0.) if overhead else (-.57 if h==1 else 1.12)
	if service: twist=-.46
	var final_yaw:=.77 if h==1 else (0. if high_back else .83)
	if under: final_yaw=.33 if h==1 else 1.16
	# A short block uses a quiet torso. A clear loads the same way as
	# a smash but extends upward instead of folding across the body.
	var action:=smoothstep(-.33,-.19,t)*(1.-smoothstep(.09,.34,t))
	var load:=action*(1.-smoothstep(-.19,-.052,t))
	var finish:=smoothstep(.02,.16,t)*(1.-smoothstep(.18,.41,t))
	# End the shoulder turn with the swing. The hip and landing still
	# follow the full leg cycle while the arm hangs beside the thigh.
	var shoulder_finish:=smoothstep(.02,.16,shoulder_time)*(1.-smoothstep(.18,.41,t))
	var side_drive:=struck_drive if follow else (approaching and prepared_drive and h>0 and shot==F.DRIVE)
	var open_drive:=smoothstep(-.205,-.117,t)*(1.-smoothstep(-.110,-.048,t)) if side_drive else 0.
	var compact:=shot in [F.NET,F.CROSS,F.BLOCK,F.SHORT,F.KILL,F.PUSH]
	if compact:
		var scale:=.38 if shot!=F.KILL else .56
		twist*=scale
		final_yaw*=scale
	elif shot==F.DRIVE:
		twist*=.78
		final_yaw*=.67
	if shot==F.DROP: final_yaw*=.64
	elif shot==F.SLICE: final_yaw*=.84
	var yaw:=lerpf(twist,final_yaw,release)*weight
	var hip_set:=twist*.52*weight
	var chest_set:=twist*weight
	if half_side:
		# Local -Z faces the net. A negative yaw leads with the left
		# shoulder, matching the staggered feet for either court end.
		var stance:=smoothstep(0.,.84,weight)
		hip_set=-deg_to_rad(30.)*stance
		chest_set=-deg_to_rad(43.)*stance
		# Blend the clear back onto its normal strike path. The smash
		# uses its own release timing below.
		if not smash: yaw+=(chest_set-twist*weight)*(1.-unwind_chest)
	var pelvis_yaw:=lerpf(hip_set,final_yaw*.64*weight,smoothstep(-.215,-.062,t))
	var rear_support:=0.
	# Let the hips unwind first, keeping the hitting shoulder behind
	# until the elbow comes up. Do not lock the chest after impact.
	if smash:
		# Keep the side-on guard while the leg solver takes over from
		# the last step. Release the shoulders only on the way up.
		if set_smash and rear_step and raising:
			var hold:=1.-smoothstep(PUSH_START,.070,launch_time)
			chest_set=lerp_angle(chest_set,-deg_to_rad(80. if footwork.left_cross else 72.),hold)
		var uncoil:=lerpf(smoothstep(-.199,-.051,t),smoothstep(-.211,-.042,t),smash_air)
		if footwork.malay_jump:
			pelvis_yaw=lerpf(hip_set,final_yaw*.64*weight,smoothstep(-.208,-.068,t))
			uncoil=smoothstep(-.162,-.025,t)
		elif china:
			# Hold the side-on draw during the rise. The hips lead the
			# hitting shoulder into the last part of the swing.
			chest_set-=.24*smoothstep(-.52,-.30,t)
			uncoil=smoothstep(-.175,-.037,t)
		var turn:=smoothstep(-.02,.168,shoulder_time)
		yaw=lerpf(chest_set,.266*weight,uncoil)+.50*turn*weight
		var hip_turn:=.13*smoothstep(-.245,-.135,t)*(1.-smoothstep(-.126,-.048,t))
		var jump_turn:=.15*smoothstep(-.254,-.149,t)*(1.-smoothstep(-.14,-.048,t))
		pelvis_yaw+=lerpf(hip_turn,jump_turn,smash_air)
	var roll:=(-.115*weight+.43*drive) if overhead else -.07*weight
	var shoulder_lift:=drive
	if smash and follow and landing_span>0. and stroke_time>Stroke.JUMP_SMASH_RELEASE:
		# Level the shoulders from the release pose. The normal wind-down
		# loses the clavicle lift before the torso finishes its side bend.
		var settle:=1.-smoothstep(Stroke.JUMP_SMASH_RELEASE,.34,stroke_time)
		var at_release:=1.-smoothstep(.02,.225,shoulder_time)
		shoulder_lift=at_release*settle
		roll=(-.115+.43*at_release)*settle
	var lean:=lerpf(-.15,.095-.31*release,weight) if overhead else -.16-.24*weight
	var tall:=0.
	if smash:
		var standing:=smoothstep(-.178,-.105,t)*(1.-smoothstep(-.10,-.05,t))
		var extension:=smoothstep(-.182,-.105,t)*(1.-smoothstep(-.098,-.021,t))
		tall=lerpf(standing,extension,smash_air)
	lean=lerpf(lean,0.,tall)
	roll=lerpf(roll,.025,tall)
	# Weight transfer already moved the hips. Only the remaining distance
	# behind that support calls for a backward lean. Keep the racket target
	# in player-local coordinates so the strings still meet the shuttle.
	var contact_depth:=point.z
	var rear:=smoothstep(.02,1.15,contact_depth)*drive if not service else 0.
	if overhead and shot in [F.CLEAR,F.SMASH,F.SLICE]:
		contact_depth-=weight_offset.z
		rear=F.rear_reach(contact_depth)*drive
	var stretch:=smoothstep(.82,1.5,Vector2(point.x,point.z).length())*drive if not service else 0.
	var reach_weight:=maxf(rear,stretch)
	if reach_weight>0:
		# Rotate the hitting shoulder toward a wide ball. Positive pitch
		# brings the chest back for a late overhead contact.
		var turn:=atan2(-point.z,point.x)
		yaw=lerp_angle(yaw,turn,reach_weight*.71)
		roll=lerpf(roll,-.31*point.x,stretch)
		lean=lerpf(lean,clampf(.53*contact_depth,-.74,.65),reach_weight)
	# A high backhand is played with the back to the net. Keep player
	# coordinates fixed so the contact, footwork and camera agree.
	var turn_in:=maxf(smoothstep(-.54,-.195,t),maxf(close_load,lateral_load)) if high_back else 0.
	# Let the approach own the backhand turn. Keep the foot planted
	# through impact even when the shuttle takes longer to descend.
	if high_back and footwork.turn_step and (approaching or follow):
		turn_in=footwork.rear_pivot
	var turn_out:=smoothstep(.038,.375,t)
	if follow and footwork.backhand_ready>0.:
		turn_out=smoothstep(.038,footwork.backhand_ready,strike_age)
	if back_takeoff:
		# Complete the turn on the ground, before the final push. A
		# retreat that already turned the hips need not turn them twice.
		turn_in=maxf(turn_in,smoothstep(-BACKHAND_TURN-BACKHAND_PLANT,-BACKHAND_PLANT,launch_time))
	elif back_landing:
		turn_in=1.
		turn_out=smoothstep(footwork.back_turn_at,footwork.landing_ready,strike_age)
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
		if footwork.malay_jump:
			var lateral:=smoothstep(.35,1.45,-footwork.malay_velocity.x)
			var moment:=stroke_time if follow else t
			across=maxf(across,.78*lateral*smoothstep(-.164,-.072,moment)*(1.-smoothstep(.068,.25,moment)))
		yaw=lerp_angle(yaw,.20,across)
		roll=lerpf(roll,.81,across)
		lean=lerpf(lean,clampf(contact_depth*.38,-.47,.42),across)
	if service: lean=-.14
	if not high_back:
		match shot:
			F.SMASH:
				lean+=.105*load*(1.-tall)-.31*shoulder_finish
				yaw+=.21*h*shoulder_finish
			F.CLEAR:
				lean+=.15*load+.085*drive
				roll+=.045*drive
			F.DROP:
				lean+=.08*load-.04*finish
			F.SLICE:
				lean+=.105*load-.135*finish
			F.LIFT:
				lean-=.12*load
				lean+=.16*finish
			F.DRIVE: lean+=.13*action
			F.KILL: lean-=.20*drive
			F.NET,F.CROSS,F.BLOCK: lean-=.09*action
	var low:=clampf(1.1-point.y,0,.91)*drive if under else 0.0
	# The legs own the descent on a running pickup. Reserve the full
	# compression for the receiving knee, after the racket foot advances.
	var chasing:=(dive==null and not follow and not footwork.struck and (approaching or missed_reach)
			and footwork.net and not footwork.defense and not footwork.china_jump and not jump_active and not jump_planned)
	var loaded:=smoothstep(.08,.79,footwork.reach_phase) if chasing and not footwork.planted else 1.
	if chasing:
		# Reaching the end of the stride is not enough when the shuttle
		# is still metres away. Keep running over the feet on a miss.
		var gap:=Footwork.flat(target-weight_offset).length()
		loaded*=1.-smoothstep(reach_radius,reach_radius+.62,gap)
		low*=loaded
		lean=lerpf(-.13,lean,.24+.76*loaded)
		roll*=.35+.65*loaded
	lean-=low*.43*(1.-rear)
	# As the arm follows through, let the rib cage straighten with the
	# hips. Keep the exact contact frame and the next preparation intact.
	if follow and footwork.balance_extra>0.:
		var end:=minf(.49,footwork.push_at())
		var peak:=minf(.155,end*.5)
		var settle:=smoothstep(.025,peak,t)*(1.-smoothstep(peak,end,t))
		lean+=footwork.balance_shift.z*1.25*settle
		roll-=footwork.balance_shift.x*settle
	var jump:=maxf(0,point.y-2.24)*drive if overhead and side<0 and launch_time<-.33 else 0.0
	# Carry the pelvis over the feet while waiting and travelling. Choosing
	# a stroke early should not hold the legs in the strike's loading pose.
	var upright:=1.-smoothstep(-.41,-.16,stroke_time)
	if follow: upright=smoothstep(.12,.42,strike_age)
	if service: upright=1.-serve_stance
	if raising: upright*=1.-launch_weight
	if footwork.active and (footwork.diagonal_front or footwork.malay_pad):
		# The split still needs a loaded knee for a forward reach or pivot.
		upright*=1.-footwork.load
	if footwork.contact_delay>0. and not follow and not raising:
		# The final stride already loads the legs. Keep the running
		# height through preparation and release it as the foot plants.
		var carry:=smoothstep(.22,.58,footwork.distance)*(1.-smoothstep(-.16,-.04,t))
		upright=maxf(upright,carry)
	var breathing:=lerpf(.013,.006,upright)*sin(3.9*clock)
	var hip:=Vector3(.064*h*weight,lerpf(.808,.893,upright)+breathing,0)
	lean=lerpf(lean,-.105,upright*.75)
	# A late jump order can arrive partway through the load. Ease into
	# the bend from the current stance instead of dropping in one frame.
	var bend:=knee_bend*smoothstep(0.,.5,launch_weight) if raising else knee_bend
	hip.y+=jump-bend+.099*drive-lerpf(.078,.027,upright)*weight-.285*low
	hip.z+=weight*(lerpf(.072,.036,upright)-.134*release)-.028*upright
	hip.x+=drive*clampf(point.x*.21,-.23,.23)
	if overhead: hip.y+=.014*drive
	# Load the racket leg before the pelvis unwinds, then brake on
	# the opposite leg. Keep the elbow stable until after impact.
	if overhead and h>0 and not compact:
		var push:=1. if shot==F.SMASH else (.78 if shot==F.CLEAR else .48)
		hip+=Vector3(.087,-.065,.066)*load*push
		hip+=Vector3(-.135,-.052,-.13)*finish*push
	elif under or compact:
		var sink:=.09 if shot==F.LIFT else .054
		hip.y-=sink*action
		hip.z-=.09*action*(1.-rear)
	elif shot==F.DRIVE:
		hip.y-=.048*action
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
	# A nearby net shot may need only a small step from the ready
	# stance. Don't replace the saved travel with a full forward fold.
	var short_pickup:=0.
	if under and not service and (not footwork.active or footwork.planted) and point.z<-.12:
		var gap:=Footwork.flat(point).length()
		var front:=1.-smoothstep(2.18,Footwork.NET_DEPTH,absf(position.z*side+point.z))
		short_pickup=front*(1.-smoothstep(.12,.37,gap-net_arm_space(point.y)))
		hip.z+=.11*short_pickup*action
		lean+=.19*short_pickup*action
	# Shift the pelvis over the loaded foot before pushing off. A pickup
	# rotates the racket hip toward the contact, never the hit target.
	if footwork.active and footwork.defense and footwork.struck:
		footwork.defense_feet(maxf(footwork.impact_at,footwork.age)+strike_age)
	elif footwork.active and footwork.struck and footwork.close_at_hit>=0.:
		footwork.close_net(footwork.close_at_hit+strike_age,Vector3.ZERO)
		footwork.gather_net(strike_age,struck_kind)
	var clear:=0.
	var standing_smash:=0.
	if (high_clear or smash) and overhead and h>0 and not around_head and not footwork.china_jump and not jump_planned and not jump_active and jump_legs==0.:
		# Leave stretched interceptions to the reach solver. The last
		# retreating step owns the feet until the stance is established.
		# Match the lift from the carrying guard. The uncommitted
		# confirmation step stops at -.44 and is shared by all shots.
		var plant_mix:=smoothstep(-.43,-.31,stroke_time)
		if rear_step and not follow: plant_mix*=smoothstep(.65,1.,footwork.finish)
		var gap:=Footwork.flat(point-weight_offset).length()
		if smash: standing_smash=plant_mix*(1.-smoothstep(1.,1.34,gap))
		else: clear=plant_mix*(1.-smoothstep(.72,1.06,gap))
	if footwork.active and footwork.exchange:
		footwork.exchange_feet(self,strike_age,clear+standing_smash)
	elif footwork.active and (not approaching or (footwork.struck and footwork.defense)) and strike_age>footwork.release_at():
		# A close reply can start its arm preparation on the old
		# support. Keep unloading that leg until the new stance takes over.
		footwork.release(dt)
		if footwork.china_jump and not footwork.active:
			launch_time=-1.
			knee_bend=0.
	clear*=1.-smoothstep(.165,.39,stroke_time)
	standing_smash*=1.-smoothstep(.165,.39,stroke_time)
	# Use the planned apex, not the instantaneous height. Even a full
	# jump passes through the low range twice. China jumps already push
	# off one foot and keep their own lateral support anchors.
	var single_push:=0.
	if smash and not lateral_jump and not footwork.malay_jump and (set_smash or (follow and landing_span>0.)):
		var rise:=landing_span if follow else launch_time-stroke_time
		var height:=.5*JUMP_G*rise*rise
		single_push=jump_legs*(1.-smoothstep(.34,.45,height))*(1.-smoothstep(.056,.15,stroke_time))
	foot_mix=footwork.amount*(1. if lateral_jump or (approaching and follow) else 1.-jump_legs) if footwork.active else 0.
	if footwork.exchange and footwork.active:
		if landing_span>0.: foot_mix=footwork.amount*smoothstep(-.102,0.,land)
		if footwork.malay_jump: foot_mix=footwork.amount*smoothstep(-.205,-.01,land)
		hip.x=lerpf(hip.x,-.035 if vertical_smash else -.094,foot_mix*smoothstep(.0,footwork.support_at,strike_age))
		if footwork.rear_load>0.:
			# Stay over the rear (left) leg through the catch. Bring the
			# ribs upright as the centre moves back between both feet.
			var catch:=footwork.rear_load*foot_mix*(1.-smoothstep(.045,footwork.push_at()-landing_span,land))
			hip+=Vector3(-.024,-.035,.085)*catch
			lean+=.35*catch
		if footwork.malay_jump:
			var catch:=foot_mix*footwork.scissor_width
			var transfer:=smoothstep(.0,footwork.scissor_delay+.06,land)
			hip.x=lerpf(hip.x,lerpf(-.135,.063,transfer),catch)
			hip.z=lerpf(hip.z,.08-.14*transfer,catch)
			lean+=.17*catch*(1.-transfer)
			roll+=.12*catch*(1.-transfer)
	if back_landing:
		foot_mix=0.
	elif back_takeoff and footwork.turn_step:
		foot_mix*=1.-smoothstep(-.23,-.065,launch_time)
	elif high_back and not footwork.net and not footwork.turn_step and not (approaching and follow): foot_mix*=1.-smoothstep(.05,.83,pivot)
	if not footwork.struck or approaching: recovery.active=false
	if recovery.active:
		hip.y+=recovery.spring_height()
	elif adjustment==null and not (footwork.active and approaching):
		hip.y+=run*(.007+.027*cos(2.*gait-.39))*(1.-foot_mix)
	if foot_mix>0.:
		var pressure:=footwork.load*foot_mix
		# The gameplay reach centre advances faster than the pelvis on
		# push-off. Keep it independent of the planted animation.
		if not footwork.struck:
			hip-=weight_offset*foot_mix*(1.-smoothstep(-.30,-.11,t))
		# Shift toward the bent lead knee and keep the drive leg soft.
		var shift:=footwork.split_foot(footwork.push)*.29
		if footwork.shared_support>0.: shift=shift.limit_length(.085)
		if footwork.diagonal_front:
			# Sit back enough that the leading shin stays behind the toe.
			var transfer:=.10 if footwork.push>0 else .09
			shift=Footwork.flat(footwork.split_foot(-footwork.push)).normalized()*transfer
			shift+=Vector3.BACK.rotated(Vector3.UP,footwork.opening_pelvis)*.115
		hip.x=lerpf(hip.x,shift.x,pressure)
		hip.z=lerpf(hip.z,shift.z,pressure)
		hip.y+=footwork.bounce*foot_mix
		# Fade the idle motion so the same footfall always gets the same lift.
		var chasse:=footwork.pattern==Footwork.CHASSE and not (footwork.left_pivot or footwork.turn_step)
		if not follow and not footwork.china_jump and (footwork.long_cross or footwork.left_cross or chasse):
			hip.y-=breathing*smoothstep(0.,.44,footwork.distance)*(1.-footwork.finish)*foot_mix
		if footwork.side_load>0.:
			# Sink over the receiving leg without moving the reach circle.
			var brace:=footwork.side_load*foot_mix*(1.-drive)
			var support:=footwork.direction*.086+Vector3(.0,.670,.055)
			hip=hip.lerp(support,brace)
			pelvis_yaw=lerp_angle(pelvis_yaw,.23*footwork.push,brace)
		var orient:=footwork.orientation*foot_mix*(1.-pivot)
		pelvis_yaw=lerp_angle(pelvis_yaw,footwork.opening_pelvis,orient)
		yaw=lerp_angle(yaw,footwork.opening_yaw,orient)
		if china_carry!=null:
			yaw=lerp_angle(china_carry_yaw,yaw,smoothstep(-.52,-.32,t))
		if footwork.lateral_pass and not footwork.struck and not footwork.china_jump:
			# Carry one small turn into the travel, through both footfalls.
			var carry:=smoothstep(.0,.72,footwork.distance)*foot_mix*(1.-drive)
			pelvis_yaw-=.085*carry
			hip.x-=.027*footwork.push*carry
		# Tip the spine into the net pickup as the feet open. The lunge
		# and striking pose take over without shifting either ankle.
		if footwork.net and not footwork.parallel:
			lean-=deg_to_rad(7.)*orient*(1.-drive)
		# After contact the scissor still owns the ankles. Its old
		# approach must never wind the trunk up again as follow ends.
		var retreat:=not follow and not footwork.struck
		if footwork.rear_forehand and retreat:
			var align:=foot_mix*(1.-smoothstep(-.32,-.115,t))
			var sway:=.086*(footwork.swing[0]-footwork.swing[1])*(1.-footwork.finish)
			var chest_align:=align
			var hip_angle:=66.
			var shoulder_angle:=72.
			if footwork.long_cross or footwork.left_cross: sway*=.46
			if footwork.left_cross:
				hip_angle=lerpf(79.,74.,footwork.finish)
				shoulder_angle=lerpf(85.,80.,footwork.finish)
				sway*=.52
			if footwork.left_pivot:
				# Follow the pad diagonally over the left forefoot. Ease
				# into the normal overhead stance before the swing.
				var settle_pivot:=smoothstep(footwork.pivot_end,footwork.length,footwork.distance)
				var diagonal:=rad_to_deg(footwork.pivot_angle)*(1.-settle_pivot)
				hip_angle+=minf(36.,diagonal*1.25)
				shoulder_angle+=minf(90.-shoulder_angle,diagonal*.72)
				# Hold the loaded stance until the stroke unwinds it once.
				var pivot_mix:=foot_mix*footwork.pivot_weight
				var rise:=.084 if footwork.left_cross else .043
				hip=hip.lerp(footwork.pivot_hip+Vector3.UP*(rise*upright),pivot_mix)
				sway*=smoothstep(footwork.pivot_end,footwork.pivot_end+.28,footwork.distance) if footwork.left_cross else 0.
				align=foot_mix*(1.-smoothstep(-.255,-.14,t))
				chest_align=foot_mix*(1.-smoothstep(-.219,-.104,t))
			pelvis_yaw=lerp_angle(pelvis_yaw,-deg_to_rad(hip_angle)+sway,align*footwork.hip_turn)
			yaw=lerp_angle(yaw,-deg_to_rad(shoulder_angle)+sway*.54,chest_align*footwork.shoulder_turn)
			rear_support=footwork.rear_transfer*align*footwork.hip_turn*(1.-footwork.pivot_weight)
			hip-=Footwork.across(footwork.route)*(.016*rear_support)
			pelvis_yaw-=.048*rear_support
		elif footwork.rear and retreat:
			var turn:=footwork.turn*(1.-pivot)*foot_mix
			pelvis_yaw=lerp_angle(pelvis_yaw,turn*.77,clampf(absf(turn),0.,1.))
			yaw=lerp_angle(yaw,turn,clampf(absf(turn),0.,1.))
		if footwork.rear_forehand and not footwork.planted and retreat:
			# Load the right leg, then let the stroke or take-off transfer weight.
			var set_right:=footwork.finish*foot_mix*(1.-smoothstep(-.30,-.13,t))
			hip.x=lerpf(hip.x,.094,set_right)
			var rear_depth:=.093 if jump_step else lerpf(.093,.055,upright)
			hip.z=lerpf(hip.z,rear_depth,set_right)
		if jump_step and footwork.jump_plant_height==0.:
			# Carry the height of the last travelling stride into the
			# plant. Once the final shoe swings, only allow compression.
			var previous:=rig.get_bone_pose_position(bones["Hip"]).y
			var travel:=footwork.distance/maxf(.01,footwork.length)
			var carry:=smoothstep(.42,.70,travel)
			hip.y=lerpf(hip.y,.868,carry)
			if carry>0.:
				hip.y=minf(hip.y,previous+dt*1.1)
		var forward:=footwork.lunge*foot_mix
		if forward>0.:
			var heading:=footwork.defense_heading() if footwork.defense else Footwork.yaw(footwork.reach)
			pelvis_yaw=lerp_angle(pelvis_yaw,heading+.64,forward)
			if footwork.defense:
				# Turn the racket shoulder into a cross-body reach. Turning
				# the trunk early leaves the hips behind the landing heel.
				var turn:=smoothstep(.0,.83,footwork.lunge)*foot_mix
				yaw=lerp_angle(yaw,heading+.62,turn)
				lean=lerpf(lean,-.54-.16*low,turn)
				roll=lerpf(roll,.12,turn)
			else:
				yaw=lerp_angle(yaw,heading+.32,forward*.74)
				lean=lerpf(lean,-.39-.20*low,forward)
			# Avoid stacking the reach shift and the last stride in mid-air.
			hip-=weight_offset*.65*footwork.lunge*(1.-footwork.lunge)*foot_mix
			var center:=weight_offset*.39+footwork.reach*(.066+footwork.net_extension-footwork.net_trim)
			# Let the shin reach forward before loading the front knee.
			center-=footwork.reach*(.098*footwork.heel_roll)
			if footwork.closing:
				# Let the knee and racket lead the pelvis through the last
				# stride. Do not rush over the heel and then sit back.
				center-=footwork.reach*(.115*(1.-smoothstep(.43,.69,footwork.elapsed_close/footwork.duration)))
			center.y=.633-.11*low+.048*footwork.heel_roll-.033*footwork.cushion
			# Let the pelvis travel over the braced knee while the shoe stays fixed.
			if footwork.struck and footwork.brake_extra>0.:
				var decel:=footwork.braking_offset(strike_age)-footwork.contact_offset
				var braking:=1.-smoothstep(.0,.6,footwork.recovery)
				center+=decel*.37*braking
				if footwork.close_at_hit>=footwork.duration:
					# An early plant still carries the incoming body weight.
					center+=footwork.balance_shift*(.22*braking*smoothstep(.0,.085,strike_age))
				center.y-=.22*decel.length()*braking
			var push_back:=smoothstep(.0,.53,footwork.recovery)
			if footwork.close_at_hit>=0.: push_back=footwork.recovery
			var recoil:=.195 if footwork.close_at_hit>=0. else .112
			center-=footwork.reach*(recoil*push_back)
			center.y+=.088*push_back
			hip=hip.lerp(center,forward)
			# Carry the hips with the last stride even without a selected
			# shot. Otherwise a long plant pulls the heel off the floor.
			var socket:=hip+Vector3.RIGHT.rotated(Vector3.UP,pelvis_yaw)*.109
			var gap:=Footwork.flat(footwork.shoes[1]-socket)
			var stride_limit:=.61 if footwork.defense else .575+.035*smoothstep(0.,.24,footwork.recovery)
			if footwork.close_at_hit>=0.: stride_limit=.575+.081*footwork.recovery
			hip+=(gap-gap.limit_length(stride_limit))*smoothstep(.45,.80,footwork.lunge)*foot_mix
		# Flex at the hip to avoid pulling a planted ankle off the court.
		for i in 2:
			var socket:=hip+Vector3.RIGHT.rotated(Vector3.UP,pelvis_yaw)*(.109 if i==1 else -.109)
			var ankle:Vector3=recovery.shoes[i] if recovery.active else footwork.shoes[i]
			var span:=Footwork.flat(socket-ankle)
			if i==0 and footwork.closing and not footwork.struck:
				# Keep the pelvis on the take-off side until the trailing
				# leg can reach. Folding the hips vertically here makes
				# them spring up a second time just before contact.
				var cross:=smoothstep(.0,.26,-footwork.reach.x)
				var hold:=1.-smoothstep(.48,.66,footwork.elapsed_close/footwork.duration)
				var ease:=(span.limit_length(.59)-span)*cross*hold*smoothstep(.05,.48,footwork.lunge)
				hip+=ease
				span+=ease
			# Brake the pelvis against the planted rear leg at the bottom
			# of a long net lunge, before the hip reaches its height floor.
			if i==0 and footwork.close_at_hit>=0. and footwork.struck:
				var limit:=sqrt(.834*.834-.21)
				hip+=(span.limit_length(limit)-span)*foot_mix
			var span2:=span.length_squared()
			# Two 42 cm segments at 140 degrees leave room to brake.
			# Lower the pelvis into a long plant without moving the heel.
			var limit:=.834
			if i==1:
				limit=lerpf(limit,.84*sin(deg_to_rad(70.)),smoothstep(.55,.85,footwork.lunge))
			var ceiling:=ankle.y+sqrt(maxf(.21,limit*limit-span2))
			# Ease into the extension limit without lifting a planted ankle.
			var soften:=maxf(0.,.056-absf(hip.y-ceiling))
			var height:=minf(hip.y,ceiling)-soften*soften/(4.*.056)
			hip.y=lerpf(hip.y,height,foot_mix)
		if jump_step and footwork.finish>0. and footwork.jump_plant_height==0.:
			var previous:=rig.get_bone_pose_position(bones["Hip"]).y
			hip.y=minf(hip.y,previous)
			if footwork.finish>.85 and footwork.shoes[1].y<=Footwork.FLOOR+.002:
				footwork.jump_plant_height=hip.y
				footwork.jump_plant_age=footwork.age
	# Open the chest over the lunge without moving the planted feet.
	if side_drive:
		var close:=smoothstep(-.114,-.048,t)*(1.-smoothstep(.061,.248,t))
		yaw=lerpf(yaw,-.21,close)
	yaw=lerpf(yaw,-.58,open_drive)
	lean=lerpf(lean,-.075,open_drive)
	var step_drive:=Vector3.ZERO
	var step_swing:=0.
	var step_guard:=0.
	var backhand_carry:=0.
	if overhead and h>0 and (lateral_load>0. or close_load>0.):
		step_guard=maxf(lateral_load,close_load)
		# Turn during the gather. Leave the release and impact unchanged.
		var hold:=step_guard*(1.-smoothstep(-.30,-.20,t))
		pelvis_yaw=lerp_angle(pelvis_yaw,-.52,hold)
		yaw=lerp_angle(yaw,-.78,hold)
	adjustment_weight=0.
	if adjustment!=null and not jump_active:
		adjustment_weight=smoothstep(.05,.18,time_to)*(1.-jump_legs) if approaching else 1.
		if footwork.finishing_step:
			adjustment_weight=1.-smoothstep(0.,.12,adjustment.age-adjustment.duration)
		elif adjustment.quick and approaching:
			adjustment_weight=smoothstep(.0,.078,time_to)*(1.-jump_legs)
		hip.y+=adjustment.bounce*adjustment_weight
		# Let the hips lead the turn. The shoulders balance the push and
		# give way to the racket preparation as soon as it takes over.
		var balance_mix:=adjustment_weight*(1.-weight)
		step_drive=adjustment.drive*balance_mix
		step_swing=adjustment.counter*balance_mix
		if adjustment.malay and not follow and h>0:
			# Even a drive selected mid-turn must inherit the planted
			# stance. Fade the raised guard as the flat swing takes over.
			var hold:=1.-smoothstep(-.30,-.20,t)
			if not overhead: step_guard=close_load*hold
			pelvis_yaw=lerp_angle(pelvis_yaw,adjustment.twist,hold)
			yaw=lerp_angle(yaw,adjustment.turn,hold)
			if adjustment.path.from_backhand:
				# Keep spine interpolation on one side of the angle wrap.
				yaw=pelvis_yaw+angle_difference(pelvis_yaw,yaw)
				backhand_carry=(1.-adjustment.path.shoulder_turn)*hold
		elif close_load<=0. or not overhead:
			pelvis_yaw+=adjustment.twist*balance_mix
			yaw+=adjustment.turn*balance_mix
		roll-=.10*step_drive.x-.045*step_swing
		lean-=.09*step_drive.length()-.05*step_drive.z
	var waist:=Basis(Vector3.UP,pelvis_yaw)
	if rear_support!=0.: waist*=Basis(Vector3.BACK,-.037*rear_support)
	# Arch peaks between hip drive and elbow lift. The rib cage closes
	# after release. The final 52 ms still use the exact contact triangle.
	var air:=smoothstep(.0,.21,position.y)
	# Bring the racket shoulder under the shuttle as the hips release.
	# The hand can then turn square without flexing the wrist.
	var transfer_weight:=0.
	if overhead and h>0:
		transfer_weight=smoothstep(-.104,-.052,t)*(1.-smoothstep(.02,.21,t))
		lean+=clampf((contact_depth+.10)*1.05,-.45,.28)*transfer_weight
	var bow:=0.
	var recoil:=0.
	var reach_up:=0.
	if overhead and h>0:
		var strength:=(1. if shot==F.SMASH else (.73 if shot==F.CLEAR else .52))*lerpf(.78,1.,power)
		if smash:
			bow=strength*smoothstep(-.34,-.192,t)*(1.-smoothstep(-.175,-.098,t))*(.62+.56*air)
			# Keep the pelvis up during extension. On landing load the
			# left foot first, then carry the weight onto the right.
			hip.y+=smash_air*(.105*load+.061*tall+.087*finish)
			if landing_span>0. and follow and not lateral_jump:
				var brake:=smoothstep(-.155,.0,land)*(1.-smoothstep(.006,.105,land))
				var transfer:=smoothstep(.014,.095,land)*(1.-smoothstep(.097,.172,land))*(1.-footwork.rear_load)
				var catch_shift:=Vector3(-.125,.028,.082)*brake+Vector3(.086,0,-.089)*transfer
				hip+=catch_shift*(.32 if vertical_smash else 1.)
		else:
			bow=strength*smoothstep(-.39,-.16,t)*(1.-smoothstep(-.145,-.052,t))*(.62+.56*air)
		if lateral_jump:
			var catch:=smoothstep(-.045,.075,land)*(1.-smoothstep(.075,.24,land)) if follow else 0.
			hip+=Vector3(.08,-.08,.047)*catch
		recoil=shoulder_finish*strength
		reach_up=load*(.72+.28*air)
		if raising:
			# The hip leads the ribs. Keep the root rising through the heel tuck
			# instead of dipping as the standing wind-up loses its support.
			var airborne_load:=launch_weight*smoothstep(-.32,-.213,t)*(1.-smoothstep(-.15,-.052,t))
			hip.y=lerpf(hip.y,.843,airborne_load)
			hip.z-=.096*airborne_load
			# Sit back over planted shoes, fold at the hips, then drive the
			# pelvis forward and up. Let the chest open only after toe-off.
			var plant_load:=launch_weight*(1.-smoothstep(.0,.13,launch_time))
			var flex:=knee_bend/LOAD_DEPTH
			var push:=smoothstep(PUSH_START,0.,launch_time)
			if not jump_step and not standing_load:
				hip.y=lerpf(hip.y,.883-knee_bend+.026*push,plant_load)
			hip.x=lerpf(hip.x,weight_offset.x+.014+.011*flex,plant_load)
			hip.z=lerpf(hip.z,weight_offset.z+.014+.045*flex,plant_load)
			if footwork.malay_jump:
				var support:=smoothstep(-.18,-.08,launch_time)*(1.-smoothstep(-.08,.05,launch_time))
				hip+=Vector3(.074,0.,.061)*support
			lean=lerpf(lean,-.245*flex,plant_load)
			var ascent:=launch_time/maxf(.20,launch_time-t)
			var open:=smoothstep(.0,.44,ascent)*(1.-smoothstep(-.174,-.105,t))
			var extension:=(1.20+.06*power) if smash else .98
			bow=lerpf(bow,extension*open,launch_weight)
			hip.z-=.033*open*launch_weight
		hip.z-=.062*bow
		hip.y+=.059*bow
		if (jump_step or standing_load) and footwork.jump_plant_height>0.:
			hip.y=planted_jump_height()
		if footwork.malay_jump and (raising or follow):
			var lengthen:=smoothstep(.014,.128,launch_time)*(1.-smoothstep(.032,.18,stroke_time))
			hip.y=lerpf(hip.y,.902,lengthen)
		if china:
			# Keep the pelvis between the opening legs while the shoulder
			# reaches out. Gather again before loading the right landing.
			var extend:=smoothstep(.015,.18,launch_time)*(1.-smoothstep(-.135,.0,footwork.age-footwork.land_at))
			var catch:=smoothstep(.055,.29,stroke_time)
			hip=hip.lerp(Vector3(.063,.89,.012).lerp(Vector3(.096,.81,.054),catch),extend)
		pelvis_yaw+=.18*bow
		waist=Basis.from_euler(Vector3(-.085*bow,pelvis_yaw,.072*bow-.08*recoil))
	if single_push>0.:
		var support:=single_push*(1.-smoothstep(.0,.135,launch_time))
		var drive_up:=smoothstep(PUSH_START,.015,launch_time)
		var dip:=.035*smoothstep(LOAD_START,PUSH_START,launch_time)
		hip=hip.lerp(Vector3(.125,.836-dip+.154*drive_up,.125-.045*drive_up),support)
		lean=lerpf(lean,.045,support)
		lean=lerpf(lean,clampf(lean,-.24,.17),single_push)
		bow*=1.-.34*single_push
	if standing_smash>0.:
		# Rotate over a tall front support. The hitting arm reaches a
		# little farther forward than on a clear, without dragging the hips.
		var push:=smoothstep(-.235,-.085,stroke_time)
		var centre:=Vector3(.09,.835,.101).lerp(Vector3(.09,.915,-.085),push)
		centre.y-=.026*smoothstep(-.33,-.235,stroke_time)*(1.-push)
		centre.y-=.04*smoothstep(.055,.22,stroke_time)
		hip=hip.lerp(centre+.055*weight_offset,standing_smash)
		# Keep the shoulder steady through the existing forearm turnover.
		var torso:=standing_smash*(1.-smoothstep(.056,.165,stroke_time))
		lean=lerpf(lean,lerpf(.04,-.434,drive),torso)
		yaw=lerp_angle(yaw,.76,torso*drive)
		roll=lerpf(roll,-.113,torso*drive)
		pelvis_yaw=lerp_angle(pelvis_yaw,.12,standing_smash*drive)
		waist=waist.slerp(Basis(Vector3.UP,pelvis_yaw),standing_smash)
		bow*=1.-.69*standing_smash
	if clear>0.:
		# Let the rear leg extend before the elbow rises. Settle over
		# the front leg by the racket drop, not during pronation.
		var push:=smoothstep(-.225,-.083,stroke_time)
		var settle:=smoothstep(.055,.225,stroke_time)
		var centre:=Vector3(.093,.837,.094).lerp(Vector3(-.055,.912,-.097),push)
		centre.y-=.022*smoothstep(-.31,-.225,stroke_time)*(1.-push)
		centre+=Vector3(.042,-.044,.025)*settle
		hip=hip.lerp(centre+weight_offset,clear)
		lean=lerpf(lean,-.026-.047*push*(1.-smoothstep(.04,.13,stroke_time)),clear)
		roll=lerpf(roll,lerpf(-.025,.055,push),clear)
		bow*=1.-clear
		yaw=lerp_angle(yaw,.83,clear*smoothstep(-.18,-.076,stroke_time))
		pelvis_yaw=lerp_angle(pelvis_yaw,.115,clear*smoothstep(-.21,-.092,stroke_time))
		waist=waist.slerp(Basis(Vector3.UP,pelvis_yaw),clear)
	if receive>0.:
		# Sink onto the left leg and lean towards the net over the front foot.
		hip=hip.lerp(Vector3(-.064,.896+.004*sin(3.9*clock),-.106),receive)
		pelvis_yaw=lerpf(pelvis_yaw,-.38,receive)
		waist=Basis(Vector3.UP,pelvis_yaw)
		lean=lerpf(lean,-.19,receive)
		yaw=lerp_angle(yaw,-.18,receive)
	elif serve_stance>0. and (not follow or shot==F.SHORT):
		var change:=smoothstep(0.,1.,short_step)
		var ready_hip:=Vector3(lerpf(.018,-.012,change),.903+.003*sin(3.9*clock),.01)
		ready_hip.z+=.115*sin(PI*change)
		hip=hip.lerp(ready_hip,serve_stance)
		pelvis_yaw=lerpf(pelvis_yaw,lerpf(-.48,.36,change),serve_stance)
		waist=Basis(Vector3.UP,pelvis_yaw)
	if serve_mix>0.:
		# Extend the rear leg, turn the pelvis, then bring the shoulder
		# through. Hold the front support while the racket wraps up.
		var push:=smoothstep(-.232,-.084,t)
		var turn:=smoothstep(-.192,-.030,t)
		var wrap:=smoothstep(.012,.165,t)
		hip=hip.lerp(Vector3(.066,.895,.058).lerp(Vector3(-.044,.904,-.105),push),serve_mix)
		pelvis_yaw=lerpf(pelvis_yaw,lerpf(-.86,.07,push),serve_mix)
		waist=Basis(Vector3.UP,pelvis_yaw)
		yaw=lerpf(yaw,-1.22+1.33*turn+.44*wrap,serve_mix)
		lean=lerpf(lean,-.07+.10*turn,serve_mix)
		roll=lerpf(roll,-.035+.054*turn,serve_mix)
	var walk_transfer:=Vector3.ZERO
	var returning:=recovery.stride_weight()
	if returning>0. and not recovery.walking:
		var phase:=recovery.gait_phase()
		var side_step:float=recovery.lead*returning
		var heading:=clampf(-recovery.axis.x*.26,-.26,.26)
		pelvis_yaw+=.44*heading*returning-.048*side_step*sin(phase)
		yaw+=.68*heading*returning+.095*side_step*sin(phase-.50)
		waist=Basis(Vector3.UP,pelvis_yaw)
		lean-=.065*returning
		roll+=.035*side_step*cos(phase)
	if recovery.active and recovery.walking:
		var phase:=recovery.gait_phase()
		var walking:=smoothstep(0.,.40,recovery.progress)*(1.-smoothstep(recovery.pairs-.47,recovery.pairs,recovery.progress))*(1.-recovery.settle)
		var turn:=recovery.walk_yaw*smoothstep(.68,.98,recovery.span)
		if recovery.through_walk:
			walking=recovery.walk_blend()
			turn=lerp_angle(recovery.walk_from_yaw,recovery.walk_yaw,smoothstep(0.,.38,recovery.progress))
		# The hip advances with the swinging leg. Load the opposite
		# shoe at mid-stride, then release the shoulders a little later.
		var twist_step:=recovery.lead*sin(phase)
		var load_step:=recovery.lead*cos(phase)
		var counter:=twist_step
		if recovery.walk_steps>0:
			twist_step=recovery.lead*cos(phase+.24)
			load_step=recovery.lead*sin(phase+.25)
			counter=recovery.lead*cos(phase-.18)
			roll+=.032*load_step*walking
			lean=lerpf(lean,-.19-.018*cos(2.*phase-.25),walking)
		pelvis_yaw=lerp_angle(pelvis_yaw,.84*turn-.11*twist_step,walking)
		waist=Basis(Vector3.UP,pelvis_yaw)
		yaw=lerp_angle(yaw,.44*turn+.07*counter,walking)
		var support:Vector3=-recovery.lane*(.042*load_step)
		hip=hip.lerp(support+Vector3.UP*hip.y,walking)
		hip.y=lerpf(hip.y,(.832 if recovery.walk_steps>0 else .895)+recovery.spring_height(),walking)
		# Transfer out of a wide hitting stance before straightening
		# the support leg. Keep the planted shoe fixed on the court.
		var anchor:Vector3=recovery.shoes[0 if recovery.lead>0 else 1]
		var offset:=Footwork.flat(anchor-hip)+waist.x*(.109*recovery.lead)
		var opening:=smoothstep(0.,.20,recovery.progress)*(1.-smoothstep(.30,.54,recovery.progress))
		if recovery.through_walk and recovery.continuing: opening=0.
		walk_transfer=(offset-offset.limit_length(.40)).limit_length(.18)*opening*(1.-recovery.settle)
		hip+=walk_transfer
		if recovery.rear_walk:
			var weight_shift:=smoothstep(0.,.64,recovery.progress*recovery.walk_steps/recovery.pairs)
			hip=recovery.entry_hip.lerp(hip,weight_shift)
	# Keep the extension from the elbow lead through contact. Let the
	# arm and shoulder reach forward before the trunk follows the racket.
	if vertical_smash and smash:
		var reach:=smoothstep(-.11,-.075,stroke_time)*(1.-smoothstep(.035,.16,stroke_time))
		lean=lerpf(lean,clampf(lean,-.105,.09),reach)
		roll=lerpf(roll,clampf(roll,-.12,.14),reach)
	# Rest offsets match art/rig.py. Solve shoulder origins from the
	# same four segments that deform the shirt and carry the neck.
	# Successive spine segments release a few milliseconds apart.
	var unwind:=smash_air*smoothstep(-.23,-.148,t)*(1.-smoothstep(-.148,-.104,t))
	var local_bow:=0. if china else bow
	var spine:=Basis.from_euler(Vector3(lean*.39+.11*local_bow-.085*unwind,lerpf(pelvis_yaw,yaw,.17),roll*.30))
	var lumbar:=Basis.from_euler(Vector3(lean*.75+.26*local_bow-.046*unwind,lerpf(pelvis_yaw,yaw,.43),roll*.62))
	# Let the clavicles retract a little without adding a second
	# full turn on top of the torso during the overhead backswing.
	var retract_scale:=.45 if half_side else 1.
	var chest:=Basis.from_euler(Vector3(lean+.34*local_bow-.06*recoil,yaw-.13*bow*retract_scale,roll))
	var ribs:=Basis.from_euler(Vector3(lean+.42*local_bow+.058*unwind-.12*recoil,yaw-(.22*bow+.095*unwind)*retract_scale+.12*recoil,roll-.12*local_bow))
	if china and bow>0.:
		# Arch along the flight path even while the shoulders turn side-on.
		var axis:=Vector3.UP.cross(Vector3.BACK+footwork.route).normalized()
		spine=Basis(axis,.11*bow)*spine
		lumbar=Basis(axis,.26*bow)*lumbar
		chest=Basis(axis,.34*bow)*chest
		ribs=Basis(axis,.42*bow)*ribs
	# The rear foot comes under the body before the right shin folds.
	# Keep the knees flexed as the distance constraint on the hip clears.
	if footwork.struck and footwork.close_at_hit>=0. and not approaching:
		var rise:=smoothstep(.10,footwork.push_at()+.045,strike_age)
		var standing:=smoothstep(footwork.push_at()+.045,footwork.push_at()+.35,strike_age)
		var height:=lerpf(.568,.804,rise)+.09*standing
		if recovery.closing:
			var catch:=smoothstep(0.,recovery.close_span,recovery.close_age)
			height=lerpf(recovery.close_hip,.804,catch)+.012*sin(PI*catch)
			height=lerpf(height,.90,recovery.settle)
		hip.y=lerpf(hip.y,minf(hip.y,height),smoothstep(.055,.125,strike_age))
	if recovery.active:
		recovery.base_height=hip.y-recovery.spring_height()
	if step_load<1. and adjustment!=null:
		hip=adjustment.entry_hip.lerp(hip,step_load)
	var heel_lock:=0.
	if chasing and footwork.active and footwork.closing:
		# Hand back to the two-leg IK limit before the front heel locks.
		heel_lock=smoothstep(.40,.76,footwork.elapsed_close/footwork.duration)*loaded
		var support_mix:=foot_mix*(1.-heel_lock)
		# Keep the torso over the actual stride. Shift toward the long
		# leg before its extension could pull the pelvis straight down.
		var knee_height:=lerpf(.735,.552,loaded)
		var ground:=Footwork.flat(footwork.shoes[0])
		var other:=Footwork.flat(footwork.shoes[1])
		var base:=Geometry3D.get_closest_point_to_segment(Footwork.flat(hip),ground,other)
		var offset:=Footwork.flat(hip)-base
		hip+=(offset.limit_length(.145+.09*loaded)-offset)*support_mix
		hip.y=maxf(hip.y,knee_height)
		for i in 2:
			var ankle:=footwork.shoes[i]
			var span:=Footwork.flat(hip+waist.x*(2*i-1)*.109-ankle)
			var room:=sqrt(maxf(.09,.835*.835-pow(maxf(0.,knee_height-ankle.y),2)))
			hip+=(span.limit_length(room)-span).limit_length(.13)*support_mix
	if recovery.active or adjustment_weight>0.:
		# Flex the supporting knee instead of pulling a planted ankle along.
		for i in 2:
			var ankle:Vector3=adjustment.ankle(2*i-1,position) if adjustment_weight>0. else recovery.shoes[i]
			var diff:Vector3=hip+waist.x*(2*i-1)*.109-ankle
			var sink:=maxf(0.,diff.y-sqrt(maxf(.21,.835*.835-Footwork.flat(diff).length_squared())))
			hip.y-=sink*(adjustment_weight if adjustment_weight>0. else 1.)
	if approaching and footwork.shared_support>0. and not footwork.struck:
		var carry:=footwork.shared_support*(1.-smoothstep(0.,footwork.split_time+.058,footwork.age))
		hip=hip.lerp(footwork.shared_hip-footwork.travelled,carry)
	elif adjustment_weight>0. and adjustment.path.shared_support>0.:
		# A nearby reply uses a single adjustment instead of a new
		# approach. Keep the compression captured on the last landing.
		var carry:float=adjustment.path.shared_support*(1.-smoothstep(0.,.125,adjustment.age))
		hip.y=lerpf(hip.y,adjustment.path.shared_hip.y,carry*adjustment_weight)
	if vertical_smash and follow:
		# Set the pelvis over the left support before the floor catches the
		# shoe. Release its height into the landing compression after contact.
		var settle:=smoothstep(-.16,-.012,land)*(1.-smoothstep(0.,.09,land))
		# Raise the free hip a little so the right foot can trail without
		# folding the shin back or widening the stance.
		waist*=Basis(Vector3.BACK,.08*settle)
		var support:=Vector3(-.065,0.,.01)
		var socket:=support-waist.x*.109
		support.y=Footwork.FLOOR+vertical_drop(socket-Footwork.vertical_ankle(-1))-socket.y
		hip=hip.lerp(support,settle)
	var shoulders:=hip+(spine.y+lumbar.y+chest.y)*.10+ribs.y*.124
	var pull:=.16*load*retract_scale if overhead and not compact else .05*load
	var collar:=ribs*Basis(Vector3.BACK,.20*shoulder_lift if overhead else .015)
	if clear>0.:
		# High contacts on tall profiles need extra shoulder elevation.
		# Otherwise the reach correction would lift the planted ankle.
		var elevation:=.49*smoothstep(2.43,2.575,point.y)
		var set_arm:=smoothstep(-.18,-.10,stroke_time)*(1.-smoothstep(.02,.225,stroke_time))
		var room:=smoothstep(.35,.51,weight_offset.z-point.z)
		# Match the shoulder height to the feed so the forearm can
		# stay upright without straightening the elbow on tall profiles.
		var lift:=clampf((point.y-2.43)*4.4,-.32,.68)
		collar*=Basis(Vector3.BACK,clear*lerpf(lift*set_arm-.20*drive,elevation*drive,room))
		collar*=Basis(Vector3.UP,clear*lerpf(-.22*set_arm,.24*drive,room))
	collar=collar*Basis(Vector3.UP,-pull+.18*shoulder_finish-.18*open_drive)
	var free_collar:=ribs*Basis(Vector3.BACK,-.23*reach_up+.03*action)
	free_collar=free_collar*Basis(Vector3.UP,-pull+.13*shoulder_finish+.18*open_drive)
	var reach_forward:=.20*action if under else (.16*action if shot==F.DRIVE else 0.)
	reach_forward-=.34*open_drive
	var scapula:=collar*Basis.from_euler(Vector3(0,-.43*bow*retract_scale+.32*recoil+reach_forward,.21*bow))
	var free_scapula:=free_collar*Basis.from_euler(Vector3(0,-.24*reach_up*retract_scale+.27*drive,-.36*reach_up))
	var right:=shoulders+collar.x*.145+scapula.x*.086
	transfer_weight*=1.-clear-.8*single_push
	if recovery.active and recovery.rear_walk:
		# The captured hip already includes the reach of the stroke.
		transfer_weight=0.
	if transfer_weight>0.:
		var line:=point-right
		var height:=sqrt(maxf(0.,Stroke.SET_REACH*Stroke.SET_REACH-line.x*line.x))
		var shift:=Vector3(0,clampf(line.y-height,-.115,.04),
			clampf(line.z+Stroke.ELBOW_LEAD,-.245,.18))*transfer_weight
		if standing_smash>0.:
			shift.y=lerpf(shift.y,maxf(shift.y,-.011),standing_smash)
			shift.z=lerpf(shift.z,maxf(shift.z,-.048),standing_smash)
		if footwork.malay_jump or china:
			# Keep the hips extended at contact and let the outside
			# leg take the weight progressively during the follow-through.
			shift.y=maxf(shift.y,-.022*transfer_weight)
			shift.z=maxf(shift.z,-.12*transfer_weight)
		if footwork.contact_delay>0.:
			# Keep the moving overhead contact tall. The last stride
			# has already lowered the centre of mass for the swing.
			shift.y=maxf(shift.y,-.025*transfer_weight)
			shift.z=maxf(shift.z,-.055*transfer_weight)
		# The shoulder transfer must not pull either planted foot up.
		if foot_mix>0.:
			for i in 2:
				var socket:=hip+shift+waist.x*(.109 if i==1 else -.109)
				var ankle:=footwork.shoes[i]
				var span2:=Footwork.flat(socket-ankle).length_squared()
				var limit:=ankle.y+sqrt(maxf(.21,.834*.834-span2))
				var support:=smoothstep(0.,.5,transfer_weight) if footwork.malay_jump else 1.
				shift.y-=maxf(0.,socket.y-limit)*foot_mix*support
		hip+=shift
		shoulders+=shift
		right+=shift
	if drive>.01:
		# Shift weight into a lunge instead of stretching the arm.
		var extra:=(point-right)
		# A high pickup can need the last few centimetres of body
		# transfer before the arm and racket reach full extension.
		var extension:=maxf(0.,extra.length()-(Stroke.ARM+Stroke.LENGTH-.012))
		var limit:=maxf(.23+.65*reach_weight,minf(.26,extension))
		var shift:=extra.normalized()*clampf(extension,0.,limit)*drive
		shift*=loaded*step_load
		if (approaching or missed_reach) and not follow and footwork.active and not footwork.china_jump:
			# Keep the pelvis between the supports during a missed reach.
			var support:=Footwork.flat(footwork.shoes[1]-footwork.shoes[0])
			var allowance:=.065+.12*footwork.lunge
			shift=shift.limit_length(allowance*minf(1.,support.length()/.55))
		lunge+=Vector3(shift.x,0,shift.z)*reach_weight
		hip+=shift
		shoulders+=shift
		right+=shift
	var catching:=follow and pickup_follow and strike_age<.10 and not recovery.active
	var defending:=footwork.active and footwork.defense and approaching and not follow and not footwork.struck
	if dt>0. and (chasing or pickup or catching or defending or missed_reach) and not serving and dive==null:
		# A changing interception cannot carry the torso faster than
		# the athlete can transfer weight over the planted legs.
		var prior:=rig.get_bone_pose_position(bones.Hip)
		var reach_load:=loaded*step_load
		if chasing: hip.y=maxf(hip.y,lerpf(.73,.542,loaded))
		if defending:
			reach_load=smoothstep(footwork.drive_start,footwork.impact_at,footwork.age)
			hip.y=maxf(hip.y,lerpf(.735,.53,reach_load))
		var change:=Footwork.flat(hip-prior).limit_length(dt*(1.85+1.30*reach_load))
		change.y=clampf(hip.y-prior.y,-dt*3.0,dt*2.5)
		var correction:=prior+change-hip
		correction.x*=1.-heel_lock
		correction.z*=1.-heel_lock
		# Keep the original sideways transfer into the split plant.
		if chasing and footwork.active and not missed_reach:
			var after_split:=smoothstep(footwork.split_time,footwork.split_time+.045,footwork.age)
			correction.x*=after_split
			correction.z*=after_split
		if defending:
			correction*=1.-smoothstep(.22,.86,footwork.reach_phase)
		if missed_reach and time_to>=.4 and correction.length()<.003 and not footwork.active:
			missed_reach=false
		if catching:
			# Keep a supported contact precisely on the strings.
			var gap:=point-right-correction
			correction+=gap-gap.limit_length(Stroke.ARM+Stroke.LENGTH-.002)
			correction*=1.-smoothstep(.035,.10,strike_age)
		hip+=correction
		shoulders+=correction
		right+=correction
	t=stroke_time
	# The right guard tracks the turn of the chest, independently of
	# the left clavicle rising and dropping during the overhead stroke.
	var guard_line:=right-(shoulders-free_collar.x*.145-free_scapula.x*.086)
	var guiding:=overhead and h==1 and not compact
	var guide_lift:=smoothstep(-.365,-.218,t)
	var stride_lift:=footwork.guard_progress() if approaching and not follow else 0.
	if guiding and not follow:
		guide_lift+=.34*stride_lift*(1.-guide_lift)
	var guide_fold:=smoothstep(-.193,lerpf(-.042,-.074,smash_air),t)
	if china:
		guide_lift=smoothstep(-.51,-.295,t)
		guide_fold=smoothstep(-.155,-.012,t)
	if guiding:
		var lead:=smoothstep(-.406,-.245,t)*(1.-smoothstep(-.195,-.085,t))
		var raise_shoulder:=Basis(Vector3.UP.cross(free_collar.x).normalized(),.20*lead)
		free_collar=raise_shoulder*free_collar
		free_scapula=raise_shoulder*free_scapula
	rig.set_bone_pose_position(bones["Hip"],hip)
	orient("Hip",waist)
	orient("Spine",spine)
	orient("Lumbar",lumbar)
	orient("Chest",chest)
	orient("Thorax",ribs)
	orient("CollarR",collar)
	orient("CollarL",free_collar)
	orient("ScapulaR",scapula)
	orient("ScapulaL",free_scapula)
	var gaze:=Basis.from_euler(Vector3(.37*weight if overhead else -.16*weight,-h*.29*weight,roll*.12))
	if serve_mix>0.:
		var watch:=smoothstep(-.22,-.016,t)*(1.-smoothstep(.0,.13,t))
		gaze=gaze.slerp(Basis.from_euler(Vector3(-.11-.38*watch,-.53+.31*watch,0.)),serve_mix)
	if reach_weight>0:
		var toward:=point-shoulders
		var look_pitch:=clampf(atan2(toward.y,Vector2(toward.x,toward.z).length()),-.65,.85)
		var look_yaw:=yaw+clampf(wrapf(atan2(-toward.x,-toward.z)-yaw,-PI,PI),-1.1,1.1)
		gaze=gaze.slerp(Basis.from_euler(Vector3(look_pitch,look_yaw,roll*.24)),reach_weight)
	if backhand_carry>0.:
		# Follow the shoulders around the back, then look up at the feed.
		gaze=Basis(Vector3.UP,(2.23-TAU)*backhand_carry)*Basis(Vector3.RIGHT,.65*backhand_carry)*gaze
	elif pivot>0.:
		# Track over the racket shoulder, without twisting the neck through 180°.
		gaze=Basis.from_euler(Vector3(.65*pivot,lerpf(.29*weight,2.23,pivot),roll*.14))
	if overhead and h>0:
		# The neck compensates for the arch while the eyes stay on the feed.
		var track:=.10*smoothstep(-.38,-.15,t)*(1.-smoothstep(.0,.14,t))
		gaze=Basis(Vector3.RIGHT,track if china else .30*bow+.23*drive)*gaze
	# Release the upward gaze after impact. Follow the outgoing line
	# within a comfortable neck range as the upper body turns through.
	if follow and not struck_direction.is_zero_approx():
		var watch:=smoothstep(.008,.135,t)*(1.-smoothstep(.24,.46,t))*(1.-pivot)
		var gaze_yaw:=atan2(-struck_direction.x,-struck_direction.z)
		var gaze_pitch:=clampf(asin(clampf(struck_direction.y,-1.,1.)),-.37,.46)
		gaze=gaze.slerp(Basis.from_euler(Vector3(gaze_pitch,gaze_yaw,0)),watch)
	orient("Neck",ribs.slerp(gaze,.52))
	orient("Head",gaze)
	var lead:=weight*(.98 if h<0 or under else lerpf(-.49,1.0,release))
	if overhead and h>0 and not compact:
		# Keep the loaded stance through take-off. Exchange the feet
		# in the air for a jump, after contact for a standing stroke.
		var exchange:=lerpf(smoothstep(.03,.24,t),smoothstep(-.14,.11,t),air)
		lead=weight*lerpf(-.39,.96,exchange*(1.-clear))
	if under and not service:
		# Brake with the racket foot ahead of the hip. The other foot
		# stays back on a low pickup, less so when blocking at the body.
		var depth:=.30 if shot==F.BLOCK else (.96 if shot==F.LIFT else .79)
		lead+=depth*action*(1.-rear)*(1.-plant)*(1.-air)*(1.-short_pickup)
	if high_back: lead=0.
	# Set the feet before the stroke. Unwind in the air on a jump,
	# or through the weight transfer on a grounded overhead.
	var set_goal:=clampf(weight/.42,0.,1.) if half_side else 0.
	overhead_plant=move_toward(overhead_plant,set_goal,dt*7.2)
	var release_feet:=lerpf(smoothstep(-.18,.065,t),smoothstep(.034,.270,launch_time),jump_legs)
	var side_plant:=smoothstep(0.,1.,overhead_plant)*(1.-release_feet)
	var leg_air:=0. if lateral_jump else jump_legs
	for s in [-1,1]:
		leg(s,hip+waist.x*s*.109,weight,jump,lead,waist.get_euler().y,lunge,leg_air,
			side_plant,back_takeoff or back_landing,clear,serve_stance,receive,single_push,standing_smash)
	# The free arm points on the forehand and pulls in during rotation.
	var left:=shoulders-free_collar.x*.145-free_scapula.x*.086
	var sway:=cos(gait)*run*.18
	if recovery.active: sway=cos(recovery.gait_phase())*run*.105
	# Carry the relaxed hand up with the shoulder instead of straightening
	# the free elbow as the legs extend.
	var hand_rise:=clampf(hip.y-.808,0.,.085)*upright
	var balance:=Vector3(-.39,.99+hand_rise,-.43+sway-.028*upright)
	if recovery.active and recovery.walk_steps>0:
		var pendulum:=recovery.lead*cos(recovery.gait_phase()-.38)
		var loose:=Vector3(-.365,.91-.033*pendulum,-.32+.128*pendulum)
		balance=balance.lerp(loose.rotated(Vector3.UP,.42*recovery.walk_yaw),returning)
	balance+=walk_transfer
	balance+=Vector3(-.105*step_drive.length(),.055*step_swing,-.105*step_swing)
	var support:=0.
	var guide_weight:=0.
	if service:
		balance=balance.lerp(Vector3(.206,1.09,-.575).lerp(Vector3(-.38,1.03,-.21),release),maxf(weight,1.-release))
		if serve_mix>0.:
			var retract:=smoothstep(-.25,-.012,t)
			var free:=Stroke.SERVE_PRESENT.lerp(Vector3(-.34,1.045,-.48),retract)
			free=free.lerp(Vector3(-.41,1.,-.24),smoothstep(-.025,.14,t))
			balance=balance.lerp(free,serve_mix)
	elif guiding:
		guide_weight=weight
		if footwork.active and approaching:
			guide_weight=maxf(guide_weight,smoothstep(.0,.10,footwork.age))
		guide_weight*=1.-smoothstep(.06,.32,t)
	else:
		support=smoothstep(.0,.58,weight)
		# A long braking lunge can outlast the swing. Keep the free arm
		# open with the legs until the torso is upright again.
		if footwork.struck: support=maxf(support,smoothstep(.0,.42,foot_mix*footwork.lunge))
		if footwork.active and approaching:
			support=maxf(support,smoothstep(0.,minf(.078,footwork.split_time*.73),footwork.age))
		if high_back: support=maxf(support,smoothstep(.0,.4,pivot))
	support=maxf(support,smoothstep(.0,.45,backhand_carry))
	free_arm(left,balance,ribs,support,guide_weight,guide_lift,guide_fold)
	var load_weight:=weight if t<0 else 0.0
	var frame:=Stroke.guard_frame(style,h,load_weight)
	if high_back:
		frame=Basis(Vector3.UP,2.94*pivot)*Basis(Vector3.RIGHT,.26*pivot)
	var wrist_roll:=lerpf(-.52 if service and t<0 else -.33,.64 if h<0 else -.55,load_weight)
	# Use the same arm clock for the lift, drop and release. The legs,
	# trunk and shuttle stay on the real contact deadline.
	var air_smash:=setting and smash and (jump_planned or taking_off)
	var rear_smash:=air_smash and footwork.rear_smash
	var arm_time:=Stroke.rear_smash_time(t) if rear_smash else t
	var adjusting:=adjustment_weight>0.
	var travelling:=approaching and footwork.active and not footwork.struck
	var carry_weight:=1. if setting else 1.-smoothstep(0.,.6,load_weight)
	var guard_frame:=Basis.IDENTITY if setting else frame
	if adjustment_weight>0.:
		guard_frame=Basis.from_euler(Vector3(.065*step_swing,-.15*step_drive.x-.10*step_swing,-.06*step_drive.x))*guard_frame
	var ready:=Stroke.guard(guard_frame,service and t<0,wrist_roll,carry_weight)
	if china_carry!=null:
		var raised:=-Stroke.SMASH_GUARD if air_smash else -Stroke.GUARD_READY
		var lift:=smoothstep(minf(raised-.01,maxf(china_carry_time,-.56)),raised,arm_time)
		var draw:=smoothstep(china_carry_time,maxf(-.455,china_carry_time+.12),arm_time)
		ready=Stroke.china_guard(china_carry,draw,lift*lift)
	elif setting:
		var carry:=load_weight
		if footwork.active and footwork.rear_forehand:
			carry=maxf(carry,.60*smoothstep(0.,footwork.split_time,footwork.age))
		# Preserve the carrying pose and the raised guard at either
		# end of the lift. Lead with the arm sooner for a loaded stroke.
		var lift:=smoothstep(-.43,-.22,arm_time)
		var draw:=0.
		# Open with the shoulders on the side step. The China jump
		# has its own low-arm preparation during the take-off.
		if (adjusting or travelling or set_smash) and not footwork.china_jump:
			draw=maxf(0.,atan2(guard_line.z,guard_line.x))
			if travelling and footwork.left_cross and footwork.left_pivot:
				# The torso turns from the opposite side of the split.
				# Let the low elbow follow the whole turn through centre.
				draw=lerpf(1.5*footwork.shoulder_turn,draw,smoothstep(footwork.pivot_end,footwork.pivot_end*1.6,footwork.distance))
		var guard_time:=arm_time+.064*windup_load*lift*(1.-lift)
		if air_smash:
			guard_time+=(Stroke.SMASH_GUARD-Stroke.GUARD_READY)*smoothstep(-Stroke.GUARD_LEAD,-Stroke.SMASH_GUARD,arm_time)
		# On a fast or stationary feed the shuttle deadline completes
		# the lift, even when the last shoe is still coming through.
		var deadline:=smoothstep(-.62,-Stroke.GUARD_LEAD,guard_time)
		if set_smash and not rear_step: deadline=maxf(deadline,smoothstep(-.57,-.29,launch_time))
		var progress:=maxf(stride_lift,deadline)
		ready=Stroke.high_guard(ready,carry,guard_time,draw,progress)
	elif not service or not serving:
		var relaxed:=Stroke.low_guard(wrist_roll,frame if high_back and not follow else Basis.IDENTITY)
		if adjusting and adjustment.malay and not follow and h>0:
			var draw:=maxf(0.,atan2(guard_line.z,guard_line.x))
			var carry:=Stroke.high_guard(ready,0.,-1.,draw,0.)
			relaxed=Stroke.blend(relaxed,carry,smoothstep(.20,.30,-t),true)
		elif not approaching and footwork.struck:
			var fall:=0.
			if landing_span>0. and footwork.malay_jump:
				fall=smoothstep(.18,.34,strike_age)*(1.-smoothstep(.41,.61,strike_age))
			var phase:=recovery.gait_phase()-.85
			var swing:float=returning*recovery.lead*sin(phase)
			if recovery.walk_steps>0:
				fall=maxf(fall,.78*returning)
				swing=1.65*returning*recovery.lead*cos(recovery.gait_phase()-.46)
			relaxed=Stroke.return_guard(wrist_roll,fall,returning,swing)
		var progress:=0.
		if approaching and not follow:
			if high_back:
				progress=maxf(stride_lift,smoothstep(-.59,-.35,t))
			elif footwork.defense or shot==F.BLOCK:
				# The low block extends straight from the split. Rotate
				# the face into the incoming line during the reach.
				progress=.22*stride_lift*smoothstep(-.42,-.20,t)
			elif shot==F.DRIVE or shot==F.KILL:
				progress=maxf(.82*stride_lift,smoothstep(-.46,-.21,t))
			else:
				progress=maxf(.45*stride_lift,smoothstep(-.37,-.19,t))
		ready=Stroke.blend(relaxed,ready,progress,true)
	if not china and step_guard>0. and t<-Stroke.GUARD_READY:
		# Raise from the carrying pose only once, including when the
		# shot is selected after the feet have already settled.
		ready=Stroke.lift_guard(ready,Stroke.raised_guard(),step_guard)
	if not china and not follow and smash_air>0. and t<0. and not set_smash:
		ready=Stroke.takeoff(ready,smash_air,launch_time,arm_time)
	# A close pivot can turn the shoulders before a shot is selected.
	# It has its own clock and never starts the full approach.
	var guarding:=(h>0 and not service and not reaching_net) if approaching else not serving
	if not china and not follow and guarding and (adjusting or travelling):
		var carry_turn:=smoothstep(.22,.27,-arm_time) if overhead else smoothstep(.31,.43,-t)
		if not adjusting: carry_turn*=stride_lift
		Stroke.turn_guard(ready,guard_line,carry_turn)
	if backhand_carry>0.:
		# Raise the racket in the turning frame so that the hand travels
		# around the torso instead of cutting straight through it.
		var carry:=Basis(Vector3.UP,(2.94-TAU)*backhand_carry)*Basis(Vector3.RIGHT,.26*backhand_carry)
		ready=Stroke.blend(ready,Stroke.low_guard(-.33),backhand_carry,true)
		ready=Stroke.Chain.new(carry*ready.upper,carry*ready.fore,carry*ready.shaft,ready.twist)
	var key:=ready
	var reach_early:=footwork.active and (footwork.net or footwork.defense or short_block) and not overhead and not side_drive
	var arm_lead:=.31 if reach_early else SWING_LEAD
	if air_smash:
		arm_lead=Stroke.smash_draw(launch_time-t)
		if rear_smash: arm_lead=-Stroke.rear_smash_time(-arm_lead)
		if footwork.malay_jump: arm_lead=Stroke.GUARD_LEAD
	if setting and not air_smash and t<-.10:
		var fold:=smoothstep(-.19,-.10,t)
		arm_time+=.016*windup_load*fold*(1.-fold)
	if high_serve and serve_mix>0.:
		var impact:=forehand_contact if follow else null
		if impact==null:
			var outgoing:=struck_direction if follow else planned_direction
			impact=Stroke.serve_impact(point-right,outgoing)
			if follow: forehand_contact=impact
		key=Stroke.high_serve(t,ready,impact,serve_mix)
	elif arm_time > -arm_lead and t<.49:
		var outgoing:=struck_direction if follow else planned_direction
		# Once the shuttle leaves the strings it no longer constrains
		# the arm. Retain the contact frame as the start of the arc.
		var forehand:=overhead and h>0
		if forehand:
			var jump_weight:=float(smash and landing_span>0.) if follow else smash_air
			var impact:=forehand_contact if follow else null
			if impact==null:
				impact=Stroke.forehand_impact(point-right,clear)
				if not outgoing.is_zero_approx(): Stroke.steer_forehand(impact,outgoing,smoothstep(-.18,.18,point.x))
				if shot==F.SLICE: Stroke.slice_face(impact,h,power)
				if follow: forehand_contact=impact
			if air_smash:
				key=Stroke.jump_smash(arm_time,arm_lead,ready,impact,china)
			else:
				key=Stroke.forehand(arm_time,ready,impact,shot,power,jump_weight,clear)
			elbow_hold=clear*smoothstep(-.16,-.10,arm_time)*(1.-smoothstep(.0,.06,arm_time))
		elif side_drive:
			var impact:=forehand_contact if follow else null
			if impact==null:
				var line:=point-right
				var flare:=smoothstep(.20,.64,line.x)*smoothstep(.60,.84,line.length())
				impact=Stroke.impact(line,h,style,flare)
				Stroke.align_contact(impact,Vector3.BACK if outgoing.is_zero_approx() else -outgoing)
				if follow: forehand_contact=impact
			key=Stroke.forehand_drive(t,ready,impact,power)
		else:
			# A follow-through must not solve IK against a departing shuttle.
			var impact:=forehand_contact if follow else null
			if impact==null:
				impact=Stroke.impact(point-right,h,style)
				var face:=-outgoing.slide(Vector3.UP if overhead else impact.shaft)
				if face.is_zero_approx(): face=Vector3.BACK
				Stroke.align_contact(impact,face*(-1 if shot==F.SHORT else h))
				if shot==F.SLICE: Stroke.slice_face(impact,h,power)
				if follow: forehand_contact=impact
			key=Stroke.sample(style,h,t,ready,impact,power,shot,reach_early)
	# Keep the guard through the gather. Open the elbow with the leading
	# leg, leaving the final forearm turn on the shuttle clock.
	var reaching:=approaching and reaching_net and not footwork.struck and not prepared_drive
	net_reach_time=net_reach_time+dt if reaching else 0.
	var extend:=smoothstep(0.,.145,net_reach_time)*smoothstep(.105,.31,time_to)
	if reaching:
		extend*=maxf(maxf(stride_lift,smoothstep(.0,.15,footwork.age-footwork.drive_start)),smoothstep(-.33,-.15,t))
	if extend>0.:
		var guide:=Stroke.impact((target-right).limit_length(1.10),hand,Stroke.TOUCH)
		Stroke.align_contact(guide,-planned_direction*hand)
		key=Stroke.blend(key,guide,.90*extend,true)
	if reach_early and not short_block and approaching and not follow and not footwork.planted and t<-.047:
		var send:=maxf(smoothstep(.18,.74,footwork.reach_phase),smoothstep(-.15,-.047,t))
		if footwork.closing:
			var early:=shot in [F.KILL,F.DRIVE,F.BLOCK]
			var lead_time:=-.22 if early else (-.16 if shot==F.LIFT else -.19)
			var leg:=smoothstep(.14,.71,footwork.reach_phase)
			send=maxf(leg,smoothstep(lead_time,-.065,t))
		# Carry the racket farther ahead on a running crossover.
		var carry:=lerpf(.28,.92,smoothstep(1.6,2.5,footwork.length))
		key=Stroke.blend(ready,key,lerpf(carry,1.,send),true)
	shoulder_position=right
	elbow_position=right+key.upper*Stroke.UPPER
	grip_position=elbow_position+key.fore*Stroke.FOREARM
	last_twist=key.twist
	# The thumb web faces the narrow edge (-X in racket space).
	# The back of the hand and the strings share the same normal.
	var axis:=key.shaft
	var back:=key.hand_back()
	var lower:=Basis(back,-key.fore,back.cross(-key.fore))
	skin_arm("R",down_axis(key.upper),lower)
	var racket_basis:=Basis(axis.cross(back),axis,back)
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
	if approaching and dt>0. and position.y<.01:
		var ankle:=rig.get_bone_global_pose(bones["ShoeR"]).origin
		footwork.track_plant(to_global(ankle),dt)
	strike_age+=dt


func setup_materials():
	# Keep the imported surfaces shared. Only the kit changes between selections.
	for part in model.find_children("*","MeshInstance3D",true,false):
		for i in part.mesh.get_surface_count():
			var mat=part.mesh.surface_get_material(i)
			if mat==null: continue
			var slot:String
			match mat.resource_name:
				"0988FC","FF483D": slot="base"
				"50F5FF","FFCC56": slot="trim"
				"0948B8","B22246": slot="shade"
				"Skin","11203B","F3FBFF": slot=""
				_: continue
			var surface:=ShaderMaterial.new()
			surface.shader=Surface
			var skin:bool=mat.resource_name=="Skin"
			surface.set_shader_parameter("skin",skin)
			surface.set_shader_parameter("detail",SkinDetail if skin else JerseyDetail)
			surface.set_shader_parameter("tint",mat.albedo_color)
			if mat.resource_name=="F3FBFF":
				print_surface=surface
			part.set_surface_override_material(i,surface)
			if slot!="": kit_surfaces[slot]=surface

func uniform(base:String,trim:String):
	var fabric:=Color(base)
	kit_surfaces.base.set_shader_parameter("tint",fabric)
	kit_surfaces.trim.set_shader_parameter("tint",Color(trim))
	kit_surfaces.shade.set_shader_parameter("tint",fabric.darkened(.46))
	print_surface.set_shader_parameter("ink",Color("11203b") if fabric.srgb_to_linear().get_luminance()>.52 else Color("f3fbff"))
