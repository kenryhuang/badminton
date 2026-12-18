extends RefCounted
const Court=preload("res://court.gd")
## SI units. The same midpoint scheme drives actual play, interception and tests.
const DT := 1.0/240
# Quadratic drag (1/m). Without gravity speed falls as v0 * exp(-K * distance).
const K := 0.22
const GRAV := Vector3(0,-9.81,0)
const NAMES := ["高远球","吊球","平抽","杀球","挑球","搓球","勾球","扑球","抽挡","高发球","短发球"]
enum { CLEAR, DROP, DRIVE, SMASH, LIFT, NET, CROSS, KILL, BLOCK, SERVE, SHORT }
# Speeds at 0%, 10%, 50%, 100% charge (km/h), then steering limit (degrees).
# Keep touch shots slow enough to play just over the net.
const MAX_KMH:=350.
const DATA := [
	[90.,100.,158.4,240.,16.],     # clear
	[50.4,60.48,100.8,129.6,23.],  # drop
	[80.,100.,180.,270.,18.],      # drive
	[80.,100.,300.,MAX_KMH,18.],   # smash
	[54.,64.8,108.,175.,21.],      # lift
	[16.56,18.288,25.2,36.,36.],   # net
	[19.8,22.32,32.4,46.8,57.],    # cross
	[72.,100.,200.,300.,35.],      # kill
	[28.8,33.84,54.,93.6,26.],     # block
	[90.,100.,144.,210.,21.],      # high serve
	[32.4,35.64,48.6,64.8,32.]     # short serve
]
var p := Vector3.ZERO
var v := Vector3.ZERO
var elapsed := 0.0
var net_height := -1.0
var hit_net := false
var landed := false
var peak := 0.0

func _init(origin:Vector3, velocity:Vector3):
	p=origin
	v=velocity
	peak=p.y

static func tape(x:float)->float:
	return Court.height(x)

func step()->void:
	if landed or hit_net: return
	var start:=p
	var mid:=v+(GRAV-K*v.length()*v)*(.5*DT)
	p+=mid*DT
	v+=(GRAV-K*mid.length()*mid)*DT
	elapsed+=DT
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

static func launch_speed(kind:int,power:float)->float:
	var row:Array=DATA[kind]
	var t:=clampf(power,0.,1.)
	if t<=.1: return lerpf(row[0],row[1],t/.1)/3.6
	if t<=.5: return lerpf(row[1],row[2],(t-.1)/.4)/3.6
	return lerpf(row[2],row[3],(t-.5)/.5)/3.6

# Signed world-space bearing, measured from the forward direction of each side.
static func bearing(origin:Vector3,kind:int,steer:float)->float:
	var center:=0.
	var across:=-1. if origin.x>=0 else 1.
	if kind==CROSS: center=across*39.
	if kind==SERVE: center=across*14.
	if kind==SHORT: center=across*24.
	return lerpf(center,signf(steer)*float(DATA[kind][4]),minf(absf(steer),1.))

# W flattens a high arc or eases a downward stroke. S does the opposite.
# A higher contact opens a steeper attack cone. Neither power nor the
# eventual landing point is available here. No automatic net correction.
static func elevation(origin:Vector3,kind:int,steer:float,jump:=false)->float:
	var d:=clampf(steer,-1.,1.)
	var z:=maxf(.15,absf(origin.z))
	var attack:=rad_to_deg(atan2(maxf(.08,origin.y-1.54),z))
	var scoop:=rad_to_deg(atan2(1.63-origin.y,z))
	match kind:
		# Higher arcs keep clears, lifts and long serves inside the baseline.
		CLEAR: return 48.-d*(28. if d>0 else 13.)
		LIFT: return clampf(maxf(59.,scoop+7.)-d*12.,28.,83.)
		SERVE: return 51.-d*14.
		SHORT: return 19.+d*6.
		DRIVE: return d*(7. if d>0 else 6.)
		DROP:
			# A rear-court slice needs a shallower launch than a midcourt one.
			var cut:=clampf(.74-.24*(z-3.5),.14,.8)
			var base:=maxf(.65,attack*cut-maxf(0.,2.5-origin.y)*5.)
			return -base+d*minf(base*.8+.1,3.5)
		SMASH:
			# From the back line a standing stroke has less downward range.
			var rear:=smoothstep(4.65,5.95,z)
			var base:=.84 if jump else .81-.16*rear
			var deep:=.47 if jump else .63-.10*rear
			var steep:=.89 if jump else .84-.16*rear
			return -attack*lerpf(base,deep if d>0 else steep,absf(d))
		KILL: return -attack*clampf(.73-d*(.32 if jump else .21),.28,.94)
		BLOCK: return clampf(scoop+3.+d*7.,-8.,78.)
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
	if kind==CLEAR:
		var upright:=angle+11.*lateral-2.*forward
		# As the body leans back it gets harder to drive a low, deep clear.
		return lerpf(upright,62.+.60*(angle-48.),rear_reach(offset.y))
	var open_face:=maxf(smoothstep(0.,1.25,offset.y),lateral)
	match kind:
		DROP,KILL: return angle*(1.-.55*open_face+.10*forward)
		LIFT: return minf(84.,angle+11.*open_face)
		DRIVE: return angle+1.5*open_face
		_: return minf(84.,angle+8.*open_face)

static func direction(origin:Vector3,kind:int,side:int,steer:float,depth:float,jump:=false,offset:=Vector2.ZERO)->Vector3:
	var yaw:=deg_to_rad(bearing(origin,kind,steer))
	var angle:=contact_pitch(elevation(origin,kind,depth,jump),kind,offset)
	var pitch:=deg_to_rad(angle)
	# Project the down-court slope onto the longer diagonal to the net.
	if kind in [SMASH,KILL]: pitch=atan(tan(pitch)*cos(yaw))
	return Vector3(sin(yaw)*cos(pitch),sin(pitch),-side*cos(yaw)*cos(pitch))

static func shot(origin:Vector3,kind:int,side:int,steer:float,depth:float,power:=.5,jump:=false,offset:=Vector2.ZERO):
	return new(origin,direction(origin,kind,side,steer,depth,jump,offset)*launch_speed(kind,power))

static func choose(slot:int,contact:Vector3,velocity:Vector3)->int:
	var front:=absf(contact.z)<2.18
	var high:=contact.y>=1.95 and velocity.y<4
	var fast:=velocity.length()>15.0
	var wide:=absf(velocity.x)>absf(velocity.z)*.36
	match slot:
		1: return LIFT if front else CLEAR
		2: return NET if front else (DROP if high else BLOCK)
		3: return BLOCK if front else DRIVE
		4: return (KILL if front else SMASH) if high else (BLOCK if front else DRIVE)
		5: return CROSS if front else (DROP if high else BLOCK)
	if high and front: return KILL
	if fast or (wide and contact.y<1.35): return BLOCK if front else DRIVE
	if front: return NET if contact.y>1.1 else LIFT
	return CLEAR if contact.y>1.45 else DRIVE
