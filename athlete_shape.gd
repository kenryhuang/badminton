extends Skeleton3D
## Display-only retargeting. Joint transforms are in player space so
## stretching one segment never scales the shoes or grip. Only the
## muscle leaves inherit the fitted segment transform.
## The mesh retains its original inverse binds. The motion skeleton stays
## authoritative for the shuttle, footwork, racket attachment and replay.
const ANKLE:=.11
const HIP:=.95
const HEAD:=1.54
const CROWN:=1.799
const SHOULDER:=.231
const FINGERS:=.171
const UPPER:=.34
const LOWER:=.29
const MUSCLES:=["UpperMuscle","Triceps","Forearm","Quad","Hamstring","Gastroc"]
const Crossover=preload("res://crossover_pose.gd")
## Swing effort, knee drive and forefoot push. Independent of render rate.
var activation:=Vector3.ZERO
var leg_extension:=0.
# Left/right sleeve tension and left/right hip compression.
var drape:=Vector4.ZERO
var clothing:MeshInstance3D
var cross_pose:Crossover
var source:Skeleton3D
var ids:Dictionary
var original:Array[Transform3D]=[]
var motion_ids:=PackedInt32Array()
var floor_offset:=0.
var leg_scale:=1.
var trunk:=1.
var skull:=1.
var girth:=1.
var chest:=1.
var waist:=1.
var shoulders:=1.
var hand:=1.
var arm_scale:=1.
var neck:=1.

func _init(control:Skeleton3D,indices:Dictionary):
	name="PlayerShape"
	source=control
	ids=indices
	for i in source.get_bone_count():
		add_bone(source.get_bone_name(i))
		motion_ids.append(i)
		set_bone_rest(i,source.get_bone_global_rest(i))
	for side in ["L","R"]:
		for group in MUSCLES:
			var id:int=ids[group+side]
			motion_ids.remove_at(motion_ids.find(id))
			set_bone_parent(id,source.get_bone_parent(id))
			set_bone_rest(id,Transform3D.IDENTITY)
	original.resize(get_bone_count())
	control.add_child(self)
	for part in control.get_children():
		if part is MeshInstance3D and part.skin!=null:
			part.skeleton=part.get_path_to(self)
			clothing=part

func configure(height:float,kg:float,span:float,legs:float):
	# Legacy scenes can override height alone, beyond the editor limits.
	legs=clampf(legs,.48*height-.005,.57*height+.005)
	var stature:=height/1.80
	# Approximate sectional area from volume / length. Keep the skull,
	# hands and joint widths much less dependent on mass than muscle.
	var size:=clampf(sqrt((kg/72.)/stature),.76,1.27)
	girth=1.+1.18*(size-1.)
	chest=1.+.95*(size-1.)
	waist=1.+.72*(size-1.)
	skull=1.+.24*(stature-1.)
	neck=1.+.55*(stature-1.)
	hand=1.+.45*(stature-1.)
	leg_scale=(legs-ANKLE)/(HIP-ANKLE)
	trunk=(height-legs-(CROWN-HEAD)*skull-.07*neck)/.52
	# Half a fingertip span includes half the shoulder girdle, both
	# arm segments and the open hand. The grip is partway along the hand.
	var half_width:=.197*(.55*stature+.45*chest)
	shoulders=half_width/SHOULDER
	arm_scale=(span*.5-half_width-FINGERS*hand)/(UPPER+LOWER)

func put(id:int,p:Vector3,scale:Vector3,turn:=Basis.IDENTITY):
	var rot:=turn*original[id].basis
	set_bone_pose(id,Transform3D(rot.scaled_local(scale),p))

# Preserve the original plane of flexion. Transport the pole along with
# the limb to avoid selecting the other elbow or knee solution at a turn.
func hinge(a:Vector3,b:Vector3,c:Vector3,start:Vector3,end:Vector3,upper:float,lower:float,bend_weight:=0.)->Vector3:
	var axis:=end-start
	var length:=axis.length()
	var ratio:=upper/(upper+lower)
	if length<.001 or length>=upper+lower: return start.lerp(end,ratio)
	axis/=length
	var old:=(c-a).normalized()
	var pole:=(b-a).slide(old)
	if pole.is_zero_approx(): return start.lerp(end,ratio)
	var along:=(upper*upper-lower*lower+length*length)/(2.*length)
	var offset:=sqrt(maxf(0.,upper*upper-along*along))
	# At full extension the bend plane is undefined. Fade the bend
	# with the source pose so a tiny sign change cannot flip the joint.
	offset=lerpf(minf(offset,pole.length()*1.35),offset,bend_weight)
	return start+axis*along+Quaternion(old,axis)*pole.normalized()*offset

