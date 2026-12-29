extends RefCounted
const Court=preload("res://court.gd")
## SI units. The same midpoint scheme drives actual play, interception and tests.
const DT := 1.0/240
# Quadratic drag (1/m). Without gravity speed falls as v0 * exp(-K * distance).
const K := 0.245
const GRAV := Vector3(0,-9.81,0)
const NAMES := ["高远球","吊球","平抽","杀球","挑球","搓球","勾球","扑球","抽挡","劈吊","平高球","推球","挑高远","高发球","短发球"]
enum { CLEAR, DROP, DRIVE, SMASH, LIFT, NET, CROSS, KILL, BLOCK, SLICE, FLAT_CLEAR, PUSH, HIGH_LIFT, SERVE, SHORT }
const HIGH_CLEAR_SLOT:=6
const PUSH_LIMIT:=3.65
const OVERHEAD_HEIGHT:=1.80
# Speeds at 0%, 10%, 50%, 100% charge (km/h), then steering limit (degrees).
# Keep touch shots slow enough to play just over the net.
const MAX_KMH:=350.
const DRIVE_CONTACT:=.12
const DRIVE_CLEARANCE:=.08
const BLOCK_CLEARANCE:=.15
const DATA := [
	[90.,100.,196.,305.,16.],     # clear
	[54.,65.,94.,124.,23.],  # drop
	[80.,100.,185.,265.,18.],      # drive
	[80.,100.,300.,MAX_KMH,18.],   # smash
	[52.,64.,108.,175.,28.],      # lift
	[15.,18.,26.4,37.,36.],   # net
	[17.,20.,29.,48.,57.],    # cross
	[72.,100.,190.,290.,35.],      # kill
	[28.,33.,50.,92.,26.],     # block
	[62.,69.,96.,150.,24.],     # slice at a 4.5 m contact depth
	[90.,100.,176.,260.,16.],     # attacking clear
	[65.,82.,119.,175.,24.],      # compact push
	[90.,100.,196.,305.,16.],     # underhand high clear
	[90.,100.,164.,230.,21.],      # high serve
	[33.,38.,52.,68.,32.]     # short serve
]
var p := Vector3.ZERO
var v := Vector3.ZERO
var elapsed := 0.0
var net_height := -1.0
var hit_net := false
var landed := false
var peak := 0.0

# A gameplay approximation of the extra downward bend from a cut.
# Apply it continuously, including before the tape and in predictions.
var cut:=0.
var slice_lane:=0.

func _init(origin:Vector3, velocity:Vector3, slice_force:=0.):
	cut=clampf(slice_force,0.,1.)
	# Signed distance along the lane, also for cross-court slices.
	if cut>0. and absf(velocity.z)>.001:
		slice_lane=Vector2(velocity.x,velocity.z).length()/velocity.z
	p=origin
	v=velocity
	peak=p.y

static func tape(x:float)->float:
	return Court.height(x)

# Spread the cut over the approach and descent. Quadratic resistance
# eases off as the shuttle slows, leaving forward carry through landing.
func slice_drag(z:float,velocity:Vector3)->Vector3:
	var gain:=smoothstep(-2.8,.6,z*slice_lane)
	var horizontal:=Vector3(velocity.x,0.,velocity.z)
	return horizontal*(.71*cut*gain*horizontal.length())

func step(dt:=DT)->void:
	if landed or hit_net: return
	var start:=p
	var acceleration:=GRAV*(1.+cut)
	var first:=acceleration-K*v.length()*v
	if cut>0.: first-=slice_drag(p.z,v)
	var mid:=v+first*(.5*dt)
	var change:=acceleration-K*mid.length()*mid
	if cut>0.: change-=slice_drag(p.z+mid.z*.5*dt,mid)
	p+=mid*dt
	v+=change*dt
	elapsed+=dt
	peak=maxf(peak,p.y)
	if start.z*p.z<=0 and start.z!=p.z and net_height<0:
		var cross:=start.lerp(p,start.z/(start.z-p.z))
		net_height=cross.y
		if absf(cross.x)<=Court.DOUBLES and cross.y<tape(cross.x)+.014:
			p=cross
			hit_net=true
			return
	if p.y<=.02:
		p=start.lerp(p,clampf((start.y-.02)/(start.y-p.y),0,1))
		landed=true

