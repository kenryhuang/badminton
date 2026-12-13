extends RefCounted
## Player-local coordinates. The net lies in -Z. All joint directions
## are unit vectors; the three segment lengths are invariant.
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

# Directions are in player space. Interpolate rotations, never a world-space
# grip path: shoulder -> elbow -> hand -> strings is a rigid three-link chain.
class Chain:
	var upper:Vector3
	var fore:Vector3
	var shaft:Vector3
	var normal:Vector3
	var twist:float
	func _init(u:Vector3,f:Vector3,r:Vector3,spin:float,face:=Vector3.BACK):
		upper=u.normalized()
		fore=f.normalized()
		shaft=r.normalized()
		twist=spin
		normal=face.slide(shaft)
		if normal.length_squared()<.0001: normal=Vector3.UP.slide(shaft)
		if normal.length_squared()<.0001: normal=Vector3.RIGHT.slide(shaft)
		normal=normal.normalized()

static func guard(frame:Basis,service:bool,roll:float)->Chain:
	var upper:=GUARD_UPPER.normalized()
	var guide:=Vector3(-.19,.40 if service else .49,-.85)
	var fore:=(-upper).rotated((-upper).cross(guide).normalized(),deg_to_rad(ELBOW_DEG))
	var up:=Vector3(-.28,.94,-.28)
	var shaft:=frame*(-fore).rotated((-fore).cross(up).normalized(),deg_to_rad(GRIP_DEG))
	return Chain.new(frame*upper,frame*fore,shaft,roll,Vector3.BACK.rotated(shaft,roll))

static func family(p:Vector3,kind:int)->int:
	if kind>=F.SERVE: return SERVICE
	if p.y>1.80: return OVERHEAD
	if kind in [F.CROSS,F.NET,F.BLOCK]: return TOUCH
	return UNDER if p.y<1.18 or kind==F.LIFT else FLAT

static func blend(a:Chain,b:Chain,t:float)->Chain:
	if t<=0.: return a
	if t>=1.: return b
	var shaft:=a.shaft.slerp(b.shaft,t).normalized()
	# Transport the string plane along the arc before applying axial roll.
	# Projecting world +Z afresh each frame flips the face as the shaft sweeps past Z.
	var n0:=Quaternion(a.shaft,shaft)*a.normal
	var n1:=Quaternion(b.shaft,shaft)*b.normal
	var spin:=n0.signed_angle_to(n1,shaft)
	return Chain.new(a.upper.slerp(b.upper,t),a.fore.slerp(b.fore,t),shaft,
		lerpf(a.twist,b.twist,t),n0.rotated(shaft,spin*t))