func turn_to(from:Vector3,to:Vector3)->Basis:
	if from.length_squared()<.000001 or to.length_squared()<.000001: return Basis.IDENTITY
	return Basis(Quaternion(from.normalized(),to.normalized()))

# Restore volume on the compressed side of a bend. Expand from the
# outside of the joint so the bony tip stays on its original arc.
func fit_bend(id:int,start:Vector3,joint:Vector3,end:Vector3,turn:Basis,width:float,length:float,radius:float):
	var frame:=turn*original[id].basis
	var inside:=(start-joint).normalized()+(end-joint).normalized()
	var flex:=frame.transposed()*inside
	var amount:=.12+.021*flex.length_squared()
	var fill:=amount*flex.length_squared()
	var offset:=inside.normalized()*radius*width*fill
	var size:=Vector3(width*(1.+amount*flex.x*flex.x),length*(1.-.88*fill),width*(1.+amount*flex.z*flex.z))
	put(id,joint+offset,size,turn)

# A negative amount lengthens the belly. Keep the local determinant at
# one and move the peak slightly towards the origin during shortening.
# The baked weights taper to zero at the tendons and garment edges.
func contract(id:int,peak:float,amount:float,offset:float):
	var width:=1.+.068*amount
	var depth:=1.+.108*amount
	var length:=1./(width*depth)
	var centre:=Vector3(0,peak*(1.-length)-.006*amount,offset*amount)
	set_bone_pose(id,Transform3D(Basis.from_scale(Vector3(width,length,depth)),centre))

