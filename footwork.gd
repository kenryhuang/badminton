extends RefCounted
## Ankle targets in player space (-Z toward the net). The match still owns
## horizontal travel, timing and reach. One split is planned per incoming ball.
enum { DIRECT, CHASSE, CROSSOVER, CHASSE_CROSS }
enum { STANDARD, MALAY, BACK_TURN }
const LEVEL_BAND:=.14
const FLOOR:=.11
const DIRECT_RANGE:=.91
const CROSS_RANGE:=2.08

var active:=false
var net:=false
var pattern:=DIRECT
var entry:=STANDARD
var opening_yaw:=0.
var orientation:=0.
var parallel:=false
var push:=0
var direction:=Vector3.FORWARD
var reach:=Vector3.FORWARD
var rear:=false
var turn:=0.
var lane_sign:=1.
var moving:=1.
var heel_roll:=0.
var last:=Vector3.ZERO
var route:=Vector3.ZERO
var distance:=0.
var length:=0.
var split_time:=.095
var age:=0.
var amount:=0.
var load:=0.
var finish:=0.
var lunge:=0.
var bounce:=0.
var initial:Array[Vector3]=[Vector3.ZERO,Vector3.ZERO]
var shoes:Array[Vector3]=[Vector3.ZERO,Vector3.ZERO]
var angles:Array[float]=[0.,0.]
var start_angle:Array[float]=[0.,0.]
var anchors:Array[Vector3]=[Vector3.ZERO,Vector3.ZERO]
var base_angle:Array[float]=[0.,0.]
var closing:=false
var recovery:=0.
var end_offset:=Vector3.ZERO
var elapsed_close:=0.
var duration:=0.

static func flat(v:Vector3)->Vector3:
	return Vector3(v.x,0,v.z)

static func yaw(v:Vector3)->float:
	return atan2(-v.x,-v.z)

static func across(v:Vector3)->Vector3:
	return Vector3(-v.z,0,v.x)

# The flight solver includes drag. Time left at the chosen contact gives a
# better measure of pressure than launch speed, especially on a high clear.
static func choose_pattern(span:float,available:float)->int:
	if span<=DIRECT_RANGE: return DIRECT
	if span<=CROSS_RANGE or available<.52: return CHASSE
	if span>3.35 or (span>2.78 and available<.88): return CHASSE_CROSS
	return CROSSOVER

func begin(a,landing:Vector3,point:Vector3,mark:Vector3,delay:float,eta:float,speed:float):
	last=flat(a.position)
	var aim:=flat(a.global_basis.inverse()*(landing-a.reach_center()))
	var contact:=flat(a.to_local(point))
	if aim.length()<.04: aim=contact
	if aim.length()<.04 or eta>=9.: return
	# Freeze the support foot at key-down. The interception and actual run
	# can differ substantially from the landing on a diagonal return.
	push=1 if aim.x<0. else -1
	parallel=absf(aim.z)<=LEVEL_BAND
	direction=aim.normalized()
	if parallel:
		direction=Vector3.RIGHT*(-push)
	elif absf(direction.z)<.5:
		direction=Vector3(-push*.8660254,0,signf(aim.z)*.5)
	net=absf(point.z)<2.55 and point.y<1.99 and contact.z<-.12
	rear=point.y>1.80 and aim.z>LEVEL_BAND
	if rear and push==1:
		entry=MALAY if a.hand>0 else BACK_TURN
	opening_yaw=clampf(yaw(direction),-.84,.84)
	if entry==MALAY: opening_yaw=-.41
	var path:=flat(a.to_local(mark))
	route=path.normalized() if path.length()>.05 else direction
	lane_sign=-1. if route.z>0. else 1.
	length=minf(path.length(),speed*maxf(0.,eta-delay))
	pattern=choose_pattern(length,eta-delay)
	split_time=clampf(delay,.075,.155)
	for i in 2:
		var bone:String="ShoeR" if i==1 else "ShoeL"
		var shoe:Transform3D=a.rig.get_bone_global_pose(a.bones[bone])
		initial[i]=shoe.origin
		# Undo the GLB rest orientation before reading the ground heading.
		var basis:Basis=shoe.basis*a.rest[a.bones[bone]].transposed()
		start_angle[i]=yaw(-basis.z)
	active=true