static func launch_speed(kind:int,power:float,contact_z:=4.5)->float:
	var row:Array=DATA[kind]
	var t:=clampf(power,0.,1.)
	var kmh:float
	if t<=.1: kmh=lerpf(row[0],row[1],t/.1)
	elif t<=.5:
		# A short overhead swing must still reach the rear court.
		var f:=(t-.1)/.4
		if kind in [CLEAR,HIGH_LIFT]: f+=.58*f*(1.-f)
		kmh=lerpf(row[1],row[2],f)
	else: kmh=lerpf(row[2],row[3],(t-.5)/.5)
	# Compensate for drag on the way to the tape. Midcourt requires a
	# shorter cut than the back line at the same requested pressure.
	if kind==SLICE: kmh*=exp(K*(clampf(absf(contact_z),2.18,7.)-4.5))
	return kmh/3.6

# Estimate the minimum launch speed to reach the tape. The drag-free
# solution is sqrt(g * (rise + range)). Account for drag along the chord
# and the longer default diagonal of a cross-court net shot.
static func touch_speed(origin:Vector3,kind:int,power:float,speed:float)->float:
	var yaw:=deg_to_rad(bearing(origin,kind,0.))
	var distance:=absf(origin.z)/cos(yaw)
	var rise:=tape(origin.x+distance*sin(yaw))+.10-origin.y
	var span:=maxf(.15,Vector2(distance,rise).length())
	var needed:=sqrt(2.*drop_factor(span)*(span+rise))/span
	var full:=launch_speed(kind,1.)
	# A tight touch needs very little key time at tape height. From
	# below the tape, reserve more of the first 130 ms for lifting.
	var low:=smoothstep(.15,1.40,rise)
	var near:=1.-smoothstep(.55,1.65,distance)
	var tap:=minf(full*.90,needed*lerpf(1.09,.95+.11*near,low))
	var light:=minf(full*.98,needed*1.26)
	var hold:=lerpf(.10,.215,low)
	var q:=clampf(power,0.,1.)
	# After lifting the low contact, hand back to the original power
	# curve as soon as it supplies enough speed on its own.
	var slope:=(full-light)/(1.-hold)
	slope=lerpf(minf(.9,slope),slope,smoothstep(.55,1.10,rise))
	var curve:=lerpf(tap,light,q/hold) if q<hold else light+slope*(q-hold)
	return maxf(speed,curve)

static func contact_speed(origin:Vector3,kind:int,power:float)->float:
	if origin==Vector3.ZERO: return launch_speed(kind,power)
	var speed:=launch_speed(kind,power,origin.z)
	return touch_speed(origin,kind,power,speed) if kind in [NET,CROSS] else speed

# A brief finger squeeze can play deep from the front. The steep lift
# needs more speed per metre than a flatter push through the same lane.
# These are neutral-face speeds in km/h at 60 ms (10% of the meter).
static func quick_j_speed(origin:Vector3,kind:int,power:float,base:float)->float:
	var z:=absf(origin.z)
	var weight:=1.-smoothstep(3.15,PUSH_LIMIT,z) if kind==FLAT_CLEAR else 1.
	if weight<=0.: return base
	var height:=origin.y-1.15
	var lift:=kind==LIFT
	var tap:float
	if kind==PUSH:
		tap=124.*exp(K*(z-3.1)-.07*height)
	elif lift:
		var steep:=maxf(0.,elevation(origin,LIFT,0.)-53.)
		tap=96.*exp(.36*(z-1.)-.045*height+.065*steep)
	else:
		tap=106.*exp(.245*(z-3.1)-.069*height)
	var full:=launch_speed(kind,1.)
	tap=minf(tap/3.6,.92*full)
	# Keep fine control from 60 to 180 ms, then blend up to the
	# existing maximum. Hand, player rating and fatigue still apply.
	var firm:=minf(tap*(1.18 if lift else 1.105),lerpf(tap,full,.52))
	var q:=clampf(power,0.,1.)
	var speed:float
	if q<=.1: speed=tap*lerpf(.8,1.,q/.1)
	elif q<=.3: speed=lerpf(tap,firm,(q-.1)/.2)
	else: speed=lerpf(firm,full,(q-.3)/.7)
	return lerpf(base,speed,weight)