func fit_leg(side:String,hip:Vector3,pelvis:Basis):
	var t:int=ids["Thigh"+side]
	var c:int=ids["Calf"+side]
	var foot:int=ids["Shoe"+side]
	var root:=original[t].origin
	var knee:=original[c].origin
	var ankle:=original[foot].origin
	var start:=hip+pelvis*(root-original[ids.Hip].origin)*waist
	var i:=1 if side=="R" else 0
	var plant:=ankle
	var shoe_turn:=Basis.IDENTITY
	if cross_pose!=null:
		plant+=cross_pose.shift[i]
		var heading:=Basis(Vector3.UP,cross_pose.yaw[i])
		var roll:=Basis(original[foot].basis.x,-.22*cross_pose.tuck[i])
		shoe_turn=heading*roll
	var bend:=cross_pose.chasse_flex if cross_pose!=null else 0.
	var scale_leg:=leg_scale
	if leg_extension>0.:
		# Match the source angle during the vertical smash. Scaling both
		# segments by the hip-to-ankle ratio keeps short legs from locking.
		scale_leg=lerpf(leg_scale,start.distance_to(plant)/root.distance_to(ankle),leg_extension)
	var joint:=hinge(root,knee,ankle,start,plant,.42*scale_leg,.42*scale_leg,bend)
	if cross_pose!=null:
		var axis:=(plant-start).normalized()
		var pole:=(joint-start).slide(axis)
		var heading:=cross_pose.twist+(-.36 if i==1 else .36)+cross_pose.knee
		var toward:=Vector3.FORWARD.rotated(Vector3.UP,heading).slide(axis)
		var angle:=pole.signed_angle_to(toward,axis)
		joint=start+(joint-start).rotated(axis,angle*cross_pose.open)
	var thigh:=turn_to(knee-root,joint-start)
	var shin:=turn_to(ankle-knee,plant-joint)
	var width:=lerpf(1.,girth,.84)
	var thigh_size:=Vector3(width,start.distance_to(joint)/.42,girth)
	put(t,start,thigh_size,thigh)
	# Keep the half-angle support centred on the fitted hip socket.
	put(ids["Seat"+side],start,Vector3(waist,trunk,waist).lerp(thigh_size,.5),pelvis.slerp(thigh,.5))
	put(c,joint,Vector3(width,joint.distance_to(plant)/.42,width),shin)
	fit_bend(ids["Knee"+side],start,joint,plant,thigh.slerp(shin,.5),lerpf(1.,width,.62),leg_scale,.066)
	var toe:int=ids["Toe"+side]
	# Estimate support at the ball of the foot. A raised heel can still
	# push off, but a pointed toe in flight should not look loaded.
	var lower:=(plant-joint).normalized()
	var flex:=smoothstep(.035,1.10,1.-(joint-start).normalized().dot(lower))
	var thigh_lift:=smoothstep(.02,.64,1.-(joint-start).normalized().dot(-pelvis.y))
	drape[2+i]=.45*thigh_lift+.55*flex
	var ball:=shoe_turn*(original[toe].origin-ankle)
	var clearance:=minf(plant.y-ANKLE,plant.y+ball.y-.041)+floor_offset
	var support:=1.-smoothstep(.015,.165,clearance)
	var press:=smoothstep(.47,.93,ball.normalized().dot(lower))
	var heel:=smoothstep(.006,.075,-ball.y-.069)
	# The quad lengthens under load, stays active as the knee straightens,
	# then releases before the calf. Flexing in flight favours the hamstrings.
	var drive:=support*activation.y
	var load:=support*smoothstep(.02,.93,flex)
	var quad:=lerpf(.80*load-.22*flex*(1.-support),1.,drive)
	var ham:=.46*flex+.27*load-.24*drive
	var calf:=.16*press-.14*flex
	calf=lerpf(calf,.29*load+.46*press+.20*heel,support)
	calf=lerpf(calf,1.,support*activation.z)
	contract(ids["Quad"+side],.307,quad,.005)
	contract(ids["Hamstring"+side],.292,ham,-.0035)
	contract(ids["Gastroc"+side],.134,.52*calf,-.004)
	if cross_pose==null or (cross_pose.yaw[i]==0. and cross_pose.tuck[i]==0. and plant==ankle):
		set_bone_pose(foot,original[foot])
		set_bone_pose(toe,original[toe])
		return
	put(foot,plant,Vector3.ONE,shoe_turn)
	put(toe,plant+shoe_turn*(original[toe].origin-ankle),Vector3.ONE,shoe_turn)

