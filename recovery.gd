extends RefCounted
const F=preload("res://flight.gd")
const W=preload("res://footwork.gd")
const HALF_STANCE:=.222
const DEPTH:=.30

var target:=Vector3.ZERO
var available:=0.
var fast:=false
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

static func near_base(point:Vector3,centre:Vector3)->Vector3:
	var d:=point-centre
	return centre+Vector3(clampf(d.x,-HALF_STANCE,HALF_STANCE),0.,clampf(d.z,-DEPTH,DEPTH))

func plan(a,centre:Vector3,eta:float):
	var plant:=W.flat(a.position+a.jump_velocity*a.landing_span)
	target=near_base(plant,centre)
	available=eta-a.footwork.push_at()
	fast=a.struck_kind in [F.SMASH,F.SLICE,F.KILL]
	relaxed=a.struck_kind in [F.CLEAR,F.LIFT,F.SERVE] and available>.85

func begin(a,limit:float,mark:Vector3):
	goal=mark
	origin=W.flat(a.position)
	var delta:Vector3=(goal-origin)*a.side
	var distance:=delta.length()
	axis=delta.normalized()
	lead=1 if axis.dot(Vector3(HALF_STANCE,0.,.13))>=0. else -1
	lane=Vector3(-axis.z,0.,axis.x)
	if lane.x<0.: lane=-lane
	var remaining:=available-maxf(0.,a.strike_age-a.footwork.push_at())
	var easy:=relaxed and remaining>.85
	var urgent:=fast or remaining<.35
	crossing=easy and distance>1.1
	pairs=ceili(distance/1.46) if crossing else maxi(1,roundi(distance/1.04))
	span=distance/pairs
	# Leave time for the first push and the final gathering step.
	var rate:=distance/maxf(remaining-.23,.15)
	if easy: speed=clampf(rate,.30*limit,.43*limit)
	elif urgent: speed=clampf(rate,.65*limit,.78*limit)
	else: speed=clampf(rate,.48*limit,.59*limit)
	var hz:float=a.max_step_hz*(1. if crossing else a.chasse_frequency)
	if not urgent and not easy and span>.66: hz*=.82
	speed=minf(speed,maxf(.52,span)*hz*.5)
	for i in 2:
		var bone:int=a.bones["ShoeL" if i==0 else "ShoeR"]
		var pose:Transform3D=a.rig.get_bone_global_pose(bone)
		start[i]=pose.origin
		yaw_from[i]=W.yaw(-(pose.basis*a.rest[bone].transposed()).z)
	settle=0.
	active=true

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

func advance(a):
	var travel:Vector3=W.flat(a.position-origin)*a.side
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
			var lift:=.0 if pair==0 else -.15
			if phase<.42:
				foot=swing(before,pass_at,(phase-lift)/(.42-lift),.105)
			elif pair==pairs-1:
				foot=swing(pass_at,after,clampf((phase-.79)/.21,0.,1.),.048)
			else:
				foot=swing(pass_at,pass_at+axis*span,maxf(0.,phase-.85)/.57,.105)
		else:
			var lift:=.37 if crossing else (0. if first else .23)
			var land:=.93 if crossing else (1. if not first else (.80 if pair==pairs-1 else .68))
			foot=swing(before,after,clampf((phase-lift)/(land-lift),0.,1.),.105 if crossing else .075)
		shoes[i]=foot-travel
		headings[i]=lerp_angle(yaw_from[i],0.,smoothstep(0.,.56,progress))

# Finish an interrupted step locally, without moving a manual player
# after key release or borrowing a split from the next incoming shot.
func finish(dt:float):
	if not active: return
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
