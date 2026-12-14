extends RefCounted
## SI units. The same midpoint scheme drives actual play, interception and tests.
const DT := 1.0/240
const K := 0.219
const GRAV := Vector3(0,-9.81,0)
const NAMES := ["高远球","吊球","平抽","杀球","挑球","搓球","勾球","扑球","抽挡","高发球","短发球"]
enum { CLEAR, DROP, DRIVE, SMASH, LIFT, NET, CROSS, KILL, BLOCK, SERVE, SHORT }
# Target depth (m), minimum net margin, preferred elevation (degrees, for lobs), speed ceiling.
const DATA := [
	[6.12, .50, 39.0, 86.0], [1.23, .15, 0.0, 30.0],
	[5.25, .23, 0.0, 52.0], [4.20, .075, 0.0, 110.0],
	[5.86, .38, 48.0, 78.0], [.72, .095, 0.0, 11.0],
	[1.02, .12, 0.0, 15.0], [2.3, .09, 0.0, 65.0],
	[3.6, .29, 0.0, 35.0], [6.02, .8, 49.0, 83.0], [2.29, .095, 0.0, 18.0]
]
# Each row specifies short/full depth offsets (m) and speed multipliers.
# Gentle net shots have a narrower range than attacking shots. Half = stock.
const POWER := [
	[-1.68,.44,.98,1.01], [-.60,.92,.99,1.015],
	[-1.62,.82,.97,1.05], [-.72,.85,.89,1.17],
	[-1.57,.57,.98,1.02], [0,.67,.987,1.025],
	[0,.84,.986,1.03], [-.51,.62,.83,1.11],
	[-1.37,1.33,.98,1.04], [-1.37,.49,1.0,1.0], [-.24,.92,1.0,1.0]
]
var p := Vector3.ZERO
var v := Vector3.ZERO
var elapsed := 0.0
var net_height := -1.0
var hit_net := false
var landed := false
var drag:float
var peak := 0.0

func _init(origin:Vector3, velocity:Vector3,resistance:=K):
	drag=resistance
	p=origin
	v=velocity
	peak=p.y

static func tape(x:float)->float:
	return 1.524 + .026*pow(minf(absf(x)/3.05,1.0),2)

func step()->void:
	if landed or hit_net: return
	var start:=p
	var mid:=v+(GRAV-drag*v.length()*v)*(.5*DT)
	p+=mid*DT
	v+=(GRAV-drag*mid.length()*mid)*DT
	elapsed+=DT
	peak=maxf(peak,p.y)
	if start.z*p.z<=0 and start.z!=p.z and net_height<0:
		var cross:=start.lerp(p,start.z/(start.z-p.z))
		net_height=cross.y
		if absf(cross.x)<=3.09 and cross.y<tape(cross.x)+.014:
			p=cross
			hit_net=true
			return
	if p.y<=.02:
		p=start.lerp(p,clampf((start.y-.02)/(start.y-p.y),0,1))
		landed=true

# Solve in the vertical plane. With distance x as independent variable,
# slope s=vy/vx, q=1/vx, ds/dx=-g*q², dq/dx=k*q*sqrt(1+s²).
# This makes finding the launch vector independent of frame time.
static func height(h:float,dist:float,s:float,q:float,k:float)->float:
	var n:=maxi(6,ceili(dist*5.0))
	var dx:=dist/n
	for i in n:
		var sq:=s-4.905*dx*q*q
		var qq:=q+k*.5*dx*q*sqrt(1.0+s*s)
		h+=dx*sq
		s-=9.81*dx*qq*qq
		q+=k*dx*qq*sqrt(1.0+sq*sq)
		if h<-.1 or q>10: return -1
	return h

# W moves away from the net, S moves toward it. These are landing
# distances in metres, not offsets to a launch angle.
const DEPTH_LIMITS=[
	[3.55,6.54],[.62,3.25],[2.55,6.38],[3.48,6.15],
	[3.28,6.5],[.46,2.05],[.5,2.46],[1.48,4.55],
	[1.33,5.86],[3.25,6.52],[2.03,3.92]
]

static func player_depth(origin:Vector3,kind:int,steer:float,power:float,jump:bool)->float:
	var bias:=2*power-1
	var base:float=DATA[kind][0]+absf(bias)*float(POWER[kind][0 if bias<0 else 1])
	var near:float=DEPTH_LIMITS[kind][0]
	var far:float=DEPTH_LIMITS[kind][1]
	if kind==SMASH:
		# A rear-court attack needs extra length to clear the tape.
		var rear:=clampf(absf(origin.z)-2.2,0,4.5)
		near=1.38+.255*rear if jump else 3.20+.205*rear
		base=(2.86 if jump else 4.33)+.16*rear+.56*bias
	elif kind==KILL and jump:
		near=.76
		base=1.76+.38*bias
	elif jump:
		near=maxf(.45,near-.7)
		far=minf(6.56,far+.35)
	# Keep a small power contribution even at either end of the travel.
	near=maxf(.45,near+minf(.18,(far-near)*.09)*bias)
	far=minf(6.58,far+minf(.17,(far-near)*.07)*bias)
	# Leave travel in both directions even at full charge.
	var centre:=clampf(base,near+.17*(far-near),far-.14*(far-near))
	return lerpf(centre,far if steer>0 else near,absf(steer))