func fit_arm(side:String,centre:Vector3,extra:Vector3,pin:bool,dive_mix:=0.,elbow_hold:=0.):
	var collar:int=ids["Collar"+side]
	var blade:int=ids["Scapula"+side]
	var arm:int=ids["Arm"+side]
	var fore:int=ids["Wrist"+side] # elbow pivot in the imported rig
	var palm:int=ids["Hand"+side]
	var root:=original[arm].origin
	var elbow:=original[fore].origin
	var wrist:=original[palm].origin
	var shoulder:=centre+(root-original[collar].origin)*shoulders+extra
	var joint:=shoulder+(elbow-root)*arm_scale
	var end:=joint+(wrist-elbow)*arm_scale
	if pin:
		end=wrist
		# The diving elbow has already been solved with the profile lengths.
		# Blend out the ordinary wrist constraint alongside the pose blend.
		if dive_mix<1.:
			var fitted:=hinge(root,elbow,wrist,shoulder,end,UPPER*arm_scale,LOWER*arm_scale)
			joint=fitted.lerp(joint,dive_mix)
			if elbow_hold>0.:
				# During the clear, fit from the pinned wrist back to the
				# raised elbow. Absorb differences in span at the shoulder.
				var pivot:=elbow+Vector3(.35,.93,.78)*LOWER*(1.-arm_scale)
				var fixed:=end+(pivot-end).normalized()*LOWER*arm_scale
				joint=end+(joint-end).slerp(fixed-end,elbow_hold)
				# Transport both segments through the same change of axis
				# so fitting a different wingspan preserves the elbow angle.
				var axis:=turn_to(wrist-elbow,end-joint)
				var upper_arm:Vector3=(shoulder-joint).normalized().slerp(axis*(root-elbow).normalized(),elbow_hold)
				var offset:=joint+upper_arm*UPPER*arm_scale-shoulder
				shoulder+=offset
				extra+=offset
	var upper:=turn_to(elbow-root,joint-shoulder)
	var lower:=turn_to(wrist-elbow,end-joint)
	var upper_size:=Vector3(girth,shoulder.distance_to(joint)/UPPER,girth)
	var lower_size:=Vector3(girth,joint.distance_to(end)/LOWER,girth)
	# Measure elevation in the rib frame, even when the player dives.
	var ribs:=original[ids.Thorax].basis
	var direction:=(joint-shoulder).normalized()
	var lift:=smoothstep(-.61,.70,direction.dot(ribs.y))
	var reach:=-direction.dot(ribs.z)
	# A broad response through mid-flexion avoids a second, sharp pulse
	# as the elbow leads and then folds again during racket preparation.
	var flex:=clampf((1.-direction.dot((end-joint).normalized()))/1.52,0.,1.)
	# The racket hand is always R, including a backhand. Allow the
	# opposite arm to balance the stroke without gripping a second racket.
	var swing:=activation.x if side=="R" else 0.
	var extend:=(1.-flex)*(.31*lift+.69*swing)
	var biceps:=flex*(.85+.15*lift)-.37*extend
	var triceps:=extend-.29*flex
	var squeeze:=.21*flex+swing*(.79-.16*flex)
	contract(ids["UpperMuscle"+side],.222,biceps,.0052)
	contract(ids["Triceps"+side],.210,triceps,-.0046)
	contract(ids["Forearm"+side],.087,.48*squeeze,.002)
	# Local Y runs sideways along the collar and scapula. Let the blade
	# glide over the rib cage as the upper arm sweeps across the body.
	var girdle:=Vector3(chest,shoulders,trunk)
	var sweep:=swing*smoothstep(-.30,.70,reach)
	drape[1 if side=="R" else 0]=.76*lift+.24*sweep
	var shrug:=ribs.y*((.023*lift+.005*extend)*trunk)
	var slide:=-ribs.z*((.014*reach+.009*sweep)*chest)
	put(collar,centre+shrug*.54,girdle)
	put(blade,centre+(original[blade].origin-original[collar].origin)*shoulders+extra*.53+shrug+slide,girdle)
	put(arm,shoulder,upper_size,upper)
	put(ids["UpperTwist"+side],shoulder,upper_size,upper)
	var tension:=lift*(.72+.28*swing)
	var cap:=upper_size*Vector3(1.+.14*tension,1.-.042*tension,1.+.095*tension+.045*sweep)
	put(ids["Deltoid"+side],shoulder+shrug*.37,cap,Basis.IDENTITY.slerp(upper,.5))
	fit_bend(ids["Elbow"+side],shoulder,joint,end,upper.slerp(lower,.5),lerpf(1.,girth,.70),arm_scale,.045)
	put(fore,joint,lower_size,lower)
	put(ids["ForeTwist"+side],joint,lower_size,lower)
	put(ids["Pronator"+side],joint,lower_size,lower)
	put(palm,end,Vector3.ONE if pin else Vector3.ONE*hand, Basis.IDENTITY if pin else lower)
	if side=="R":
		var grip:Transform3D=original[ids.Grip]
		if not pin: grip.origin=end+(grip.origin-wrist)*hand
		set_bone_pose(ids.Grip,grip)

# Reach the displayed ankles once, from a common centre. A soft knee
# limit spreads the load across the plant instead of snapping at lockout.
func balanced_hip(hip:Vector3,old_hip:Vector3,pelvis:Basis)->Vector3:
	var centre:=hip+cross_pose.body*leg_scale
	var correction:=Vector3.ZERO
	for i in 2:
		var side:="R" if i==1 else "L"
		var socket:=centre+pelvis*(original[ids["Thigh"+side]].origin-old_hip)*waist
		var delta:Vector3=original[ids["Shoe"+side]].origin+cross_pose.shift[i]-socket
		var reach:=delta.length()/leg_scale
		var excess:=maxf(0.,reach-.785)
		var yield_amount:=excess-.047*(1.-exp(-excess/.047))
		correction+=delta.normalized()*yield_amount
	return centre+correction*leg_scale*cross_pose.chasse_flex

