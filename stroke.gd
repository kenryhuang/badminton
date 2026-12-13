extends RefCounted
## Player-local coordinates. The net lies in -Z. Each key contains
## grip centre, shaft direction and forearm roll at a specific swing phase.
const F=preload("res://flight.gd")
enum { OVERHEAD, FLAT, UNDER, TOUCH, SERVICE }
const LENGTH=.535
const UPPER=.34
const FOREARM=.345
const ARM=UPPER+FOREARM
# Player space, +X on the racket side. The elbow stays outside the hand.
const GUARD_UPPER=Vector3(.88,-.47,.05)
const ELBOW_DEG=65.0
const GRIP_DEG=140.0

# Turn the entire guard around the shoulder. Interpolating the grip
# alone would unfold the elbow before the stroke begins.
static func guard_frame(style:int,h:int,weight:float)->Basis:
	var turn:=Vector3(0,-.13,0)
	if style==OVERHEAD: turn=Vector3(.77,-.32,.18)
	if style in [UNDER,TOUCH,SERVICE]: turn=Vector3(-.36,-.12,.02)
	if h<0:
		turn.y=1.58
		if style==OVERHEAD: turn=Vector3(.31,1.58,.19)
	return Basis.IDENTITY.slerp(Basis.from_euler(turn),weight)

# Rotate the ray pointing back to the previous joint towards the next
# segment by the interior joint angle. Follow the shoulder as it moves.
static func guard_pose(shoulder:Vector3,frame:Basis,service:bool,roll:float)->Array:
	var upper:=GUARD_UPPER.normalized()
	var guide:=Vector3(-.19,.40 if service else .49,-.85)
	var forearm:=(-upper).rotated((-upper).cross(guide).normalized(),deg_to_rad(ELBOW_DEG))
	var grip:=shoulder+frame*(UPPER*upper+FOREARM*forearm)
	var up:=Vector3(-.28,.94,-.28)
	var shaft:=(-forearm).rotated((-forearm).cross(up).normalized(),deg_to_rad(GRIP_DEG))
	return [grip,frame*shaft,roll]

static func family(p:Vector3,kind:int)->int:
	if kind>=F.SERVE: return SERVICE
	if p.y>1.80: return OVERHEAD
	if kind in [F.CROSS,F.NET,F.BLOCK]: return TOUCH
	return UNDER if p.y<1.18 or kind==F.LIFT else FLAT

static func mix(a:Array,b:Array,t:float)->Array:
	return [a[0].lerp(b[0],t),a[1].normalized().slerp(b[1].normalized(),t),lerpf(a[2],b[2],t)]

static func impact(shoulder:Vector3,p:Vector3,h:int,style:int)->Array:
	# Triangle of shoulder, hand and sweet spot. Near the limit straighten
	# the elbow before allowing the racket to line up with the arm.
	var line:=p-shoulder
	var d:=maxf(.01,line.length())
	var axis:=line/d
	var extension:=clampf(.53+.34*(d-.74),absf(d-LENGTH)+.001,ARM-.003)
	var cos_angle:=clampf((d*d+LENGTH*LENGTH-extension*extension)/(2*d*LENGTH),-1,1)
	var bend:=Vector3(.84*h,.38,.45)
	if style==OVERHEAD: bend=Vector3(.52*h,1.0,.42)
	if style in [UNDER,TOUCH]: bend=Vector3(.82*h,-.53,.27)
	if style==SERVICE: bend=Vector3(-1,-.2,-.2)
	var normal:=bend.slide(axis).normalized()
	var shaft:=(axis*cos_angle+normal*sqrt(maxf(0,1-cos_angle*cos_angle))).normalized()
	return [p-shaft*LENGTH,shaft,0.0]

