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
const CARRY_ELEVATION=PI/3.
const SET_PITCH=deg_to_rad(-15.)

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
	var round_over:=0.
	func _init(u:Vector3,f:Vector3,r:Vector3,spin:float,face:=Vector3.BACK):
		upper=u.normalized()
		fore=f.normalized()
		shaft=r.normalized()
		twist=spin
		normal=face.slide(shaft)
		if normal.length_squared()<.0001: normal=Vector3.UP.slide(shaft)
		if normal.length_squared()<.0001: normal=Vector3.RIGHT.slide(shaft)
		normal=normal.normalized()

static func guard(frame:Basis,service:bool,roll:float,carry_weight:float)->Chain:
	# Pitch the whole neutral chain down from 66 to 60 degrees, keeping
	# the elbow and wrist angles unchanged. Service has its own stance.
	if not service: frame=frame*Basis(Vector3.RIGHT,deg_to_rad(-6.)*carry_weight)
	var upper:=GUARD_UPPER.normalized()
	var guide:=Vector3(-.19,.40 if service else .49,-.85)
	var fore:=(-upper).rotated((-upper).cross(guide).normalized(),deg_to_rad(ELBOW_DEG))
	var up:=Vector3(-.28,.94,-.28)
	var shaft:=frame*(-fore).rotated((-fore).cross(up).normalized(),deg_to_rad(GRIP_DEG))
	return Chain.new(frame*upper,frame*fore,shaft,roll,Vector3.BACK.rotated(shaft,roll))

# Keep the elbow outside the hand as the shoulder retracts. Set the
# shaft in the player's court frame, independently of the torso twist.
static func carry_pitch(inward:float)->float:
	# Correct for inward cant so elevation is measured from the floor.
	return -acos(sin(CARRY_ELEVATION)/cos(inward))

static func high_guard(ready:Chain,amount:float,t:float)->Chain:
	var inward:=deg_to_rad(8.)
	var low:=Basis(Vector3.RIGHT,carry_pitch(inward))
	var carry:=Chain.new(Vector3(.93,-.29,.225),Vector3(-.125,.36,-.925),
		low*Vector3.UP.rotated(Vector3.BACK,inward),ready.twist,low.z)
	# The split sets the carrying side. Only time to contact lifts the arm.
	var moving:=blend(ready,carry,smoothstep(0.,.60,amount))
	if t<=-.43: return moving
	var pitch:=Basis(Vector3.RIGHT,SET_PITCH)
	var shaft:=pitch*Vector3.UP.rotated(Vector3.BACK,inward)
	var set_arm:=Chain.new(Vector3(.93,-.04,.37),Vector3(-.13,.565,-.815),
		shaft,ready.twist,pitch.z)
	return blend(moving,set_arm,smoothstep(-.43,-.22,t))

# Pitch the racket behind the right shoulder, never taking the
# shortest great-circle path past the left ear during the drop.
static func high_loop(ready:Chain,key:Chain,t:float,smash:bool):
	if t<=-.19 or t>=-.055: return
	var bottom:=-.098 if smash else -.108
	var u:=smoothstep(-.19,bottom,t)
	var angle:=lerpf(atan2(ready.shaft.z,ready.shaft.y),2.93 if smash else 2.32,u)
	var inward:=lerpf(asin(ready.shaft.x),-.19,u)
	var axis:=Vector3(sin(inward),cos(inward)*cos(angle),cos(inward)*sin(angle))
	var square:=Vector3.RIGHT.cross(axis).normalized()
	var initial:=Vector3.RIGHT.cross(ready.shaft).normalized().signed_angle_to(ready.normal,ready.shaft)
	var face:=square.rotated(axis,lerpf(initial,1.51,u))
	var loop:=Chain.new(key.upper,key.fore,axis,key.twist,face)
	var release:=blend(loop,key,smoothstep(bottom-.009,-.055,t))
	key.shaft=release.shaft
	key.normal=release.normal

