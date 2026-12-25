extends RefCounted
const F=preload("res://flight.gd")
const W=preload("res://footwork.gd")
const HALF_STANCE:=.222
const DEPTH:=.30

var target:=Vector3.ZERO
var available:=0.
var fast:=false
var quick_chasse:=false
var continuing:=false
var held_time:=0.
var support_time:=0.
var push_age:=0.
var relaxed:=false
var active:=false
var crossing:=false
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
var start:=[Vector3.ZERO,Vector3.ZERO]
var yaw_from:=[0.,0.]
var settle:=0.
var interrupted:=false
var cross_pose
var entry_hip:=Vector3.ZERO
var base_height:=0. # Unconstrained pelvis height for the display rig.
var pace:=0.
var shoe_velocity:=[Vector3.ZERO,Vector3.ZERO]
var flight:=[0.,0.]
var touchdown:=[Vector3.ZERO,Vector3.ZERO]
var stop_origin:=Vector3.ZERO
var finish_exchange:=false
var clear_landing:=Vector3.ZERO
var clear_start:=0.
var first_lift:=0.

static func near_base(point:Vector3,centre:Vector3)->Vector3:
	var d:=point-centre
	return centre+Vector3(clampf(d.x,-HALF_STANCE,HALF_STANCE),0.,clampf(d.z,-DEPTH,DEPTH))

func plan(a,centre:Vector3,eta:float):
	var plant:=W.flat(a.position+a.jump_velocity*a.landing_span)
	target=near_base(plant,centre)
	available=eta-a.footwork.push_at()
	fast=a.struck_kind in [F.SMASH,F.SLICE,F.KILL]
	relaxed=a.struck_kind in [F.CLEAR,F.FLAT_CLEAR,F.LIFT,F.SERVE] and available>.85

func begin(a,limit:float,mark:Vector3,manual:=false,extend:=false):
	var carry:=extend and span>0.
	var previous_speed:=speed
	continuing=extend
	support_time=0.
	goal=mark
	entry_hip=a.rig.get_bone_global_pose(a.bones.Hip).origin
	origin=W.flat(a.position)
	finish_exchange=manual and not extend and a.footwork.exchange and origin.x<goal.x and origin.z>goal.z
	first_lift=0.
	var delta:Vector3=(goal-origin)*a.side
	var distance:=delta.length()
	axis=delta.normalized()
	lead=1 if axis.dot(Vector3(HALF_STANCE,0.,.13))>=0. else -1
	lane=Vector3(-axis.z,0.,axis.x)
	if lane.x<0.: lane=-lane
	var remaining:=available-maxf(0.,a.strike_age-a.footwork.push_at())
	# Manual overhead clears use the same chasse and pace limits as drops.
	var easy:bool=relaxed and remaining>.85 and not (manual and a.struck_kind in [F.CLEAR,F.FLAT_CLEAR])
	# A drive can arrive almost as early as a smash. Only the manual
	# striker uses the faster return, after the normal support delay.
	quick_chasse=manual and (fast or a.struck_kind==F.DRIVE)
	var urgent:=fast or remaining<.35
	# Coming out of the left rear or left sideline, open the racket
	# foot toward base and gather the left. Keep the shot's return pace.
	var rightward:=delta.x>.001 and (delta.z<=.001 or W.is_lateral(delta.x,delta.z))
	if not carry:
		crossing=easy and distance>1.1 and not rightward
		if rightward and axis.x>.28: lead=1
	# Keep the left support down while the racket foot finishes
	# landing on a short first crossover after a grounded clear.
	if crossing and not extend and lead==1 and a.footwork.exchange and a.landing_span==0.:
		first_lift=.015
	var stride:float=a.stride_scale()
	if extend:
		pairs=1
	elif quick_chasse:
		# Spread the distance across full push-and-gather pairs.
		var max_span:=minf(1.60*stride,a.step_limit())
		pairs=maxi(1,ceili(distance/maxf(.01,max_span)))
	elif crossing: pairs=ceili(distance/(1.46*stride))
	else: pairs=maxi(1,roundi(distance/(1.04*stride)))
	span=distance/pairs
	# Leave time for the first push and the final gathering step.
	var rate:=distance/maxf(remaining-.23,.15)
	if carry: speed=previous_speed
	elif quick_chasse: speed=clampf(rate,.75*limit,.84*limit)
	elif easy: speed=clampf(rate,.30*limit,.43*limit)
	elif urgent: speed=clampf(rate,.65*limit,.78*limit)
	else: speed=clampf(rate,.48*limit,.59*limit)
	var hz:float=a.max_step_hz*(1. if crossing else a.chasse_frequency)
	if not carry and not urgent and not easy and not quick_chasse and span>.66: hz*=.82
	speed=minf(speed,maxf(.52,span)*hz*.5)
	progress=0.
	for i in 2:
		var bone:int=a.bones["ShoeL" if i==0 else "ShoeR"]
		var pose:Transform3D=a.rig.get_bone_global_pose(bone)
		start[i]=pose.origin
		shoes[i]=pose.origin
		yaw_from[i]=W.yaw(-(pose.basis*a.rest[bone].transposed()).z)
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