# Solve the contact triangle in an arm-local frame. Bend the elbow and wrist
# together as available reach changes. At a 1.138 m overhead reach the
# interior angles are about 160 and 147 degrees respectively.
static func impact(line:Vector3,h:int,style:int,outgoing:Vector3)->Chain:
	var d:=line.length()
	var axis:=line.normalized() if d>.0001 else Vector3.UP
	var overhead:=style==OVERHEAD
	var across:=Vector3(.86*h,0,.68) if overhead else Vector3(.87*h,.6,.28)
	if overhead and h<0: across=Vector3(.96,0,.76)
	if style in [UNDER,TOUCH,SERVICE]: across=Vector3(.72*h,-.78,.15)
	if style==SERVICE: across=Vector3(-1,-.35,-.2)
	var tangent:=across.slide(axis)
	if tangent.length_squared()<.001: tangent=Vector3.UP.slide(axis)
	tangent=tangent.normalized()
	if not overhead or d<.78:
		# For compact strokes place the elbow first. Intersect its reach
		# sphere with the desired forearm-to-racket triangle at the ball.
		var span:=clampf(.79+.16*(d-.77),absf(d-UPPER)+.0001,minf(d+UPPER,FOREARM+LENGTH)-.0001)
		var c:=clampf((d*d+UPPER*UPPER-span*span)/maxf(.00001,2*d*UPPER),-1.,1.)
		var pole:=Vector3(.40*h,-1.,-.26).slide(axis)
		if pole.length_squared()<.0001: pole=tangent
		var upper:=axis*c+pole.normalized()*sqrt(maxf(0.,1.-c*c))
		var ray:=line-upper*UPPER
		var along:=(span*span+LENGTH*LENGTH-FOREARM*FOREARM)/(2*span*LENGTH)
		var bend_dir:=Vector3(.86*h,.76 if style==FLAT else .44,.21)
		if style==SERVICE: bend_dir=Vector3(-1.,-.13,.15)
		var normal:=bend_dir.slide(ray.normalized())
		if normal.length_squared()<.0001: normal=Vector3.UP.slide(ray.normalized())
		var shaft:=ray.normalized()*along+normal.normalized()*sqrt(maxf(0.,1.-along*along))
		var face:=-outgoing if not outgoing.is_zero_approx() else Vector3.BACK
		return Chain.new(upper,ray-shaft*LENGTH,shaft,0.,face)
	var target:=Basis(tangent,axis,tangent.cross(axis))
	# The out-of-plane component keeps the bent elbow clear of the head.
	var side:=lerpf(-1.,-.62,smoothstep(.38,.94,d))
	var bend:=Vector3(side,0,-h*sqrt(1.-side*side))
	var lo:=0.
	var hi:=2.62
	var u:=Vector3.UP
	var r:=Vector3.UP
	var reach:=Vector3.UP
	for i in 16:
		var a:=(lo+hi)*.5
		var b:=minf(a*1.65,1.83)
		u=Vector3.UP*cos(a)+bend*sin(a)
		r=Vector3(sin(b),cos(b),0)
		reach=u*UPPER+Vector3.UP*FOREARM+r*LENGTH
		if reach.length()>d: lo=a
		else: hi=a
	var y:=reach.normalized()
	var x:=r.slide(y).normalized()
	var rotate:=target*Basis(x,y,x.cross(y)).transposed()
	var shaft:=rotate*r
	var face:=-outgoing if not outgoing.is_zero_approx() else Vector3.BACK
	return Chain.new(rotate*u,rotate.y,shaft,0.,face)

# The elbow arrives first. For the short acceleration window its upper-arm
# direction is held. The forearm extends, then the racket sweeps about the
# moving hand; spin turns the strings square at t=0. Backhand reverses spin.
static func whip(hit:Chain,h:int,style:int,kind:int,t:float,effort:float)->Chain:
	var high:=style==OVERHEAD
	var small:=style==TOUCH
	var under:=style==UNDER or style==SERVICE
	var back:=h<0
	var travel:=Vector3(-.26,0,-1) if not back else Vector3(-1.,0,-.47)
	if high and back: travel=Vector3(-.18,.46,-1.)
	if under: travel=Vector3(0,.82,-1)
	if style==FLAT: travel=Vector3(-.38,0,-1)
	var axis:=hit.shaft.cross(travel)
	if axis.length_squared()<.01: axis=hit.shaft.cross(Vector3.UP)
	if axis.length_squared()<.01: axis=hit.shaft.cross(Vector3.RIGHT)
	axis=axis.normalized()
	var before:=.052 if high else .047
	var after:=.055 if high else .047
	var amount:=1. if high else (.26 if small else .61)
	if kind==F.DROP: amount*=.76
	amount*=lerpf(.86,1.04,effort)
	var pre:=clampf(-t/before,0,1)
	var post:=clampf(t/after,0,1)
	# Angular speed peaks at impact. A backhand punch arrests the hand
	# while the head carries through briefly and recoils.
	# The forearm starts opening ahead of the shaft. Axial rotation is
	# latest, so the broad face only appears at the end of the swing.
	var arm:=-amount*.90*pre*(1.+pre-pre*pre)
	if high and back: arm=-amount*1.69*pre*(1.+pre-pre*pre)
	var lag:float=-amount*1.82*(1.-pow(1.-pre,1.88))
	var spin:float=-h*amount*1.21*(1.-pow(1.-pre,2.25))
	if back:
		arm+=amount*.12*sin(minf(post*4.,1.)*PI*.5)
		lag+=amount*(.51*sin(minf(post*2.25,1.)*PI*.5)-.29*smoothstep(.46,1.,post))
		spin-=amount*.43*sin(minf(post*2.,1.)*PI*.5)
	else:
		arm+=amount*.48*sin(post*PI*.5)
		lag+=amount*1.23*(1.-pow(1.-post,2.42))
		spin+=amount*.86*(1.-pow(1.-post,2.25))
	var shaft:=hit.shaft.rotated(axis,lag)
	var face:=hit.normal.rotated(axis,lag).rotated(shaft,spin)
	return Chain.new(hit.upper,hit.fore.rotated(axis,arm),shaft,spin,face)

