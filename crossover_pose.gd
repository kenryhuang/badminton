extends RefCounted
## Pose offsets for the display skeleton only. The movement solver retains
## its own footprints, support tests, root trajectory and contact clock.
const W=preload("res://footwork.gd")
var shift:=[Vector3.ZERO,Vector3.ZERO]
var yaw:=Vector2.ZERO
var tuck:=Vector2.ZERO
var open:=0.
var flex:=0.
var chasse_flex:=0.
var body:=Vector3.ZERO
var roll:=0.
var twist:=0.
var knee:=0.

func blend(other,t:float):
	var result=new()
	for i in 2: result.shift[i]=shift[i].lerp(other.shift[i],t)
	result.yaw=yaw.lerp(other.yaw,t)
	result.tuck=tuck.lerp(other.tuck,t)
	result.open=lerpf(open,other.open,t)
	result.knee=lerpf(knee,other.knee,t)
	result.flex=lerpf(flex,other.flex,t)
	result.chasse_flex=lerpf(chasse_flex,other.chasse_flex,t)
	result.body=body.lerp(other.body,t)
	result.roll=lerpf(roll,other.roll,t)
	result.twist=lerpf(twist,other.twist,t)
	return result

# Each intermediate landing is a fixed point in court space. Offset that
# point throughout support and interpolate only while the shoe is airborne.
func return_step(r):
	var amount:=smoothstep(.38,.72,r.axis.x*r.lead)
	var pair:=mini(floori(r.progress),r.pairs-1)
	var phase:float=r.progress-pair
	var lead:=1 if r.lead>0 else 0
	var trail:=1-lead
	var last:bool=pair==r.pairs-1
	var lane:Vector3=Vector3(-r.axis.z,0.,r.axis.x)*r.lead
	var stride:=minf(.09,r.span*.075)
	var front:Vector3=r.axis*stride-lane*.14-r.lane*(r.lead*.105)
	var rear:Vector3=-r.axis*stride+lane*.17+r.lane*(r.lead*.105)
	# When the struck-side shoe started behind the hip on a diagonal
	# return, its heel occupies the usual passing lane. Delay the lead
	# shoe's lateral sweep until it has gone around the new support.
	var late:=smoothstep(.02,.30,r.start[lead].z)*smoothstep(.12,.55,-r.axis.z)
	var diagonal:=smoothstep(.34,.71,-r.axis.z)
	var first:=rear+Vector3(r.lead*.11,0.,.18*late)*diagonal
	rear.z+=.09*diagonal
	var back_start:=minf(.22,r.start[lead].z)
	first.z+=maxf(0.,back_start+.035)*smoothstep(-.6,0.,r.axis.z)
	# On a short return the first footprint can otherwise sit directly
	# on the supporting heel. Give that crossing a little more width.
	var room:float=r.lead*(r.axis.x*r.span*.56-r.lane.x*r.lead*.105+first.x-r.start[lead].x)
	first.x+=r.lead*clampf(.235-room,0.,.16)*smoothstep(.70,.95,absf(r.axis.x))
	var lead_step:=smoothstep(.37,.93,phase)
	var pass_step:=smoothstep(-.15 if pair>0 else 0.,.42,phase)
	var gather:=smoothstep(.79,1.,phase) if last else 0.
	var stance:=lerpf(0. if pair==0 else 1.,0. if last else 1.,lead_step)
	shift[lead]=front*stance*amount
	var from:=Vector3.ZERO if pair==0 else (first if pair==1 else rear)
	var to:=first if pair==0 else rear
	var passing:=from.lerp(to,pass_step)
	if last: passing*=1.-gather
	else: passing=passing.lerp(rear,smoothstep(.85,1.42,phase))
	shift[trail]=passing*amount
	# The heel rises before the ankle passes the other shoe. The toes
	# turn out of the way, then settle flat before transferring weight.
	var u:=inverse_lerp(.37,.93,phase)
	var v:=inverse_lerp(0. if pair==0 else -.15,.42,phase)
	if not last and phase>.85: v=inverse_lerp(.85,1.42,phase)
	var arc:=smoothstep(.02,.53,v)*(1.-smoothstep(.53,1.,v))
	var clear:=smoothstep(.02,.46,u)*(1.-smoothstep(.46,.97,u))
	shift[trail]+=(Vector3.UP*.071+lane*.08)*arc*amount
	if pair==0 and phase<.42:
		var sweep:=smoothstep(0.,.52,v)*(1.-smoothstep(.69,1.,v))
		shift[trail]+=Vector3.BACK*sweep*amount*clampf(back_start+.02,.05,.23)
	shift[lead]+=(Vector3.UP*.015-lane*.062)*clear*amount
	if pair==0:
		shift[lead]+=Vector3(-r.lead*.13,.055,-.25)*late*clear*amount
		if phase<.42:
			shift[trail]+=Vector3(.12*r.lead*diagonal,.11*late,.30*late)*arc*amount
	tuck[trail]=arc*amount
	tuck[lead]=clear*amount*.35
	yaw[lead]=-.28*r.lead*amount*maxf(stance,clear)
	var placed:=pass_step*(1.-gather)
	if pair>0: placed=1.-gather
	yaw[trail]=r.lead*amount*(.34*placed+.18*arc)
	var load:=smoothstep(.04,.34,phase)*(1.-smoothstep(.44,.82,phase))
	open=amount*load
	flex=amount*smoothstep(.02,.30,r.progress)*(1.-smoothstep(r.pairs-.19,r.pairs,r.progress))
	twist=r.lead*(.40-.56*r.axis.z)*open
	if pair==0: twist+=r.lead*.42*late*open
	knee=r.lead*(.44-.38*r.axis.z)
	if pair==0: knee+=.77*r.lead*late

