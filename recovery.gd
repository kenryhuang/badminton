extends RefCounted
const F=preload("res://flight.gd")
const W=preload("res://footwork.gd")
const HALF_STANCE:=.222
const DEPTH:=.30
const CLOSE_TIME:=.145
const CLEAR_WALK_PAIR:=.66 # seconds for two unhurried footfalls

var target:=Vector3.ZERO
var available:=0.
var fast:=false
var quick_chasse:=false
var continuing:=false
var held_time:=0.
var relaxed:=false
var active:=false
var walking:=false
var clear_walk_speed:=0.
var walk_yaw:=0.
var speed:=0.
var goal:=Vector3.ZERO
var origin:=Vector3.ZERO
var axis:=Vector3.ZERO
var lane:=Vector3.ZERO
var lead:=1
var pairs:=1
var span:=0.
var progress:=0.
var shoes:=[Vector3.ZERO,Vector3.ZERO]
var headings:=[0.,0.]
var heel_lift:=Vector2.ZERO
var start:=[Vector3.ZERO,Vector3.ZERO]
var yaw_from:=[0.,0.]
var settle:=0.
var interrupted:=false
var cross_pose
var entry_hip:=Vector3.ZERO
var base_height:=0. # Unconstrained pelvis height for the display rig.
var pace:=0.
var timed_pace:=0.
var shoe_velocity:=[Vector3.ZERO,Vector3.ZERO]
var flight:=[0.,0.]
var touchdown:=[Vector3.ZERO,Vector3.ZERO]
var stop_origin:=Vector3.ZERO
var finish_exchange:=false
var clear_landing:=Vector3.ZERO
var clear_start:=0.
var first_lift:=0.
var closing:=false
var close_age:=0.
var close_span:=0.
var close_velocity:=Vector3.ZERO
var close_height:=0.
var close_hip:=0.
var short_push:=Vector3.ZERO
var open_weight:=0.
var caught_at:=-1.
var late_step:=false
var from_net:=false

static func near_base(point:Vector3,centre:Vector3)->Vector3:
	var d:=point-centre
	return centre+Vector3(clampf(d.x,-HALF_STANCE,HALF_STANCE),0.,clampf(d.z,-DEPTH,DEPTH))

func plan(a,centre:Vector3,eta:float):
	var plant:=W.flat(a.position+a.jump_velocity*a.landing_span)
	target=near_base(plant,centre)
	available=eta-a.footwork.push_at()
	if a.footwork.malay_jump and a.footwork.exchange:
		caught_at=a.footwork.push_at()
	fast=a.struck_kind in [F.SMASH,F.SLICE,F.KILL,F.DRIVE]
	relaxed=a.struck_kind in [F.CLEAR,F.FLAT_CLEAR,F.LIFT,F.SERVE]

