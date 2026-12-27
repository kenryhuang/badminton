extends RefCounted
## Player-local coordinates. The net lies in -Z. All joint directions
## are unit vectors; the three segment lengths are invariant.
const F=preload("res://flight.gd")
enum { OVERHEAD, FLAT, UNDER, TOUCH, SERVICE }
const LENGTH=.535
const UPPER=.34
const FOREARM=.345
const ARM=UPPER+FOREARM
const GUARD_LEAD=.43
const GUARD_READY=.22
const SMASH_DRAW=.075
const SMASH_GUARD=.25
# The one-step rear jump needs to finish the draw during the push.
# Reserve the whole drop and forward stroke after toe-off.
const REAR_SMASH_GUARD=.30
const REAR_SMASH_DROP=SMASH_DROP*REAR_SMASH_GUARD/SMASH_GUARD
const REAR_SMASH_LEAD=GUARD_LEAD+REAR_SMASH_GUARD-SMASH_GUARD
const SMASH_DROP=.225
const SMASH_DRIVE=.1125
const JUMP_SMASH_RELEASE=.1125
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
	var twist:float
	func _init(u:Vector3,f:Vector3,r:Vector3,spin:float):
		upper=u.normalized()
		fore=f.normalized()
		shaft=r.normalized()
		twist=spin

	func hand_back()->Vector3:
		var edge:=fore.cross(shaft)
		# At full extension the two directions can coincide.
		if edge.length_squared()<1e-10: edge=fore.cross(Vector3.BACK)
		if edge.length_squared()<1e-10: edge=fore.cross(Vector3.UP)
		return edge.normalized()

# Let the upper arm hang with flexion at the elbow. The shaft is
# carried forward, above the knuckles, without lifting the shoulder.
static func low_guard(roll:float,frame:=Basis.IDENTITY)->Chain:
	return Chain.new(frame*Vector3(.34,-.85,-.41),frame*Vector3(-.132,-.101,-.986),
		frame*Vector3(-.230,.545,-.806),roll)

static func return_guard(roll:float,fall:float,weight:float,swing:float)->Chain:
	# Let the elbow swing, with a quieter wrist. The head continues
	# down as the hand comes to the hip on a scissor landing.
	var hang:=maxf(fall,.42*weight)
	var frame:=Basis.from_euler(Vector3(-.19*hang+.056*swing,.085*swing,0.))
	var pose:=low_guard(roll,frame)
	pose.shaft=pose.shaft.slerp(frame*Vector3(-.54,-.12,-.83).normalized(),hang)
	return pose

static func guard(frame:Basis,service:bool,roll:float,carry_weight:float)->Chain:
	# Pitch the whole neutral chain down from 66 to 60 degrees, keeping
	# the elbow and wrist angles unchanged. Service has its own stance.
	if not service: frame=frame*Basis(Vector3.RIGHT,deg_to_rad(-6.)*carry_weight)
	var upper:=GUARD_UPPER.normalized()
	var guide:=Vector3(-.19,.40 if service else .49,-.85)
	var fore:=(-upper).rotated((-upper).cross(guide).normalized(),deg_to_rad(ELBOW_DEG))
	var up:=Vector3(-.28,.94,-.28)
	var shaft:=frame*(-fore).rotated((-fore).cross(up).normalized(),deg_to_rad(GRIP_DEG))
	return Chain.new(frame*upper,frame*fore,shaft,roll)

# Turn the forearm with the shoulder line, keeping both ends of the
# racket fixed. The elbow can swivel about the shoulder-to-grip axis.
static func turn_guard(pose:Chain,shoulders:Vector3,weight:float):
	var turn:=atan2(shoulders.z,shoulders.x)
	var amount:=smoothstep(deg_to_rad(10.),deg_to_rad(70.),turn)*weight
	if amount<=0.: return
	# The strings and the back of the hand share one normal. Local +Z
	# points away from the net. Keep the existing pitch of the shaft.
	var back:=pose.hand_back()
	var square:=Vector3.RIGHT.cross(pose.shaft).normalized()
	var normal:=back.slerp(square,amount)
	var grip:=pose.upper*UPPER+pose.fore*FOREARM
	# In the string plane, solve the triangle with the original arm
	# lengths. Keep the elbow on the bent side of the wrist.
	var span:=grip.slide(normal)
	if span.length_squared()<.000001: return
	var along:=grip.dot(pose.fore)/span.length()
	if absf(along)>=1.: return
	var axis:=span.normalized()
	var fore:=axis*along+normal.cross(axis)*sqrt(1.-along*along)
	# A low hand during jump loading leaves less room beside the ribs.
	# Limit the elbow's arc instead of moving the grip or bending the wrist.
	var ray:=grip.normalized()
	var swivel:=pose.fore.slide(ray).signed_angle_to(fore.slide(ray),ray)
	var outside:=shoulders.slide(Vector3.UP).normalized()
	var upper:=pose.upper.rotated(ray,swivel)
	if upper.dot(outside)<-.10:
		var safe:=0.
		for i in 8:
			var mid:=(safe+swivel)*.5
			if pose.upper.rotated(ray,mid).dot(outside)<-.10: swivel=mid
			else: safe=mid
		swivel=safe
	pose.upper=pose.upper.rotated(ray,swivel)
	pose.fore=pose.fore.rotated(ray,swivel)