func follow(pin_grip:=true,dive_mix:=0.,crossing:Crossover=null,elbow_hold:=0.,effort:=Vector3.ZERO,extension:=0.):
	activation=effort
	leg_extension=extension
	cross_pose=crossing
	floor_offset=source.global_position.y if source.is_inside_tree() else 0.
	for i in motion_ids: original[i]=source.get_bone_global_pose(i)
	var old_hip:=original[ids.Hip].origin
	# Scale the vertical support height above the ankle, not the jump
	# displacement. As a dive goes prone, the support height tends to zero.
	var hip:=old_hip+Vector3.UP*maxf(0.,old_hip.y-ANKLE)*(leg_scale-1.)
	var centre:=hip+(original[ids.CollarR].origin-old_hip)*trunk
	var extend:=Vector3.ZERO
	if pin_grip:
		var shoulder:=centre+(original[ids.ArmR].origin-original[ids.CollarR].origin)*shoulders
		var line:=original[ids.HandR].origin-shoulder
		# Share the last centimetres of extension between the trunk
		# and shoulder without displacing either foot or the racket.
		var reach:=original[ids.ArmR].origin.distance_to(original[ids.HandR].origin)
		var straight:=smoothstep(.46,UPPER+LOWER,reach)
		var target:=reach*arm_scale
		var shift:=line.length()-target
		# Carry the original elbow bend through extension. In a folded
		# pose allow the elbow to absorb more of the change in span.
		var amount:=lerpf(maxf(0.,shift-.035),shift,straight)
		# Distribute large corrections along the kinetic chain for very
		# short or long custom builds instead of stretching just one limb.
		amount*=1.-dive_mix
		var extra:=line.normalized()*(amount-clampf(amount,-.12,.16))
		hip+=extra*.36
		centre+=extra*.36
		extend=line.normalized()*clampf(amount,-.12,.16)+extra*.36
	var pelvis:=Basis(Vector3.UP,cross_pose.twist) if cross_pose!=null else Basis.IDENTITY
	if cross_pose!=null and (cross_pose.chasse_flex>0. or cross_pose.body!=Vector3.ZERO):
		pelvis=Basis(Vector3.BACK,cross_pose.roll)*pelvis
		var balanced:=balanced_hip(hip,old_hip,pelvis)
		centre+=balanced-hip
		hip=balanced
	# In a cross-behind step only the pelvis settles over a wide plant.
	var support:=hip
	if cross_pose!=null and cross_pose.flex>0.:
		for i in 2:
			var side:="R" if i==1 else "L"
			var socket:=hip+pelvis*(original[ids["Thigh"+side]].origin-old_hip)*waist
			var delta:Vector3=original[ids["Shoe"+side]].origin+cross_pose.shift[i]-socket
			var load:=smoothstep(.73,.94,delta.length()/leg_scale)
			support+=delta.normalized()*(.11*load*cross_pose.flex)
	put(ids.Hip,support,Vector3(waist,trunk,waist),pelvis)
	put(ids.Spine,support,Vector3(waist,trunk,waist))
	for i in [ids.Lumbar,ids.Chest,ids.Thorax]:
		var fraction:float=(original[i].origin-old_hip).length()/.424
		var width:=lerpf(waist,chest,fraction)
		put(i,hip+(original[i].origin-old_hip)*trunk+extend*.52*fraction,Vector3(width,trunk,width))
	var n:=hip+(original[ids.Neck].origin-old_hip)*trunk+extend*.52
	var head:=n+(original[ids.Head].origin-original[ids.Neck].origin)*neck
	put(ids.Neck,n,Vector3(waist,neck,waist))
	put(ids.Head,head,Vector3.ONE*skull)
	fit_leg("L",support,pelvis)
	fit_leg("R",support,pelvis)
	fit_arm("L",centre+extend*.52,Vector3.ZERO,false)
	fit_arm("R",centre+extend*.52,extend*.48,pin_grip,dive_mix,elbow_hold)
	if clothing:
		clothing.set_instance_shader_parameter(&"drape",drape)
