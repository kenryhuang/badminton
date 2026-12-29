extends RefCounted
const F=preload("res://flight.gd")
## Ankle targets in player space (-Z toward the net). The match still owns
## horizontal travel, timing and reach.
enum { DIRECT, CHASSE, CROSSOVER, CHASSE_CROSS }
enum { STANDARD, MALAY, BACK_TURN }
const LEVEL_BAND:=.14
const CENTRAL_HALF_WIDTH:=.35
const SIDE_SLOPE:=tan(deg_to_rad(12.))
const NET_DEPTH:=2.55
const FLOOR:=.11
const HEEL_BACK:=.085
const HEEL_PITCH:=.21
const REAR_STANCE:=Vector3(.178,FLOOR,.204)
const VERTICAL_LAND_DELAY:=.060
const CLEAR_LAND:=Vector3(.18,FLOOR,-.115)
const BALL_OF_FOOT:=Vector3(0.,-.069,-.116)
const PIVOT_YAW:=-.58
const DIRECT_RANGE:=1.04
const CROSS_RANGE:=2.08
const CHASSE_BEAT:=.65
const CROSS_BEAT:=.78

# Manual travel and in-reach steps share the stride and foot swing.
class FootSwing:
	static func tuck(u:float)->float:
		return smoothstep(.0,.36,u)*(1.-smoothstep(.36,.89,u))

	static func sample(first:Vector3,target:Vector3,u:float,lift:float,axis:Vector3,vertical:float=-1.)->Vector3:
		var travel:=Vector2(target.x-first.x,target.z-first.z).length()
		var foot:=first.lerp(target,smoothstep(.0,1.,u))
		foot-=axis*(minf(.085,travel*.12)*tuck(u))
		if vertical<0.: vertical=u
		else: foot.y=lerpf(first.y,target.y,smoothstep(.0,1.,vertical))
		var clearance:=smoothstep(.0,.39,vertical)*(1.-smoothstep(.39,1.,vertical))
		foot.y+=lift*clearance
		return foot

# One manual stride from the current support. The match clips its endpoint
# to the court and landing circle before we plan the two contacts.
class Adjustment:
	const BACKHAND_RETURN:=.38
	var origin:Vector3
	var offset:=Vector3.ZERO
	var lead:=0
	var age:=0.
	var duration:=0.
	var quick:=false
	var pattern:=DIRECT
	var shoes:Array[Vector3]=[]
	var plants:Array[Vector3]=[]
	var yaw_from:Array[float]=[]
	var yaw_to:Array[float]=[]
	var transfer:=Vector3.ZERO
	var bounce:=0.
	var twist:=0.
	var turn:=0.
	var from_hip:=0.
	var from_chest:=0.
	var overhead_hand:=0
	var entry_hip:=Vector3.ZERO
	var right_step:=false
	var malay:=false
	var forward
	var path
	var drive:=Vector3.ZERO
	var counter:=0.

	static func manual_stride(a,crossing:bool)->float:
		var scale:float=a.stride_scale()
		var stride:float=CROSS_BEAT*scale*a.crossover_length if crossing else CHASSE_BEAT*scale/a.chasse_frequency
		return minf(a.step_limit(),stride)

	func _init(a,step:Vector3,request:Vector3,budget:float,rate:float,defending:=false,pivot:=false):
		origin=a.position
		entry_hip=a.rig.get_bone_global_pose(a.bones.Hip).origin
		# Take the same support and heading sample as a full start, without
		# inserting a second split-step before a nearby contact.
		path=a.Footwork.new()
		path.begin_split(a,a.reach_center()+request)
		shoes=path.initial
		yaw_from=path.start_angle
		if budget<=.06 or (step.is_zero_approx() and not pivot): return
		quick=defending or budget<.16
		var axis:=step.normalized()
		var span:=shoes[1]-shoes[0]
		var along:=span.dot(axis)
		var ahead:=1 if along>=0. else -1
		var previous=a.adjustment
		if previous!=null and previous.age>=previous.duration:
			drive=previous.drive
			from_hip=previous.twist
			from_chest=previous.turn
		# Leave time to land before the stroke. The peak of a smooth
		# start and stop is 1.5 times the average travel speed.
		var passing:=absf(request.z)>.55 and (span-axis*along).length()>.29
		var stride:=manual_stride(a,passing)
		var limit:=minf(rate*.73,a.max_step_hz*stride)
		offset=step.limit_length(minf(stride,limit*budget/1.5))
		var travel:=offset.length()
		lead=ahead
		if not quick and travel>.14:
			if passing and travel>absf(along)+.04:
				pattern=CROSSOVER
				lead=-ahead
			else:
				pattern=CHASSE
		var acceleration:float=21.*minf(a.push_strength,a.braking_strength)
		var span_time:=sqrt(6.*travel/acceleration)
		if pivot: span_time=maxf(.255,span_time)
		duration=minf(budget,maxf(1.5*travel/limit,span_time))
		right_step=request.x>0. and request.z==0. and offset.x>.04
		malay=pivot and not quick
		if malay:
			path.begin_close_pivot(offset,a.pivot>.5)
			if path.from_backhand:
				# A planted backhand has already turned away from the net.
				# Resume the actual pose, not the previous step's counter-swing.
				from_hip=body_heading(a,a.bones.Hip)
				from_chest=body_heading(a,a.bones.Chest)
				duration=minf(budget,maxf(duration,BACKHAND_RETURN))
			lead=-1
			return
		if request.z<0. and request.x==0. and not quick:
			# Borrow the recovery footprints only. Possession and the actual
			# post-hit recovery clock remain with the match.
			forward=a.Recovery.new()
			forward.begin(a,rate,origin+offset)
			lead=forward.lead
			return
		# Narrow the tracks to pass, then open back out on a side shuffle.
		# Keep the existing stance for a quick defensive catch.
		var stance:=Vector3(.163,0.,.084) if pattern==CROSSOVER else Vector3(.214,0.,.118)
		var change:=0. if quick else smoothstep(.10,.26,travel)
		for i in 2:
			var side:=2*i-1
			var plant:=stance*side+Vector3.UP*FLOOR
			plants.append(offset+shoes[i].lerp(plant,change))
			var facing:float=-side*(.11 if pattern==CROSSOVER else .21)-axis.x*.13
			if right_step: facing=path.parallel_heading(side,travel,travel,1.)
			yaw_to.append(lerp_angle(yaw_from[i],facing,change))

	func body_heading(a,id:int)->float:
		var basis:Basis=a.rig.get_bone_global_pose(id).basis*a.rest[id].transposed()
		return atan2(-basis.x.z,basis.x.x)

	# Settle into the same footprints used by the high backhand so the
	# swing can take over without dragging either ankle across the floor.
	func set_backhand():
		malay=false
		forward=null
		path.left_pivot=false
		plants.assign([offset+Vector3(.10,FLOOR,-.155),offset+Vector3(-.44,FLOOR,.26)])
		yaw_to.assign([2.18,2.62])
		lead=-1

	func advance(a,dt:float):
		if age>=duration:
			a.move_to(a.position,0.,dt)
			return
		if age==0. and dt>0.: duration=maxf(dt,roundf(duration/dt)*dt)
		age=minf(duration,age+dt)
		if duration-age<.00001: age=duration
		var u:=age/duration
		var axis:=offset.normalized()
		a.move_to(origin+offset*smoothstep(0.,1.,u),2.*offset.length()/duration,dt)
		var strength:=smoothstep(.04,.22,offset.length())*smoothstep(.07,.24,duration)
		var effort:=strength*(1.-smoothstep(.55,.94,u))
		drive=axis*effort*smoothstep(0.,.23,u)
		var spring:=sin(PI*u)**2*strength
		counter=lead*spring
		var support:=shoes[1]-shoes[0]
		support.y=0.
		if not axis.is_zero_approx(): transfer=support.slide(axis).limit_length(.4)*(-.072*lead*sin(TAU*u)*spring)
		bounce=.029*spring-.020*drive.length()-.016*strength*sin(TAU*u)**2
		var blend:=smoothstep(0.,.45,u)
		twist=lerp_angle(from_hip,-.23*drive.x+.21*counter*axis.z,blend)
		turn=lerp_angle(from_chest,-.14*drive.x-.12*counter,blend)
		if path.left_pivot:
			path.advance_close_pivot(offset,a.position-origin,u)
			twist=lerp_angle(from_hip,-.74,path.hip_turn)
			turn=lerp_angle(from_chest,-1.06,path.shoulder_turn)
			bounce-=.018*path.pivot_weight
		elif forward!=null:
			forward.advance(a,dt)
			bounce=forward.spring_height()
			twist=lerp_angle(from_hip,.10*counter,blend)
			turn=lerp_angle(from_chest,-.11*counter,blend)

	func swing_phase(s:int)->float:
		# A chasse has a brief flight phase. Keep a late block grounded.
		var overlap:=.10 if pattern==CHASSE else (.025 if pattern==CROSSOVER else -.008)
		var start:=.02 if s==lead else .5-overlap
		var end:=.5+overlap if s==lead else .99
		return clampf(inverse_lerp(start,end,age/duration),0.,1.)

	func heading(s:int)->float:
		var i:=(s+1)/2
		if path.left_pivot: return path.angles[i]
		if forward!=null: return forward.headings[i]
		if duration<=0. or yaw_to.is_empty(): return yaw_from[i]
		return lerp_angle(yaw_from[i],yaw_to[i],smoothstep(.06,.90,swing_phase(s)))

	func ankle(s:int,position:Vector3)->Vector3:
		var index:=(s+1)/2
		if path.left_pivot: return path.shoes[index]
		if forward!=null: return forward.shoes[index]
		var moved:=position-origin
		if duration<=0. or plants.is_empty(): return shoes[index]-moved
		if overhead_hand<0:
			var phase:=smoothstep(0.,1.,swing_phase(s))
			var shoe:=shoes[index].lerp(plants[index],phase)
			shoe+=Vector3(0.,.078,.115*s)*sin(PI*phase)
			return shoe-moved
		var lift:=.167 if pattern==CROSSOVER else (.076 if s==lead else .055)
		lift*=smoothstep(0.,.44,offset.length())
		return FootSwing.sample(shoes[index],plants[index],swing_phase(s),lift,offset.normalized())-moved

var active:=false
var net:=false
var pattern:=DIRECT
var short_run:=false
var entry:=STANDARD
var opening_yaw:=0.
var opening_pelvis:=0.
var diagonal_front:=false
var orientation:=0.
var parallel:=false
var lateral_pass:=false
var side_pad:=0.
var side_beat:=0.
var side_pairs:=0
var side_reach:=0.
var side_load:=0.
var left_pivot:=false
var from_backhand:=false
var fixed_left:=false
var pad_end:=0.
var pivot_end:=0.
var pivot_toe:=Vector3.ZERO
var pivot_release:=0.
var pivot_delay:=0.
var pivot_duration:=0.
var pivot_weight:=0.
var pivot_hip:=Vector3.ZERO
var pivot_angle:=0.
var travelled:=Vector3.ZERO
var push:=0
var split_only:=false
var replant:=false
var wrong_speed:=0.
var stop_age:=0.
var stop_span:=0.
var settle_span:=0.
var stop_at:=0.
var stop_feet:Array[Vector3]=[Vector3.ZERO,Vector3.ZERO]
var first_plant:=0
var plant_span:=0.
var gather_span:=0.
var direction:=Vector3.FORWARD
var reach:=Vector3.FORWARD
var rear:=false
var rear_forehand:=false
var stride_scale:=1.
var step_cap:=1.75
var travel_limit:=INF
var step_hz:=0.
var beat_span:=0.
var cross_stride:=0.
var front_pad:=0.
var chasse_scale:=1.
var hip_turn:=0.
var shoulder_turn:=0.
var exchange:=false
var support_at:=0.
var strike_origin:=Vector3.ZERO
var malay_pad:=false
var malay_velocity:=Vector3.ZERO
var scissor_width:=0.
var scissor_delay:=0.
var pivot_load_time:=0.
var malay_jump:bool:
	get: return not malay_velocity.is_zero_approx()
var travel_start:=0.
var heel_lift:Array[float]=[0.,0.]
var china_jump:=false
var straight_jump:=false
var rear_smash:=false
var gather_distance:=0.
var china_step_start:=0.
var china_step_end:=0.
var china_entry:=-1.
var china_speed:=0.
var china_brake:=0.
var defense:=false
var smash_recovery:=0.
var finishing_step:=false
var impact_at:=0.
var start_weight:=Vector3.ZERO
const DEFENSE_PLANT:=.048
const SOLE_ROLL:=.040
var struck:=false
var origin:=Vector3.ZERO
var lift_at:=0.
var land_at:=0.
var push_time:=0.
var air_speed:=0.
var air_brake:=.105
var long_cross:=false
var straight_retreat:=0.
var rear_transfer:=0.
# Includes the left support and the final right heel.
var front_passes:=0
var front_stride:=0.
# Relative to the player's ordinary passing rhythm. An isolated lunge
# has a plant speed, but no repeated steps to charge as a sprint.
var cadence:=0.
var plant_speed:=0.
var plant_delay:=0.
var left_cross:=false
var gather_finish:=false
var pad_mark:=0.
var cross_mark:=0.
var passes:=0
var pass_length:=0.
var turn_step:=false
var rear_pivot:=0.
var turn:=0.
var lane_sign:=1.
var heel_roll:=0.
var last:=Vector3.ZERO
var route:=Vector3.ZERO
var distance:=0.
var length:=0.
var split_time:=.095
var shared_support:=0.
var shared_hip:=Vector3.ZERO
var balance_rate:=1.
var age:=0.
var planted:=false
var ramp:=0.
var brake:=0.
var cruise:=0.
var lead_time:=0.
var contact_delay:=0.
var sync_start:=0.
var drive_start:=0.
var takeoff:=0.
var amount:=0.
var load:=0.
var finish:=0.
var jump_plant_height:=0.
var jump_plant_age:=0.
var lunge:=0.
var reach_phase:=0.
var trail_release:=0.
var bounce:=0.
# Display-only leg pose captured for the handoff to a fresh split.
var start_cross
var opening_mix:=0.
var initial:Array[Vector3]=[Vector3.ZERO,Vector3.ZERO]
var shoes:Array[Vector3]=[Vector3.ZERO,Vector3.ZERO]
var angles:Array[float]=[0.,0.]
var knee_yaw:Array[float]=[0.,0.]
var entry_velocity:=Vector3.ZERO
var step_velocity:=Vector3.ZERO
var carry:=0.
var entry_knee:Array[float]=[0.,0.]
var swing:Array[float]=[0.,0.]
var cushion:=0.
var start_angle:Array[float]=[0.,0.]
var anchors:Array[Vector3]=[Vector3.ZERO,Vector3.ZERO]
var base_angle:Array[float]=[0.,0.]
var closing:=false
var recovery:=0.
var end_offset:=Vector3.ZERO
var net_extension:=0.
var net_trim:=0.
var elapsed_close:=0.
var close_at_hit:=-1.
var duration:=0.
var braking:=1.
var brake_extra:=0.
var balance_extra:=0.
var landing_ready:=0.
var back_turn_at:=0.
var back_plant:=Vector3.ZERO
var rear_load:=0.
var smash_drive:=0.
var entry_speed:=0.
var load_axis:=Vector3.ZERO
var turn_time:=0.
var backhand_ready:=0.
var impact_lunge:=0.
var restart_at:=0.
var coast_time:=0.
var coast_velocity:=Vector3.ZERO
var balance_shift:=Vector3.ZERO
var drift:=Vector3.ZERO
var contact_offset:=Vector3.ZERO
var last_span:=0.
var last_plant:=Vector3.ZERO
var tracking:=false
var airborne:=false