# Signed half turn in player space. Both ends of the swing have the
# same string plane, so shortest-arc interpolation can choose the wrong side.
static func inward(axis:Vector3)->Vector3:
	var side:=Vector3.LEFT.slide(axis)
	if side.length_squared()<.0001: return Vector3.FORWARD.slide(axis).normalized()
	return side.normalized()

static func roll_phase(t:float)->float:
	return smoothstep(-.076,.076,t)

static func turn_strings(key:Chain,hit:Chain,t:float):
	if t<=-.118 or t>=.30: return
	var u:=roll_phase(t)
	# Preserve the chosen launch angle at contact. Fade its deviation
	# from square as the shaft rolls onto its edge before and after.
	var square:=inward(hit.shaft).rotated(hit.shaft,-PI*.5)
	var bias:=square.signed_angle_to(-hit.normal,hit.shaft)
	var angle:=-PI*u+bias*4.*u*(1.-u)
	var face:=-inward(key.shaft).rotated(key.shaft,angle)
	var weight:=smoothstep(-.118,-.094,t)*(1.-smoothstep(.145,.30,t))
	key.normal=key.normal.rotated(key.shaft,key.normal.signed_angle_to(face,key.shaft)*weight)

static func family(p:Vector3,kind:int)->int:
	if kind>=F.SERVE: return SERVICE
	if kind in [F.CROSS,F.NET,F.BLOCK]: return TOUCH
	if kind in [F.KILL,F.DRIVE]: return FLAT
	if p.y>1.80: return OVERHEAD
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

# Round-the-head forehand: put the hand above the racket shoulder.
# Intersect the shoulder and shaft reach spheres, then open the elbow
# in the forward plane. The racket supplies the remaining leftward reach.
static func round_contact(line:Vector3,hit:Chain,amount:float,outgoing:Vector3)->Chain:
	var d:=line.length()
	if d<.78 or amount<=0.: return hit
	var axis:=line/d
	var reach:=lerpf((line-hit.shaft*LENGTH).length(),.677,amount)
	reach=clampf(reach,minf(ARM,d-LENGTH),ARM)
	var along:=(d*d+reach*reach-LENGTH*LENGTH)/(2.*d)
	var radius:=sqrt(maxf(0.,reach*reach-along*along))
	var outside:=Vector3(.90,0,-.44).slide(axis).normalized()
	var old:=(line-hit.shaft*LENGTH).slide(axis).normalized()
	var wrist:=axis*along+old.slerp(outside,amount)*radius
	var ray:=wrist.normalized()
	var lead:=Vector3.FORWARD.slide(ray).normalized()
	var pole:=hit.upper.slide(ray).normalized().slerp(lead,amount)
	var offset:=(reach*reach+UPPER*UPPER-FOREARM*FOREARM)/(2.*reach)
	var elbow:=ray*offset+pole*sqrt(maxf(0.,UPPER*UPPER-offset*offset))
	var face:=-outgoing if not outgoing.is_zero_approx() else Vector3.BACK
	var contact:=Chain.new(elbow,wrist-elbow,line-wrist,0.,face)
	contact.round_over=amount
	return contact