# Minimum usable touch along the actual lane, including the lift from a
# low pickup. Apply after backhand and fatigue losses, not before them.
static func short_return_speed(origin:Vector3,kind:int,steer:float,power:float,speed:float)->float:
	var yaw:=deg_to_rad(bearing(origin,kind,steer))
	var distance:=absf(origin.z)/cos(yaw)
	var rise:=tape(origin.x+distance*sin(yaw))+(.12 if kind==NET else BLOCK_CLEARANCE)-origin.y
	var span:=maxf(.15,Vector2(distance,rise).length())
	var minimum:=sqrt(2.*drop_factor(span)*(span+rise))/span
	# The longer arc of a deep block loses more speed than the straight
	# chord estimate. Keep a small positive charge slope on low contacts.
	var soft:=minimum*(1.075+.10*power+.34*smoothstep(2.5,7.,distance))
	if kind==NET:
		# Reserve a small amount of depth control even on a long press.
		speed=minf(speed,6.2+1.8*power)
	else:
		speed=minf(speed,defense_speed_limit(origin,BLOCK,power))
	return maxf(soft,speed)

# Signed world-space bearing, measured from the forward direction of each side.
static func bearing(origin:Vector3,kind:int,steer:float,jump:=false)->float:
	var center:=0.
	var across:=-1. if origin.x>=0 else 1.
	if kind==CROSS and not jump: center=across*39.
	if kind==SERVE: center=across*14.
	if kind==SHORT: center=across*24.
	return lerpf(center,signf(steer)*float(DATA[kind][4]),minf(absf(steer),1.))

static func drive_height(p:Vector3)->float:
	return tape(p.x)+DRIVE_CONTACT

# For a nearly flat shot, horizontal speed decays as v0 * exp(-K*s).
# Integrating gravity gives a drop of drop_factor(s) / v0².
static func drop_factor(distance:float,rate:=2.*K)->float:
	var drag:=rate*distance
	return -GRAV.y*(exp(drag)-1.-drag)/(rate*rate)

# For a very deep or diagonal drop a tap can be too slow to cross even
# with an open face. Limit the estimated fall to 1.65 m at the tape and
# blend back into the normal charge curve by half power.
static func rear_drop_speed(origin:Vector3,steer:float,speed:float)->float:
	var distance:=absf(origin.z)/cos(deg_to_rad(bearing(origin,DROP,steer,true)))
	var tap:=launch_speed(DROP,0.)
	var half:=launch_speed(DROP,.5)
	var minimum:=clampf(sqrt(drop_factor(distance)/1.65),tap,half)
	return speed+(minimum-tap)*clampf((half-speed)/(half-tap),0.,1.)

# A low drive must leave the strings going up. Solve for the speed
# that clears the tape and lands short of the baseline on a straight
# shot. Aiming still changes the angle and can send the shuttle out.
static func defense_speed_limit(origin:Vector3,kind:int,strength:float)->float:
	var net:=maxf(.15,absf(origin.z))
	var end:=net+Court.HALF_LENGTH-(.35 if kind==DRIVE else 1.35)
	var rise:=tape(origin.x)+(DRIVE_CLEARANCE if kind==DRIVE else BLOCK_CLEARANCE)-origin.y
	var fall:=origin.y-.02+rise*end/net
	if fall<=0.: return MAX_KMH/3.6
	var near_drop:=drop_factor(net)
	var horizontal_sq:=(drop_factor(end)-near_drop*end/net)/fall
	var slope:=(rise+near_drop/horizontal_sq)/net
	var limit:=sqrt(horizontal_sq*(1.+slope*slope))
	return limit*lerpf(.56,1.,sqrt(clampf(strength,0.,1.)))