# Follow the racket shoe in court coordinates, including a cross step.
# Once planted, its contribution decays even if the stance stays wide.
func track_plant(ankle:Vector3,dt:float):
	if not tracking:
		last_plant=flat(ankle)
		tracking=true
	if ankle.y>FLOOR+.026:
		airborne=true
	if airborne:
		last_span=flat(ankle).distance_to(last_plant)
		if ankle.y<=FLOOR+.012: airborne=false
	else:
		last_span*=exp(-dt/.145)
	if not airborne: last_plant=flat(ankle)

# A short velocity history survives the last zero-speed sample of a
# planned stop. A settled stroke has no remaining horizontal impulse.
func absorb(a,velocity:Vector3,contact:=Vector3.ZERO):
	balance_rate=a.braking_strength
	impact_lunge=lunge
	if closing and not defense and not exchange: close_at_hit=elapsed_close
	plant_delay=DEFENSE_PLANT if defense else 0.
	if close_at_hit>=0.: plant_delay=maxf(0.,duration*.77-close_at_hit)
	brake_extra=0.
	balance_extra=0.
	balance_shift=Vector3.ZERO
	drift=Vector3.ZERO
	contact_offset=a.weight_offset
	landing_ready=0.
	back_turn_at=0.
	rear_load=0.
	smash_drive=0.
	load_axis=Vector3.ZERO
	turn_time=0.
	backhand_ready=0.
	restart_at=0.
	coast_time=0.
	coast_velocity=Vector3.ZERO
	if china_jump:
		# The China jump already brakes horizontally after landing.
		landing_ready=maxf(0.,land_at-age)+air_brake
		load_axis=route
		turn_time=air_brake
		return
	if a.landing_span>0.:
		# A retreating jump has to arrest the centre of mass even if the
		# racket has caught up to the shuttle by the time of impact.
		rear_load=smoothstep(0.,1.25,a.jump_velocity.z*a.side)
		var lean:=smoothstep(.10,1.05,(contact.z-contact_offset.z)/a.stride_scale())
		lean=maxf(lean,smoothstep(.05,.33,contact_offset.z/a.stride_scale()))
		if malay_jump:
			# Catch a lateral flight on the outside foot, then plant inside.
			# The heel must take weight before a return can lift it again.
			scissor_width=smoothstep(.23,.67,-malay_velocity.x)
			scissor_delay=lerpf(.073,.137,scissor_width)
		if a.struck_hand<0:
			# The racket foot lands facing the baseline. Absorb the
			# landing before stepping back around the support foot.
			back_plant=flat(a.position+a.jump_velocity*a.landing_span)
			var settle:=maxf(a.jump_brake,(.085+.055*rear_load)/a.braking_strength)
			back_turn_at=a.landing_span+settle
			landing_ready=back_turn_at+(.30+.065*lean)/sqrt(a.braking_strength)
			return
		if a.struck_kind!=a.F.SMASH:
			balance_extra=(.14*rear_load+.12*lean)/a.braking_strength
			load_axis=Vector3.BACK
			turn_time=.48*balance_extra
			landing_ready=a.landing_span+maxf(a.jump_brake,clampf((.055+.08*a.landing_span)/a.braking_strength,.06,.095))+balance_extra
			if malay_jump: landing_ready=maxf(landing_ready,a.landing_span+scissor_delay+.012)
			return
		# The left support takes the landing and the right shoe finishes
		# the scissor. Use the contact relative to the loaded centre, not
		# the arch during preparation, to decide how long it takes to turn.
		var scale:float=1./a.stride_scale()
		var arm:=flat(contact-contact_offset)*scale
		var behind:=smoothstep(.04,.92,arm.z)
		var back_load:=smoothstep(.07,.34,contact_offset.z*scale)
		var wide:=smoothstep(.82,1.35,absf(arm.x))
		var stress:=clampf(behind+.38*back_load+.60*wide+.82*rear_load,0.,1.)
		var cushion:=maxf(a.jump_brake,clampf((.036+.075*a.landing_span)/a.braking_strength,.05,.09))
		balance_extra=.176*stress/a.braking_strength
		load_axis=Vector3(signf(arm.x)*wide,0.,behind+back_load+rear_load).normalized()
		balance_shift=load_axis*(.085*stress)
		turn_time=.062*stress/a.braking_strength
		landing_ready=a.landing_span+cushion+balance_extra
		if a.vertical_smash: landing_ready=maxf(landing_ready,a.landing_span+VERTICAL_LAND_DELAY)
		if malay_jump: landing_ready=maxf(landing_ready,a.landing_span+scissor_delay+.012)
		smash_drive=1.-stress
		return
	if a.position.y>.01: return
	if a.struck_hand<0 and a.Stroke.family(contact,a.struck_kind)==a.Stroke.OVERHEAD:
		# The pelvis faces the baseline at impact. Finish the actual
		# unwind even if the contact itself was comfortably in reach.
		backhand_ready=.038+.337/sqrt(a.braking_strength)
	# Either player can be wrong-footed even at zero running speed.
	# +Z is behind the player on both ends. Measure the racket's extension
	# from the transferred centre and the load already over the back foot.
	if contact.y>0.:
		var scale:float=1./a.stride_scale()
		var arm:Vector3=(contact-contact_offset)*scale
		var rear:=smoothstep(.10,1.05,arm.z)
		var back_load:=smoothstep(.05,.33,contact_offset.z*scale)
		var wide:=smoothstep(.78,1.32,absf(arm.x))*(1.-.8*lunge)
		var low:=smoothstep(.94,1.37,-arm.z)*(1.-smoothstep(.35,1.22,arm.y))
		var forward:=maxf(smoothstep(.96,1.55,-arm.z),smoothstep(.12,.38,-contact_offset.z*scale))
		# The planted front stride is measured separately below.
		if (close_at_hit>=0. and close_at_hit<duration) or defense: forward=0.
		var load:=Vector3(.15*wide*signf(arm.x),0.,.31*rear+.10*back_load-maxf(.14*low,.13*forward))
		# A planted reach still needs a weight transfer even if the root
		# has stopped. Measure the final stride, not total running distance.
		var extension:=lunge
		var span_load:=smoothstep(.48,1.55,last_span*scale)
		if defense:
			extension=1.
			span_load=maxf(span_load,smoothstep(.08,1.1,length*scale))
		var stretch:=extension*(.055+.105*maxf(span_load,smoothstep(.9,1.50,flat(arm).length())))
		balance_extra=minf(.38,(load.length()+stretch)/a.braking_strength)
		balance_shift=(load*.43).limit_length(.14)
		load_axis=load+flat(contact).normalized()*stretch
	var speed:=velocity.length()
	var span:float=last_span/a.stride_scale()
	var load_speed:=speed/6.
	var load_stride:=minf(1.,span/1.65)*smoothstep(.075,1.1,speed)
	var stress:=clampf((.68*load_speed+.46*load_stride)/a.braking_strength,0.,1.)
	if speed>=.075:
		brake_extra=.119*stress
		drift=velocity.normalized()*(.142*stress)
		# In local coordinates the baseline is +Z at either end. Only
		# speed carried away from base adds to the stop in the corners.
		var outward:Vector3=flat(a.position)*a.side-F.Court.BASE_MARK
		var away:=maxf(0.,velocity.dot(outward.normalized()))
		brake_extra+=.065*smoothstep(.4,2.6,outward.length())*smoothstep(.3,5.5,away)/a.braking_strength
	# Braking starts at the heel. A hard approach and a rapid succession
	# of supports both need recovery, even if the last root sample is zero.
	var rush:=smoothstep(3.1,5.8,plant_speed)
	var tempo:=smoothstep(.96,1.18,cadence)*smoothstep(.6,3.4,plant_speed)
	brake_extra+=(.055*rush+.054*tempo)/a.braking_strength
	load_axis=(load_axis+drift).normalized()
	turn_time=minf(.18,.45*balance_extra+.8*brake_extra)
	if defense:
		turn_time=maxf(turn_time,(.105+.045*float(a.struck_hand<0))/a.braking_strength)

# Both the return to base and the next approach start on the loaded
# support. Staying on the same line costs less than reversing the hips.
func ready_for(next:Vector3)->float:
	var travel:=smoothstep(.35,1.4,next.length())
	var opposition:=.5*(1.-load_axis.dot(next.normalized()))
	return push_at()+turn_time*opposition*travel

# Freeze the deadline when committing to the next direction.
# Reading the shuttle and braking overlap. If already returning, only
# the current run can require a new stop, never the expired lunge.
func plan_restart(a,landing:Vector3):
	coast_time=0.
	var next:Vector3=flat(landing-a.reach_center())*a.side
	var direction:=next.normalized()
	var travel:=smoothstep(.35,1.4,next.length())
	restart_at=ready_for(next)
	if a.strike_age>push_at() and not (china_jump and active):
		var speed:float=a.approach_velocity.length()
		if speed<.6: return
		# The return run has taken over from the original support leg.
		var turn:=1.-smoothstep(-1.,.8,a.approach_velocity.normalized().dot(direction))
		coast_time=.156*smoothstep(.6,4.,speed)*turn*travel/a.braking_strength
		coast_velocity=a.approach_velocity*a.side
		restart_at=a.strike_age+coast_time

func brake_return(a,dt:float):
	# Integrate a linear velocity ramp, including the last partial tick.
	var remaining:float=clampf(restart_at-a.strike_age,0.,coast_time)
	var step:=minf(dt,remaining)
	var delta:=coast_velocity*(step*(remaining-.5*step)/coast_time)
	a.move_to(a.position+delta,coast_velocity.length(),dt)

func braking_offset(t:float)->Vector3:
	var duration:=.055+brake_extra
	var coast:=plant_delay
	# The front leg can brake only after the heel hits the floor.
	var u:=clampf((t-coast)/duration,0.,1.)
	var travel:=minf(t,coast)+duration*u*(1.-.5*u)
	return contact_offset+drift*(travel/(coast+.5*duration))

# The centre follows the stroke, then crosses back over the planted feet.
# Keep the original momentum ramp separate from the slower body transfer.
func transfer_end()->float:
	return push_at() if balance_extra>0. or brake_extra>0. else .065+plant_delay

func recovery_offset(t:float)->Vector3:
	var offset:=braking_offset(t)
	if balance_extra<=0. and brake_extra<=0.: return offset
	var peak:=.06+brake_extra+.24*balance_extra+plant_delay
	if rear_load>0.: peak=minf(push_at()-.01,support_at+.025)
	var transfer:=smoothstep(0.,peak,t)
	return (offset+balance_shift*transfer)*(1.-smoothstep(peak,push_at(),t))

func push_at()->float:
	if landing_ready>0.: return landing_ready
	# A balanced drive can leave on the follow-through. A late plant,
	# loaded knee or hard stop must still finish taking the weight.
	var plant:=lerpf(.068,.22,smoothstep(.01,.09,balance_extra+.5*brake_extra))
	plant=lerpf(plant,.145,1. if defense else smoothstep(.38,.96,impact_lunge))
	if exchange: plant=support_at+.014
	var balanced:=plant/clampf(balance_rate,.75,1.25)+brake_extra+balance_extra+(0. if defense else plant_delay)
	return maxf(balanced+smash_recovery,backhand_ready)

func return_gain(t:float,ready:=0.)->float:
	var start:=maxf(push_at(),ready)
	return smoothstep(start,start+lerpf(.115,.083,smash_drive)+.52*brake_extra+.23*balance_extra,t)


static func flat(v:Vector3)->Vector3:
	return Vector3(v.x,0,v.z)

# Near the player allow for small depth errors. Farther out, use the
# bearing from the centre of weight, so wide balls can still be lateral.
static func is_lateral(dx:float,dz:float)->bool:
	var width:=absf(dx)
	return absf(dz)<width and absf(dz)<=maxf(LEVEL_BAND,width*SIDE_SLOPE)

# Each nonzero component is an independent start key. Keep the central
# lane for lateral input without masking the depth of a wide return.
static func start_axes(delta:Vector3)->Vector3:
	# Ignore sub-millimetre integration error in level feeds.
	var depth:=0. if absf(delta.z)<.001 else signf(delta.z)
	var side:=signf(delta.x) if absf(delta.x)>CENTRAL_HALF_WIDTH or depth==0. else 0.
	return Vector3(side,0.,depth)

static func net_pickup(point:Vector3,contact:Vector3)->bool:
	var low:=point.y<1.35 and contact.z<-2.73 and absf(point.z)<NET_DEPTH+.50
	return low or (absf(point.z)<NET_DEPTH and point.y<1.99 and contact.z<-.12)

static func split_duration(eta:float,run_time:float,front:=false)->float:
	# A low, fast split gets the first push off earlier on a short return.
	var spare:=eta-run_time
	var quick:=.060 if front else .082
	return lerpf(quick,.106,smoothstep(.14,.58,spare))

static func remaining_split(a,full:float)->float:
	return lerpf(full,minf(full,.064),a.recovery.readiness(a.strike_age))

static func push_span(a,front:bool)->float:
	return (.075 if front else .088)/a.push_strength

static func stop_span_time(a,front:bool)->float:
	return (.106 if front else .116)/a.braking_strength

# Both ramps spend half their duration below cruise speed on average.
static func run_margin(a,run:float,front:bool)->float:
	return minf(run*.55,.5*(push_span(a,front)+stop_span_time(a,front)))

static func yaw(v:Vector3)->float:
	return atan2(-v.x,-v.z)

static func across(v:Vector3)->Vector3:
	return Vector3(-v.z,0,v.x)

# The flight solver includes drag. Time left at the chosen contact gives a
# better measure of pressure than launch speed, especially on a high clear.
static func preparation(height:float,incoming:float)->float:
	return .045+.067*smoothstep(1.5,2.32,height)+.064*smoothstep(6.,22.,incoming)

# Compare adjacent gaits where both are viable. The extra support of
# a crossover costs time at short range, while a long chasse needs more
# footfalls and braking. Reserve preparation time before comparing them.
static func choose_pattern(span:float,available:float,speed:=4.69,scale:=1.,ready:=0.,step_limit:=1.8,braking_strength:=1.)->int:
	var reference:=span/scale
	var margin:=available-ready-span/speed
	if reference<=DIRECT_RANGE and span<=step_limit: return DIRECT
	if reference<=CROSS_RANGE: return CHASSE
	var pressure:=1.-smoothstep(.01,.16,margin)
	var braking:=1./braking_strength
	var stride:=minf(1.,step_limit/(1.75*scale))
	var chasse:float=(reference-CROSS_RANGE)*braking
	var cross:float=.02+.34*pressure+.14*(1.-stride)
	if reference<=2.45 and chasse<=cross: return CHASSE
	# A preparatory step distributes a long or hurried final reach.
	var load:float=(reference-2.73)*braking+.65*(1.-smoothstep(.12,.28,margin))
	if reference>2.73 and load>.65*stride: return CHASSE_CROSS
	return CROSSOVER

# A grounded attacking clear leaves much less time than a defensive
# clear. Spread a short preparation reserve over the strides still ahead
# instead of planting both shoes and only then starting the stroke.
func sync_overhead(eta:float):
	if contact_delay>0. or not rear_forehand or china_jump or malay_jump or struck or planted or defense: return
	if length<1.48*stride_scale or distance>length*.55: return
	var spare:=eta+age-drive_start-lead_time
	var left:=lead_time-maxf(0.,age-drive_start)
	# Keep an early balanced stance on a towering clear. Do not stretch
	# the running steps into slow motion or force a late runner to wait.
	var allowance:=.48
	if (left_cross or long_cross) and passes==1 and length>=2.8*stride_scale:
		# One full crossover can absorb extra time. Keep the running
		# cadence when chasing a deep ball with multiple passes.
		allowance=.76
	if spare<=0. or spare>minf(allowance,left*.92): return
	sync_start=maxf(0.,age-drive_start)
	contact_delay=spare