static func shot(origin:Vector3,kind:int,side:int,lateral:float,depth_adjust:float,quality:float,power:=.5,goal:float=-1.0):
	var k:=K
	var velocity:=solve_velocity(origin,kind,side,lateral,depth_adjust,quality,power,goal,k)
	if kind==SMASH:
		# A faster launch with stronger quadratic drag preserves the target.
		# Taper the additional drag on long diagonals near the speed ceiling.
		var depth:=goal if goal>0 else float(DATA[kind][0])+depth_adjust
		var distance:=Vector2(lateral-origin.x,absf(origin.z)+depth).length()
		var limit:=float(DATA[kind][3])*lerpf(.74,1.,quality)*lerpf(.81,1.14,power)
		var reserve:=log(maxf(1.,limit/velocity.length()))/(.8*distance)
		var overhead:=smoothstep(2.55,2.94,origin.y)
		k+=minf(.076+.066*power+.075*overhead,reserve)
		if k>K:
			velocity=solve_velocity(origin,kind,side,lateral,depth_adjust,quality,power,goal,k)
	return new(origin,velocity,k)

static func solve_velocity(origin:Vector3,kind:int,side:int,lateral:float,depth_adjust:float,quality:float,power:float,goal:float,k:float)->Vector3:
	var row:Array=DATA[kind]
	var profile:Array=POWER[kind]
	var bias:=clampf(2.0*power-1.0,-1,1)
	var offset:=absf(bias)*float(profile[0 if bias<0 else 1])
	var factor:=lerpf(1.0,float(profile[2 if bias<0 else 3]),absf(bias))
	var depth:=goal if goal>0 else clampf(row[0]+depth_adjust+offset,.45,6.58)
	var aim:=Vector3(lateral,origin.y,-side*depth)-origin
	var length:=aim.length()
	var to_net:=length*absf(origin.z)/(absf(origin.z)+depth)
	var level:=tape(origin.x+aim.x*to_net/length)+.02+float(row[1])
	if kind in [NET,CROSS] and bias<0:
		level+=.025*bias
	var max_speed:float=row[3]*lerpf(.74,1.0,quality)*factor
	var slope:=tan(deg_to_rad(row[2]))
	# For non-lobs the string-bed angle is solved to pass just above the tape.
	var low:=(level-origin.y)/maxf(to_net,.01)
	if kind==LIFT:
		# A low net pickup needs a steeper face than a full-court lift.
		slope=maxf(slope,minf(3.6,(1.72-origin.y)/maxf(.1,to_net)+.045))
	var upper:=maxf(low+.5,3.8)
	var inv:=.1
	for a in (14 if row[2]==0.0 else 1):
		if row[2]==0.0: slope=(low+upper)*.5
		var lo:=sqrt(1+slope*slope)/max_speed
		var hi:=1.7
		for i in 17:
			inv=(lo+hi)*.5
			if height(origin.y,length,slope,inv,k)>.02:
				lo=inv
			else: hi=inv
		if height(origin.y,to_net,slope,inv,k)<level:
			low=slope
		else:
			upper=slope
	if goal>0:
		# At a high contact a steep shot can hit the speed cap before
		# reaching the back line. Flatten it until the target is reachable.
		if row[2]==0 and height(origin.y,length,slope,inv,k)<.0:
			var bottom:=slope
			var top:=maxf(.35,slope+.45)
			for i in 16:
				slope=(bottom+top)*.5
				inv=sqrt(1+slope*slope)/max_speed
				if height(origin.y,length,slope,inv,k)<.02: bottom=slope
				else: top=slope
		# Power is already represented by the chosen depth and speed cap.
		return ((aim.normalized()+Vector3.UP*slope)/inv).limit_length(max_speed)
	var vel:=(aim.normalized()+Vector3.UP*slope)/inv
	return (vel*factor).limit_length(max_speed)

static func choose(slot:int,contact:Vector3,velocity:Vector3)->int:
	var front:=absf(contact.z)<2.18
	var high:=contact.y>=1.95 and velocity.y<4
	var fast:=velocity.length()>15.0
	var wide:=absf(velocity.x)>absf(velocity.z)*.36
	match slot:
		1: return LIFT if front else CLEAR
		2: return NET if front else DROP
		3: return BLOCK if front else DRIVE
		4: return (KILL if front else SMASH) if high else (BLOCK if front else DRIVE)
		5: return CROSS if front else DROP
	if high and front: return KILL
	if fast or (wide and contact.y<1.35): return BLOCK if front else DRIVE
	if front: return NET if contact.y>1.1 else LIFT
	return CLEAR if contact.y>1.45 else DRIVE