func begin(a,limit:float,mark:Vector3,manual:=false,extend:=false,eta:=INF):
	var carry:=extend and span>0.
	var previous_speed:=speed
	continuing=extend
	goal=mark
	entry_hip=a.rig.get_bone_global_pose(a.bones.Hip).origin
	origin=W.flat(a.position)
	finish_exchange=manual and not extend and a.footwork.exchange and origin.x<goal.x and origin.z>goal.z
	first_lift=0.
	heel_lift=Vector2.ZERO
	var delta:Vector3=(goal-origin)*a.side
	var distance:=delta.length()
	from_net=not extend and a.footwork.close_at_hit>=0.
	axis=delta.normalized()
	lead=1 if axis.dot(Vector3(HALF_STANCE,0.,.13))>=0. else -1
	lane=Vector3(-axis.z,0.,axis.x)
	if lane.x<0.: lane=-lane
	var remaining:=available-maxf(0.,a.strike_age-a.footwork.push_at())
	if eta<INF: remaining=eta
	# A return queued in flight is on time even if landing uses most
	# of the rally. A genuinely late manual tap still gets its full step.
	late_step=manual and remaining<.28 and a.strike_age>a.footwork.push_at()+.04
	# Wait for the previous support, then use the actual time left before
	# the reply. A late return command can turn a clear into a chase.
	var stride:float=a.stride_scale()
	if not carry:
		walking=relaxed and remaining>=maxf(.98,.10+distance/(.48*limit))
		quick_chasse=fast or remaining<.35 or (relaxed and remaining<.7)
		if eta<INF:
			# Check the actual number of heel strikes. A nominal walking
			# speed may require too many short steps before a flat clear.
			var need:=distance/maxf(.08,remaining-.18)
			var walk_span:=minf(1.36*stride,a.step_limit())
			var contacts:=2*maxi(1,ceili(distance/walk_span))
			var walk_time:=contacts/minf(a.max_step_hz,3.45)
			var walk_min:=.74 if from_net and relaxed and distance>.72 else .98
			walking=remaining>=maxf(walk_min,walk_time+.13) and need<=.45*limit
			quick_chasse=not walking and (need>.60*limit or remaining<.39)
	if axis.x>.28 and (delta.z<=.001 or W.is_lateral(delta.x,delta.z)): lead=1
	if walking:
		# Face along the lane, keeping sight of the net on a backward walk.
		walk_yaw=clampf(W.yaw(axis if axis.z<=0. else -axis),-1.22,1.22)
		lane=Vector3.RIGHT.rotated(Vector3.UP,walk_yaw)
		pairs=maxi(1,ceili(distance/(1.24*stride)))
		if eta<INF: pairs=maxi(1,ceili(distance/minf(1.36*stride,a.step_limit())))
	elif extend:
		pairs=1
	elif quick_chasse:
		pairs=maxi(1,ceili(distance/minf(1.60*stride,a.step_limit())))
	else: pairs=maxi(1,roundi(distance/(1.04*stride)))
	span=distance/pairs
	var rate:=distance/maxf(remaining-.18,.15)
	if carry: speed=previous_speed
	elif walking: speed=clampf(rate,.30*limit,.45*limit)
	elif quick_chasse: speed=clampf(rate,.72*limit,.82*limit)
	else: speed=clampf(rate,.48*limit,.60*limit)
	var hz:float=minf(a.max_step_hz,3.45) if walking else a.max_step_hz*a.chasse_frequency
	if not carry and not walking and not quick_chasse and span>.66: hz*=.82
	speed=minf(speed,maxf(.52,span)*hz*.5)
	# Keep a relaxed cadence over short distances. If the walk needs
	# a quicker tempo, retain the required rate within the player's limits.
	# A held direction carries the normal travel speed into the next
	# stride, even if the walk to base was only a few centimetres.
	clear_walk_speed=0.
	if walking and not extend and eta<INF and a.struck_kind in [F.CLEAR,F.FLAT_CLEAR]:
		clear_walk_speed=minf(speed,maxf(rate,span/CLEAR_WALK_PAIR))
	timed_pace=0.
	progress=0.
	for i in 2:
		var bone:int=a.bones["ShoeL" if i==0 else "ShoeR"]
		var pose:Transform3D=a.rig.get_bone_global_pose(bone)
		start[i]=pose.origin
		shoes[i]=pose.origin
		yaw_from[i]=W.yaw(-(pose.basis*a.rest[bone].transposed()).z)
		headings[i]=yaw_from[i]
	if walking:
		# After a lunge free the trailing or airborne leg first. Otherwise
		# a long opening stride pulls the pelvis down over a fixed heel.
		var trailing:Vector3=start[0 if lead==1 else 1]
		var lag:=W.flat(trailing-axis*minf(.29,span*.27))
		if W.flat(trailing).length()>.46 and (trailing.y>W.FLOOR+.045 or lag.length()>.64):
			lead=-lead
	# A return can start while the racket foot is still in the air,
	# even on a stationary clear with no approach or scissor exchange.
	clear_landing=Vector3.ZERO
	if not extend and a.struck_kind==F.CLEAR and a.struck_hand>0 and a.landing_span==0. and not a.around_head and start[1].y>W.FLOOR+.01:
		clear_start=W.clear_progress(a.strike_age)
		if clear_start<1.:
			clear_landing=start[1]
			finish_exchange=false
	settle=0.
	interrupted=false
	active=true