# With a launch slope m, gravity costs drop * (1 + m²). Use the
# lower-angle root, allowing a soft block to lift more than a drive.
static func net_pitch(origin:Vector3,yaw:float,speed:float,clearance:float,cut:=0.)->float:
	var distance:=maxf(.15,absf(origin.z)/cos(yaw))
	var net_x:=origin.x+distance*sin(yaw)
	var rise:=tape(net_x)+clearance-origin.y
	var slope:=rise/distance
	for i in 3:
		# Estimate the mean slope again after accounting for gravity.
		var mean:=lerpf(rise/distance,slope,.5)
		var rate:=2.*K*sqrt(1.+mean*mean)
		var drop:=(1.+cut)*drop_factor(distance,rate)/(speed*speed)
		var disc:=distance*distance-4.*drop*(rise+drop)
		if disc<=0.:
			slope=distance/(2.*drop)
			break
		slope=2.*(rise+drop)/(distance+sqrt(disc))
	if cut>0.:
		# The extra drag now starts before the tape. Refine the launch
		# slope against the same flight model, keeping speed and yaw fixed.
		var previous:=slope
		var previous_height:=0.
		for i in 2:
			var probe=new(origin,Vector3(sin(yaw),slope,-signf(origin.z)*cos(yaw)).normalized()*speed,cut)
			while probe.net_height<0. and not probe.landed and probe.elapsed<3.: probe.step()
			if probe.net_height<0.: break
			var error:float=rise+origin.y-probe.net_height
			if absf(error)<.002: break
			var response:=distance
			if i>0: response=(probe.net_height-previous_height)/(slope-previous)
			previous=slope
			previous_height=probe.net_height
			slope+=error/maxf(.5*distance,response)
	return rad_to_deg(atan(slope))

static func defense_pitch(origin:Vector3,kind:int,yaw:float,speed:float,depth:float)->float:
	var clearance:=DRIVE_CLEARANCE if kind==DRIVE else BLOCK_CLEARANCE
	var angle:=clampf(net_pitch(origin,yaw,speed,clearance),-20.,84.)
	return clampf(angle+clampf(depth,-1.,1.)*(3. if kind==DRIVE else 7.),-30.,86.)

static func drive_pitch(origin:Vector3,yaw:float,speed:float)->float:
	var distance:=maxf(.15,absf(origin.z)/cos(yaw))
	var net_x:=origin.x+sin(yaw)*distance
	var drop:=drop_factor(distance)/(speed*speed)
	var rise:=tape(net_x)+DRIVE_CLEARANCE-origin.y
	# Correct for the horizontal component of speed on a low, soft drive.
	var slope:=(rise+drop)/distance
	return clampf(rad_to_deg(atan2(rise+drop*(1.+slope*slope),distance)),-12.,12.)

static func carries(origin:Vector3,velocity:Vector3,side:int,target:float,tape_y:float)->bool:
	var probe=new(origin,velocity)
	# Bound the distance per sample on the fast part of the trajectory.
	# Actual play and the preview always use DT.
	while not probe.landed and not probe.hit_net and -side*probe.p.z<target and probe.elapsed<5.:
		probe.step(minf(.033,.24/maxf(.1,probe.v.length())))
	return probe.net_height>=tape_y and -side*probe.p.z>=target

# A tired backhand tap near the baseline can fall short even at the
# neutral clear angle. Reserve just enough speed for the widest lane.
static func high_clear_speed(origin:Vector3,speed:float)->float:
	if absf(origin.z)<4. or speed>=35.: return speed
	var side:=1 if origin.z>0. else -1
	var yaw:=deg_to_rad(DATA[CLEAR][4])
	var pitch:=deg_to_rad(46.5)
	var axis:=Vector3(sin(yaw)*cos(pitch),sin(pitch),-side*cos(yaw)*cos(pitch))
	var tape_y:=tape(Court.DOUBLES)+.10
	if carries(origin,axis*speed,side,0.,tape_y): return speed
	var low:=speed
	var high:=35.
	for i in 8:
		var mid:=(low+high)*.5
		if carries(origin,axis*mid,side,0.,tape_y): high=mid
		else: low=mid
	return high