# Chasse only. Move with the planted shoe, then carry momentum toward
# the next landing. Crossovers keep their independent pelvis motion.
func chasse_balance(a,r):
	var p:float=r.progress
	var u:=fposmod(p,1.)
	var lead:=1 if r.lead>0 else 0
	var trail:=1-lead
	var front:Vector3=r.shoes[lead]
	var back:Vector3=r.shoes[trail]
	# Trail pushes through .23, lead takes the landing at .68 and
	# yields to the gathering shoe at the end of the cycle.
	var on_lead:=smoothstep(.25,.74,u)*(1.-smoothstep(.76,1.,u))
	# Peak between toe-off and landing. Absorb the first contact before
	# the trailing shoe gathers so the next push starts from a soft knee.
	var lift:=-.016*cos(TAU*(u+.035))
	# Give the follow-through priority while it still drives the torso.
	var released:=smoothstep(.14,.225,a.strike_age)
	var push:=smoothstep(0.,.34,p)
	chasse_flex=push*(1.-smoothstep(r.pairs-.29,r.pairs,p))
	var support:=W.flat(back.lerp(front,on_lead))
	var stride:=smoothstep(.38,1.21,r.span)
	body+=support.limit_length(.36)*.078
	roll=(on_lead-.5)*r.lead*.052*chasse_flex
	var hip:Vector3=a.rig.get_bone_global_pose(a.bones.Hip).origin
	# Long returns need room for the trailing leg before the feet close.
	# Spread this flexion over the whole stride instead of sinking at reach.
	var reach:=smoothstep(.94,1.30,r.span)
	body+=W.flat((front+back)*.5-hip).limit_length(.22)*(.34*reach)
	# The follow-through already supplies the bend on the first push.
	var depth:=.013+.012*stride+.022*reach*smoothstep(.30,.42,a.strike_age)
	var height:float=r.base_height-depth+lift*stride
	body.y+=height-hip.y
	body*=chasse_flex
	# Ease out of the striking stance across the first push, before
	# switching fully to the running supports. Leave the racket pinned.
	var carry:=1.-push
	# Follow-through already lowered the pelvis. Transfer directly
	# from that loaded height, without dipping a second time as the
	# striking pose fades out of the underlying skeleton.
	var inherited:=lerpf(r.entry_hip.y,height,smoothstep(.08,.61,p))
	body+=W.flat(r.entry_hip-hip)*(.18*carry*released)
	if p<.61:
		body.y=inherited-hip.y