# Lift the elbow behind the shoulder. The bent arm opens to the
# right as the chest turns, carrying the palm from inward to forward.
static func raised_guard()->Chain:
	var pitch:=Basis(Vector3.RIGHT,SET_PITCH)
	var fore:=pitch*Vector3.UP.rotated(Vector3.BACK,deg_to_rad(-29.))
	var pole:=Vector3(.31,-.35,.90).slide(fore).normalized()
	var bend:=deg_to_rad(ELBOW_DEG)
	return held(pole*sin(bend)-fore*cos(bend),fore,pitch.z,PI-deg_to_rad(GRIP_DEG),0.)

# Draw the elbow out as the racket rises. Retain the same high wrist
# and string angle as a jump smash for the transition into the drop.
static func china_guard(entry:Chain,draw:float,lift:float)->Chain:
	var low:=Chain.new(Vector3(.75,-.62,.30),Vector3(.90,.32,-.25),Vector3(.54,.78,-.31),entry.twist)
	var high:=raised_guard()
	high.upper=Vector3(.76,-.10,.64).normalized()
	return blend(blend(entry,low,draw,true),high,lift,true)

# Transfer the whole bent arm between guards without opening the elbow.
static func lift_guard(low:Chain,high:Chain,t:float)->Chain:
	var result:=blend(low,high,t,true)
	var pole:=result.upper.slide(result.fore).normalized()
	var bend:=lerpf(low.fore.angle_to(low.upper),high.fore.angle_to(high.upper),t)
	result.upper=result.fore*cos(bend)+pole*sin(bend)
	return result

static func carry_pitch(inward:float)->float:
	# Correct for inward cant so elevation is measured from the floor.
	return -acos(sin(CARRY_ELEVATION)/cos(inward))

static func high_guard(ready:Chain,amount:float,t:float,shoulder_turn:=0.,progress:=1.)->Chain:
	var inward:=deg_to_rad(8.)
	var low:=Basis(Vector3.RIGHT,carry_pitch(inward))
	var carry:=Chain.new(Vector3(.93,-.29,.225),Vector3(-.125,.36,-.925),
		low*Vector3.UP.rotated(Vector3.BACK,inward),ready.twist)
	var moving:=blend(ready,carry,smoothstep(0.,.60,amount))
	# Draw the bent arm as one piece while the racket is still low.
	# Keep the shaft pitch and let turn_guard square the strings.
	# Lifting from this pose ends at the original raised guard.
	if shoulder_turn>0.:
		var draw:=minf(.86*shoulder_turn,deg_to_rad(62.))
		var turn:=Basis(Vector3.UP,-draw)
		moving.upper=turn*moving.upper
		moving.fore=turn*moving.fore
	if progress<1.:
		# While low, carry the elbow around the rib cage with the
		# shoulder. Otherwise the hand cuts across a side-on chest.
		var bearing:=minf(1.24*shoulder_turn,1.86)
		var relaxed:=low_guard(ready.twist,Basis(Vector3.UP,-bearing))
		# The passing elbow opens before the forearm comes up.
		var open:=progress*(1.+.42*(1.-progress))
		var upper:=relaxed.upper.slerp(moving.upper,open)
		moving=blend(relaxed,moving,progress,true)
		moving.upper=upper
	if t<=-GUARD_LEAD: return moving
	return lift_guard(moving,raised_guard(),smoothstep(-GUARD_LEAD,-GUARD_READY,t))

# Roll the whole triangle around the elbow-to-contact ray. The
# hand and the racket share a normal perpendicular to that ray.
static func align_contact(hit:Chain,direction:Vector3):
	var ray:=(FOREARM*hit.fore+LENGTH*hit.shaft).normalized()
	var normal:=direction.slide(ray)
	if normal.length_squared()<.000001: return
	var roll:=hit.hand_back().signed_angle_to(normal,ray)
	hit.fore=hit.fore.rotated(ray,roll)
	hit.shaft=hit.shaft.rotated(ray,roll)

# Turn forearm and racket together around the elbow-to-contact line.
# Bound the correction to preserve the elbow lead and the slice angle.
static func steer_forehand(hit:Chain,outgoing:Vector3,room:float):
	var ray:=(FOREARM*hit.fore+LENGTH*hit.shaft).normalized()
	# Straight shots keep the square face. The vertical component is
	# already set by the height of the overhead contact.
	var roll:=room*clampf(-outgoing.x*.25,-.075,.075)
	hit.fore=hit.fore.rotated(ray,roll)
	hit.shaft=hit.shaft.rotated(ray,roll)