static func sample(style:int,h:int,t:float,ready:Array,at_contact:Array,effort:float,kind:int)->Array:
	# Independent strokes for the same right hand, never mirror the whole arm.
	var cock:Array
	var lead:Array
	var through:Array
	var finish:Array
	var rise:=.0
	if style==SERVICE:
		cock=[Vector3(.57,.90,-.12),Vector3(.73,-.51,.41),-.71]
		lead=[Vector3(.57,.9,-.39),Vector3(.19,-.68,-.72),-.48]
		through=[Vector3(.21,1.23,-.65),Vector3(-.6,.44,-.61),.23]
		finish=[Vector3(-.12,1.45,-.47),Vector3(-.69,.72,.05),.78]
	elif style==OVERHEAD and h==1:
		# Elbow back, forearm upright, racket drops behind the shoulder.
		cock=[Vector3(.47,1.66,.30),Vector3(-.49,.06,.87),-.83]
		lead=[Vector3(.46,1.87,.07),Vector3(-.27,.64,.73),-.58]
		through=[Vector3(.31,1.68,-.57),Vector3(-.19,.28,-.94),.52]
		finish=[Vector3(-.24,1.04,-.44),Vector3(-.74,-.65,-.17),1.16]
		if kind==F.CLEAR: rise=.32
		if kind==F.DROP: rise=.16
	elif style==OVERHEAD:
		# Present the back, tuck the racket across the chest, then
		# lead with the right elbow and open the forearm to the left.
		cock=[Vector3(-.19,1.43,-.48),Vector3(.78,-.60,-.18),1.06]
		lead=[Vector3(-.38,1.72,-.50),Vector3(.81,.52,-.26),.77]
		through=[Vector3(-.62,1.72,-.44),Vector3(-.68,.41,-.63),-.54]
		finish=[Vector3(-.64,1.27,-.27),Vector3(-.88,-.38,.24),-.96]
		if kind==F.CLEAR: rise=.24
	elif style==FLAT:
		cock=[Vector3(.61,1.34,.035),Vector3(.78,.27,.53),-.82] if h==1 else [Vector3(-.17,1.32,-.48),Vector3(.65,.74,-.13),.96]
		lead=[Vector3(.63,1.31,-.29),Vector3(.91,.28,.04),-.46] if h==1 else [Vector3(-.28,1.31,-.58),Vector3(.17,.98,-.14),.47]
		through=[Vector3(.28*h,1.32,-.62),Vector3(-.32,.12,-.94),.43] if h==1 else [Vector3(-.43,1.34,-.60),Vector3(-.94,.01,-.35),-.44]
		finish=[Vector3(-.15,1.3,-.46),Vector3(-.89,.32,-.31),.78] if h==1 else [Vector3(-.46,1.35,-.47),Vector3(-.99,.03,.07),-.81]
	else:
		var soft:=style==TOUCH
		cock=[Vector3(.59,.92,-.13),Vector3(.92,-.28,.21),-.77] if h==1 else [Vector3(-.22,.94,-.45),Vector3(.29,-.9,-.31),.83]
		lead=[Vector3(.56,.78,-.39),Vector3(.72,-.68,-.13),-.42] if h==1 else [Vector3(-.29,.79,-.52),Vector3(-.26,-.88,-.41),.56]
		through=[Vector3(.31*h,1.12,-.70),Vector3(.32*h,.31,-.9),.28*h]
		finish=[Vector3(.03,1.42,-.64),Vector3(-.32,.85,-.4),.57] if h==1 else [Vector3(-.45,1.37,-.55),Vector3(-.71,.65,-.26),-.62]
		if soft:
			cock=mix(ready,at_contact,.55)
			lead=mix(cock,at_contact,.49)
			through=mix(at_contact,through,.32)
			finish=mix(at_contact,finish,.38 if kind==F.CROSS else .22)
	if rise>0:
		through[1].y+=rise
		finish[0].y+=rise
		finish[1].y+=rise
	if t<=-.19: return ready
	if t<-.11: return mix(ready,cock,smoothstep(-.19,-.11,t))
	if t<-.059: return mix(cock,lead,pow((t+.11)/.051,1.5))
	# Move rapidly *through* contact. No easing to a stop on the shuttle.
	if t<0: return mix(lead,at_contact,pow((t+.059)/.059,1.35))
	var span:=lerpf(.072,.052,effort)
	var end:=lerpf(.167,.246,effort)
	if t<span: return mix(at_contact,through,1-pow(1-t/span,1.44))
	if t<end: return mix(through,finish,smoothstep(span,end,t))
	return mix(finish,ready,smoothstep(end,end+.26,t))