# A direction change needs two planted shoes and a new push. The
# braking clock above finishes the swing before this transfer starts.
func ready_to_push(a,along:Vector3,dt:float)->bool:
	var turn:=1.-clampf(axis.dot(along),-1.,1.)
	if not interrupted and turn<.015: return true
	var balance:=W.flat(a.weight_offset).length()
	var wait:float=(.045+.044*turn+.08*balance)/clampf(a.braking_strength,.65,1.5)
	support_time+=dt
	return support_time>=wait

static func stance(s:int)->Vector3:
	return Vector3(HALF_STANCE*s,W.FLOOR,.13*s)

# Placements are fixed in court space. Subtract the actual root travel
# only after interpolating the airborne shoe, including on braking ticks.
func plant(pair:int,s:int)->Vector3:
	if pair<0: return start[(s+1)/2]
	if pair==pairs-1: return axis*(span*pairs)+stance(s)
	var forward:=.18 if s==lead else -.18
	if crossing: forward=.07 if s==lead else -.44*span
	return axis*((pair+1)*span+forward)+lane*(.105*s)+Vector3.UP*W.FLOOR

func swing(from:Vector3,to:Vector3,u:float,height:float)->Vector3:
	var p:=from.lerp(to,smoothstep(0.,1.,u))
	p.y+=height*sin(PI*u)
	return p

func spring_height()->float:
	var spring:=sin(PI*progress)
	return (.043*spring*spring-.012*sin(TAU*progress))*(1.-settle)

func advance(a,dt:float):
	var travel:Vector3=W.flat(a.position-origin)*a.side
	var previous:=axis*(progress*span)
	if clear_landing!=Vector3.ZERO:
		var u:=W.clear_progress(a.strike_age)
		# Land a little farther forward when the left shin must pass behind.
		var target_foot:=W.CLEAR_LAND
		if crossing and lead==1: target_foot.z-=.085
		start[1]=clear_landing.lerp(target_foot,inverse_lerp(clear_start,1.,u))
		if not crossing: first_lift=minf(.23,progress+.08)
		if u>=1.: clear_landing=Vector3.ZERO
	# In the left rear corner the right shoe can still be descending as
	# the return starts. Keep the live scissor as the first swing's base.
	if finish_exchange and a.footwork.active and progress<1.:
		start[1]=a.footwork.shoes[1]+previous
		# The right foot now leads the chasse after a left-rear clear.
		# Let it accept weight before it lifts again, within this same beat.
		if a.struck_kind in [F.CLEAR,F.FLAT_CLEAR] and not crossing and lead==1:
			first_lift=minf(.23,progress+.08)
		if start[1].y<=W.FLOOR+.001: finish_exchange=false
	pace=travel.distance_to(previous)/maxf(dt,.00001)
	progress=clampf(travel.dot(axis)/span,0.,pairs)
	var pair:=mini(floori(progress),pairs-1)
	var phase:=progress-pair
	for i in 2:
		var s:=2*i-1
		var first:=s==lead
		var before:=plant(pair-1,s)
		var after:=plant(pair,s)
		var foot:Vector3
		if crossing and not first:
			# Pass the support foot, plant, then leave only as the other
			# shoe lands. Gather into the ready stance on the final pair.
			var pass_at:=axis*(span*(pair+.56))+lane*(.105*s)+Vector3.UP*W.FLOOR
			var lift:=first_lift if pair==0 else -.15
			if phase<.42:
				foot=swing(before,pass_at,maxf(0.,phase-lift)/(.42-lift),.105)
			elif pair==pairs-1:
				foot=swing(pass_at,after,clampf((phase-.79)/.21,0.,1.),.048)
			else:
				foot=swing(pass_at,pass_at+axis*span,maxf(0.,phase-.85)/.57,.105)
		else:
			var lift:=.37 if crossing else (0. if first else .23)
			if pair==0 and not crossing:
				# Release the trailing heel earlier on the long first push
				# so the loaded knee does not lock at full extension.
				lift=first_lift if first else lerpf(.23,.125,smoothstep(.7,1.1,span))
			var land:=.93 if crossing else (1. if not first else (.80 if pair==pairs-1 else .68))
			foot=swing(before,after,clampf((phase-lift)/(land-lift),0.,1.),.105 if crossing else (.074 if first else .068))
		shoe_velocity[i]=(foot-previous-shoes[i])/maxf(dt,.00001)
		shoes[i]=foot-travel
		headings[i]=lerp_angle(yaw_from[i],0.,smoothstep(0.,.56,progress))

# A manual return can end between footfalls. Use the braking clock so
# a fresh key can wait for support without starting another stride.
func end_current_step(a):
	if not active or interrupted or settle>0. or progress>=pairs: return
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
		if crossing and flight[1-i]==0.:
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