# Cut across the cork. Roll both links about the elbow-to-contact
# line so the strings still meet the shuttle at the same instant.
static func slice_face(hit:Chain,h:int,power:float):
	var ray:=(FOREARM*hit.fore+LENGTH*hit.shaft).normalized()
	var angle:=h*deg_to_rad(lerpf(13.,21.,power))
	hit.fore=hit.fore.rotated(ray,angle)
	hit.shaft=hit.shaft.rotated(ray,angle)

# Author the forearm and its axial roll. The thumb side of the hand
# carries the handle throughout. No independent string rotation.
static func held(upper:Vector3,fore:Vector3,back:Vector3,tilt:float,turn:float)->Chain:
	var edge:=back.slide(fore).normalized().rotated(fore,turn)
	return Chain.new(upper,fore,fore.rotated(edge,tilt),-turn)

# At contact the elbow, hand and sweet spot are in the string plane.
# The upper arm leads the forearm both outwards and towards the net.
# If the feed is too deep, pitch that plane just enough to reach it.
const ELBOW_LEAD=.078
const SET_REACH=1.10
static func forehand_impact(line:Vector3,clear:=0.)->Chain:
	var d:=line.length()
	if d<.78:
		var short:=impact(line,1,OVERHEAD)
		align_contact(short,Vector3.BACK)
		return short
	var axis:=line/d
	# An upright clear reaches forward with the elbow. Keep the forearm
	# and racket in the plane of the strings at contact.
	var forward:=lerpf(ELBOW_LEAD,clampf(-line.z,0.,.245),clear)
	var lead:=minf(forward,sqrt(maxf(.0001,(UPPER+FOREARM+LENGTH-d)*.82)))
	var reach:=sqrt(d*d-lead*lead)
	var flat:=line.slide(Vector3.BACK)
	if flat.is_zero_approx(): flat=Vector3.UP
	var normal:=(Vector3.BACK*flat.length()-flat.normalized()*line.z).normalized()
	normal=normal*(reach/d)-axis*(lead/d)
	var arm:=sqrt(UPPER*UPPER-lead*lead)
	# Keep the elbow outside the line of extension through the hit.
	# Collapse this offset only at the limit of the available reach.
	# The forward component already bends the arm out of the string
	# plane. Solve the remaining angle in that plane for a 135° elbow.
	var bend:=acos(minf(1.,cos(PI/4.)*UPPER/arm))
	var flare:=lerpf(.335,bend,clear)*(1.-smoothstep(SET_REACH,1.21,d))
	var side:=arm*sin(flare)
	var along:=arm*cos(flare)+FOREARM
	var span:=Vector2(side,along).length()
	var cosine:=(reach*reach+span*span-LENGTH*LENGTH)/(2.*reach*span)
	var angle:=acos(clampf(cosine,-1.,1.))-atan2(side,along)
	var fore:=axis.slide(normal).normalized().rotated(normal,-angle)
	var upper:=fore.rotated(normal,-flare)*arm-normal*lead
	return Chain.new(upper,fore,line-upper-fore*FOREARM,0.)

# Start drawing the elbow during push-off. A lower jump has less ascent,
# but the wrist still gets the same time for the drop and release.
static func smash_draw(rise:float)->float:
	return minf(GUARD_LEAD,rise+SMASH_DRAW)

static func rear_smash_time(t:float)->float:
	# Start the guard 50 ms earlier. Stretch the drop and the beginning
	# of extension, then return to real time at the strings.
	var lead:=REAR_SMASH_GUARD-SMASH_GUARD
	if t<=-REAR_SMASH_GUARD: return t+lead
	var u:=-t/REAR_SMASH_GUARD
	return t+lead*u*smoothstep(0.,.25,u)

static func jump_smash(t:float,lead:float,ready:Chain,hit:Chain,china:=false)->Chain:
	var drop_u:=Vector3(.46,.84,-.29).normalized()
	var drop_f:=Vector3(0,.195,.981).normalized()
	var cock:=deg_to_rad(84.)
	if t < -SMASH_DRIVE:
		# The elbow is already moving up and out while the strings
		# still face the net. Keep the hand behind the rising elbow.
		var outside:=Vector3(.80,.22 if china else .025,.60).normalized()
		var upper:=ready.upper.slerp(outside,smoothstep(-lead,-.16,t))
		upper=upper.slerp(drop_u,smoothstep(-.216,-SMASH_DRIVE,t))
		var u:=clampf((t+SMASH_DROP)/(SMASH_DROP-SMASH_DRIVE),0.,1.)
		u+=.60*u*(1.-u)*(1.-2.*u)
		var fold:=smoothstep(0.,1.,u)
		# Fold the hand inwards as it passes the ear. A direct arc
		# between guards would straighten the arm before the drop.
		var f:=ready.fore.slerp(drop_f,fold)
		var tuck:=sin(PI*fold)
		f=(f-Vector3(.23 if china else .40,0.,.17)*tuck*tuck).normalized()
		var back:=ready.hand_back().slerp(Vector3.RIGHT,smoothstep(.06,1.,u))
		return held(upper,f,back,lerpf(ready.fore.angle_to(ready.shaft),cock,fold),0.)

	# Lead with the upper arm. Carry the dropped hand frame along the
	# forearm arc, then pronate into the exact aimed contact frame.
	var u:=1.+t/SMASH_DRIVE
	var upper:=drop_u.slerp(hit.upper,smoothstep(-SMASH_DRIVE,-.042,t))
	var reach:=u*u*(2.55-1.55*u)
	var f:=drop_f.slerp(hit.fore,reach)
	var start:=f.cross(Vector3.BACK).normalized()
	var end:=Quaternion(hit.fore,f)*hit.hand_back()
	var spin:=start.signed_angle_to(end,f)
	var roll:=spin*(.14*reach+.86*pow(u,3.35))
	var open:=lerpf(cock,hit.fore.angle_to(hit.shaft),smoothstep(-.083,0.,t))
	return held(upper,f,start,open,roll)