# The leading foot sets the rhythm, the trailing foot opens directly
# into the split. Leave half of the braking interval as travel time.
# Re-evaluate the deadline as the opponent commits to an interception.
func return_speed(a,gap:float,eta:float,dt:float,carry:bool)->float:
	if carry: return speed
	# On a comfortable clear, walk at the pace chosen at push-off.
	# Spare flight time belongs at base, not between footfalls.
	if clear_walk_speed>0.:
		var stop_distance:=minf(.20,.14*span)
		return clear_walk_speed*minf(1.,sqrt(gap/stop_distance))
	var brake:=minf(1.,sqrt(gap/(.11 if quick_chasse else .22)))
	if eta==INF or continuing or late_step or eta<=0.: return speed*brake
	var time_left:=maxf(eta-.5*CLOSE_TIME,.04)
	var desired:=gap/time_left
	# A loaded front knee pushes immediately. Spend surplus time
	# gathering the trailing shoe instead of hovering on the lunge.
	if a.footwork.lunge>.5:
		desired=lerpf(speed,desired,smoothstep(.12,.42,a.strike_age-a.footwork.push_at()))
	# A very short move on a towering lift can finish early. Don't
	# stretch a single stride beyond a relaxed weight transfer.
	var minimum:=minf(speed,span/(1.36 if walking else .84))
	desired=clampf(desired,minimum,speed)
	if timed_pace==0.: timed_pace=desired
	timed_pace=move_toward(timed_pace,desired,dt*7.)
	return minf(timed_pace,speed*brake)

static func stance(s:int)->Vector3:
	return Vector3(HALF_STANCE*s,W.FLOOR,.13*s)

# Placements are fixed in court space. Subtract the actual root travel
# only after interpolating the airborne shoe, including on braking ticks.
func plant(pair:int,s:int)->Vector3:
	if pair<0: return start[(s+1)/2]
	if pair==pairs-1: return axis*(span*pairs)+stance(s)
	var forward:=.18 if s==lead else -.18
	return axis*((pair+1)*span+forward)+lane*(.105*s)+Vector3.UP*W.FLOOR

func swing(from:Vector3,to:Vector3,u:float,height:float)->Vector3:
	var p:=from.lerp(to,smoothstep(0.,1.,u))
	p.y+=height*sin(PI*u)
	return p

# One foot stays in court space throughout the other foot's swing.
# Short opening and closing steps bracket alternating full strides.
func walk_mark(step:int,s:int)->Vector3:
	if step<0: return start[(s+1)/2]
	if step>=2*pairs-1: return axis*(span*pairs)+stance(s)
	var mark:=axis*((step+1)*span*.5)+lane*(.123*s)+Vector3.UP*W.FLOOR
	if step==0:
		var gap:=W.flat(mark-start[(1-s)/2])
		if gap.length()<.24:
			mark-=axis*(gap.dot(axis)+.24)
	return mark

func walk_foot(i:int,s:int)->Vector3:
	if pairs==1 and span<.72:
		# On a short, unhurried return spend the spare time transferring
		# weight on the floor, not suspending the moving foot.
		var slow:=smoothstep(.84,1.30,span/maxf(.01,timed_pace)) if timed_pace>0. else 0.
		var lift:=first_lift if s==lead else .53+.09*slow
		var land:=.50-.14*slow if s==lead else 1.
		var u:=clampf(inverse_lerp(lift,land,progress),0.,1.)
		headings[i]=lerp_angle(yaw_from[i],0.,smoothstep(0.,1.,u))
		var origin_foot:Vector3=start[i]
		if s!=lead:
			origin_foot.y=lerpf(origin_foot.y,W.FLOOR,smoothstep(0.,.10,progress))
		return swing(origin_foot,axis*span+stance(s),u,minf(.06,.12*span))
	var beat:=progress*2.
	# Bring the closing pair through a little earlier on a long walk.
	# Move both contacts together so the supporting foot never slides.
	var remaining:=2.*pairs-beat
	var close_lead:=.16*smoothstep(.91,1.22,span)
	beat+=close_lead*smoothstep(.0,.58,remaining)*(1.-smoothstep(.64,1.65,remaining))
	var step:=mini(floori(beat+.5),2*pairs)
	if (step%2==0)!=(s==lead): step-=1
	if step<0: return start[i]
	var from:=walk_mark(step-2,s)
	var closing:=step>=2*pairs-1
	var to:=walk_mark(step,s)
	var begin_at:=first_lift*2. if step==0 else step-.46
	var end_at:=minf(2.*pairs,step+.46)
	var u:=smoothstep(begin_at,end_at,beat)
	headings[i]=lerp_angle(yaw_from[i] if step<2 else walk_yaw,0. if closing else walk_yaw,u)
	var shoe:=from.lerp(to,u)
	shoe.y+=minf(.082,.085*from.distance_to(to))*sin(PI*u)
	# Roll the departing heel over a fixed forefoot. Keep the close
	# flat once this foot reaches its final mark.
	if beat>=1. and beat<2*pairs-(0 if s==lead else 1):
		var phase:=fposmod(beat+(0. if s==lead else 1.),2.)
		var push:=smoothstep(1.34,1.55,phase)*(1.-smoothstep(1.55,1.89,phase))
		heel_lift[i]=.24*push*smoothstep(.84,1.18,span)
		var toe:=W.BALL_OF_FOOT
		shoe+=(toe-toe.rotated(Vector3.RIGHT,-heel_lift[i])).rotated(Vector3.UP,headings[i])
	# At the turns the support may not lie on its walking lane. Round
	# the actual planted ankle, leaving both endpoints fixed.
	if (step<2 or closing) and u>0. and u<1.:
		var support:=W.flat(walk_mark(step-1,-s))
		var gap:=Geometry3D.get_closest_point_to_segment(support,W.flat(from),W.flat(to))-support
		if gap.length()<.25:
			var out:=gap.normalized() if gap.length()>.001 else lane*s
			shoe+=out*(.25-gap.length())*sin(PI*u)
	return shoe