# The elbow arrives first. For the short acceleration window its upper-arm
# direction is held. The forearm extends, then the racket sweeps about the
# moving hand; spin turns the strings square at t=0. Backhand reverses spin.
static func whip(hit:Chain,h:int,style:int,kind:int,t:float,effort:float)->Chain:
	var high:=style==OVERHEAD
	var back:=h<0
	# Racket tangent, swing amplitude and axial rotation are separate.
	# A sliced drop and a clear can share a preparation without sharing
	# either the contact velocity or the follow-through.
	var travel:=Vector3(-.26,0,-1) if not back else Vector3(-1.,0,-.47)
	var amount:=1. if high else .61
	var roll:=1.
	if high and back: travel=Vector3(-.18,.46,-1.)
	match kind:
		F.CLEAR:
			travel=Vector3(-.18*h,.67,-1.)
			amount=.91
		F.DROP:
			travel=Vector3(-.58*h,-.18,-1.)
			amount=.58
			roll=1.22
		F.DRIVE:
			travel=Vector3(-.35*h,.05,-1.)
			amount=.59
		F.KILL:
			travel=Vector3(-.1*h,-.87,-1.)
			amount=.48
		F.LIFT,F.SERVE:
			travel=Vector3(-.16*h,1.23,-1.)
			amount=.72 if kind==F.LIFT else .61
		F.SHORT:
			travel=Vector3(0,.31,-1.)
			amount=.19
			roll=.38
		F.NET:
			travel=Vector3(.32*h,.46,-1.)
			amount=.15
			roll=.54
		F.CROSS:
			travel=Vector3(-1.1*h,.35,-.5)
			amount=.31
			roll=1.38
		F.BLOCK:
			travel=Vector3(.04*h,.26,-1.)
			amount=.21
			roll=.29
	var axis:=hit.shaft.cross(travel)
	if axis.length_squared()<.01: axis=hit.shaft.cross(Vector3.UP)
	if axis.length_squared()<.01: axis=hit.shaft.cross(Vector3.RIGHT)
	axis=axis.normalized()
	var before:=.052 if high else .047
	var after:=.055 if high else .047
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
	var spin:float=-h*amount*roll*1.21*(1.-pow(1.-pre,2.25))
	if back:
		arm+=amount*.12*sin(minf(post*4.,1.)*PI*.5)
		lag+=amount*(.51*sin(minf(post*2.25,1.)*PI*.5)-.29*smoothstep(.46,1.,post))
		spin-=amount*roll*.43*sin(minf(post*2.,1.)*PI*.5)
	else:
		arm+=amount*.48*sin(post*PI*.5)
		lag+=amount*1.23*(1.-pow(1.-post,2.42))
		spin+=amount*roll*.86*(1.-pow(1.-post,2.25))
	var shaft:=hit.shaft.rotated(axis,lag)
	var face:=hit.normal.rotated(axis,lag).rotated(shaft,spin)
	var snap:=Chain.new(hit.upper,hit.fore.rotated(axis,arm),shaft,spin,face)
	if hit.round_over<=0.: return snap
	# Keep the elbow leading. Roll the strings about the forearm, then
	# release the wrist forward. Only the racket sweeps across the head.
	var hinge:=Vector3(-.98,0.,.20).normalized()
	var roll_axis:=Basis(hinge,lag)*Basis(hit.fore,-spin)
	var upper:=hit.upper.rotated(hinge,.84*maxf(arm,0.))
	var across:=Chain.new(upper,hit.fore.rotated(hinge,arm),roll_axis*hit.shaft,
		-spin-amount*roll*1.21,roll_axis*hit.normal)
	return blend(snap,across,hit.round_over)

# The elbow starts close to the waist. The shoulder lifts first,
# then the forearm opens and the racket head trails behind the hand.
static func takeoff(ready:Chain,weight:float,elapsed:float,t:float)->Chain:
	var inward:=asin(.025)
	var pitch:=Basis(Vector3.RIGHT,lerpf(carry_pitch(inward),SET_PITCH,smoothstep(-.36,-.22,t)))
	var low:=Chain.new(Vector3(.30,-.952,.05),Vector3(.26,.53,-.81),
		pitch*Vector3.UP.rotated(Vector3.BACK,inward),-.30,pitch.z)
	var cocked:=Chain.new(Vector3(.64,.05,.77),Vector3(.19,.94,-.29),
		Vector3(-.36,.901,-.2414),-.76,Vector3(0,.259,.966))
	var phase:=elapsed/maxf(.20,elapsed-t)
	var rising:=blend(low,cocked,smoothstep(.045,.537,phase))
	rising.upper=low.upper.slerp(cocked.upper,smoothstep(-.056,.55,phase))
	rising.fore=low.fore.slerp(cocked.fore,smoothstep(.06,.59,phase))
	return blend(ready,rising,weight)