# Ground strokes and the shared overhead follow-through.
static func forehand(t:float,ready:Chain,hit:Chain,kind:int,power:float,air:float,clear:=0.)->Chain:
	var jump:=kind==F.SMASH and air>0.
	var drop_u:=Vector3(.46,.84,-.29).normalized()
	# Set the upper arm at the drop. The forearm then rotates about
	# this elbow all the way through the square contact and turnover.
	if clear>0.: drop_u=drop_u.slerp(hit.upper,clear*smoothstep(-.15,-.10,t))
	var drop_f:=Vector3(0,.26,.966).normalized()
	var cock:=deg_to_rad(82.)
	if t<-.10:
		# Lead with the elbow. As the hand passes over it, turn the
		# palm towards the head before the racket drops behind the back.
		var fold:=smoothstep(-.19,-.10,t)
		var outside:=Vector3(1.,-.08,.16).normalized()
		var upper:=ready.upper.slerp(outside,fold).slerp(outside.slerp(drop_u,fold),fold)
		var f:=ready.fore.slerp(drop_f,fold)
		var back:=ready.hand_back().slerp(Vector3.RIGHT,smoothstep(-.19,-.115,t))
		return held(upper,f,back,lerpf(ready.fore.angle_to(ready.shaft),cock,fold),0.)

	var edge:=hit.hand_back()
	var tilt:=hit.fore.angle_to(hit.shaft)
	if t<0.:
		var upper:=drop_u.slerp(hit.upper,smoothstep(-.10,-.052,t))
		# Brake the grip before the hit but keep it moving forwards.
		var reach:=lerpf(smoothstep(-.10,-.008,t),1.+3.6*t,smoothstep(-.06,-.018,t))
		var f:=drop_f.slerp(hit.fore,reach)
		# Pronate throughout extension. The early turn follows the elbow,
		# then accelerates into the square face at the point of contact.
		var start:=f.cross(Vector3.BACK).normalized()
		var end:=Quaternion(hit.fore,f)*edge
		var spin:=start.signed_angle_to(end,f)
		var u:=1.+t/.10
		var roll:=spin*(.13*reach+.87*pow(u,6.1))
		# Uncock in the vertical plane before the final axial turn.
		var open:=lerpf(cock,tilt,smoothstep(-.042-.003*clear,-.005*clear,t))
		return held(upper,f,start,open,roll)

	# Continue through the shuttle on the racket side. Turn the palm
	# outwards before sweeping across the body towards the opposite hip.
	var strength:=1.08 if kind==F.DROP else lerpf(1.045,1.,power)
	var time:=t/strength
	var through:=.052
	var forward:=Vector3(0,.10,-.995).normalized()
	if kind==F.SLICE: forward=Vector3(-.24,-.075,-1.).normalized()
	# Keep the elbow at its impact direction during the turnover.
	if time<through:
		var u:=time/through
		var upper:=hit.upper
		var f:=hit.fore.slerp(forward,u*(.42+u*(1.22-.64*u)))
		f=(f-Vector3.RIGHT*.084*sin(PI*u)*smoothstep(.0,.38,u)).normalized()
		var start:=Quaternion(hit.fore,f)*edge
		var end:=Quaternion(forward,f)*Vector3.LEFT
		var spin:=start.signed_angle_to(end,f)
		var roll:=spin*u*(1.45+.10*u-.55*u*u)
		return held(upper,f,start,tilt,roll)
	var turn:=Chain.new(Vector3(.04,.58,-.81),Vector3(-.51,-.68,-.58),
		Vector3(-.31,-.91,-.29),2.3)
	var release:=.071
	var sweep_time:=minf(time,release) if jump else time
	var sweep:=turn
	if sweep_time<.098:
		var u:=(sweep_time-through)/(.098-through)
		var outside:=held(hit.upper,forward,Vector3.LEFT,tilt,0.)
		sweep=blend(outside,turn,u*(1.70-.70*u),true)
		sweep.upper=hit.upper.slerp(turn.upper,smoothstep(0.,1.,u))
	if jump:
		var drop:=jump_smash_drop(minf(t,JUMP_SMASH_RELEASE)/strength-release,sweep)
		return jump_smash_finish(t,drop,ready)
	var finish:=Chain.new(Vector3(-.45,-.23,-.84),
		Vector3(-.76,-.46,-.47),Vector3(-.32,-.94,.14),2.4)
	if time<.18: return blend(sweep,finish,smoothstep(.076,.17,time),true)
	# Let the elbow fall to the ribs without lifting the fist back to
	# chest height. The shaft follows the forearm through the low arc.
	var release_end:=.38 if kind in [F.DROP,F.SLICE] else .44
	var u:=smoothstep(.17,release_end,time)
	var result:=blend(finish,ready,u,true)
	result.upper=finish.upper.slerp(ready.upper,u*(1.+.35*(1.-u)))
	return result