# Find the steepest playable launch that still carries to the requested
# depth. The bracket starts on the high side of the range maximum. A very
# tight pickup may only be able to clear the tape and fall short.
static func lob_direction(origin:Vector3,side:int,yaw:float,speed:float,target:float,min_pitch:=45.)->Vector3:
	var lane:=Vector3(sin(yaw),0.,-side*cos(yaw))
	var near:=absf(origin.z)/cos(yaw)
	var tape_y:=tape(origin.x+near*lane.x)+.08
	var low:=maxf(deg_to_rad(min_pitch),atan2(tape_y+.25-origin.y,near))
	if near>=4. and not carries(origin,(lane*cos(low)+Vector3.UP*sin(low))*speed,side,0.,tape_y):
		low=deg_to_rad(46.5)
	var high:=PI*.5
	for i in 10:
		var angle:=(low+high)*.5
		if carries(origin,(lane*cos(angle)+Vector3.UP*sin(angle))*speed,side,target,tape_y):
			low=angle
		else: high=angle
	return lane*cos(low)+Vector3.UP*sin(low)

# W flattens a high arc or eases a downward stroke. S does the opposite.
static func elevation(origin:Vector3,kind:int,steer:float,jump:=false,yaw:=0.,speed:=0.)->float:
	var d:=clampf(steer,-1.,1.)
	var z:=maxf(.15,absf(origin.z))
	var attack:=rad_to_deg(atan2(maxf(.08,origin.y-1.54),z))
	var scoop:=rad_to_deg(atan2(1.63-origin.y,z))
	match kind:
		# Higher arcs keep clears, lifts and long serves inside the baseline.
		CLEAR,HIGH_LIFT: return 46.5-d*(26.5 if d>0 else 15.)
		FLAT_CLEAR: return 31.-d*(12. if d>0 else 16.)
		LIFT: return clampf(maxf(53.,scoop+7.)-d*(24. if d>0. else 14.),28.,83.)
		SERVE: return 48.-d*14.
		SHORT: return 19.5+d*6.
		DRIVE: return drive_pitch(origin,yaw,speed if speed>0. else launch_speed(DRIVE,.5))+d*3.
		DROP:
			# A rear-court slice needs a shallower launch than a midcourt one.
			var cut:=clampf(.74-.24*(z-3.5),.14,.8)
			var base:=maxf(.65,attack*cut-maxf(0.,2.5-origin.y)*5.)
			return -base+d*minf(base*.8+.1,3.5)
		SMASH:
			# From the back line a standing stroke has less downward range.
			var rear:=smoothstep(4.65,5.95,z)
			var base:=.83-.19*rear if jump else .78-.20*rear
			var deep:=.47 if jump else .54-.10*rear
			var steep:=.89 if jump else .81-.19*rear
			return -attack*lerpf(base,deep if d>0 else steep,absf(d))
		KILL: return -attack*clampf(.77-d*(.32 if jump else .21),.28,.94)
		BLOCK: return clampf(scoop+4.+d*7.,-8.,78.)
		NET,CROSS: return clampf(scoop+(9. if kind==NET else 7.)+z*4.+d*8.,-12.,80.)
	return 0.

# Horizontal component of a tilted overhead reach. Use a nominal metre
# from shoulder to strings. Depth is positive toward the player's baseline.
static func rear_reach(depth:float)->float:
	var back:=maxf(0.,depth)
	return back/sqrt(1.+back*back)