func spring_height()->float:
	if closing: return close_height*(1.-open_weight)+.013*sin(PI*open_weight)-.055*open_weight
	if walking:
		var wave:=sin(TAU*progress)
		return -.021*wave*wave*(1.-settle)
	var spring:=sin(PI*progress)
	return (.036*spring*spring-.010*sin(TAU*progress))*(1.-settle)

# Drive the torso and the hanging arm from the same footfalls. Release
# their swing into the last plant, even on an interrupted return.
func stride_weight()->float:
	if not active: return 0.
	var enter:=smoothstep(0.,.32,progress)
	var exit:=smoothstep(pairs-.46,pairs,progress)
	var brake:=smoothstep(0.,close_span,close_age) if closing else settle
	return enter*(1.-exit)*(1.-brake)

func advance(a,dt:float):
	var travel:Vector3=W.flat(a.position-origin)*a.side
	var previous:=axis*(progress*span)
	if clear_landing!=Vector3.ZERO:
		var u:=W.clear_progress(a.strike_age)
		start[1]=clear_landing.lerp(W.CLEAR_LAND,inverse_lerp(clear_start,1.,u))
		first_lift=minf(.08 if walking else .23,progress+.08)
		if u>=1.: clear_landing=Vector3.ZERO
	# In the left rear corner the right shoe can still be descending as
	# the return starts. Keep the live scissor as the first swing's base.
	if finish_exchange and a.footwork.active and progress<1.:
		start[1]=a.footwork.shoes[1]+previous
		# The right foot now leads the chasse after a left-rear clear.
		# Let it accept weight before it lifts again, within this same beat.
		if a.struck_kind in [F.CLEAR,F.FLAT_CLEAR] and lead==1:
			first_lift=minf(.08 if walking else .23,progress+.08)
		if start[1].y<=W.FLOOR+.001: finish_exchange=false
	pace=travel.distance_to(previous)/maxf(dt,.00001)
	progress=clampf(travel.dot(axis)/span,0.,pairs)
	var pair:=mini(floori(progress),pairs-1)
	var phase:=progress-pair
	var slow:=smoothstep(.42,.65,span/maxf(.01,timed_pace)) if timed_pace>0. else 0.
	for i in 2:
		var s:=2*i-1
		var foot:Vector3
		if walking:
			heel_lift[i]=0.
			foot=walk_foot(i,s)
		else:
			var first:=s==lead
			var lift:=0. if first else .23
			if pair==0:
				lift=first_lift if first else lerpf(.23,.125,smoothstep(.7,1.1,span))
				# After a deep stroke the trailing foot has already
				# used its push. Bring it through before the knee locks.
				if not first and self==a.recovery:
					lift*=1.-smoothstep(.22,.38,-start[i].dot(axis))
			# Shorten the flight phase as the return slows. Leave an
			# extended trailing leg free to lift early after a deep lunge.
			if not first: lift*=1.+.54*slow
			var land:=1. if not first else (.80 if pair==pairs-1 else .68)-.09*slow
			var height:=(.074 if first else .068)*(1.-.27*slow)
			if from_net:
				# Keep the push shoe down until the receiving foot is
				# coming down. A rushed reply can interrupt either swing.
				lift=0. if first else .34+.16*slow
				land=.69-.19*slow if first else 1.
				height*=.64
			var u:=clampf((phase-lift)/(land-lift),0.,1.)
			foot=swing(plant(pair-1,s),plant(pair,s),u,height)
			var turn:=smoothstep(0.,1.,u) if from_net and pair==0 else smoothstep(0.,.56,progress)
			headings[i]=lerp_angle(yaw_from[i],0.,turn)
		shoe_velocity[i]=(foot-previous-shoes[i])/maxf(dt,.00001)
		shoes[i]=foot-travel