static func jump_smash_drop(t:float,entry:Chain)->Chain:
	if t<=0.: return entry
	var down:=Chain.new(Vector3(.40,.05,-.92),Vector3(-.63,-.69,-.40),
		Vector3(-.36,-.93,-.08),2.3)
	var finish:=Chain.new(Vector3(-.59,-.79,-.16),Vector3(-.76,.46,-.46),
		Vector3(-.35,-.93,.06),2.4)
	# Overlap the descent and cross-body sweep for 20 ms to avoid
	# a corner in the elbow path as it passes shoulder height.
	var across:=t-.024
	if t<.034: across=.010*pow(maxf(0.,(t-.014)/.020),2.)
	var fall:=blend(entry,down,(t-across)/.024,true)
	var u:=across/.068
	return blend(fall,finish,u*(1.+u-u*u),true)

static func jump_smash_finish(t:float,drop:Chain,ready:Chain)->Chain:
	if t<=JUMP_SMASH_RELEASE: return drop
	# One short coast to the outside of the left knee, without a hold.
	var coast:=1./60.
	var low:=Chain.new(Vector3(.08,-.55,-.83),Vector3(-.68,-.41,-.58),
		Vector3(-.31,-.95,-.03),2.4)
	var elapsed:=t-JUMP_SMASH_RELEASE
	if elapsed<coast:
		var u:=elapsed/coast
		return blend(drop,low,u*(2.-u),true)
	# Lead the return with the upper arm and let the wrist open so the
	# racket head comes up without a second sweep across the body.
	var rise:=smoothstep(coast,.265,elapsed)
	var guard:=blend(low,ready,rise,true)
	if rise>0. and rise<1.:
		guard.upper=low.upper.slerp(ready.upper,rise*(1.+.65*(1.-rise)))
		guard.shaft=guard.shaft.slerp(guard.fore,.65*sin(PI*rise))
	return guard

static func family(p:Vector3,kind:int)->int:
	if kind>=F.SERVE: return SERVICE
	if kind in [F.CROSS,F.NET,F.BLOCK,F.PUSH]: return TOUCH
	if kind in [F.KILL,F.DRIVE]: return FLAT
	if kind==F.HIGH_LIFT: return UNDER
	if p.y>F.OVERHEAD_HEIGHT: return OVERHEAD
	return UNDER if p.y<1.18 or kind==F.LIFT else FLAT

static func blend(a:Chain,b:Chain,t:float,keep_grip:=false)->Chain:
	if t<=0.: return a
	if t>=1.: return b
	var shaft:=a.shaft.slerp(b.shaft,t).normalized()
	var fore:=a.fore.slerp(b.fore,t).normalized()
	if keep_grip:
		# Interpolate wrist opening and roll separately. The shaft must
		# never cross the forearm axis when changing sides.
		var x0:=Quaternion(a.fore,fore)*a.hand_back()
		var x1:=Quaternion(b.fore,fore)*b.hand_back()
		var back:=x0.rotated(fore,x0.signed_angle_to(x1,fore)*t)
		var tilt:=lerpf(a.fore.angle_to(a.shaft),b.fore.angle_to(b.shaft),t)
		shaft=fore.rotated(back,tilt)
	return Chain.new(a.upper.slerp(b.upper,t),fore,shaft,lerpf(a.twist,b.twist,t))