# Practice and live play integrate exactly the same displacement,
# even when take-off falls between two physics ticks.
func planned_advance(dt:float)->float:
	var t:=age-drive_start
	return travel_at(t+dt)-travel_at(t)

# Do not translate the root until the ankle targets have landed. Integrate
# just the part of this physics tick after landing, including slow motion.
func travel_dt(dt:float,_eta:float,remaining:float,speed:float)->float:
	var free:=clampf(age+dt-drive_start,0.,dt)
	if free<=0.: return 0.
	if remaining<=0. or speed<=0.: return 0.
	# Even a retarget or an impossible deadline must respect the feet.
	free*=minf(1.,travel_limit/speed)
	# Budget both halves of the velocity ramp at take-off. Sample the
	# integral so a short push also finishes at zero speed at 120/240 Hz.
	var t:=age+dt-drive_start
	var stride:=planned_advance(dt)
	# A late shot selection or a jump can move the target mid-stride.
	if t-dt>=lead_time+contact_delay or (remaining>length-distance+.002 and t>=ramp): return free
	return clampf(stride/speed,0.,free)

func travel_at(t:float)->float:
	if t<=0.: return 0.
	if contact_delay>0. and t>sync_start:
		# Join an existing run without a velocity jump. With an early
		# selection stretch the cadence evenly, including the push.
		var u:=clampf((t-sync_start)/(lead_time+contact_delay-sync_start),0.,1.)
		t-=contact_delay*(u if sync_start==0. else u*u*(2.-u))
	if t>=lead_time: return length-travel_start
	if pivot_delay>0.: t-=pivot_delay*smoothstep(0.,pivot_duration,t)
	if t<ramp:
		var u:=t/ramp
		return entry_speed*t+(cruise-entry_speed)*ramp*u*u*u*(1.-.5*u)
	var end:=lead_time-pivot_delay
	if t>end-brake:
		var u:=(end-t)/brake
		return length-travel_start-cruise*brake*u*u*u*(1.-.5*u)
	return cruise*(t-.5*ramp)+.5*ramp*entry_speed

# The landing alone chooses the split, in the player's court frame.
# No path to the interception, racket hand or movement key is needed.
func begin_split(a,landing:Vector3):
	start_cross=a.shape.cross_pose
	opening_mix=0.
	last=flat(a.position)
	if a.recovery.active: amount=1.
	var aim:=flat(a.global_basis.inverse()*(landing-a.reach_center()))
	if aim.is_zero_approx(): aim=Vector3.FORWARD
	push=1 if aim.x<0. else -1
	parallel=is_lateral(aim.x,aim.z)
	# Frozen drills have a predicted landing but no interception point.
	if split_only: net=absf(landing.z)<NET_DEPTH and aim.z<-.12
	direction=aim.normalized()
	if parallel:
		direction=Vector3.RIGHT*(-push)
	elif absf(direction.z)<.5:
		direction=Vector3(-push*.8660254,0,signf(aim.z)*.5)
	opening_yaw=push*.32 if parallel else clampf(yaw(direction),-.84,.84)
	diagonal_front=aim.z<0. and not parallel and not is_lateral(aim.z,aim.x)
	opening_pelvis=0. if parallel else opening_yaw*.76
	if diagonal_front:
		# Bring the leading hip forward with the ankle. The chest can
		# turn toward the shuttle independently of the pelvic line.
		var stance:=split_foot(1)-split_foot(-1)
		opening_pelvis=atan2(-stance.z,stance.x)
		opening_yaw=yaw(direction)*.36
	route=direction
	drive_start=split_time
	for i in 2:
		var bone:String="ShoeR" if i==1 else "ShoeL"
		var shoe:Transform3D=a.rig.get_bone_global_pose(a.bones[bone])
		initial[i]=shoe.origin
		# Undo the GLB rest orientation before reading the ground heading.
		var basis:Basis=shoe.basis*a.rest[a.bones[bone]].transposed()
		start_angle[i]=yaw(-basis.z)
	shared_support=a.recovery.readiness(a.strike_age)
	if shared_support>0.:
		shared_hip=a.rig.get_bone_global_pose(a.bones.Hip).origin
		replant_split()
	active=true

# A mistaken first read commits the split and a short push. Keep the
# receiving foot in front of the moving hip until it takes the load.
func begin_wrong_step(a,axis:Vector3,room:=-1.):
	split_only=true
	begin_split(a,a.reach_center()+axis)
	stride_scale=a.stride_scale()
	if room>=0.:
		# Reuse the live travel footprints. A short or sideways read
		# shuffles; a longer depth read has room for passing strides.
		length=room
		pattern=CROSSOVER if not parallel and room>CROSS_RANGE*stride_scale else CHASSE
		lane_sign=-1. if route.z>0. else 1.
		chasse_scale=stride_scale/a.chasse_frequency
		cross_stride=CROSS_BEAT*stride_scale
	if axis==Vector3.BACK:
		opening_yaw=-.42
		opening_pelvis=-.36

func wrong_stage()->String:
	if age<split_time: return "开合启动"
	if stop_span==0.: return "蹬地移动"
	return "支撑脚制动" if stop_age<stop_span else "重心调整"

func hold_brake()->bool:
	return stop_span>0. and pattern!=DIRECT and not struck

func replant_split():
	replant=true
	amount=1.
	shoes.assign(initial)
	angles.assign(start_angle)
	knee_yaw.assign(start_angle)

func plan_stop_feet():
	# Land around the actual stopping point. A crossover may have both
	# shoes on the same side of it, even when one is already grounded.
	var centre:=direction*stop_at
	# Keep the current fore/aft order so the arriving shoe never has
	# to pass through the support shoe during a lateral stop.
	var stagger:=clampf(.5*(anchors[1].z-anchors[0].z),-.13,.13)
	var stance:=Vector3(.23,0.,stagger)
	for i in 2:
		stop_feet[i]=centre+stance*(2*i-1)+Vector3.UP*FLOOR
		base_angle[i]=angles[i]
	var left_up:=anchors[0].y>FLOOR+.001
	var right_up:=anchors[1].y>FLOOR+.001
	if left_up!=right_up:
		first_plant=0 if left_up else 1
	elif left_up:
		first_plant=0 if anchors[0].distance_to(stop_feet[0])<anchors[1].distance_to(stop_feet[1]) else 1
	else:
		first_plant=1 if stance.dot(direction)>0. else 0
	var other:=1-first_plant
	# An airborne foot finishes its swing. A grounded one must stay
	# planted until the opposite foot is ready to take the load.
	var travel:=anchors[first_plant].distance_to(stop_feet[first_plant])
	plant_span=clampf(.046+.115*travel,.064,.155)
	gather_span=clampf(.055+.13*anchors[other].distance_to(stop_feet[other]),.078,.175)
	if anchors[other].y>FLOOR+.001:
		gather_span=maxf(plant_span+.028,gather_span)
	var last_plant:=gather_span if anchors[other].y>FLOOR+.001 else plant_span+gather_span
	settle_span=maxf(settle_span,last_plant+.04-stop_span)

func plant_wrong_step(i:int)->Vector3:
	var first:=i==first_plant
	var airborne:=anchors[i].y>FLOOR+.001
	var start:=0. if first or airborne else plant_span
	var u:=clampf((stop_age-start)/(plant_span if first else gather_span),0.,1.)
	var blend:=smoothstep(0.,1.,u)
	var travel:=flat(stop_feet[i]-anchors[i]).length()
	var lift:=minf(.075,travel*.22)
	if airborne: lift*=1.-smoothstep(FLOOR,FLOOR+.065,anchors[i].y)
	var foot:=anchors[i].lerp(stop_feet[i],blend)
	foot.y+=lift*sin(PI*u)
	angles[i]=lerp_angle(base_angle[i],-.21*(2*i-1),blend)
	knee_yaw[i]=angles[i]
	swing[i]=0.
	return foot

func start_braking(a,turn_to:Vector3,room:float):
	var reverse:=maxf(0.,-direction.dot(flat(turn_to).normalized()))
	var force:=clampf(a.braking_strength,.65,1.5)
	stop_span=(.063+wrong_speed*(.018+.009*reverse))/force
	settle_span=(.044+.013*wrong_speed+.026*reverse)/force
	if pattern!=DIRECT:
		# The deceleration curve and both feet must agree on the boundary.
		wrong_speed=minf(wrong_speed,2.*room/stop_span)
	stop_at=distance+.5*wrong_speed*stop_span
	for i in 2: anchors[i]=shoes[i]+direction*distance
	if pattern!=DIRECT:
		plan_stop_feet()
		return
	for i in 2:
		var lead:=(2*i-1)!=push
		var offset:=anchors[i].dot(direction)-stop_at
		# Keep a planted shoe fixed if the leg can span the stop.
		var grounded:=shoes[i].y<=FLOOR+.004
		var goal:=clampf(offset,.27,.48) if lead else clampf(offset,-.51,-.21)
		if lead and grounded and offset>=.10 and offset<=.52: goal=offset
		stop_feet[i]=flat(anchors[i])+direction*(goal-offset)+Vector3.UP*FLOOR

func advance_wrong_step(a,dt:float,held:bool,turn_to:Vector3,rate:float,room:float)->bool:
	if age<split_time:
		var part:=minf(dt,split_time-age)
		update(a,part,a.position,a.position,1.,0.)
		dt-=part
		if dt<=.000001: return false
	age+=dt
	var t:=age-split_time
	var stride:=.56*stride_scale
	var push_time:=.105 if pattern!=DIRECT else .075
	if stop_span==0. and ((not held and t>=push_time) or room<=.04+wrong_speed*.09):
		start_braking(a,turn_to,room)
	var previous:=distance
	if stop_span==0.:
		var limit:=rate*.73
		if pattern!=DIRECT:
			limit=minf(limit,a.max_step_hz*(cross_stride if pattern==CROSSOVER else CHASSE_BEAT*chasse_scale))
		var next:=minf(limit,wrong_speed+21.*a.push_strength*dt)
		distance+=.5*(next+wrong_speed)*dt
		wrong_speed=next
	else:
		stop_age+=dt
		var left:=maxf(0.,stop_span-stop_age)
		distance=stop_at-.5*wrong_speed*left*left/stop_span
	distance=minf(distance,previous+room)
	a.move_to(a.position+direction*(distance-previous),rate,dt)
	a.step_balance(dt,false,a.position,a.position,0.)
	var drive:=smoothstep(0.,.112,t)
	var stop:=clampf(stop_age/maxf(.001,stop_span),0.,1.)
	var settle:=smoothstep(stop_span,stop_span+maxf(.001,settle_span),stop_age)
	load=(1.-drive)*(1.-stop)
	orientation=(1.-.54*drive)*(1.-settle)
	side_load=lerpf(.50,1.,smoothstep(.8,4.,wrong_speed))*smoothstep(.12,.96,stop)*(1.-settle)
	bounce=-.083*load+.018*sin(PI*drive)*(1.-stop)
	if pattern!=DIRECT:
		var beat:=cross_stride if pattern==CROSSOVER else CHASSE_BEAT*chasse_scale
		bounce+=.034*sin(PI*distance/beat)*(1.-stop)
	for i in 2:
		var s:=2*i-1
		if pattern!=DIRECT:
			shoes[i]=moving_foot(s,distance) if stop_span==0. else plant_wrong_step(i)-direction*distance
			continue
		if stop_span==0.:
			# Alternate the moving shoe and the fixed support in court space.
			var cycle:=maxf(0.,distance/stride-(.0 if s!=push else .50))
			var first:=split_foot(s)+direction*stride*floorf(cycle)
			var u:=minf(1.,fmod(cycle,1.)/.60)
			shoes[i]=swing_foot(s,first,first+direction*stride,u,.085,direction)
		else:
			# The trailing shoe can unload after the outside foot lands.
			var delayed:=s==push and anchors[i].y<=FLOOR+.004
			var u:=clampf(inverse_lerp(.44 if delayed else 0.,.48 if s!=push else 1.,stop),0.,1.)
			var lift:=minf(.045,anchors[i].distance_to(stop_feet[i])*.22)
			shoes[i]=anchors[i].lerp(stop_feet[i],smoothstep(0.,1.,u))
			shoes[i].y+=lift*sin(PI*u)
		shoes[i]-=direction*distance
	if pattern==DIRECT: return settle>=1.
	if stop_span==0.: return false
	# The velocity filter otherwise carries the last stride into the
	# next split, even though the pelvis has stopped.
	a.approach_velocity=a.approach_velocity.limit_length(wrong_speed*(1.-settle))
	a.run=minf(a.run,1.-settle)
	if settle<1.: return false
	wrong_speed=0.
	var centre:=flat((shoes[0]+shoes[1])*.5)
	planted=shoes[0].y<=FLOOR+.001 and shoes[1].y<=FLOOR+.001 and shoes[1].x-shoes[0].x>.35
	return planted and centre.distance_to(flat(a.weight_offset))<.04