func split_foot(s:int)->Vector3:
	return (-push*direction*.292+Vector3.RIGHT*.11)*s+Vector3.UP*FLOOR

# Each travel cycle contains a plant interval and a swing. Subtracting
# the actual travel holds the support ankle still in court coordinates.
func moving_foot(s:int,d:float)->Vector3:
	var first:=split_foot(s)
	var lead:=s!=push
	var mixed:=pattern==CHASSE_CROSS
	var cross:=pattern==CROSSOVER or mixed
	var period:=1.42 if cross else 1.12
	var lane:=across(route)*lane_sign
	# The pad is a small left-foot adjustment before the right hip opens.
	var pad:=entry==MALAY
	var start:=.0 if lead else (.21 if pad else .11)
	if d<=start: return first-route*d
	var first_cross:=cross and not mixed
	var first_end:=.40 if lead else (.99 if first_cross else .69)
	var stride:=.68 if lead else (1.30 if first_cross else .67)
	if pad and lead:
		stride=.52
		first_end=.32
	var target:=route*stride+lane*s*(.145 if cross else .155)+Vector3.UP*FLOOR
	var lift:=.115 if lead else (.175 if first_cross else .105)
	if mixed and d>first_end:
		# Start the passing stride from the actual chasse plant.
		first=target
		start=.66 if lead else .90
		first_end=1.19 if lead else 1.80
		target=route*(1.48 if lead else 2.12)+lane*s*.145+Vector3.UP*FLOOR
		lift=.135 if lead else .175
	if d>first_end:
		var cycle:=floorf((d-first_end)/period)
		first=target+route*cycle*period
		target=first+route*period
		first_end+=(cycle+1.)*period
		start=first_end-(.97 if cross else .84)
	var f:=smoothstep(start,first_end,d)
	var foot:=first.lerp(target,f)-route*d
	var arc:=sin(PI*f)
	foot.y+=lift*arc
	if entry==BACK_TURN and s==1 and first_end<=1.:
		foot.z-=.18*arc
	if pad and lead and first_end<=.32:
		foot.y-=.052*arc
	return foot