# Solve the contact triangle in an arm-local frame. Bend the elbow and wrist
# together as available reach changes. At a 1.138 m overhead reach the
# interior angles are about 160 and 147 degrees respectively.
static func impact(line:Vector3,h:int,style:int,flare:=0.)->Chain:
	var d:=line.length()
	var axis:=line.normalized() if d>.0001 else Vector3.UP
	var overhead:=style==OVERHEAD
	var across:=Vector3(.86*h,0,.68) if overhead else Vector3(.87*h,.6,.28)
	if overhead and h<0: across=Vector3(.96,0,1.70)
	if style in [UNDER,TOUCH,SERVICE]: across=Vector3(.72*h,-.78,.15)
	if style==SERVICE: across=Vector3(-1,-.35,-.2)
	var tangent:=across.slide(axis)
	if tangent.length_squared()<.001: tangent=Vector3.UP.slide(axis)
	tangent=tangent.normalized()
	if not overhead or d<.78:
		# For compact strokes place the elbow first. Intersect its reach
		# sphere with the desired forearm-to-racket triangle at the ball.
		var span:=lerpf(.79+.16*(d-.77),.710+.44*(d-.90),flare)
		span=clampf(span,absf(d-UPPER)+.0001,minf(d+UPPER,FOREARM+LENGTH)-.0001)
		var c:=clampf((d*d+UPPER*UPPER-span*span)/maxf(.00001,2*d*UPPER),-1.,1.)
		# For a side drive let the elbow lead out from the shoulder.
		# Keep the normal low elbow for body blocks and low pickups.
		var pole:=Vector3(.40*h,-1.,-.26).lerp(Vector3(0.,-.55,.83),flare).slide(axis)
		if pole.length_squared()<.0001: pole=tangent
		var upper:=axis*c+pole.normalized()*sqrt(maxf(0.,1.-c*c))
		var ray:=line-upper*UPPER
		var along:=(span*span+LENGTH*LENGTH-FOREARM*FOREARM)/(2*span*LENGTH)
		var bend_dir:=Vector3(.86*h,.76 if style==FLAT else .44,.21)
		if style==SERVICE: bend_dir=Vector3(-1.,-.13,.15)
		var normal:=bend_dir.slide(ray.normalized())
		if normal.length_squared()<.0001: normal=Vector3.UP.slide(ray.normalized())
		var shaft:=ray.normalized()*along+normal.normalized()*sqrt(maxf(0.,1.-along*along))
		return Chain.new(upper,ray-shaft*LENGTH,shaft,0.)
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
	return Chain.new(rotate*u,rotate.y,shaft,0.)

# High serve in player space. The open hand releases the cork while
# the racket is still high behind the right shoulder.
const SERVE_DRAW=.135
const SERVE_SWING=.25
const SERVE_PRESENT=Vector3(.39,1.36,-.71)
const SERVE_CONTACT=Vector3(.635,.575,-.78)

static func serve_impact(line:Vector3,outgoing:Vector3)->Chain:
	# The elbow leads beside the hip. Close the wrist/shaft triangle
	# on the cork and rotate its plane towards the intended launch.
	var upper:=Vector3(.46,-.88,-.055).normalized()
	var ray:=line-UPPER*upper
	var span:=ray.length()
	if span<=LENGTH-FOREARM or span>=LENGTH+FOREARM:
		return impact(line,1,SERVICE)
	var axis:=ray/span
	var face:=Vector3(0,-.77,.64) if outgoing.is_zero_approx() else -outgoing
	var tangent:=face.cross(axis).normalized()
	var c:=(span*span+LENGTH*LENGTH-FOREARM*FOREARM)/(2.*span*LENGTH)
	var shaft:=axis*c+tangent*sqrt(maxf(0.,1.-c*c))
	return Chain.new(upper,ray-LENGTH*shaft,shaft,0.)

static func high_serve(t:float,ready:Chain,hit:Chain,draw:float)->Chain:
	# Head lags the shoulder and then the grip. Around contact the
	# shaft passes through the bottom of its arc without a pause.
	var open:=Chain.new(Vector3(.55,-.16,.83),Vector3(.31,-.04,.95),Vector3(-.10,.82,.56),-.4)
	if t<=-.18:
		open.upper=open.upper.slerp(Vector3(.64,.04,.77).normalized(),smoothstep(-.25,-.18,t))
		return blend(ready,open,draw,true)
	open.upper=Vector3(.64,.04,.77).normalized()
	var trail:=Chain.new(Vector3(.49,-.71,.51),Vector3(.31,-.83,.46),Vector3(.20,.12,.97),-.65)
	if t<-.094:
		var u:=(t+.18)/.086
		return blend(open,trail,u*u*(1.76-.76*u),true)
	var low:=Chain.new(Vector3(.52,-.84,.20),Vector3(.11,-.82,-.54),Vector3(.49,-.50,.71),-.84)
	# A higher feed folds the elbow more. Start the turn earlier so
	# the palm can roll into that plane without snapping at contact.
	var release:=lerpf(.045,.075,smoothstep(-.30,.11,hit.fore.y))
	if t< -release: return blend(trail,low,(t+.094)/(.094-release),true)
	if t<0.:
		var u:=(t+release)/release
		return blend(low,hit,u*(.79+.21*u),true)
	var through:=Chain.new(Vector3(.27,-.56,-.78),Vector3(-.04,.02,-1.),Vector3(.56,.58,-.60),.55)
	if t<.052:
		var u:=t/.052
		return blend(hit,through,u*(1.6-.6*u),true)
	var finish:=Chain.new(Vector3(-.32,.085,-.945),Vector3(-.86,.51,.06),Vector3(-.27,.44,.86),.84)
	if t<.205:
		var u:=(t-.052)/.153
		return blend(through,finish,u*(1.+u-u*u),true)
	var lower:=Chain.new(Vector3(.30,-.78,-.55),Vector3(-.46,.22,-.86),Vector3(-.56,.81,-.17),.12)
	if t<.354: return blend(finish,lower,smoothstep(.205,.354,t),true)
	return blend(lower,ready,smoothstep(.354,.49,t),true)