# Upper arm leads the loop. The shaft is still upright as the free arm
# folds, drops behind the back, then trails the wrist through extension.
static func jump_load(t:float,ready:Chain,hit:Chain,effort:float)->Chain:
	var throw:=whip(hit,1,OVERHEAD,F.SMASH,t,effort)
	if t>=-.023: return throw
	var open:=Chain.new(Vector3(.77,.18,.61),Vector3(-.17,.981,.09),
		Vector3(-.78,.52,.39),-.94,Vector3(-.32,-.74,.50))
	var dropped:=Chain.new(Vector3(.46,.84,-.29),Vector3(.075,.17,.98),
		Vector3(-.29,-.945,.16),-1.28,Vector3(-.82,.21,-.22))
	var lift:=blend(ready,open,smoothstep(-.19,-.137,t))
	var loop:=blend(ready,dropped,smoothstep(-.19,-.094,t))
	loop.upper=lift.upper.slerp(dropped.upper,smoothstep(-.167,-.099,t))
	loop.fore=lift.fore.slerp(dropped.fore,smoothstep(-.167,-.098,t))
	var drive:=blend(loop,throw,smoothstep(-.108,-.028,t))
	drive.upper=loop.upper.slerp(throw.upper,smoothstep(-.126,-.046,t))
	drive.fore=loop.fore.slerp(throw.fore,smoothstep(-.112,-.023,t))
	return drive

# A square jump-smash contact. The strings face the net. Project the
# shaft onto the net plane, constrained by the two-link reach cone.
# On a wide feed use the closest attainable face without moving the tip.
static func jump_impact(line:Vector3,hit:Chain)->Chain:
	var radial:=line.slide(Vector3.FORWARD)
	if radial.length_squared()<.001: return hit
	var reach:=minf(ARM-.001,(line-hit.shaft*LENGTH).length())
	var required:=(line.length_squared()+LENGTH*LENGTH-reach*reach)/(2.*LENGTH)
	var shaft:=hit.shaft.slide(Vector3.FORWARD).normalized()
	var center:=radial.normalized()
	if required>radial.length():
		var angle:=acos(clampf(required/line.length(),-1.,1.))
		var axis:=line.normalized()
		shaft=axis.slerp(center,angle/maxf(.0001,axis.angle_to(center)))
	elif shaft.dot(radial)<required or shaft.is_zero_approx():
		var cone:=acos(clampf(required/radial.length(),-1.,1.))
		shaft=center.rotated(Vector3.BACK,clampf(center.signed_angle_to(shaft,Vector3.BACK),-cone,cone))
	var arm:=line-shaft*LENGTH
	var axis:=arm.normalized()
	var pole:=hit.upper.slide(axis)
	if pole.length_squared()<.00001: pole=Vector3.RIGHT.slide(axis)
	var along:=clampf((arm.length_squared()+UPPER*UPPER-FOREARM*FOREARM)/(2.*UPPER*arm.length()),-1.,1.)
	var upper:=axis*along+pole.normalized()*sqrt(maxf(0.,1.-along*along))
	var contact:=Chain.new(upper,arm-upper*UPPER,shaft,0.,Vector3.BACK)
	contact.round_over=hit.round_over
	return contact