func begin(a,landing:Vector3,point:Vector3,mark:Vector3,_delay:float,eta:float,speed:float,incoming:=0.):
	if eta>=9.: return
	begin_split(a,landing)
	var contact:=flat(a.to_local(point))
	net=net_pickup(point,contact)
	rear=point.y>1.80 and not parallel and direction.z>0.
	rear_forehand=rear and a.hand>0
	braking=a.braking_strength
	stride_scale=a.stride_scale()
	step_cap=a.crossover_limit()
	chasse_scale=stride_scale/a.chasse_frequency
	if rear and push==1:
		entry=BACK_TURN if a.hand<0 else (MALAY if absf(landing.x-a.reach_center().x)<=1. else STANDARD)
	var path:=flat(a.to_local(mark))
	route=path.normalized() if path.length()>.05 else direction
	lane_sign=-1. if route.z>0. else 1.
	split_time=remaining_split(a,split_duration(eta,path.length()/speed,net)*a.reaction_scale())
	drive_start=split_time
	# A fresh running split can push immediately along the existing stride.
	if entry_speed>0.: drive_start=0.
	var available:=maxf(0.,eta-drive_start)
	length=minf(path.length(),speed*available)
	planted=path.is_zero_approx()
	if parallel and not net and length<=DIRECT_RANGE*stride_scale:
		side_reach=smoothstep(.03,.36,length*route.dot(direction))
	# Budget the fastest route before choosing how much of the available
	# flight to spend on the same footprints at lower cadence.
	var run:=length/speed
	var spare:=maxf(0.,available-run)
	# A slow clear leaves time for a longer passing stride. Reserve time
	# for the plant and a possible jump before spending any of it.
	long_cross=rear_forehand and push<0 and length>=2.48*stride_scale and spare>.16
	turn_step=entry==BACK_TURN and length>DIRECT_RANGE*stride_scale and length<=2.84*stride_scale and spare>.16
	# The overhead side starts with a pad. Leave enough time to load
	# the right foot for a jump, even when slowing down a long clear.
	left_cross=rear_forehand and push>0 and not malay_pad and length>CROSS_RANGE*stride_scale
	left_pivot=rear_forehand and push>0 and length>.12 and not split_only
	if left_pivot:
		plan_left_pivot()
	ramp=push_span(a,net)
	brake=stop_span_time(a,net)
	if left_pivot:
		# The right-foot plant has to coincide with the overhead turn.
		ramp=.052/a.push_strength
		brake=.102/a.braking_strength
	elif net and length<=DIRECT_RANGE*stride_scale:
		ramp=.040/a.push_strength
		brake=.091/a.braking_strength
	var ready:=preparation(point.y,incoming)
	pattern=choose_pattern(length,available,speed,stride_scale,ready,a.step_limit(),braking)
	if left_cross: pattern=CROSSOVER
	if long_cross: pattern=CHASSE_CROSS
	if turn_step: pattern=CHASSE
	if net and length>=2.73*stride_scale:
		pattern=CROSSOVER
	if pattern in [CROSSOVER,CHASSE_CROSS]:
		# Short or rushed straight retreats also need the side-on rear
		# footprints. Keep the selected pattern and its original beat budget.
		if rear_forehand and push<0:
			straight_retreat=1.-smoothstep(.16,.50,absf(route.x))
		var quick_rear:=not long_cross and straight_retreat>0.
		if quick_rear: long_cross=true
		plan_passes(a.crossover_length)
		if quick_rear: beat_span=cross_stride
		travel_limit=minf(speed,beat_span*a.max_step_hz)
		run=length/travel_limit
		spare=maxf(0.,available-run)
	if pattern!=DIRECT or entry==MALAY:
		# Protect a high contact and the option to jump. With less time,
		# spend the reserve on reaching the shuttle, not on waiting.
		var reserve:=ready if rear else (.043 if net else .018)
		if rear_forehand: reserve+=.28
		if entry==MALAY or turn_step: reserve=maxf(reserve,.16)
		var slack:=maxf(0.,spare-(ramp+brake)*.5-reserve)
		var stretch:=lerpf(.25,.33,smoothstep(DIRECT_RANGE,2.65,length/stride_scale))
		run+=minf(run*stretch,slack)
	# On a late arrival keep the push and let the ball pass if necessary.
	# A running split has already supplied some of the initial velocity.
	var budget:=minf(run,.5*(ramp+brake))
	budget-=minf(budget,.5*ramp)*entry_speed/speed
	var minimum:=lerpf(.105,.205,smoothstep(.08,.64,length))
	minimum=maxf(minimum,.209*side_reach)
	if left_pivot: minimum=maxf(minimum,.203 if fixed_left else .266)
	lead_time=maxf(run+budget,minf(available,minimum))
	var scale:=minf(1.,lead_time/maxf(.0001,ramp+brake))
	ramp*=scale
	brake*=scale
	entry_speed=minf(entry_speed,length/maxf(.00001,lead_time))
	cruise=(length-.5*ramp*entry_speed)/maxf(.00001,lead_time-(ramp+brake)*.5)
	if left_pivot and not left_cross:
		# Spend spare flight time on loading the pivot. Ease back up to
		# normal stride speed before the next plant, preserving the brake.
		var reserve:=preparation(point.y,incoming)+.19
		pivot_delay=clampf(available-lead_time-reserve,0.,.049)
		pivot_duration=minf(lead_time,pivot_end/cruise+ramp*.5+.034)+pivot_delay
		lead_time+=pivot_delay
	if pattern!=DIRECT:
		var step_scale:float=chasse_scale if pattern==CHASSE else stride_scale*a.crossover_length
		cadence=cruise/(speed*.86)*stride_scale/step_scale
		if beat_span>0.: step_hz=cruise/beat_span
	short_run=not net and length<=CROSS_RANGE*stride_scale and not planted
	lateral_pass=parallel and not net and not short_run and pattern in [CROSSOVER,CHASSE_CROSS]
	if lateral_pass:
		# One outside plant and one pass per pair, then one beat to brake.
		side_pad=.61*stride_scale if pattern==CHASSE_CROSS else 0.
		side_pairs=maxi(1,roundi(((length-side_pad)/stride_scale-1.)*.5))
		side_beat=(length-side_pad)/(2*side_pairs+1)

# Work in court metres. A beat is one advancing step, not the distance
# covered by the same shoe over a complete left/right cycle.
func plan_passes(stride_factor:float):
	var reach_scale:=stride_scale*stride_factor
	# Open the first passing stride on the way in instead of topping
	# out at the cadence limit on a short crossover.
	var base_stride:=.96 if net else .78
	cross_stride=minf(step_cap,lerpf(base_stride,1.36,smoothstep(2.55,4.05,length/stride_scale))*reach_scale)
	beat_span=cross_stride
	if left_cross or long_cross:
		# Both rear routes leave a left support and finish on the right.
		# Divide only the distance BETWEEN the two left footprints.
		pad_mark=pivot_ankle().dot(route) if left_cross else minf(.35*stride_scale,step_cap)
		var support:=length-flat(REAR_STANCE).dot(route)
		# Let the pad absorb a small remainder before adding two steps.
		var needed:=support-2.*step_cap
		if long_cross and needed<=minf(.60*stride_scale,step_cap):
			pad_mark=maxf(pad_mark,needed)
		elif left_cross and needed>pad_mark and needed-pad_mark<=.11*stride_scale:
			pivot_toe+=route*(needed-pad_mark)
			pad_mark=needed
		var span:=support-pad_mark
		passes=maxi(1,ceili(span/(2.*step_cap)-.000001))
		pass_length=span/passes
		gather_finish=left_cross and passes==1 and length<3.20*stride_scale
		var mid:=pass_length*(.56 if gather_finish else .50)
		if malay_jump:
			# Leave room for a long final right stride into takeoff.
			mid=pass_length*.48
		if long_cross:
			# Shift some distance onto the first passing step to give
			# the leg time to come through after the gather.
			mid+=maxf(0.,gather_end()+rear_lead()-pad_mark)*.5
		mid=clampf(mid,pass_length-step_cap,step_cap)
		cross_mark=pad_mark+mid
		# Use the shortest interval between successive plants, including
		# the transition out of the pad. The closing stance is not a run.
		beat_span=minf(mid,pass_length-mid)
		if left_cross:
			# The Malay pad takes weight as soon as the toe arrives.
			# The heel keeps turning while the other leg passes through.
			var support_at_pad:=pad_end if malay_jump else pivot_end
			beat_span=minf(beat_span,cross_mark-rear_lead()-support_at_pad)
		else:
			beat_span=minf(beat_span,cross_mark-rear_lead()-gather_end())
	elif net and length>=2.73*stride_scale:
		# Count the support as part of the run, avoiding two tiny steps
		# just before the lunge. Keep the correct split push and finish L/R.
		var span:=length-.51
		var count:=2 if push<0 else 3
		count+=2*maxi(0,ceili((span/step_cap-count)*.5))
		if count>=3 and span<=(count-1)*step_cap+.60*stride_scale:
			front_pad=minf(.60*stride_scale,span/count)
		front_passes=count+1
		front_stride=(span-front_pad)/(count-int(front_pad>0.))
		beat_span=front_stride

func rear_lead()->float:
	var lead:=minf(.29*stride_scale,pass_length*.20)
	if long_cross: lead*=smoothstep(.70,2.30,pass_length/stride_scale)
	# The pivot shoe rolls onto its sole after touching down on its toe.
	# On a short stride let the hips travel farther before planting R.
	if left_cross: lead=minf(lead,pad_mark-pivot_end+.16*pass_length)
	return lead

func gather_end()->float:
	return minf(.42*stride_scale,.49)

func split_foot(s:int)->Vector3:
	if shared_support>0.:
		# The preceding step already opened both feet. Keep the push foot
		# planted and let the lead foot turn into the first running stride.
		var from:=flat(initial[1 if s>0 else 0])
		var shift:=Vector3.ZERO if s==push else direction*.088
		return from+shift+Vector3.UP*FLOOR
	if parallel: return Vector3(s*.35,FLOOR,0.)
	var foot:=(-push*direction*.292+Vector3.RIGHT*.11)*s
	if replant and (malay_jump or china_jump):
		# A close adjustment may have already opened the stance. Land
		# from that shoe position within the remaining split time.
		var from:=flat(initial[1 if s>0 else 0])
		foot=from+(foot-from).limit_length(2.25*split_time)
	if diagonal_front:
		if push>0:
			# The right drive leg opens mostly sideways. Keep a small
			# stagger, with the left ankle slightly nearer the net.
			var axis:=Vector3.RIGHT.rotated(Vector3.UP,-clampf(absf(direction.z)*.37,.21,.30))
			foot=axis*(.45 if s>0 else -.36)
		elif s<0:
			foot+=foot.normalized()*.07
	return foot+Vector3.UP*FLOOR

# Recover the heel under the thigh first. The shin unfolds toward
# the plant later, with the ankle already descending at full reach.
func swing_foot(s:int,first:Vector3,target:Vector3,u:float,lift:float,axis:Vector3)->Vector3:
	var i:=1 if s>0 else 0
	swing[i]=FootSwing.tuck(u)
	return FootSwing.sample(first,target,u,lift,axis)

# Plan the last footfalls from the distance actually needed. A short
# push uses one swing per shoe. A chasse adds just one lead-foot plant.
# All targets are measured from the split, so a grounded shoe stays put.
func lateral_foot(s:int,d:float,first:Vector3)->Vector3:
	# Plant the outside shoe past the moving pelvis. Only bring the
	# push foot along by the distance the trailing leg cannot span.
	var lead:=s!=push
	var extra:=.30*side_reach if lead else -minf(.235*side_reach,length*route.dot(direction))
	var goal:=first+route*length+direction*extra
	var start:=0. if lead else minf(.20,length*.53)
	var stop:=length*.80 if lead else length
	var u:=clampf((d-start)/(stop-start),0.,1.)
	var lift:=.125*side_reach if lead else .047*smoothstep(.0,.26,goal.distance_to(first))
	return swing_foot(s,first,goal,u,lift,route)-route*d

func lateral_chasse()->bool:
	return active and parallel and short_run and pattern==CHASSE and not defense and not china_jump

func short_stride(s:int,d:float,first:Vector3,lane:Vector3)->Vector3:
	if side_reach>0.: return lateral_foot(s,d,first)
	var lead:=s!=push
	var start:=0. if lead else minf(.115,length*.38)
	var stop:=length
	var goal:=first+route*length
	var lift:=.115 if lead else .085
	if pattern==DIRECT:
		if not lead and length<=.12: return first-route*d
		if lead: stop=length*.76
		lift*=smoothstep(.01,.30,length)
	else:
		# Bring the trailing foot through only once, between the two
		# leading footfalls. The loaded ankle waits until push-off.
		goal=route*(length+(.285 if lead else -.285))+lane*s*.145+Vector3.UP*FLOOR
		if lead:
			var pad:=route*(length*.52)+lane*s*.145+Vector3.UP*FLOOR
			if d<=length*.42:
				goal=pad
				stop=length*.32
				lift=.074 if parallel else .092
			else:
				first=pad
				start=length*.42
		else:
			start=.21 if entry==MALAY else .11
			stop=length*.92
			lift=.073 if parallel else .13
		if parallel:
			if lead and start>0.: lift=.083
			if not lead: start=.085
	var u:=clampf((d-start)/maxf(.001,stop-start),0.,1.)
	var shoe:=swing_foot(s,first,goal,u,lift,route)-route*d
	if entry==BACK_TURN and s==1: shoe.z-=.18*swing[1]
	return shoe

# Keep the outside foot on the net side and the passing foot behind it.
# Both lanes stay fixed across the pass, even on a slightly oblique feed.
func sideways_stride(s:int,first:Vector3)->Vector3:
	var lead:=s!=push
	var lane:=across(route)*(-push)
	var side:=(-.19 if lead else .222)*lane
	if push<0 and lead: side-=.045*lane
	var start:=0. if lead else .11*stride_scale
	if side_pad>0.:
		var gather:=route*(side_pad+(.14 if lead else -.16))+side+Vector3.UP*FLOOR
		var stop:=side_pad*(.65 if lead else 1.12)
		var release:=side_pad*(.92 if lead else 1.37)
		if distance<release: return rear_swing(s,first,gather,start,stop,.078)
		first=gather
		start=release
	for k in side_pairs:
		var beat:=side_pad+(2*k+1)*side_beat
		var pass_span:=.53 if push<0 else .64
		var mark:=beat if lead else beat+minf(pass_span*side_beat,.67*stride_scale)
		var plant:=route*mark+side+Vector3.UP*FLOOR
		var stop:=mark-(.23 if lead else .025)*side_beat
		var release:=mark+(.08 if lead else .16)*side_beat
		if distance<release:
			return side_swing(s,first,plant,start,stop,lead and k>0)
		first=plant
		start=release
	var goal:=route*(length+(.22 if lead else -.22))+side+Vector3.UP*FLOOR
	return side_swing(s,first,goal,start,length-(.16 if lead else .02)*side_beat,lead)

func side_swing(s:int,first:Vector3,goal:Vector3,start:float,stop:float,reopen:bool)->Vector3:
	var u:=clampf(inverse_lerp(start,stop,distance),0.,1.)
	# The racket foot opens into the same advancing stride as a
	# forecourt run. Let the trailing heel clear behind it.
	if push<0 and s>0 and not reopen:
		return swing_foot(s,first,goal,u,.13,route)-route*distance
	# As the trailing foot takes the load, the outside knee has already
	# begun to open. Let the trailing heel settle a little earlier.
	var trail:=s==push
	var phase:=u
	if reopen: phase+=.068*smoothstep(.0,.26,u)*(1.-smoothstep(.26,.80,u))
	swing[1 if s>0 else 0]=FootSwing.tuck(u)
	var vertical:=u+.085*sin(PI*u) if trail else u
	return FootSwing.sample(first,goal,phase,.105,Vector3.ZERO,vertical)-route*distance

# Each travel cycle contains a plant interval and a swing. Subtracting
# the actual travel holds the support ankle still in court coordinates.
func moving_foot(s:int,d:float)->Vector3:
	swing[1 if s>0 else 0]=0.
	var first:=split_foot(s)
	if left_pivot and not left_cross: return overhead_foot(s,first)
	if long_cross or left_cross: return rear_cross_stride(s,first)
	if turn_step: return clear_stride(s,first)
	if front_passes>0: return front_stride_foot(s,first,d)
	if lateral_pass: return sideways_stride(s,first)
	var lead:=s!=push
	var mixed:=pattern==CHASSE_CROSS
	var cross:=pattern==CROSSOVER or mixed
	var period:=2.*cross_stride if cross else 1.30*chasse_scale
	var lane:=across(route)*lane_sign
	if short_run: return short_stride(s,d,first,lane)
	# The pad is a small left-foot adjustment before the right hip opens.
	var pad:=entry==MALAY
	var start:=.0 if lead else (.21 if pad else .11)
	if d<=start: return first-route*d
	var stride:=.68 if lead else .67
	var first_end:=.40 if lead else .64
	var lift:=.115 if lead else .105
	if cross:
		# A short gather replaces the first full step. The other shoe
		# swings through it without a second plant beside the pad.
		var opening:=minf(.49*stride_scale,cross_stride) if mixed else cross_stride
		stride=opening+(0. if lead else cross_stride)
		first_end=stride-minf(.24*stride_scale,.34*opening)
		lift=.09 if lead and mixed else .167
	elif pad and lead:
		stride=.52
		first_end=.32
	var target:=route*stride+lane*s*(.145 if cross else .155)+Vector3.UP*FLOOR
	if d>first_end:
		var cycle:=floorf((d-first_end)/period)
		first=target+route*cycle*period
		first-=route*maxf(0.,first.dot(route)-length)
		target=first+route*period
		first_end+=(cycle+1.)*period
		start=first_end-period*(.67 if cross else .70)
	target-=route*maxf(0.,target.dot(route)-length)
	var u:=clampf((d-start)/(first_end-start),0.,1.)
	if pad and lead and first_end<=.32: lift=.063
	var foot:=swing_foot(s,first,target,u,lift,route)-route*d
	if entry==BACK_TURN and s==1 and first_end<=1.:
		foot.z-=.18*swing[1]
	return foot