# The last returning stride becomes the direction-neutral part of the split.
# Capture the live shoes, including a hanging trail foot. No incoming direction
# is used here. The remaining split is still gated by the key / AI read.
func close_return(a,eta:float,dt:float):
	if not closing:
		# A fast counter can arrive while the racket leg is still across
		# the body. Use that support instead of swapping both shoes in
		# the last few frames before the opponent hits.
		var w=a.footwork
		if not active and w.defense and w.active and w.shoes[1].x<w.shoes[0].x:
			caught_at=a.strike_age
			a.move_to(a.position,0.,dt)
			return
		close_height=spring_height() if active else 0.
		close_hip=a.rig.get_bone_global_pose(a.bones.Hip).origin.y
		closing=true
		from_net=a.footwork.close_at_hit>=0. and not continuing
		cross_pose=a.shape.cross_pose
		close_span=clampf(eta,.075,CLOSE_TIME)
		stop_origin=W.flat(a.position)
		var gap:=target-stop_origin
		var v:=minf(pace,2.*gap.length()/close_span) if active and settle==0. else 0.
		close_velocity=gap.normalized()*v
		# When a deep lunge releases during the split, the lead leg can
		# still push the hips a few centimetres back under the torso.
		if not active and a.footwork.lunge>.5:
			short_push=gap.limit_length(minf(.055,4.*close_span**2*a.push_strength))
		walking=false
		heel_lift=Vector2.ZERO
		settle=0.
		for i in 2:
			var bone:int=a.bones.ShoeL if i==0 else a.bones.ShoeR
			var pose:Transform3D=a.rig.get_bone_global_pose(bone)
			start[i]=pose.origin
			yaw_from[i]=W.yaw(-(pose.basis*a.rest[bone].transposed()).z)
			if v==0.: shoe_velocity[i]=Vector3.ZERO
			touchdown[i]=close_velocity*a.side*(.5*close_span)+Vector3((2*i-1)*.326,W.FLOOR,(2*i-1)*.053)
		active=true
	close_age+=dt
	var u:=minf(1.,close_age/close_span)
	var travel:=close_velocity*(close_span*u*(1.-.5*u))
	travel+=short_push*smoothstep(0.,1.,u)
	var push:=short_push*(6.*u*(1.-u)/close_span)
	a.move_to(stop_origin+travel,close_velocity.length()+1.5*short_push.length()/close_span,dt)
	a.approach_velocity=(close_velocity*(1.-u)+push)*a.side
	open_weight=smoothstep(.22,1.,u)
	for i in 2:
		var first:bool=start[i].y>start[1-i].y
		var phase:=clampf((u-(.0 if first else .14))/(.91 if first else .86),0.,1.)
		if from_net:
			phase=clampf(u/.80 if first else (u-.10)/.90,0.,1.)
		var step:=smoothstep(0.,1.,phase)
		var foot:Vector3=start[i].lerp(touchdown[i]+short_push*a.side,step)
		foot+=shoe_velocity[i].limit_length(6.)*close_span*phase*(1.-phase)**2
		foot.y=maxf(W.FLOOR,foot.y+(.019 if from_net else .025)*sin(PI*phase))
		shoes[i]=foot-travel*a.side
		headings[i]=lerp_angle(yaw_from[i],(1-2*i)*.16,step)

func readiness(age:float)->float:
	if not active and caught_at>=0. and age>=caught_at:
		return 1.-smoothstep(.10,.25,age-caught_at)
	if not closing or not active: return 0.
	return open_weight*(1.-smoothstep(.19,.34,close_age-close_span))