# Keep the elbow above the shoulder until the forearm has turned over.
# Keep the elbow up as the hand crosses the chest. Recover directly
# from the short finish without a second downward sweep at the hip.
static func jump_finish(t:float,ready:Chain,hit:Chain,effort:float)->Chain:
	var snap:=whip(hit,1,OVERHEAD,F.SMASH,t,effort)
	if t<=0.: return snap
	var reverse:=1.-hit.round_over
	snap.normal=snap.normal.rotated(snap.shaft,-2.*snap.twist*reverse)
	snap.twist=lerpf(snap.twist,-snap.twist,reverse)
	var turn:=Chain.new(Vector3(-.15,.59,-.80),Vector3(-.42,-.56,-.71),
		Vector3(-.21,-.89,-.40),-1.31,Vector3(-.98,.16,.19))
	var tuck:=Chain.new(Vector3(-.57,.31,-.76),Vector3(-.65,-.53,-.54),
		Vector3(-.25,-.94,.18),-1.42,Vector3(-.91,.31,.32))
	var whip_down:=blend(snap,turn,smoothstep(.008,.096,t))
	whip_down.fore=snap.fore.slerp(turn.fore,smoothstep(.002,.087,t))
	whip_down.upper=snap.upper.slerp(turn.upper,smoothstep(.014,.096,t))
	var across:=blend(whip_down,tuck,smoothstep(.075,.174,t))
	# Unfold the wrist before lowering the elbow into guard.
	var gather:=Chain.new(Vector3(.11,-.62,-.78),Vector3(-.38,.35,-.86),
		Vector3(-.84,.12,-.53),-.44,Vector3(-.36,.77,.49))
	var lift:=blend(across,gather,smoothstep(.165,.304,t))
	lift.upper=across.upper.slerp(gather.upper,smoothstep(.194,.317,t))
	lift.fore=across.fore.slerp(gather.fore,smoothstep(.169,.298,t))
	var key:=blend(lift,ready,smoothstep(.241,.394,t))
	# Open the elbow towards the racket side without moving the grip.
	# A common rotation about shoulder-to-grip also preserves flexion.
	var flare:=deg_to_rad(16.+4.*smoothstep(.075,.158,t))
	flare*=smoothstep(.006,.069,t)*(1.-smoothstep(.180,.276,t))
	var reach:=(UPPER*key.upper+FOREARM*key.fore).normalized()
	key.upper=key.upper.rotated(reach,flare)
	key.fore=key.fore.rotated(reach,flare)
	return key

# Forehand smash. Overlap the elbow lift, forearm turn and racket
# drop so their speeds do not all reach zero on the same frame.
static func smash_arc(t:float,ready:Chain,hit:Chain,effort:float)->Chain:
	if t<-.052:
		var raised:=Chain.new(Vector3(.57,.71,-.43),Vector3(.04,.35,.94),
			Vector3(-.27,-.87,.46),-1.20,Vector3(-.85,.22,-.17))
		var lag:=whip(hit,1,OVERHEAD,F.SMASH,-.052,effort)
		var load:=blend(ready,raised,smoothstep(-.19,-.095,t))
		var turn:=smoothstep(-.125,-.052,t)
		var key:=blend(load,lag,turn)
		key.upper=load.upper.slerp(lag.upper,smoothstep(-.138,-.052,t))
		key.fore=load.fore.slerp(lag.fore,smoothstep(-.111,-.052,t))
		return key
	# Start the cross-body arc before the wrist has finished turning.
	# The hand brakes first, the racket then travels past the left hip.
	var snap:=whip(hit,1,OVERHEAD,F.SMASH,t,effort)
	if t<=0.: return snap
	var across:=Chain.new(Vector3(-.51,-.55,-.74),Vector3(-.72,-.22,-.72),
		Vector3(-.56,-.81,-.16),1.18,Vector3(.48,-.55,.57))
	var low:=Chain.new(Vector3(-.68,-.69,-.30),Vector3(-.87,.03,-.49),
		Vector3(-.78,-.56,.32),1.04,Vector3(.37,-.76,.61))
	var sweep:=blend(snap,across,smoothstep(.012,.168,t))
	sweep.upper=snap.upper.slerp(across.upper,smoothstep(.0,.151,t))
	sweep.fore=snap.fore.slerp(across.fore,smoothstep(.009,.168,t))
	var carry:=blend(sweep,low,smoothstep(.095,.277,t))
	# Re-bend the elbow while the tip is still trailing. Lift the
	# strings in front of the body instead of reversing the same arc.
	var gather:=Chain.new(Vector3(.28,-.82,-.51),Vector3(-.50,.22,-.85),
		Vector3(-.82,-.08,-.57),.34,Vector3(-.36,.77,.49))
	var rising:=blend(carry,gather,smoothstep(.208,.398,t))
	return blend(rising,ready,smoothstep(.298,.49,t))