# Plant each passing foot in court coordinates. The left ankle is already
# coming through as the last right-foot push turns into the net lunge.
func front_stride_foot(s:int,first:Vector3,d:float)->Vector3:
	var lane:=across(route)*s
	var start:=0. if s!=push else .15*stride_scale
	for i in range(1 if s!=push else 2,front_passes,2):
		var pad:=i==1 and front_pad>0.
		var along:=front_pad+(i-int(front_pad>0.))*front_stride
		var support:=i==front_passes-1
		var goal:=route*along+lane*(.079 if support else .155)+Vector3.UP*FLOOR
		var release:=along+minf(.20*stride_scale,front_stride*.30)
		if d<=release or support:
			var end:=along-minf(.27*stride_scale,front_stride*.30)
			var u:=clampf(inverse_lerp(start,end,d),0.,1.)
			return swing_foot(s,first,goal,u,.083 if pad else .15,route)-route*d
		first=goal
		start=release
	# The racket foot is already releasing before close_net takes over.
	var goal:=route*(length+.675)+lane*.063+Vector3.UP*FLOOR
	var u:=clampf(inverse_lerp(start,length,d),0.,1.)
	return swing_foot(s,first,goal,u,.155,route)-route*d

# Footprints are relative to the split. A stance interval clamps the
# swing to its endpoint while the centre of mass continues travelling.
func rear_swing(s:int,from:Vector3,to:Vector3,start:float,stop:float,lift:float)->Vector3:
	var u:=clampf((distance-start)/(stop-start),0.,1.)
	return swing_foot(s,from,to,u,lift,route)-route*distance

# Store the ball of the left foot in court space relative to the split.
# A nearby shuttle only needs the right shoe to change footprints.
func plan_left_pivot(left:=split_foot(-1)):
	# Use the diagonal of the incoming shuttle as well as the stance
	# mark, which can be almost straight back on a round-the-head shot.
	var diagonal:=direction.lerp(route,.55)
	pivot_angle=clampf(atan2(-diagonal.x,maxf(.01,diagonal.z)),0.,.84)
	var bearing:=clampf(yaw(direction),-1.24,1.24)*.80+.22
	pivot_toe=left+BALL_OF_FOOT.rotated(Vector3.UP,bearing)
	var span:=flat(route*length-pivot_ankle())
	fixed_left=length<=(.44 if malay_jump else .84)*stride_scale and span.length()<.48
	if not fixed_left:
		pad_end=minf(.216*stride_scale,length*(.34 if malay_jump else .24))
		var pad:=Vector3.BACK.rotated(Vector3.UP,-pivot_angle)
		if malay_jump:
			pad=pad.lerp(route,.65).normalized()
			pivot_toe+=pad*minf(.18*stride_scale,length*.23)
		else: pivot_toe+=pad*minf(.136*stride_scale,length*.15)
	pivot_end=minf(.63*stride_scale,length*(.84 if fixed_left else .59))
	pivot_release=minf(.72*stride_scale,length*.64)

func pivot_ankle()->Vector3:
	var offset:=BALL_OF_FOOT.rotated(Vector3.UP,PIVOT_YAW)
	return pivot_toe-offset

# The close turn runs on the one-step clock, even when the player is
# already in hitting range and only has to pivot about the forefoot.
func begin_close_pivot(offset:Vector3,backhand:bool):
	entry=MALAY
	left_pivot=true
	from_backhand=backhand
	fixed_left=not backhand and offset.length()<.12
	var support:=1 if backhand else 0
	pivot_toe=initial[support]+BALL_OF_FOOT.rotated(Vector3.UP,start_angle[support])
	shoes.assign(initial)
	angles.assign(start_angle)

func advance_close_pivot(offset:Vector3,delta:Vector3,u:float):
	hip_turn=smoothstep(.04,.66,u)
	shoulder_turn=smoothstep(.13,.83,u)
	pivot_weight=sin(PI*hip_turn)
	var anchor:=pivot_toe-delta
	for i in 2:
		var s:=2*i-1
		var phase:=smoothstep(.0,.60,u) if i==0 else smoothstep(.30,.96,u)
		if fixed_left: phase=hip_turn if i==0 else smoothstep(.12,.87,u)
		var target:=-.64 if i==0 else -1.32
		angles[i]=lerp_angle(start_angle[i],target,phase)
		if from_backhand:
			# Both toes must follow the pelvis. The shortest arc for the
			# left shoe alone would wind its knee in the opposite direction.
			angles[i]=start_angle[i]+fposmod(target-start_angle[i],TAU)*hip_turn
		if i==0 and fixed_left:
			heel_lift[0]=.17*pivot_weight
			var lever:=BALL_OF_FOOT.rotated(Vector3.RIGHT,-heel_lift[0])
			shoes[0]=anchor-lever.rotated(Vector3.UP,angles[0])
			continue
		# Each shoe lifts just once. The right foot opens behind the hip
		# as the leading leg takes the load, with no preliminary pad.
		var goal:=offset+Vector3(.19*s,FLOOR,.205*s)
		var lift:=(.054 if i==0 else .073)*smoothstep(.02,.36,initial[i].distance_to(goal))
		var start:=initial[i]
		if from_backhand and i==1:
			# Pivot on the right forefoot until the left leg takes the load.
			heel_lift[i]=.17*pivot_weight*(1.-phase)
			var lever:=BALL_OF_FOOT.rotated(Vector3.RIGHT,-heel_lift[i])
			start=pivot_toe-lever.rotated(Vector3.UP,angles[i])
			lift=.073
		shoes[i]=start.lerp(goal,phase)-delta
		shoes[i].y+=lift*sin(PI*phase)

func parallel_heading(s:int,d:float,span:float,reach:float)->float:
	if s==push: return 0.
	if reach>0.: return push*lerpf(.52,.96,reach)*smoothstep(.0,span*.74,d)
	return push*.52*smoothstep(.0,.36,d)

func pivot_start_foot(first:Vector3)->Vector3:
	if fixed_left: return first-travelled
	if distance>=pad_end: return pivot_ankle()-travelled
	var neutral:=pivot_toe-BALL_OF_FOOT
	var start:=travel_start if pivot_load_time>0. else 0.
	return swing_foot(-1,first,neutral,inverse_lerp(start,pad_end,distance),.052,Vector3.ZERO)-travelled

# Ankle and pelvis sweep around the same point. Gather the heel under
# the hip on release, then open the shin into the passing stride.
func pivot_right(first:Vector3,plant:Vector3,stop:float,lift:float,compact:=false)->Vector3:
	var start:=pad_end*(.48 if malay_jump else .82)
	var u:=clampf(inverse_lerp(start,stop,distance),0.,1.)
	var foot:=swing_foot(1,first,plant,u,lift,Vector3.ZERO)
	if fixed_left or compact:
		var arm:=flat(first-pivot_toe)
		var target:=flat(plant-pivot_toe)
		var arc:=arm.slerp(target,smoothstep(0.,1.,u))
		foot=flat(pivot_toe)+arc+Vector3.UP*foot.y
	else:
		var angle:=smoothstep(start,pivot_end*1.34,distance)
		var radial:=flat(first-pivot_toe).rotated(Vector3.UP,-(1.91+pivot_angle)*angle)
		var gather:=smoothstep(start,pivot_end,distance)
		var tuck:=smoothstep(start,pivot_end*.77,distance)
		var arc:=pivot_toe+radial*lerpf(1.,.51,lerpf(gather,tuck,pivot_angle))
		arc.y=foot.y
		foot=arc.lerp(foot,smoothstep(pivot_end*.68,minf(stop,pivot_end*1.84),distance))
		var peak:=minf(stop*.60,pivot_end*.98)
		var rise:=smoothstep(start,peak,distance)
		foot.y=FLOOR+lift*rise*(1.-smoothstep(peak,stop,distance))
	return foot-travelled

# A passing step has no intermediate landing. Sweep out of the split
# and through the crossover on one arc, easing only at the two plants.
func passing_foot(first:Vector3,plant:Vector3,stop:float)->Vector3:
	# Unload R as soon as the short left pad starts descending. Waiting
	# for a flat left sole locks the trailing knee during the turn.
	var u:=clampf(inverse_lerp(pad_end*(.48 if malay_jump else .83),stop,distance),0.,1.)
	var ease_in:=.045
	var ease_out:=.28
	var t:=u-.5*ease_in
	if u<ease_in: t=.5*u*u/ease_in
	elif u>1.-ease_out: t-=.5*pow(u-1.+ease_out,2.)/ease_out
	t/=1.-.5*(ease_in+ease_out)
	var arm:=first.distance_to(plant)*.35
	var foot:=first.bezier_interpolate(first+route*arm,plant-route*arm,plant,t)
	swing[1]=smoothstep(0.,.34,u)*(1.-smoothstep(.34,.87,u))
	foot.y+=.169*smoothstep(.0,.25,u)*(1.-smoothstep(.25,1.,u))
	return foot-travelled

# Both rear approaches pass from left support to right and back. Keep the
# longitudinal footprints and clock. Fold the passing shin under the pelvis
# until the right heel releases, then let the right foot open out early.
func passing_swing(s:int,first:Vector3,plant:Vector3,start:float,stop:float,lift:float,closing_stride:=false)->Vector3:
	var u:=clampf(inverse_lerp(start,stop,distance),0.,1.)
	var lane:=-across(route)
	var phase:=u
	if s<0:
		var fold:=smoothstep(.08,.64,u)*(1.-smoothstep(.64,1.,u))
		var lag:=.084
		if left_cross and not gather_finish: lag=.119
		elif long_cross: lag+=.028*(1.-smoothstep(.0,.43,route.x))
		phase-=lag*fold
	else:
		# On a repeated pass the next right plant is a full stride
		# away. Bring the heel through sooner than on the closing step.
		var advance:=.21-.072*smoothstep(.18,.52,u)
		if closing_stride: advance=.047 if gather_finish else .066
		phase+=advance*smoothstep(0.,.36,u)*(1.-smoothstep(.36,1.,u))
	var i:=1 if s>0 else 0
	swing[i]=FootSwing.tuck(u)
	# The second outside step travels farther. Fold the shin until
	# the knee passes the hip so the forward heel cannot pull it down.
	var descent:=u
	if s>0 and not closing_stride:
		descent-=.095*smoothstep(.36,.65,u)*(1.-smoothstep(.65,1.,u))
	var foot:=FootSwing.sample(first,plant,phase,lift,route,descent)
	if closing_stride and contact_delay>0.:
		# Horizontal braking can finish before the shoe descends.
		# Let the last few centimetres settle on the contact clock.
		var left:=drive_start+lead_time+contact_delay-age
		var heel:=.048*smoothstep(.0,.10,left)*smoothstep(.46,.82,u)
		foot.y=maxf(foot.y,FLOOR+heel)
	# Pass close to the support ankle along the retreat line. Open to the
	# wider hitting stance only after the two shoes have cleared each other.
	var through:=smoothstep(.0,.18,u)*(1.-smoothstep(.71,1.,u))
	var width:=.108+.044*smoothstep(.30,.72,route.x)
	foot+=lane*(s*width-foot.dot(lane))*through
	return foot-route*distance

func rear_release(mark:float)->float:
	# Release the right heel before the passing foot runs too far ahead.
	# A long final stride already gives the right leg time to come through.
	var hold:=.045 if gather_finish else .14
	if straight_retreat>0.:
		var closing:=mark>pad_mark+(passes-1)*pass_length
		var early:=.125
		if closing: early=clampf(.105*(3.2-pass_length/stride_scale)-.15*route.x,0.,hold)
		hold-=straight_retreat*early
	return mark+minf(hold*stride_scale,pass_length*.16)

func rear_left_landing()->float:
	return length-(.22*stride_scale if left_cross else .34)

func rear_cross_stride(s:int,first:Vector3)->Vector3:
	var lane:=-across(route)
	var start:=pivot_release if left_cross else .23*(1.-straight_retreat)
	if s<0:
		if left_cross:
			if distance<start: return pivot_start_foot(first)
			first=pivot_ankle()
		else:
			var gather:=route*pad_mark-lane*.123+Vector3.UP*FLOOR
			start=.54
			if distance<start: return rear_swing(s,first,gather,.075+.035*straight_retreat,gather_end(),.09)
			first=gather
	for k in passes:
		if s<0 and k==passes-1: break
		var along:=(cross_mark if s>0 else pad_mark+pass_length)+k*pass_length
		var plant:=route*along+lane*s*.116+Vector3.UP*FLOOR
		var release:=along+minf(.24*stride_scale,pass_length*.16) if s<0 else rear_release(along)
		if distance<release:
			var touch:=along-rear_lead()*(.38 if s<0 else 1.)
			if s>0 and k==0:
				if left_cross: return passing_foot(first,plant,touch)
				if straight_retreat>0.:
					# Open R as the split releases, ahead of the short L gather.
					var u:=clampf(inverse_lerp(start,touch,distance),0.,1.)
					var phase:=u+.10*straight_retreat*smoothstep(0.,.30,u)*(1.-smoothstep(.30,1.,u))
					swing[1]=FootSwing.tuck(u)
					return FootSwing.sample(first,plant,phase,.158,route,u)-route*distance
				return rear_swing(s,first,plant,start,touch,.158)
			return passing_swing(s,first,plant,start,touch,.15)
		first=plant
		start=release
	var goal:=route*length+flat(REAR_STANCE)*s+Vector3.UP*FLOOR
	if s<0:
		return passing_swing(s,first,goal,start,rear_left_landing(),.118 if gather_finish else .148)
	return passing_swing(s,first,goal,start,length if contact_delay>0. else length-.015,.11 if gather_finish else .141,true)

# Open the racket foot during the first swing and hold its heading
# throughout support. Roll the heel around the planted ball before lift.
func crossing_heading():
	var turn_in:=smoothstep(pivot_end if left_cross else .34,cross_mark-rear_lead(),distance)
	var last:=cross_mark+(passes-1)*pass_length
	var set_down:=smoothstep(rear_release(last),length-.015,distance)
	var load:=turn_in*(1.-set_down)
	var toe:=lerp_angle(angles[1],-1.14+.21*route.x,load)
	knee_yaw[1]=lerp_angle(knee_yaw[1],toe+.09,load)
	angles[1]=toe
	var follow:=smoothstep(pivot_release if left_cross else .54,cross_mark,distance)
	var fold:=follow*smoothstep(.0,.105,shoes[0].y-FLOOR)
	angles[0]+=fold*.24
	knee_yaw[0]+=fold*.13
	# Keep the left knee beside the rising right heel on the diagonal.
	knee_yaw[0]+=.32*smoothstep(.35,.70,route.x)*smoothstep(.01,.12,shoes[1].y-FLOOR)*follow
	var k:=clampi(roundi((distance-cross_mark)/pass_length),0,passes-1)
	var plant:=cross_mark+k*pass_length
	if long_cross and k<passes-1:
		# On a diagonal pass open the hip before the other shin sweeps
		# through. Keep the inner knee on its own side of the instep.
		var pass_mix:=smoothstep(-.20,.22,distance-plant)*(1.-smoothstep(.33,minf(.86,pass_length*.5),distance-plant))
		knee_yaw[0]+=.57*pass_mix*smoothstep(.28,.68,route.x)
	var release:=rear_release(plant)
	var rise:=smoothstep(plant-minf(.13*stride_scale,rear_lead()),release,distance)
	var heel:=.26*rise*(1.-smoothstep(release,release+minf(.34*stride_scale,.26*pass_length),distance))
	heel_lift[1]=maxf(heel_lift[1],heel) if left_cross else heel
	shoes[1]+=(BALL_OF_FOOT-BALL_OF_FOOT.rotated(Vector3.RIGHT,-heel)).rotated(Vector3.UP,toe)