# Horizontal contact relative to the player's moving centre, in metres.
# Positive depth is behind the body. A wide reach limits downward rotation,
# while an overhead contact out in front allows a steeper swing.
static func contact_pitch(angle:float,kind:int,offset:Vector2)->float:
	if kind>=SERVE: return angle
	var lateral:=.35*smoothstep(.7,1.4,absf(offset.x))
	var forward:=smoothstep(.6,1.3,-offset.y)
	# Side reach and backward tilt both constrain the overhead stroke.
	# Rotate the whole range of aim so even the steepest smash flattens.
	if kind==SMASH:
		var tilt:=rear_reach(offset.y)
		# Preserve wrist control near the shoulder. More of the backward
		# tilt carries through to the racket face at full extension.
		var loss:=.85*tilt*lerpf(.4,1.,tilt)
		return angle*(1.-.55*lateral+.10*forward)*(1.-loss)
	if kind in [CLEAR,FLAT_CLEAR]:
		var upright:=angle+11.*lateral-2.*forward
		# As the body leans back it gets harder to drive a low, deep clear.
		if kind==FLAT_CLEAR:
			return lerpf(upright,46.+.60*(angle-31.),rear_reach(offset.y))
		return lerpf(upright,62.+.60*(angle-46.5),rear_reach(offset.y))
	var open_face:=maxf(smoothstep(0.,1.25,offset.y),lateral)
	match kind:
		DROP,KILL: return angle*(1.-.55*open_face+.10*forward)
		LIFT: return minf(84.,angle+11.*open_face)
		DRIVE: return angle+.4*open_face
		_: return minf(84.,angle+8.*open_face)

# Beyond a controlled cut the face closes faster than the extra
# launch speed can compensate. A high, early contact has more margin.
static func slice_clearance(origin:Vector3,cut:float,controlled:float)->float:
	var full:=-.075-.035*smoothstep(4.5,6.5,absf(origin.z))+.04*smoothstep(2.25,3.,origin.y)
	return lerpf(controlled,full,smoothstep(.60,1.,cut))