static func sample(style:int,h:int,t:float,ready:Chain,hit:Chain,effort:float,kind:int)->Chain:
	if t<=-.19 or t>=.50: return ready
	if kind==F.SMASH and h>0 and style==OVERHEAD: return smash_arc(t,ready,hit,effort)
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
			if style==TOUCH or kind in [F.SHORT,F.KILL]:
				# Meet the shuttle in front with no loop behind the head.
				return blend(ready,lag,smoothstep(-.19,start,t))
			if t<-.096: return blend(ready,load,smoothstep(-.19,-.096,t))
			return blend(load,lag,smoothstep(-.096,start,t))
		var drop:Chain
		if not back:
			drop=Chain.new(Vector3(.91,.44,-.08),Vector3(-.04,.57,.86),
				Vector3(-.38,-.64,.68),-1.14,Vector3(-.83,.38,-.23))
		else:
			drop=Chain.new(Vector3(-.60,.59,.57),Vector3(.63,-.46,.87),
				Vector3(.14,-.93,.34),1.14,Vector3(.82,.02,-.52))
		if kind==F.DROP: drop=blend(drop,ready,.24)
		if t<-.108: return blend(ready,drop,smoothstep(-.19,-.108,t))
		return blend(drop,lag,smoothstep(-.108,start,t))
	var through:=whip(hit,h,style,kind,end,effort)
	var finish:Chain
	if kind==F.CROSS:
		var sweep:=Basis(Vector3.UP,.51*h)
		finish=Chain.new(through.upper,sweep*through.fore,sweep*through.shaft,
				through.twist+.38*h,sweep*through.normal)
	elif style==TOUCH or kind==F.SHORT:
		finish=blend(through,ready,.08 if kind==F.NET else .24)
	elif kind==F.KILL:
		finish=Chain.new(Vector3(.45*h,-.38,-.81),Vector3(-.17*h,.07,-1),
			Vector3(-.24*h,-.64,-.74),.43*h,Vector3(0,-.63,.76))
	elif kind==F.DRIVE:
		finish=Chain.new(Vector3(-.35*h,-.35,-.85),Vector3(-.66*h,.18,-.74),
			Vector3(-.84*h,.26,-.48),.58*h,Vector3(.44*h,.19,.79))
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
		if kind==F.DROP:
			finish=Chain.new(Vector3(-.18,-.36,-.86),Vector3(-.55,.08,-.91),
				Vector3(-.72,-.31,-.59),.72,Vector3(.48,-.6,.67))
		elif kind==F.CLEAR:
			finish=Chain.new(Vector3(-.61,-.34,-.72),Vector3(-.8,.47,-.53),
				Vector3(-.75,-.22,.12),1.04,Vector3(.38,-.78,.61))
		else:
			finish=Chain.new(Vector3(-.69,-.58,-.46),Vector3(-.8,.12,-.53),
				Vector3(-.75,-.66,.12),1.15,Vector3(.38,-.78,.61))
	var stop:=.19 if back else lerpf(.185,.225,effort)
	if style==TOUCH or kind==F.SHORT: stop=.11
	elif kind in [F.KILL,F.DRIVE]: stop=.145
	if t<stop: return blend(through,finish,smoothstep(end,stop,t))
	return blend(finish,ready,smoothstep(stop,.49,t))