# In the approach the hips can already be side-on. Measure the pass in
# the pelvis frame so a running stride toward the net stays a running stride.
func approach(a,axis:Vector3,weight:float,rear_pass:=false):
	var left:Vector3=a.rig.get_bone_global_pose(a.bones.ShoeL).origin
	var right:Vector3=a.rig.get_bone_global_pose(a.bones.ShoeR).origin
	var across:Vector3=a.rig.get_bone_global_pose(a.bones.ThighR).origin-a.rig.get_bone_global_pose(a.bones.ThighL).origin
	across=W.flat(across).normalized()
	var back:=across.cross(Vector3.UP)
	var lateral:=axis.dot(across)
	var gap:=(right-left).dot(across)
	open=weight*smoothstep(.28,.78,absf(lateral))*(1.-smoothstep(-.03,.42,gap))
	# The retreat already turns the hips over the support and folds the
	# shin. Only add the clearance still needed between the two ankles.
	twist=(.11 if rear_pass else .23)*signf(lateral)*open
	knee=atan2(-across.z,across.x)+.49*signf(lateral)
	if rear_pass: knee+=.24*smoothstep(.35,.70,axis.x)
	var lead:=1 if lateral>0. else 0
	var trail:=1-lead
	var shoe:=left if trail==0 else right
	var other:=right if trail==0 else left
	var swing:=smoothstep(.008,.125,shoe.y-W.FLOOR)
	var window:=1.-smoothstep(.10,.48,absf(gap))
	var arc:=open*swing*window
	var depth:=(shoe-other).dot(back)
	var lift:=.012 if rear_pass else .041
	# The rear stride already has its own passing lane in court space.
	var clearance:=clampf(.19-depth,0.,.065) if rear_pass else clampf(.37-depth,.045,.30)
	shift[trail]=back*clearance*arc+Vector3.UP*(lift*arc)
	tuck[trail]=arc
	yaw[trail]=.18*signf(lateral)*arc
	yaw[lead]=-.13*signf(lateral)*open*smoothstep(.04 if rear_pass else .01,.12,other.y-W.FLOOR)

static func sample(a):
	if a.dive!=null or a.position.y>.001: return null
	var r=a.recovery
	if r.active:
		if r.interrupted:
			if r.cross_pose==null: return null
			var pose=r.cross_pose.blend(new(),r.settle)
			# Keep the weight-bearing shoe pinned to the floor until the
			# next split. Only the swinging foot can settle in a new place.
			for i in 2:
				if r.flight[i]==0.:
					pose.shift[i]=r.cross_pose.shift[i]
					pose.yaw[i]=r.cross_pose.yaw[i]
			return pose
		if r.settle>0.: return null
		var pose=new()
		if r.crossing: pose.return_step(r)
		else: pose.chasse_balance(a,r)
		return pose
	var adj=a.adjustment
	if adj!=null and a.adjustment_weight>0. and adj.pattern==W.CROSSOVER and not adj.path.left_pivot:
		var pose=new()
		pose.approach(a,adj.offset.normalized(),a.adjustment_weight)
		return pose
	var w=a.footwork
	if w.active and w.start_cross!=null and w.age<w.split_time:
		return w.start_cross.blend(new(),w.opening_mix)
	# Sideways strides already keep separate lanes through the crossing.
	# A second shoe sweep here would drag the heel across the planted foot.
	if w.lateral_pass: return null
	if w.active and not w.struck and w.pattern in [W.CROSSOVER,W.CHASSE_CROSS] and w.distance>0. and not w.defense and not w.china_jump and w.finish<1.:
		var pose=new()
		pose.approach(a,w.route,a.foot_mix*(1.-w.finish)*(1.-w.lunge),w.long_cross or w.left_cross)
		return pose
	return null