# A low point as the hips clear each support, a crest in flight.
# The two half strides can have different lengths after the initial pad.
func crossing_support()->float:
	# Keep the outside footprint long. Transfer to the passing leg
	# between successive right pushes, after its forefoot has landed.
	var half_span:=pass_length*.5
	var last:=cross_mark+(passes-1)*pass_length
	var phase:=1.+(distance-cross_mark)/half_span
	if distance<cross_mark:
		phase=clampf(inverse_lerp(pad_mark,cross_mark,distance),0.,1.)
	elif distance>last:
		# Absorb the last left plant before unwinding into the shot.
		var catch:=maxf(last+.20,rear_left_landing()+minf(.09,half_span*.12))
		phase=1.+clampf(inverse_lerp(last,catch,distance),0.,1.)
	return -cos(PI*phase)

func clear_stride(s:int,first:Vector3)->Vector3:
	var lane:=-across(route)
	var end:=route*length
	var d:=distance
	# Backhand: push from the right, gather, and swing the right shoe
	# around the front of the planted left leg into the rear corner.
	var join:=length*.41
	var pivot_start:=length*.49
	var pivot_end:=length-.015
	if s<0:
		return rear_swing(s,first,end+Vector3(.10,FLOOR,-.155),.19,length*.74,.114)
	var gather:=route*join+lane*.145+Vector3.UP*FLOOR
	if d<pivot_start: return rear_swing(s,first,gather,.105,join,.103)
	var u:=clampf((d-pivot_start)/(pivot_end-pivot_start),0.,1.)
	var foot:=rear_swing(s,gather,end+Vector3(-.44,FLOOR,.26),pivot_start,pivot_end,.187)
	return foot-lane*.44*sin(PI*u)*sin(PI*u)

# Plant the left foot first, then reach back with the right. Express the
# last two targets relative to the destination so braking cannot slide them.
func set_rear_feet(remaining:Vector3):
	var gap:=remaining.length()
	var span:=clampf(length,.001,.94)
	var p:=1.-smoothstep(0.,span,gap)
	var load_in:=smoothstep(split_time,split_time+.15,age)
	for i in 2:
		var right:=i==1
		var landed:=.0 if right else span*.30
		var u:=1.-smoothstep(landed,span if not right else span*.78,gap)
		u*=load_in
		var goal:=remaining+REAR_STANCE*(1. if right else -1.)
		goal.y=FLOOR
		shoes[i]=shoes[i].lerp(goal,u)
		shoes[i].y+=sin(PI*u)*(.095 if right else .045)
		var bearing:=-PI*.5 if right else -PI*.25
		angles[i]=lerp_angle(angles[i],bearing,u)
		knee_yaw[i]=lerp_angle(knee_yaw[i],-PI*.5 if right else -deg_to_rad(16.),u)
	finish=load_in*p

func overhead_foot(s:int,first:Vector3)->Vector3:
	var stance:=Vector3(s*.21,FLOOR,s*.218).rotated(Vector3.UP,-pivot_angle*.76)
	var goal:=route*length+stance
	if s>0: return pivot_right(first,goal,length-.015,.16)
	if fixed_left or distance<pivot_release: return pivot_start_foot(first)
	return rear_swing(s,pivot_ankle(),goal,pivot_release,length-.075,.112)

# Drive and rotation share a clock from the end of the split. The
# pelvis follows the travelling root past the planted left forefoot.
# Do not stop it at the end of the turn to start a second stride.
func crossing_drive():
	# The swing feet are driven by travelled distance even on a retimed
	# approach. Let the hips follow the pad on that same clock.
	var beat:=distance/pivot_end
	hip_turn=smoothstep(-.09,1.12,beat)
	shoulder_turn=smoothstep(.0,1.50,beat)
	var transfer:=smoothstep(.12,.83,beat)
	var release:=smoothstep(.78,1.42,beat)
	pivot_weight=smoothstep(-.12,0.,(age-drive_start)/split_time)*(1.-release)
	pivot_hip=flat(split_foot(1))*(.29*(1.-transfer))
	pivot_hip-=across(route)*(.056*sin(PI*smoothstep(.15,1.38,beat)))
	# The split has already compressed the loaded leg.
	var load_left:=smoothstep(.12,.36,beat)
	pivot_hip.y=.737-.013*load_left+.080*smoothstep(.34,1.04,beat)

# For the compact Malay step, rotate over the forefoot before release.
func pivot_motion():
	var u:=clampf(distance/pivot_end,0.,1.)
	hip_turn=smoothstep(0.,1.,u)
	if not fixed_left:
		hip_turn=lerpf(hip_turn,smoothstep(0.,pad_end*.61,distance),.161)
	shoulder_turn=smoothstep(.14,1.26,distance/pivot_end)
	if malay_jump:
		shoulder_turn=smoothstep(.05,1.06,distance/pivot_end)
	var press:=smoothstep(.0,.40,u)
	var extend:=smoothstep(.36,1.,u)
	var radius:=Vector3(.31,0,-.146).rotated(Vector3.UP,-(1.69+.62*pivot_angle)*smoothstep(.24,1.14,u))
	radius*=1.-.13*smoothstep(.26,.68,u)
	pivot_hip=flat(pivot_toe-travelled)+radius
	pivot_hip.y=.751-.061*press+.117*extend
	pivot_weight=press*(1.-smoothstep(pivot_end*.70,minf(pivot_end*1.39,length*.95),distance))

# Orient each shoe during its own swing. Once planted, hold the pose
# until the hip drives the stroke, then pivot about the forefoot.
func retreat_heading(i:int,opening:float,until:float):
	var right:=i==1
	var facing:=clampf(yaw(direction),-1.24,1.24)
	var split_yaw:=facing*.36-.22 if right else facing*.80+.22
	var toe:=lerp_angle(start_angle[i],split_yaw,opening)
	if right:
		toe=lerp_angle(toe,-1.46-.40*pivot_angle,smoothstep(pad_end*(.48 if malay_jump else .82),minf(pivot_end*1.23,length*.87),distance))
	else:
		if not fixed_left: toe=lerp_angle(toe,.0,smoothstep(.0,pad_end,distance))
		var swivel:=smoothstep(pad_end,pivot_end,distance)
		toe=lerp_angle(toe,PIVOT_YAW,swivel)
		if distance>pad_end and (fixed_left or distance<=pivot_release):
			# The heel can lift and swing out without dragging the forefoot.
			var heel:=.185*sin(PI*swivel)
			var lever:=BALL_OF_FOOT.rotated(Vector3.RIGHT,-heel).rotated(Vector3.UP,toe)
			shoes[i]=pivot_toe-travelled-lever
			heel_lift[i]=heel
		elif not fixed_left:
			toe=lerp_angle(toe,-.82,smoothstep(pivot_release,length*.82,distance))
	var push_off:=smoothstep(-.20,-.045,-until) if right else smoothstep(-.14,-.025,-until)
	var release:=push_off*smoothstep(length*.82,length,distance)
	angles[i]=lerp_angle(toe,-.45 if right else -.29,release)
	knee_yaw[i]=angles[i]+.18*swing[i]
	# Shoe-to-toe rest offset from the rig. Keep that joint fixed while
	# the heel rises and the shoe changes heading.
	if not right and distance<pivot_end: return
	heel_lift[i]=(.25 if right else .09)*release
	var forefoot:=BALL_OF_FOOT
	var rotated:=forefoot.rotated(Vector3.RIGHT,-heel_lift[i])
	shoes[i]+=forefoot.rotated(Vector3.UP,toe)-rotated.rotated(Vector3.UP,angles[i])

# Constant lateral velocity in flight. The integrated push and brake ramps
# start and end at rest, with the apex passing through the planned mark.
static func landing_brake(speed:float,strength:float)->float:
	return clampf((.063+.015*speed)/strength,.065,.168)

# One split and one push. Unlike a planted lunge, the hitting arm and
# the racket foot travel together, with the heel arriving after impact.
# Linear acceleration for 40 ms, then a 32 ms taper to half speed.
# Integrating the ramps costs 20 + 8 ms of full-speed travel.
const DRIVE_RAMP:=.040
const DRIVE_TAPER:=.032
const DRIVE_LOSS:=DRIVE_RAMP*.5+DRIVE_TAPER*.25

func begin_defense(a,point:Vector3,goal:Vector3,eta:float,opening:float,speed:float,min_drive:=.10,smash:=false):
	defense=true
	begin_split(a,point)
	origin=flat(a.position)
	start_weight=a.weight_offset
	end_offset=flat(goal-origin)
	length=flat(goal-a.reach_center()).length()
	reach=flat(a.global_basis.inverse()*(point-a.reach_center())).normalized()
	route=reach
	split_time=opening
	var minimum:=maxf(min_drive,DRIVE_LOSS+length/speed)
	impact_at=maxf(eta,opening+minimum)
	drive_start=maxf(opening,impact_at-maxf(minimum,.15+.13*length))
	lead_time=impact_at-drive_start
	land_at=impact_at+DEFENSE_PLANT
	# A faster push costs time to unload the supporting leg after the
	# heel plant. Keep the initial knee bend and weight transfer on time.
	if smash:
		var push:float=length/(a.stride_scale()*lead_time)
		smash_recovery=.14*smoothstep(1.,4.,push)/a.braking_strength

func defense_progress(dt:float)->float:
	var t:=clampf(age+dt-drive_start,0.,lead_time)
	var ramp:=minf(t,DRIVE_RAMP)
	var taper:=maxf(0.,t-lead_time+DRIVE_TAPER)
	var integrated:=.5*ramp*ramp/DRIVE_RAMP+(t-ramp)-.25*taper*taper/DRIVE_TAPER
	return clampf(integrated/(lead_time-DRIVE_LOSS),0.,1.)

func advance_defense(a,dt:float):
	var u:=defense_progress(dt)
	var previous:Vector3=a.position
	a.position=origin+end_offset*u
	a.track_speed(a.position-previous,dt)
	a.stride=Vector3.ZERO
	a.weight_offset=start_weight*(1.-u)
	a.run=0.

func defense_heading()->float:
	# Lead with the toes without forcing a full turn on a rear pickup.
	return clampf(yaw(reach),-1.82,1.82)

# Send the knee and racket forward together. Advance horizontal travel
# without shortening the time available for heel clearance and braking.
func lead_foot(first:Vector3,goal:Vector3,u:float,lift:float,advance:float)->Vector3:
	reach_phase=u+advance*u*(1.-u)
	swing[1]=FootSwing.tuck(reach_phase)
	return FootSwing.sample(first,goal,reach_phase,lift,reach,u)

func defense_feet(t:float):
	if t<drive_start: return
	var u:=clampf((t-drive_start)/lead_time,0.,1.)
	var swing_phase:=clampf((t-drive_start)/(land_at-drive_start),0.,1.)
	var land:=smoothstep(0.,1.,swing_phase)
	var span:=smoothstep(.08,1.,length)
	var plant_age:=t-land_at
	heel_roll=smoothstep(.55,.93,swing_phase)*(1.-smoothstep(0.,SOLE_ROLL,plant_age))
	cushion=smoothstep(0.,.055+.38*brake_extra,plant_age)
	lunge=smoothstep(.15,.93,swing_phase)
	var heading:=defense_heading()
	orientation*=1.-smoothstep(.0,.46,u)
	load=1.-smoothstep(0.,.45,u)
	bounce=lerpf(-.019 if diagonal_front else -.083,-.046,smoothstep(0.,.48,u))
	bounce+=.05*sin(PI*u)
	finish=land
	# Start from the split ankles. The right shoe sweeps in front of
	# the supporting leg on a cross-body save, never through its shin.
	var outside:=across(reach)
	var right:=reach*lerpf(.58,.70,span)+outside*.075+Vector3.UP*FLOOR
	var left:=-reach*lerpf(.35,.49,span)-outside*.085+Vector3.UP*FLOOR
	var arc:=outside*maxf(0.,-reach.x)
	# On the backhand the racket foot has to cross the stance first.
	shoes[1]=lead_foot(split_foot(1),right,swing_phase,.158,.55+.25*arc.length())
	shoes[1]+=arc*.32*sin(PI*smoothstep(0.,1.,reach_phase))
	roll_right_heel(Vector3.FORWARD.rotated(Vector3.UP,heading))
	var trail:=smoothstep(.12,.96,u)
	shoes[0]=split_foot(-1).lerp(left,trail)-arc*.08*sin(PI*trail)
	shoes[0].y+=.048*sin(PI*trail)
	shoes[0]-=reach*minf(.12,length*.23)*sin(PI*trail)
	for i in 2:
		var toe:=heading if i==1 else heading+1.08
		var turn:=reach_phase if i==1 else swing_phase
		angles[i]=lerp_angle(base_angle[i],toe,smoothstep(.0,.90,turn))
		knee_yaw[i]=lerp_angle(base_angle[i],toe,smoothstep(.0,.76,turn))

# The rear shoe touches down during the last half of the braking ramp.
# Count that compression toward the push instead of waiting twice.
const MALAY_LOAD:=.055

static func malay_plant_time(travel:float,rate:float,a)->float:
	return MALAY_LOAD+maxf(.266,travel/rate+.026/a.push_strength+.051/a.braking_strength)

# Preview and execution use the same pad, passing footprints and shortest
# support interval. A late order must never accelerate an extra stride.
func malay_strides(a,w,path:Vector3,velocity:Vector3,rate:float)->float:
	direction=w.direction
	stride_scale=w.stride_scale
	step_cap=a.crossover_limit()
	route=path.normalized()
	length=w.distance+path.length()
	malay_velocity=velocity
	left_cross=length>a.step_limit()
	long_cross=false
	pad_end=0.
	plan_left_pivot(w.split_foot(-1))
	if left_cross:
		plan_passes(a.crossover_length)
		return minf(rate,beat_span*a.max_step_hz)
	# On the longest single steps keep the left support under the
	# turning pelvis until the racket leg has come through.
	pivot_release=maxf(pivot_release,.56*length)
	return rate

# Keep the live split, ankle anchors and elapsed time.
func plan_malay_jump(a,mark:Vector3,lift:float,velocity:Vector3,rate:float):
	var path:=flat(a.to_local(mark))
	travel_limit=malay_strides(a,self,path,velocity,rate)
	entry=MALAY
	planted=false
	malay_pad=true
	rear=true
	rear_forehand=true
	left_pivot=true
	turn_step=false
	pattern=CROSSOVER if left_cross else DIRECT
	cadence=0.
	pivot_delay=0.
	# A chord can arrive a few frames after the split has touched down.
	# Only time the travel that is still ahead of the planted feet.
	drive_start=maxf(age,drive_start)
	travel_start=distance
	var available:=lift-(drive_start-age)
	var minimum:=malay_plant_time(path.length(),travel_limit,a)-MALAY_LOAD
	# Keep the passing shoe's swing at a natural cadence. On a high
	# clear absorb the spare time over both feet before turning, never
	# by suspending a shoe or waiting on the final takeoff leg.
	lead_time=maxf(minimum,available-(.12 if left_cross else .105))
	if distance<.03 or distance<pad_end:
		var rhythm:=.24+.20*path.length() if left_cross else .28+.125*path.length()
		pivot_load_time=maxf(0.,lead_time-maxf(minimum,rhythm))
		drive_start+=pivot_load_time
		lead_time-=pivot_load_time
	ramp=.052/a.push_strength
	brake=.102/a.braking_strength
	entry_speed=maxf(0.,a.approach_velocity.dot(route))
	cruise=(path.length()-.5*ramp*entry_speed)/(lead_time-.5*(ramp+brake))