# A manual return can end between footfalls. Use the braking clock so
# a fresh key can wait for support without starting another stride.
func end_current_step(a):
	if closing or not active or interrupted or settle>0. or progress>=pairs: return
	var w=a.footwork
	interrupted=true
	cross_pose=a.shape.cross_pose
	stop_origin=W.flat(a.position)
	var room:=stop_origin.distance_to(goal)
	var duration:=maxf(.05,w.coast_time)
	for i in 2:
		start[i]=shoes[i]
		yaw_from[i]=headings[i]
		var height:float=start[i].y-W.FLOOR
		if height<=.001:
			# A loaded shoe stays in court space. Don't pull the hip
			# farther than a bent support leg can reach.
			var offset:=W.flat(start[i])-Vector3.RIGHT*(2*i-1)*.109
			var lateral:=offset.dot(lane)
			room=minf(room,maxf(0.,offset.dot(axis)+sqrt(maxf(0.,.635*.635-lateral*lateral))))
			flight[i]=0.
		else:
			# Estimate time to the floor from the current lift and vertical
			# velocity. The same height on the way down needs less time.
			var vy:float=shoe_velocity[i].y
			var fall:=24.
			flight[i]=clampf((vy+sqrt(vy*vy+2.*fall*height))/fall,.035,.16)
			duration=maxf(duration,flight[i]+.022)
	w.coast_time=duration
	w.restart_at=a.strike_age+duration
	# A linear stop covers half the initial speed times the duration.
	var entry:float=minf(pace,a.approach_velocity.length())
	w.coast_velocity=axis*a.side*minf(entry,2.*room/duration)
	var shift:Vector3=w.coast_velocity*a.side*(.5*duration)
	for i in 2:
		if flight[i]<=0.: continue
		# Shorten the swing into a balanced stance over the stopping point.
		var s:=2*i-1
		var plant_at:=stance(s)
		if walking and flight[1-i]==0.:
			# Stop short of the support shoe on an early lift, or finish
			# passing it. Keep the two ankles in separate lanes.
			var support:=W.flat(start[1-i]-shift)
			var forward:=.24 if support.dot(axis)<=.04 else -.24
			plant_at=axis*forward-lane*(.16*signf(support.dot(lane)))
		var delta:=W.flat(shift+plant_at-start[i])
		touchdown[i]=W.flat(start[i])+delta.limit_length(6.*flight[i])+Vector3.UP*W.FLOOR

# A released continuation brakes on the foot already in the air. Keep
# the same landing clock if the opponent hits during this weight transfer.
func brake_extension(a,dt:float)->bool:
	if not interrupted: end_current_step(a)
	if not interrupted: return false
	var w=a.footwork
	if a.strike_age>=w.restart_at: return false
	w.brake_return(a,dt)
	land_step(a,dt)
	goal=W.flat(a.position)
	return true

func land_step(a,dt:float):
	var w=a.footwork
	var elapsed:float=w.coast_time-(w.restart_at-a.strike_age)+dt
	var travel:Vector3=W.flat(a.position-stop_origin)*a.side
	settle=smoothstep(0.,w.coast_time,elapsed)
	for i in 2:
		var foot:Vector3=start[i]
		if flight[i]>0.:
			# Match the incoming shoe velocity, then plant at zero speed.
			var u:=minf(1.,elapsed/flight[i])
			foot=foot.lerp(touchdown[i],smoothstep(0.,1.,u))
			foot+=shoe_velocity[i]*flight[i]*u*(1.-u)*(1.-u)
			foot.y=maxf(W.FLOOR,foot.y)
			headings[i]=lerp_angle(yaw_from[i],0.,smoothstep(0.,1.,u))
		shoes[i]=foot-travel
	if a.strike_age+dt>=w.restart_at: a.approach_velocity=Vector3.ZERO

# Finish an interrupted step locally, without moving a manual player
# after key release or borrowing a split from the next incoming shot.
func finish(dt:float):
	# Keep the planted stance until the next split takes over the feet.
	if not active or interrupted: return
	if closing:
		close_age+=dt
		if close_age<close_span+.20: return
		open_weight=move_toward(open_weight,0.,dt/.16)
	if settle==0.:
		start=shoes.duplicate()
		yaw_from=headings.duplicate()
	settle=minf(1.,settle+dt/.16)
	for i in 2:
		var neutral:=stance(2*i-1)
		var lift:=minf(.064,start[i].distance_to(neutral)*.28)
		shoes[i]=swing(start[i],neutral,settle,lift)
		headings[i]=lerp_angle(yaw_from[i],0.,smoothstep(0.,1.,settle))
	if settle>=1.: active=false
