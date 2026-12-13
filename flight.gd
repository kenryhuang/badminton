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
	[5.25, .23, 0.0, 52.0], [4.20, .13, 0.0, 100.0],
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
var peak := 0.0

func _init(origin:Vector3, velocity:Vector3):
	p=origin
	v=velocity
	peak=p.y

static func tape(x:float)->float:
	return 1.524 + .026*pow(minf(absf(x)/3.05,1.0),2)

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
static func height(h:float,dist:float,s:float,q:float)->float:
	var n:=maxi(6,ceili(dist*5.0))
	var dx:=dist/n
	for i in n:
		var sq:=s-4.905*dx*q*q
		var qq:=q+K*.5*dx*q*sqrt(1.0+s*s)
		h+=dx*sq
		s-=9.81*dx*qq*qq
		q+=K*dx*qq*sqrt(1.0+sq*sq)
		if h<-.1 or q>10: return -1
	return h

static func solve(origin:Vector3,kind:int,side:int,lateral:float,depth_adjust:float,quality:float,power:=.5)->Vector3:
	var row:Array=DATA[kind]
	var profile:Array=POWER[kind]
	var bias:=clampf(2.0*power-1.0,-1,1)
	var offset:=absf(bias)*float(profile[0 if bias<0 else 1])
	var factor:=lerpf(1.0,float(profile[2 if bias<0 else 3]),absf(bias))
	var depth:=clampf(row[0]+depth_adjust+offset,.45,6.58)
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
			if height(origin.y,length,slope,inv)>.02:
				lo=inv
			else: hi=inv
		if height(origin.y,to_net,slope,inv)<level:
			low=slope
		else:
			upper=slope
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