static func china_step(span:float,limit:float,spare:float)->float:
	# A short shift stays over the split. On a long diagonal, place the
	# outside foot farther back before pushing off instead of flying farther.
	var shift:=minf(.17,span*.34)*smoothstep(0.,.24,spare)
	var step:=minf(.50*limit,.42*span)*smoothstep(.62*limit,1.25*limit,span)
	return maxf(shift,step*smoothstep(.18,.48,spare))

func plan_china(eta:float,rise:float,path:Vector3,velocity:=Vector3.ZERO,gather:=0.):
	china_jump=true
	if straight_jump or not rear_forehand:
		# The ground route can have been a left pivot even for a small
		# negative X offset. Keep its live split but drop that next turn.
		rear_forehand=true
		left_cross=false
		left_pivot=false
		turn_step=false
		malay_pad=false
		pivot_weight=0.
	# Retarget from the current feet without replaying a completed split.
	if age>=split_time:
		china_entry=age
		anchors.assign(shoes)
		base_angle.assign(angles)
	origin=last
	distance=0.
	travelled=Vector3.ZERO
	route=path.normalized()
	length=path.length()
	planted=false
	lift_at=age+eta-rise
	land_at=age+eta+rise
	push_time=clampf(lift_at-maxf(age,split_time),.04,.174)
	# Finish braking the approach over the support leg. Subtract that
	# travel from the jump so the racket still meets the chosen sample.
	if china_entry>=0.:
		china_brake=minf(.09/braking,(lift_at-age)*.6)
		china_speed=clampf(velocity.dot(route),0.,length/china_brake)
	var remaining:=length-.5*china_speed*china_brake
	gather_distance=minf(gather,remaining*.5)
	china_step_start=maxf(split_time,china_entry)
	china_step_end=lift_at
	if gather_distance>.17:
		china_step_end-=push_time
		china_step_start=maxf(china_step_start,china_step_end-.32-.25*gather_distance)
	air_speed=(remaining-gather_distance)/(rise+push_time*.5)
	air_brake=landing_brake(air_speed,braking)
	lead_time=land_at+air_brake-split_time

func china_distance(time:float)->float:
	var t:=time-lift_at
	# Keep shifting weight over the split while waiting for a tall clear.
	# The shoes only move during the last approach to the push.
	var shift:=minf(.17,gather_distance)
	var carry:=shift*smoothstep(maxf(split_time,china_entry),lift_at,time)
	carry+=(gather_distance-shift)*smoothstep(china_step_start,china_step_end,time)
	if china_brake>0.:
		var elapsed:=clampf(time-china_entry,0.,china_brake)
		carry+=china_speed*elapsed*(1.-.5*elapsed/china_brake)
	if t<0.:
		var u:=maxf(0.,1.+t/push_time)
		return carry+air_speed*push_time*.5*u*u
	var braking:=clampf(time-land_at,0.,air_brake)
	return carry+air_speed*(push_time*.5+minf(t,land_at-lift_at)+braking*(1.-.5*braking/air_brake))

func china_feet():
	var through:=age-lift_at
	var land:=age-land_at
	var flight:=clampf(through/(land_at-lift_at),0.,1.)
	# A close hop lands under the hips. Reach out to catch a wider jump.
	var width:=smoothstep(.15,1.15,length)
	var press:=smoothstep(-push_time,.0,through)
	var drift:=china_distance(land_at)-distance
	var start_time:=maxf(split_time,china_entry)
	turn=-.91*smoothstep(start_time,lift_at+.065,age)*(1.-smoothstep(.04,.235,through))
	bounce-=.052*sin(PI*press)
	for i in 2:
		var right:=i==1
		var side:=1 if right else -1
		var start:=split_foot(side)-route*distance
		if china_entry>=0.:
			start=anchors[i]-route*distance
			start.y=lerpf(start.y,FLOOR,smoothstep(china_entry,china_entry+.085,age))
			angles[i]=base_angle[i]
		if gather_distance>.17:
			var travel:=inverse_lerp(china_step_start,china_step_end,age)
			var stride:=smoothstep(.0,.58,travel) if right else smoothstep(.55,1.,travel)
			start+=route*(gather_distance*stride)
			start.y+=.085*sin(PI*stride)
		# The left shoe unloads first. The right stays on its split mark
		# until takeoff, then leads the jump and takes the landing.
		var air:=Vector3(.25,.235,.18) if right else Vector3(-.29,.305,-.072)
		if not straight_jump:
			# Open from the tucked takeoff into a lateral split. The racket
			# leg reaches out to catch the body, the free leg trails higher.
			var open:=smoothstep(.08,.51,flight)*lerpf(.40,1.,width)
			var reach:=Vector3(.51,.195,.29) if right else Vector3(-.44,.27,-.22)
			air=air.lerp(reach,open)
			if right: air+=Vector3(.055,-.043,.015)*smoothstep(.5,.8,flight)
			else: air+=Vector3(.12,.052,.045)*smoothstep(.5,.9,flight)
		var lift:=smoothstep(.0,.175,through) if right else smoothstep(-push_time*.87,.11,through)
		var foot:=start.lerp(air,lift)
		var plant:=Vector3(lerpf(.28,.416,width),FLOOR,lerpf(.13,.22,width))+route*drift if right else Vector3(-.244,FLOOR,-.16)
		var settle:=smoothstep(-.195,0.,land) if right else smoothstep(-.085,.105,land)
		shoes[i]=foot.lerp(plant,settle)
		var heading:=-1.31 if right else -.46
		angles[i]=lerp_angle(angles[i],heading,smoothstep(start_time,lift_at+.04,age))
		angles[i]=lerp_angle(angles[i],-.91 if right else -.12,settle)
		knee_yaw[i]=angles[i]+(.22 if right else .12)

# Hand preparation follows the real push, including delayed pivots and
# shortened recovery splits. Never change the clock that owns the feet.
func guard_progress()->float:
	if not active or struck or split_only: return 0.
	var drive:=maxf(0.,age-drive_start)
	var travel:=clampf(distance/maxf(.01,length),0.,1.)
	if defense: travel=reach_phase
	if china_jump: travel=smoothstep(drive_start,lift_at,age)
	var progress:=smoothstep(.0,.94,travel)
	# Short pivots and stationary interceptions have little root travel.
	var compact:=1.-smoothstep(.20,.90,length)
	return maxf(progress,compact*smoothstep(0.,.24,drive))

func update(a,dt:float,point:Vector3,mark:Vector3,eta:float,speed:float):
	if not active: return
	rear_transfer=0.
	if split_only and age>=split_time: return
	age=minf(split_time,age+dt) if split_only else age+dt
	var here:=flat(a.position)
	var delta:=flat(a.global_basis.inverse()*(here-last))
	last=here
	travelled+=delta
	distance+=delta.length()
	if not struck and not china_jump and dt>0.:
		step_velocity=delta/dt
		# The approach can finish before the swing. Forget the impact of
		# the run while standing, and never charge the whole court distance.
		var final_step:=smoothstep(.0,.40,distance)*(1.-smoothstep(1.,1.32,length-distance))
		plant_speed=maxf(plant_speed*exp(-dt/.135),delta.length()/dt*final_step)
	var p:=clampf(age/split_time,0.,1.)
	# A lateral hop lands square before the body pushes sideways.
	var hop:=minf(1.,p/.86)
	var opening:=smoothstep(.06,.94,hop)
	opening_mix=opening
	orientation=opening*(1.-smoothstep(.10,.69,distance))*(1.-smoothstep(.24,.48,age))*smoothstep(.08,.23,eta)
	var traveling:=maxf(smoothstep(0.,.34,distance),smoothstep(drive_start,drive_start+.15,age))
	# Unload, then catch the weight as the shoes arrive. The low point
	# coincides with the existing split, with no added reaction delay.
	var absorb:=smoothstep(.38,1.,p)*(1.-traveling)
	# Start the lateral transfer in the air, before sinking onto the leading leg.
	load=smoothstep(.27,.99,p)*(1.-traveling) if diagonal_front else absorb
	# Ankles touch before the hips finish absorbing the split.
	var rise:=smoothstep(.0,.32,p)*(1.-smoothstep(.32,.80,p))
	# The shortened defensive split stays low through a late read.
	var hop_scale:=minf(1.,split_time/.068)**2 if defense or split_only else 1.
	hop_scale*=1.-.90*shared_support
	var sink:=.019 if diagonal_front else .083
	bounce=((.009 if replant else .034)*rise*hop_scale-sink*absorb)
	bounce-=.055*shared_support*(1.-smoothstep(.0,.90,p))
	if malay_jump and pivot_load_time>0.:
		# Release the split over the right leg, then transfer the weight
		# to the pivot foot. Both ankles remain on their split marks.
		var u:=smoothstep(drive_start-pivot_load_time,drive_start,age)
		var shift:=smoothstep(0.,.24,pivot_load_time)*u*(1.-smoothstep(0.,pivot_end*.55,distance))
		load*=1.-shift
		bounce+=.055*shift
	# An interrupted recovery already starts at the captured ankles.
	# Blending in a second running pose here would move them twice.
	if recovery==0.: amount=1. if defense or a.strike_age<.515 else maxf(amount,smoothstep(0.,.26,p))
	var remaining:=flat(a.to_local(mark))
	if not china_jump and not defense and delta.length_squared()>.000001:
		var angle:=lerp_angle(yaw(route),yaw(delta),minf(1.,dt*18.))
		route=Vector3.FORWARD.rotated(Vector3.UP,angle)
	# A short feed may be intercepted before the nominal stance mark.
	remaining=remaining.limit_length(maxf(0.,eta*minf(speed,travel_limit)))
	var gap:=remaining.length()
	var reserve:=DIRECT_RANGE if pattern==DIRECT else clampf(length-.64,.43,1.08)
	var front:=net and point.y<2.0 and not planted
	if rear:
		# Keep a round-the-head forehand distinct from a backhand pivot.
		var toward:float=-.93 if a.hand>0 else 1.35
		var engage:=smoothstep(.01,.70,distance)*smoothstep(.39,.72,eta)
		turn=move_toward(turn,toward*engage,dt*7.)
	if rear_forehand and not split_only:
		var elapsed:=age-drive_start
		var load_time:=maxf(0.,lift_at-drive_start-.22) if gather_distance>0. else 0.
		hip_turn=smoothstep(.0,.137+load_time,elapsed)
		shoulder_turn=smoothstep(.039,.185+load_time,elapsed)
		if left_pivot:
			if left_cross: crossing_drive()
			else: pivot_motion()
			# Keep the loaded split as the reference for the turn until
			# the shoulder has caught up. Avoid blending back to ready.
			orientation=maxf(orientation,opening*(1.-smoothstep(1.,1.28,distance/pivot_end))*smoothstep(.23,.41,eta))
	if turn_step:
		rear_pivot=smoothstep(.43,.96,distance/length)
	if not closing:
		for i in 2:
			var s:=2*i-1
			var previous:=shoes[i]
			var sample:=split_foot(s) if split_only or china_jump or defense else moving_foot(s,distance)
			shoes[i]=initial[i].lerp(sample,opening)
			var lift:=(.021 if replant else .056)*hop_scale
			if shared_support>0.: lift=.0 if s==push else .027
			shoes[i].y+=lift*sin(PI*hop)*sin(PI*hop)
			if i==1 and distance>.12:
				entry_velocity=((shoes[i]-previous+delta)/maxf(.0001,dt)).limit_length(10.)
			if left_pivot:
				# Standing clears roll the heel in the stroke itself.
				var hold:bool=a.kind==a.F.CLEAR and a.hand>0 and not a.jump_active and a.target.x>=0.
				retreat_heading(i,opening,.20 if hold else a.time_to)
				continue
			var facing:=clampf(yaw(direction),-1.24,1.24)
			if entry==MALAY: facing=lerp_angle(facing,-.64,smoothstep(.0,.46,distance))
			var toe:=facing*(.36 if s==push else .80)-.22*s
			if diagonal_front and s==push:
				var planted_toe:=-deg_to_rad(15.) if s>0 else PI*.25
				toe=lerp_angle(planted_toe,toe,smoothstep(.11,.55,distance))
			if parallel:
				# Leave the loaded shoe facing the net. Open the other shoe
				# only as it lifts away from the parallel landing.
				toe=parallel_heading(s,distance,length,side_reach)
			angles[i]=lerp_angle(start_angle[i],toe,opening)
			if rear:
				var bearing:=(-1.46 if s>0 else -.82) if a.hand>0 else (1.15 if s>0 else 1.60)
				angles[i]=lerp_angle(angles[i],bearing,smoothstep(.0,.72,absf(turn)))
			# The femur turns toward travel ahead of the toe. Limit abduction
			# on a retreat so the knee still tracks over the outside foot.
			var lead_angle:=wrapf(yaw(route)-angles[i],-PI,PI)
			# When backing up, the travel vector can cross the antipode
			# of the shoe. Track its lateral component continuously.
			if rear: lead_angle=sin(lead_angle)
			knee_yaw[i]=angles[i]+clampf(lead_angle,-.48,.48)*swing[i]*.70
			if long_cross:
				var offset:=(passes-1)*pass_length
				var step_in:=smoothstep(offset+.54,length-.34,distance) if s<0 else smoothstep(lerpf(offset,length,.59),length-.015,distance)
				angles[i]=lerp_angle(angles[i],-PI*.25 if s<0 else -PI*.5,step_in)
				knee_yaw[i]=lerp_angle(knee_yaw[i],-deg_to_rad(16.) if s<0 else -PI*.5,step_in)
			if turn_step:
				angles[i]=lerp_angle(angles[i],2.18 if s<0 else 2.62,rear_pivot)
				knee_yaw[i]=lerp_angle(knee_yaw[i],angles[i]+(.23 if s<0 else -.23),rear_pivot)
		if split_only: return
		if defense:
			base_angle.assign(angles)
			defense_feet(age)
			return
		if china_jump:
			if age>=split_time: china_feet()
			return
		if left_pivot and not left_cross:
			finish=smoothstep(.56,1.,distance/length)
		elif long_cross or turn_step or left_cross:
			finish=smoothstep(length-minf(.94,length*.30),length,distance)
		elif rear_forehand and not planted: set_rear_feet(remaining)
		# Tie the rebound to real ankle clearance, not a separate run
		# clock. Both shoes down gives a small compression at each plant.
		var clearance:=maxf(shoes[0].y,shoes[1].y)-FLOOR
		var spring:=smoothstep(0.,.135,clearance)
		takeoff=traveling*lerpf(-.034,.044,spring)*(1.-finish)
		if long_cross or left_cross:
			var support:=crossing_support()
			rear_transfer=support*smoothstep(0.,pad_mark,distance)*(1.-finish)
			takeoff=traveling*(.025-.054*support*support)*(1.-finish)
			crossing_heading()
		elif pattern==CHASSE and not (left_pivot or turn_step or planted):
			# The lead shoe lands while the trailing shoe can still be high.
			# Load the lower ankle and rise when both supports release.
			var rebound:=smoothstep(.002,.078,shoes[0].y-FLOOR)*smoothstep(.002,.078,shoes[1].y-FLOOR)
			takeoff=traveling*lerpf(-.024,.016,rebound)*(1.-finish)
			if lateral_chasse():
				# Unload the split, yield onto the outside foot at .32,
				# then spring through the gather before the last plant.
				var u:=clampf(distance/length,0.,1.)
				var push:=smoothstep(0.,.21,u)*(1.-smoothstep(.21,.38,u))
				var gather:=smoothstep(.38,.66,u)*(1.-smoothstep(.66,.93,u))
				var release:=smoothstep(0.,.19,u)
				var height:=.042*push+.029*gather-.024*release
				takeoff=height*(1.-smoothstep(.90,1.,u))
		if lateral_pass:
			# Absorb each landing with a soft knee. The opposite ankle can
			# be high even as the pelvis sinks over the loaded shoe.
			var phase:=maxf(0.,distance-side_pad)/side_beat
			# The passing foot lands earlier than the outside foot.
			var cycle:=fposmod(phase,2.)
			var step:=fposmod(cycle+.26,2.)/1.26
			if cycle>1. and cycle<1.74: step=inverse_lerp(1.,1.74,cycle)
			var load_side:=cos(TAU*step)
			takeoff=traveling*(-.013-.018*load_side)*(1.-finish)
			var passing:=smoothstep(.52,1.15,cycle)*(1.-smoothstep(1.46,2.,cycle)) if phase<side_pairs*2 else 0.
			for i in 2:
				var lead:=2*i-1!=push
				var open:=smoothstep(0. if lead else .11*stride_scale,.46*stride_scale,distance)
				if push<0:
					angles[i]=lerp_angle(angles[i],-.52 if lead else -.08,open)
					knee_yaw[i]=angles[i]+(-.16 if lead else .055+.16*passing)*open
				else:
					angles[i]=lerp_angle(angles[i],push*(.44 if lead else -.16),open)
					knee_yaw[i]=angles[i]+(.06+.18*passing)*open*(1.-2*i)
		if side_reach>0.:
			var progress:=clampf(distance/length,0.,1.)
			side_load=side_reach*smoothstep(.24,.97,progress)
			takeoff*=1.-side_reach*.8
		bounce+=takeoff
		# In reach, keep both split landings grounded through contact.
		if left_pivot or turn_step or (rear_forehand and not planted): return
		if planted and point.y<1.81: return
		if front and p>=.99 and (gap<=reserve or eta<.195):
			closing=true
			anchors.assign(shoes)
			base_angle.assign(angles)
			entry_knee.assign(knee_yaw)
			# A long last stride can already be at toe-off when it takes
			# over a crossover. Bring the trailing leg through earlier.
			trail_release=smoothstep(.32,.62,flat(anchors[0]-Vector3.LEFT*.109).length())
			# A crossing stride may already have lifted the racket foot.
			# Carry that swing into the lunge instead of lifting it twice.
			carry=smoothstep(.012,.095,anchors[1].y-FLOOR)
			# Carry the passing stride forward without driving a descending
			# shoe into the floor before the final heel strike.
			entry_velocity.y=maxf(entry_velocity.y,-.15)
			end_offset=remaining
			reach=flat(a.to_local(point))-end_offset
			# A fixed floor mark can leave the whole reach radius to
			# cover after stopping. Carry both feet into that last plant.
			if point.y<.05: net_extension=clampf(reach.length()-1.20,0.,.74)
			else:
				# Lock the heel target before the swing. A full lunge brings
				# hips and shoulder about 48 cm ahead of the root. Shorten
				# both the plant and hip travel if that would crowd the arm.
				var forward:=.48+.05*clampf(1.10-point.y,0.,.91)
				net_trim=clampf(forward+a.net_arm_space(point.y)-reach.length(),0.,.20)
			reach.z=minf(reach.z,-.12)
			reach=reach.normalized()
			var travel_left:=lead_time-maxf(0.,age-drive_start)
			duration=minf(maxf(.22,travel_left+.018),maxf(.12,eta-.006))
			duration+=.13*net_extension
			# Under pressure the strings lead the right heel. A comfortable
			# pickup can still use a grounded lunge and wait for the shuttle.
			var slack:=eta-travel_left
			var pressure:=(1.-smoothstep(.055,.12,slack))*maxf(smoothstep(.7,1.,length),1.-smoothstep(.16,.23,eta))
			if length>CROSS_RANGE*stride_scale and eta<.41 and point.y>.05:
				pressure=1.
			if eta>.10 and pressure>0.:
				# Match the heel to contact at ordinary pace. Reach ahead
				# only when the flight barely covers the last stride.
				var ahead:=.034*(1.-smoothstep(.005,.035,slack))
				duration=lerpf(duration,(eta+ahead)/.77,pressure)
		elif not front:
			# Let the existing forehand load or backhand pivot finish the
			# approach, including the exact takeoff stance of a jump smash.
			var arrive:=1.-smoothstep(.015,clampf(length*.70,.14,.78),gap)
			finish=maxf(finish,minf(arrive,smoothstep(split_time,split_time+.16,age)))
			if short_run:
				# Keep both feet in their final plants until the stroke takes over.
				amount*=1.-finish*(1.-smoothstep(.04,.22,eta))
				return
			var side_on:=smoothstep(0.,.71,absf(turn))
			for i in 2:
				var sign_x:=1 if i==1 else -1
				var z:=.189 if a.hand>0 else -.19
				var plant:=Vector3(.202*sign_x,FLOOR,z*sign_x)
				shoes[i]=shoes[i].lerp(plant,finish*side_on)
			amount*=1.-finish*(1.-side_on)
		return
	close_net(elapsed_close+dt,delta,bounce)