static func sample(style:int,h:int,t:float,ready:Chain,hit:Chain,effort:float,kind:int)->Chain:
	if t<=-.19 or t>=.50: return ready
	var high:=style==OVERHEAD
	var back:=h<0
	var start:=-.052 if high else -.047
	var end:=.055 if high else .047
	if t>=start and t<=end: return whip(hit,h,style,kind,t,effort)
	if t<start:
		var lag:=whip(hit,h,style,kind,start,effort)
		if not high:
			var load:=Chain.new(Vector3(.79,-.56,.06),Vector3(-.18,.35,-1.),
				Vector3(.74,.64,-.22),-.8,Vector3(-.54,.67,.58))
			if back:
				load=Chain.new(Vector3(-.44,-.54,-.76),Vector3(.18,.4,-.96),
					Vector3(.65,.74,-.09),.79,Vector3(-.51,.36,.79))
			if style in [UNDER,SERVICE]:
				load=Chain.new(Vector3(.62*h,-.82,.14),Vector3(-.12*h,-.41,-.90),
					Vector3(.83*h,-.59,.14),-.67*h,Vector3(.3*h,.65,.83))
			if style==TOUCH: return blend(ready,lag,smoothstep(-.19,start,t))
			if t<-.096: return blend(ready,load,smoothstep(-.19,-.096,t))
			return blend(load,lag,smoothstep(-.096,start,t))
		var drop:Chain
		if not back:
			drop=Chain.new(Vector3(.91,.44,-.08),Vector3(-.04,.57,.86),
				Vector3(-.38,-.64,.68),-1.14,Vector3(-.83,.38,-.23))
		else:
			drop=Chain.new(Vector3(-.60,.59,.57),Vector3(.63,-.46,.87),
				Vector3(.14,-.93,.34),1.14,Vector3(.82,.02,-.52))
		if t<-.108: return blend(ready,drop,smoothstep(-.19,-.108,t))
		return blend(drop,lag,smoothstep(-.108,start,t))
	var through:=whip(hit,h,style,kind,end,effort)
	var finish:Chain
	if style==TOUCH:
		finish=blend(through,ready,.25)
	elif style in [UNDER,SERVICE]:
		finish=Chain.new(Vector3(.32*h,-.68,-.64),Vector3(-.18,.4,-.9),
			Vector3(-.65*h,.71,-.35),.67*h,Vector3(.60*h,.34,.64))
	elif back and high:
		finish=Chain.new(Vector3(-.90,-.12,-.4),Vector3(-.63,.75,.16),
			Vector3(-.62,.55,-.56),-.64,Vector3(.31,.89,.52))
	elif back:
		finish=Chain.new(Vector3(-.84,-.39,-.42),Vector3(-.36,.48,-.81),
			Vector3(-.56,.6,-.58),-.66,Vector3(.67,.25,.64))
	else:
		var lift:=.35 if kind==F.CLEAR else (.21 if kind==F.DROP else 0.)
		finish=Chain.new(Vector3(-.69,-.58,-.46),Vector3(-.8,.12+lift,-.53),
			Vector3(-.75,-.66+lift,.12),1.15,Vector3(.38,-.78,.61))
	var stop:=.19 if back else lerpf(.185,.225,effort)
	if t<stop: return blend(through,finish,smoothstep(end,stop,t))
	return blend(finish,ready,smoothstep(stop,.49,t))