# Forehand drive. The racket is carried by the thumb web through the
# entire roll. The shoulder opens before the hand turns over.
static func forehand_drive(t:float,ready:Chain,hit:Chain,power:float)->Chain:
	var upper:=Vector3(.98,-.065,.17).normalized()
	var lift:=Vector3(0.,.52,-.85).slide(upper).normalized()
	var bend:=deg_to_rad(50.) # 130 degrees inside the elbow
	var fore:=upper*cos(bend)+lift*sin(bend)
	var cock:=deg_to_rad(53.)
	var upright:=held(upper,fore,fore.cross(Vector3.UP),cock,0.)
	if t<-.112:
		return lift_guard(ready,upright,smoothstep(-.19,-.112,t))
	# The grip rotates with the forearm around a planted elbow.
	var lag:=lerpf(1.50,1.69,power)
	var spin:=-lerpf(.86,1.,power)
	var release:=.050
	var through:=.056
	if t < -release:
		var loaded:=axial(hit,lag)
		return lift_guard(upright,loaded,smoothstep(-.112,-release,t))
	if t<0.:
		var u:=1.+t/release
		return axial(hit,lag*(1.-u*u))
	var post:=clampf(t/through,0.,1.)
	var turn:float=spin*(1.-pow(1.-post,3.8))
	var outside:=axial(hit,turn)
	if t<=through: return outside
	# The shoulder sweeps left only after pronation stops.
	var finish:=Chain.new(Vector3(.13,-.38,-.92),Vector3(-.64,.11,-.76),
		Vector3(-.97,.18,-.10),1.)
	if t<.167: return blend(outside,finish,smoothstep(through,.167,t),true)
	return blend(finish,ready,smoothstep(.167,.43,t),true)

static func axial(hit:Chain,angle:float)->Chain:
	return Chain.new(hit.upper,hit.fore,hit.shaft.rotated(hit.fore,angle),-angle)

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
		F.CLEAR,F.FLAT_CLEAR:
			travel=Vector3(-.18*h,.67,-1.)
			amount=.91
		F.DROP:
			travel=Vector3(-.58*h,-.18,-1.)
			amount=.58
			roll=1.22
		F.SLICE:
			travel=Vector3(-.85*h,-.46,-1.)
			amount=.72
			roll=1.12
		F.DRIVE:
			travel=Vector3(-.35*h,.05,-1.)
			amount=.59
		F.PUSH:
			travel=Vector3(-.08*h,.12,-1.)
			amount=.31
			roll=.42
		F.KILL:
			travel=Vector3(-.1*h,-.87,-1.)
			amount=.48
		F.LIFT,F.HIGH_LIFT,F.SERVE:
			travel=Vector3(-.16*h,1.23,-1.)
			amount=.61 if kind==F.SERVE else .72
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
	if style==SERVICE:
		var arm:=-amount*.90*pre*(1.+pre-pre*pre)+amount*.48*sin(post*PI*.5)
		var lag:float=-amount*1.82*(1.-pow(1.-pre,1.88))+amount*1.23*(1.-pow(1.-post,2.42))
		var spin:float=-amount*roll*1.21*(1.-pow(1.-pre,2.25))+amount*roll*.86*(1.-pow(1.-post,2.25))
		return Chain.new(hit.upper,hit.fore.rotated(axis,arm),hit.shaft.rotated(axis,lag),spin)
	var wind:=amount*roll*(1.63 if back else 1.45)
	if t<0.:
		# Extend about a stationary elbow while rotating the forearm.
		var hinge:=-amount*(1.69 if high and back else .90)
		var arm:=hinge*pre*(1.+pre-pre*pre)
		var f:=hit.fore.rotated(axis,arm)
		var edge:=Quaternion(hit.fore,f)*hit.hand_back()
		var angle:=hit.fore.angle_to(hit.shaft)
		var roll_in:=pre*(2.-pre)
		return held(hit.upper,f,edge,angle,h*wind*roll_in)
	if back:
		# A short, damped stop, followed by a small elastic return.
		var u:=minf(t/.023,1.)
		var brake:float=(1.-pow(1.-u,3.))-.10*smoothstep(.023,.042,t)
		return axial(hit,minf(.49,amount*roll*.55)*brake)
	return axial(hit,-amount*roll*.94*(1.-pow(1.-post,2.6)))

