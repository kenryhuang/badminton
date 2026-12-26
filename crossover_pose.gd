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

# The walk already alternates support on the physical skeleton.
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
	var lift:=-.018*cos(TAU*(u+.055))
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
	# Interpolate the stance, not the oscillation. The first push
	# still needs its apex while both shoes are gathering in flight.
	var running:float=r.base_height-depth
	var entry:float=clampf(r.entry_hip.y,.82,.878)
	var base:=lerpf(entry,running,smoothstep(.45,.96,p))
	var height:=lerpf(r.entry_hip.y,base+lift*stride,smoothstep(.0,.23,p))
	body.y+=height-hip.y
	body*=chasse_flex
	# Ease out of the striking stance across the first push, before
	# switching fully to the running supports. Leave the racket pinned.
	var carry:=1.-push
	# Follow-through already lowered the pelvis. Transfer directly
	# from that loaded height, without dipping a second time as the
	# striking pose fades out of the underlying skeleton.
	body+=W.flat(r.entry_hip-hip)*(.18*carry*released)
	if p<.34:
		body.y=height-hip.y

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
	if rear_pass:
		# The rig already carries the knee around with the instep.
		# Correct only a close shin pass, not every overlap in projection.
		var knee_l:Vector3=a.rig.get_bone_global_pose(a.bones.CalfL).origin
		var knee_r:Vector3=a.rig.get_bone_global_pose(a.bones.CalfR).origin
		var near:=Geometry3D.get_closest_points_between_segments(left,knee_l,right,knee_r)
		var gap_3d:=near[0].distance_to(near[1])
		open*=.42*(1.-smoothstep(.085,.18,gap_3d))
		twist*=.25

static func sample(a):
	if a.dive!=null or a.position.y>.001: return null
	var r=a.recovery
	if r.active:
		if r.closing:
			if r.cross_pose==null or r.close_age>=r.close_span: return null
			return r.cross_pose.blend(new(),smoothstep(0.,.80,r.close_age/r.close_span))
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
		if r.walking: return null
		var pose=new()
		pose.chasse_balance(a,r)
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