func update(a,dt:float,point:Vector3,mark:Vector3,eta:float,speed:float,auto_move:bool):
	if not active: return
	age+=dt
	var here:=flat(a.position)
	var delta:=flat(a.global_basis.inverse()*(here-last))
	last=here
	distance+=delta.length()*clampf((age-split_time)/dt,0.,1.)
	var p:=clampf(age/split_time,0.,1.)
	var opening:=smoothstep(.06,.94,p)
	orientation=opening*(1.-smoothstep(.10,.69,distance))*(1.-smoothstep(.24,.48,age))*smoothstep(.08,.23,eta)
	var traveling:=smoothstep(0.,.37,distance)
	load=smoothstep(.48,1.,p)*(1.-traveling)*(1.-smoothstep(.25,.42,age))
	bounce=.036*sin(PI*p)-.075*load
	amount=smoothstep(0.,.26,p)
	var remaining:=flat(a.to_local(mark))
	if delta.length_squared()>.000001:
		var angle:=lerp_angle(yaw(route),yaw(delta),minf(1.,dt*18.))
		route=Vector3.FORWARD.rotated(Vector3.UP,angle)
	if not auto_move:
		remaining=route*maxf(0.,eta*speed)
	moving=move_toward(moving,1. if auto_move or delta.length_squared()>.000001 else 0.,dt*9.)
	# A short feed may be intercepted before the nominal stance mark.
	remaining=remaining.limit_length(maxf(0.,eta*speed))
	var gap:=remaining.length()
	var reserve:=DIRECT_RANGE if pattern==DIRECT else clampf(length*.54,.79,1.08)
	var front:=net and point.y<2.0
	if rear:
		# Keep a round-the-head forehand distinct from a backhand pivot.
		var toward:float=-.93 if a.hand>0 else 1.35
		var engage:=smoothstep(.01,.70,distance)*smoothstep(.39,.72,eta)
		turn=move_toward(turn,toward*engage,dt*7.)
	if not closing:
		for i in 2:
			var s:=2*i-1
			var sample:=split_foot(s).lerp(moving_foot(s,distance),moving)
			shoes[i]=initial[i].lerp(sample,opening)
			shoes[i].y+=.056*sin(PI*p)
			var facing:=clampf(yaw(direction),-1.24,1.24)
			if entry==MALAY: facing=-.64
			var toe:=facing*(.36 if s==push else .80)-.22*s
			angles[i]=lerp_angle(start_angle[i],toe,opening)
			if rear:
				var bearing:=(-1.46 if s>0 else -.82) if a.hand>0 else (1.15 if s>0 else 1.60)
				angles[i]=lerp_angle(angles[i],bearing,smoothstep(.0,.72,absf(turn)))
		if front and p>=.99 and (gap<=reserve or eta<.245):
			closing=true
			anchors.assign(shoes)
			base_angle.assign(angles)
			end_offset=remaining if auto_move else Vector3.ZERO
			reach=flat(a.to_local(point))-end_offset
			reach.z=minf(reach.z,-.12)
			reach=reach.normalized()
			duration=minf(maxf(.20,gap/speed),maxf(.12,eta-.018))
			if not auto_move: duration=clampf(eta-.018,.115,.24)
		elif not front:
			# Let the existing forehand load or backhand pivot finish the
			# approach, including the exact takeoff stance of a jump smash.
			var arrive:=1.-smoothstep(.015,.78,gap)
			if not auto_move: arrive=1.-smoothstep(.18,.43,eta)
			finish=maxf(finish,minf(arrive,smoothstep(split_time,split_time+.16,age)))
			var side_on:=smoothstep(0.,.71,absf(turn))
			for i in 2:
				var sign_x:=1 if i==1 else -1
				var z:=.189 if a.hand>0 else -.19
				var plant:=Vector3(.202*sign_x,FLOOR,z*sign_x)
				shoes[i]=shoes[i].lerp(plant,finish*side_on)
			amount*=1.-finish*(1.-side_on)
		return
	elapsed_close+=dt
	end_offset=(end_offset-delta).limit_length(1.12)
	var t:=clampf(elapsed_close/duration,0.,1.)
	heel_roll=smoothstep(.60,.83,t)*(1.-smoothstep(.83,.985,t))
	finish=smoothstep(0.,1.,t)
	lunge=smoothstep(.08,1.,t)
	# Set the support foot first. The right leg passes on the outside
	# even on the backhand side; the heel lands before the sole settles.
	for i in 2:
		anchors[i]-=delta
		var right:=i==1
		var f:=smoothstep(.12,.94,t) if right else smoothstep(0.,.52,t)
		var step:=reach*(.555 if right else -.53)+across(reach)*(.063 if right else -.079)
		var goal:=end_offset+step+Vector3.UP*FLOOR
		var arc:=sin(f*PI)
		shoes[i]=anchors[i].lerp(goal,f)
		shoes[i].y+=arc*(.162 if right else .081)
		if right: shoes[i]+=across(reach)*.148*arc
		angles[i]=lerp_angle(base_angle[i],yaw(reach)+(.0 if right else 1.08),f)

func release(dt:float):
	if not active: return
	recovery=minf(1.,recovery+dt*5.4)
	amount=minf(amount,1.-smoothstep(.0,1.,recovery))
	if amount<=0.: active=false