# Sample the last stride on its own clock even after the shuttle has left
# the strings. The support anchors are still relative to the same root.
func close_net(elapsed:float,delta:Vector3,split_bounce:=0.):
	elapsed_close=elapsed
	end_offset=(end_offset-delta).limit_length(1.12)
	var t:=clampf(elapsed_close/duration,0.,1.)
	heel_roll=smoothstep(.33,.64,t)*(1.-smoothstep(.77,.94,t))
	cushion=smoothstep(.74,.91,t)*(1.-smoothstep(.91,1.13,elapsed_close/duration))
	finish=smoothstep(0.,1.,t)
	lunge=smoothstep(.18,.96,t)
	# The push lifts the pelvis, then the heel takes the load before
	# the knee yields. Settle once instead of bobbing in place.
	var lift:=.098 if pattern==DIRECT else .058
	# Preserve the push-off when the diagonal split starts higher.
	var direct_front:=diagonal_front and pattern==DIRECT
	if direct_front: lift+=.055
	bounce=split_bounce+takeoff*(1.-smoothstep(.0,.36,t))+lift*sin(PI*smoothstep(.0,.78 if direct_front else .74,t))
	# Set the support foot first. The right leg passes on the outside
	# even on the backhand side; the heel lands before the sole settles.
	var stride:=lerpf(.69,.805,smoothstep(.1,1.3,length+net_extension))-net_trim
	for i in 2:
		anchors[i]-=delta
		var right:=i==1
		var left_push:=push<0 and pattern==DIRECT
		var start:=0. if front_passes else .025
		var trail_start:=0. if front_passes else (.205 if left_push else .15*carry)
		var u:=inverse_lerp(start*(1.-carry),.77,t) if right else inverse_lerp(trail_start*(1.-trail_release),.60-.23*trail_release,t)
		u=clampf(u,0.,1.)
		var step:=reach*(net_extension+(stride if right else -.51))+across(reach)*(.063 if right else -.079)
		var goal:=end_offset+step+Vector3.UP*FLOOR
		if right:
			# A short push or an already passing foot needs less lead.
			var advance:=lerpf(.12,.82,smoothstep(.65,1.40,length))
			shoes[i]=lead_foot(anchors[i],goal,u,.151,advance*(1.-.75*carry))
			var f:=smoothstep(.0,1.,reach_phase)
			var lifted:=anchors[i].lerp(goal,f)+entry_velocity*(duration*.77*u*(1.-u)*(1.-u))
			lifted.y=maxf(FLOOR,lifted.y+.037*swing[i])
			shoes[i]=shoes[i].lerp(lifted,carry)+across(reach)*.127*swing[i]
			roll_right_heel(reach)
		else:
			# The left leg is already swinging after the final crossover.
			shoes[i]=swing_foot(-1,anchors[i],goal,u,.0 if front_passes else .032,reach)
		var heading:=yaw(reach)+(.0 if right else 1.08)
		var turn:=reach_phase if right else u
		knee_yaw[i]=lerp_angle(entry_knee[i],heading,smoothstep(.0,.78,turn))
		angles[i]=lerp_angle(base_angle[i],heading,smoothstep(.10,1.,turn))

# Roll the ankle around a fixed heel until the forefoot takes the load.
func roll_right_heel(forward:Vector3):
	var pitch:=HEEL_PITCH*heel_roll
	shoes[1].y+=FLOOR*(cos(pitch)-1.)+HEEL_BACK*sin(pitch)
	shoes[1]-=forward*(HEEL_BACK*(1.-cos(pitch))+FLOOR*sin(pitch))

# Sample from the original heel plant every frame. The rear toe brushes
# forward under a loaded right knee before the right shoe is free to move.
# This transfer uses the existing braking time, never an earlier restart.
func gather_net(t:float,shot:int):
	var sole:=maxf(0.,duration-close_at_hit)
	var span:=maxf(.12,push_at()-sole)
	var phase:=clampf((t-sole)/span,0.,1.)
	var fast:=shot in [F.KILL,F.DRIVE,F.BLOCK]
	var deep:=shot in [F.LIFT,F.HIGH_LIFT]
	var turn:=smoothstep(.10,.67,-reach.x)
	var take:=.53 if fast else (.72 if deep else .63)
	var follow:=smoothstep(0.,take,phase)
	recovery=smoothstep(.10 if fast else .18,1.,phase)
	amount=1.-smoothstep(.15,1.,recovery)
	var retract:=smoothstep(take-.04,1.,phase)
	var draw:=lerpf(.26,.40,turn)+(.035 if fast else 0.)
	var trail:=shoes[0]+reach*draw-across(reach)*(.055+.045*turn)
	# Rotate the trailing shoe on the ball of the foot, then flatten it
	# before the racket heel lifts. Do not raise both soles together.
	angles[0]=lerp_angle(angles[0],.30,follow)
	angles[1]=lerp_angle(angles[1],-.18,retract)
	knee_yaw.assign(angles)
	heel_lift[0]=.38*sin(PI*follow)
	heel_lift[1]=.32*smoothstep(take-.16,take,phase)*(1.-smoothstep(take,.97,phase))
	shoes[0]=shoes[0].lerp(trail,follow)
	var ready:=Vector3(.205,FLOOR,-.085)
	shoes[1]=shoes[1].lerp(ready,retract)
	var swing:=sin(PI*retract)
	shoes[1]+=Vector3(.055,.068,.0)*swing
	for i in 2:
		var toe:=BALL_OF_FOOT
		shoes[i]+=(toe-toe.rotated(Vector3.RIGHT,-heel_lift[i])).rotated(Vector3.UP,angles[i])

func begin_exchange(a):
	exchange=not china_jump and ((active and rear_forehand) or a.jump_active)
	if not exchange: return
	active=true
	support_at=a.landing_span if a.landing_span>0. else .078
	strike_origin=flat(a.position)
	if a.jump_active:
		# Plant relative to touchdown, not where the racket hit the shuttle.
		strike_origin+=a.jump_velocity*support_at
	for i in 2:
		var bone:String="ShoeR" if i==1 else "ShoeL"
		var shoe:Transform3D=a.rig.get_bone_global_pose(a.bones[bone])
		anchors[i]=shoe.origin
		base_angle[i]=yaw(-(shoe.basis*a.rest[a.bones[bone]].transposed()).z)
		entry_knee[i]=knee_yaw[i]

# A standing clear finishes over the left foot. The trailing foot
# takes a short step after contact, without a scissor kick.
static func clear_progress(t:float)->float:
	return smoothstep(.018,.165,t)

static func clear_step(anchor:Vector3,t:float)->Vector3:
	var u:=clear_progress(t)
	var foot:=anchor.lerp(CLEAR_LAND,u)
	foot.y+=.05*sin(PI*u)
	return foot

static func vertical_ankle(side:int)->Vector3:
	return Vector3(.17*side,FLOOR,-.072*side)

func exchange_feet(a,t:float,clear:=0.):
	var shift:Vector3=flat(a.position-strike_origin)*a.side
	var land:=t-support_at
	for i in 2:
		var delay:=scissor_delay if malay_jump else .048+.052*rear_load
		var u:=smoothstep(.016*i,support_at+delay*i,t)
		var target:=Vector3(-.181,FLOOR,.187) if i==0 else Vector3(.182,FLOOR,-.198)
		target+=Vector3(-.058,0.,.115)*rear_load if i==0 else Vector3(.058,0.,-.045)*rear_load
		if a.vertical_smash:
			target=vertical_ankle(2*i-1)
			u=smoothstep(.012,support_at,t)
		elif malay_jump:
			var half_span:=minf(.55*a.stride_scale(),a.step_limit()*.36)
			var catch:=Vector3(-half_span,FLOOR,.14) if i==0 else Vector3(half_span,FLOOR,-.14)
			target=target.lerp(catch,scissor_width)
			# Open the legs before contact with the floor. Keep the inside
			# shoe airborne while the outside leg absorbs the landing.
			u=smoothstep(.012,support_at+.35*delay*i,t)
		shoes[i]=anchors[i].lerp(target-shift,u)
		if not malay_jump: shoes[i].y+=sin(PI*u)*(.075 if i==0 else .112)
		if a.vertical_smash and i==1:
			# Finish the horizontal exchange before the left foot lands,
			# then lower the right shoe as the left knee takes the weight.
			shoes[i].y+=.030*u*(1.-smoothstep(0.,VERTICAL_LAND_DELAY,land))
		if malay_jump and i==1:
			shoes[i].y+=lerpf(.052,.185,scissor_width)*smoothstep(-.18,-.025,land)*(1.-smoothstep(0.,delay,land))
		angles[i]=lerp_angle(base_angle[i],.48 if i==0 else -.19,u)
		knee_yaw[i]=lerp_angle(entry_knee[i],.27 if i==0 else -.12,u)
		if clear>0.:
			var step:=clear_progress(t) if i==1 else 0.
			var support:=clear_step(anchors[i],t) if i==1 else anchors[i]
			shoes[i]=shoes[i].lerp(support-shift,clear)
			angles[i]=lerp_angle(angles[i],lerp_angle(base_angle[i],-.19,step),clear)
			knee_yaw[i]=lerp_angle(knee_yaw[i],lerp_angle(entry_knee[i],-.12,step),clear)
	amount=1.-smoothstep(.064,.16,land-brake_extra-balance_extra)
	if malay_jump: amount=1.-smoothstep(scissor_delay+.04,scissor_delay+.25,land-balance_extra)
	if amount<=0.: active=false

func release_at()->float:
	if close_at_hit>=0.:
		return lerpf(maxf(0.,duration-close_at_hit),push_at(),.36)
	var hold:=DEFENSE_PLANT+.072 if defense else .055
	return hold+brake_extra+balance_extra*(1. if defense or lunge>.9 else .66)

func release(dt:float):
	if not active: return
	if finishing_step or hold_brake(): return
	if china_jump and age<land_at+air_brake: return
	if close_at_hit>=0.:
		if recovery>=1.: active=false
		return
	recovery=minf(1.,recovery+dt*5.4)
	# Keep the racket foot loaded until the player has pushed away.
	amount=minf(amount,1.-smoothstep(.34*lunge,1.,recovery))
	if amount<=0.: active=false