# The elbow starts close to the waist. The shoulder lifts first,
# then the forearm opens and the racket head trails behind the hand.
static func takeoff(ready:Chain,weight:float,elapsed:float,t:float)->Chain:
	var inward:=asin(.025)
	var lift:=smoothstep(-.39,-SMASH_GUARD,t)
	var pitch:=Basis(Vector3.RIGHT,lerpf(carry_pitch(inward),SET_PITCH,lift))
	var low:=Chain.new(Vector3(.30,-.952,.05),Vector3(.26,.53,-.81),
		pitch*Vector3.UP.rotated(Vector3.BACK,inward),-.30)
	var phase:=elapsed/maxf(.20,elapsed-t)
	var high:=raised_guard()
	var rising:=blend(low,high,maxf(smoothstep(.06,.54,phase),lift),true)
	rising.upper=low.upper.slerp(high.upper,maxf(smoothstep(-.118,.57,phase),smoothstep(-.40,-.165,t)))
	return blend(ready,rising,weight,true)

static func sample(style:int,h:int,t:float,ready:Chain,hit:Chain,effort:float,kind:int,reach_early:=false)->Chain:
	if reach_early and t<-.047:
		# Extend toward the incoming shuttle before the final forearm turn.
		# Keep the same elbow and racket frame at the start of the whip.
		var loaded:=whip(hit,h,style,kind,-.047,effort)
		return blend(ready,loaded,smoothstep(-.31,-.047,t),true)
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
				Vector3(.74,.64,-.22),-.8)
			if back:
				load=Chain.new(Vector3(-.44,-.54,-.76),Vector3(.18,.4,-.96),
					Vector3(.65,.74,-.09),.79)
			if style in [UNDER,SERVICE]:
				load=Chain.new(Vector3(.62*h,-.82,.14),Vector3(-.12*h,-.41,-.90),
					Vector3(.83*h,-.59,.14),-.67*h)
			if style==TOUCH or kind in [F.SHORT,F.KILL]:
				# Meet the shuttle in front with no loop behind the head.
				return blend(ready,lag,smoothstep(-.19,start,t),true)
			if t<-.096: return blend(ready,load,smoothstep(-.19,-.096,t),true)
			return blend(load,lag,smoothstep(-.096,start,t),true)
		var drop:=Chain.new(Vector3(-.60,.59,.57),Vector3(.63,-.46,.87),
			Vector3(.14,-.93,.34),1.14)
		if kind==F.DROP: drop=blend(drop,ready,.24)
		# Start turning the angled strings earlier on a backhand slice.
		var folded:=-.121 if kind==F.SLICE else -.108
		if t<folded: return blend(ready,drop,smoothstep(-.19,folded,t),true)
		return blend(drop,lag,smoothstep(folded,start,t),true)
	var through:=whip(hit,h,style,kind,end,effort)
	if back:
		# Fold towards guard after braking without a second sweep.
		return blend(through,ready,smoothstep(.063,.325,t),true)
	var finish:Chain
	if kind==F.CROSS:
		var sweep:=Basis(Vector3.UP,.51*h)
		finish=Chain.new(through.upper,sweep*through.fore,sweep*through.shaft,
				through.twist+.38*h)
	elif style==TOUCH or kind==F.SHORT:
		finish=blend(through,ready,.08 if kind==F.NET else .24)
	elif kind==F.KILL:
		finish=Chain.new(Vector3(.45*h,-.38,-.81),Vector3(-.17*h,.07,-1),
			Vector3(-.24*h,-.64,-.74),.43*h)
	elif kind==F.DRIVE:
		finish=Chain.new(Vector3(-.35*h,-.35,-.85),Vector3(-.66*h,.18,-.74),
			Vector3(-.84*h,.26,-.48),.58*h)
	elif style in [UNDER,SERVICE]:
		finish=Chain.new(Vector3(.32*h,-.68,-.64),Vector3(-.18,.4,-.9),
			Vector3(-.65*h,.71,-.35),.67*h)
	elif high:
		finish=Chain.new(Vector3(-.90,-.12,-.4),Vector3(-.63,.75,.16),
			Vector3(-.52,.66,.54),-.64)
	else:
		finish=Chain.new(Vector3(-.84,-.39,-.42),Vector3(-.36,.48,-.81),
			Vector3(-.56,.6,-.58),-.66)
	var stop:=lerpf(.185,.225,effort)
	if style==TOUCH or kind==F.SHORT: stop=.11
	elif kind in [F.KILL,F.DRIVE]: stop=.145
	if t<stop: return blend(through,finish,smoothstep(end,stop,t),true)
	# Blocks and drives need the hand back in front for the counter.
	# Allow a longer release on the lift or a service follow-through.
	var settle:=.49
	if style==TOUCH: settle=.32 if kind==F.BLOCK else .36
	elif kind in [F.DRIVE,F.KILL]: settle=.38
	return blend(finish,ready,smoothstep(stop,settle,t),true)