static func direction(origin:Vector3,kind:int,side:int,steer:float,depth:float,jump:=false,offset:=Vector2.ZERO,speed:=0.,one_step:=false,charge:=.5,rear_jump:=false,player_j:=false)->Vector3:
	var yaw:=deg_to_rad(bearing(origin,kind,steer,jump))
	var angle:float
	if kind==HIGH_LIFT or (kind==CLEAR and player_j and absf(origin.z)<PUSH_LIMIT):
		var target:=5.85+(charge-.5)*1.8+1.35*depth
		var minimum:=46.5+4.*rear_reach(offset.y)-4.*depth
		return lob_direction(origin,side,yaw,speed if speed>0. else launch_speed(kind,charge),target,minimum)
	if kind==LIFT and player_j and origin.y<=tape(origin.x)-.30:
		var target:=4.55+10.*minf(.1,charge)+1.5*maxf(0.,charge-.1)+1.6*depth
		return lob_direction(origin,side,yaw,speed if speed>0. else launch_speed(kind,charge),target)
	if kind==PUSH:
		# Clear the tape on a shallow, rising line with a short swing.
		if speed<=0.: speed=launch_speed(kind,charge)
		angle=net_pitch(origin,yaw,speed,.20+.10*clampf(depth,-1.,1.))
	elif kind==SLICE:
		var cut:=clampf(charge,0.,1.)
		if speed<=0.: speed=launch_speed(SLICE,cut,origin.z)
		# Aim relative to the actual crossing point. A late or wide
		# contact opens the face slightly, making the shot less tight.
		var open:=maxf(rear_reach(offset.y),.4*smoothstep(.7,1.4,absf(offset.x)))
		var gap:=slice_clearance(origin,cut,lerpf(.185,.09,cut)+.14*open)+.115*clampf(depth,-1.,1.)
		angle=net_pitch(origin,yaw,speed,gap,cut)
	elif one_step and kind in [DRIVE,BLOCK] and speed>0.:
		angle=defense_pitch(origin,kind,yaw,speed,depth)
	else:
		angle=contact_pitch(elevation(origin,kind,depth,jump,yaw,speed),kind,offset)
		if kind==CLEAR and player_j and speed>0.:
			angle=maxf(40.,angle)
			var pitch_rad:=deg_to_rad(angle)
			var axis:=Vector3(sin(yaw)*cos(pitch_rad),sin(pitch_rad),-side*cos(yaw)*cos(pitch_rad))
			if not carries(origin,axis*speed,side,0.,tape(origin.x+absf(origin.z)*tan(yaw))+.08):
				angle=46.5
		if kind==LIFT and speed>0.:
			var near:=absf(origin.z)/cos(yaw)
			var rise:=tape(origin.x+sin(yaw)*near)+.08-origin.y
			if near*tan(deg_to_rad(angle))<rise+.20 or angle>75.:
				return lob_direction(origin,side,yaw,speed,4.5+depth)
		if kind in [NET,CROSS] and speed>0.:
			# Evaluate the actual lane and speed after hand and fatigue
			# modifiers. A faster touch should go deeper, not balloon up.
			var q:=clampf(charge,0.,1.)
			var gap:=.10+.06*q+.12*clampf(depth,-1.,1.)
			var lower:=net_pitch(origin,yaw,speed,gap)
			var upper:=net_pitch(origin,yaw,speed,gap+.02+.09*q)
			angle=clampf(angle,lower,maxf(lower,upper))
	var pitch:=deg_to_rad(angle)
	# Project the down-court slope onto the longer diagonal to the net.
	if kind in [SMASH,KILL]: pitch=atan(tan(pitch)*cos(yaw))
	# A tapped rear attack can lose most of its speed before reaching the
	# net. Open the face only as far as needed at the actual launch speed.
	if kind==DROP and speed>0. and absf(origin.z)>4.5:
		# Open the face from midcourt to the rear. Keep uncharged taps fallible.
		var safe:=deg_to_rad(net_pitch(origin,yaw,speed,.14+.12*clampf(depth,-1.,1.)))
		pitch=lerpf(pitch,maxf(pitch,safe),smoothstep(4.5,4.8,absf(origin.z))*smoothstep(0.,.10,charge))
	if rear_jump and jump and speed>0. and kind in [SMASH,DROP]:
		var margin:=(.095 if kind==SMASH else .145)+.065*clampf(depth,-1.,1.)
		pitch=maxf(pitch,deg_to_rad(net_pitch(origin,yaw,speed,margin)))
	return Vector3(sin(yaw)*cos(pitch),sin(pitch),-side*cos(yaw)*cos(pitch))

static func shot(origin:Vector3,kind:int,side:int,steer:float,depth:float,power:=.5,jump:=false,offset:=Vector2.ZERO):
	var speed:=contact_speed(origin,kind,power)
	var axis:=direction(origin,kind,side,steer,depth,jump,offset,speed,false,power)
	return new(origin,axis*speed,clampf(power,0.,1.) if kind==SLICE else 0.)

static func choose(slot:int,contact:Vector3,velocity:Vector3)->int:
	var front:=absf(contact.z)<2.18
	var high:=contact.y>=1.95 and velocity.y<4
	var fast:=velocity.length()>15.0
	var wide:=absf(velocity.x)>absf(velocity.z)*.36
	match slot:
		1:
			var z:=absf(contact.z)
			if z<Court.SHORT_SERVICE: return LIFT
			if z<PUSH_LIMIT and contact.y<1.95:
				return PUSH if contact.y>=tape(contact.x)-.15 else LIFT
			return FLAT_CLEAR
		HIGH_CLEAR_SLOT: return CLEAR if contact.y>OVERHEAD_HEIGHT else HIGH_LIFT
		2: return NET if front else (DROP if high else BLOCK)
		3: return BLOCK if front else DRIVE
		4: return (KILL if front else SMASH) if high else (BLOCK if front else DRIVE)
		5: return CROSS if front else (SLICE if high else BLOCK)
	if high and front: return KILL
	if fast or (wide and contact.y<1.35): return BLOCK if front else DRIVE
	if front: return NET if contact.y>1.1 else LIFT
	return CLEAR if contact.y>1.45 else DRIVE
