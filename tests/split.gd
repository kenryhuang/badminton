extends SceneTree
const DT:=1./240.
var game
var a
var errors:=0
var capture:=OS.get_cmdline_user_args().has("--capture")

func _initialize(): call_deferred("run")

func check(ok:bool,label:String):
	if not ok:
		errors+=1
		if errors<15: push_error(label)

func key(code:int,down:=true,hold:=false):
	var e:=InputEventKey.new()
	e.keycode=code
	e.pressed=down
	e.shift_pressed=hold
	e.ctrl_pressed=code>=KEY_1 and code<=KEY_8 # technique feeds
	game._input(e)

func bone(n:String)->Vector3:
	return a.rig.get_bone_global_pose(a.bones[n]).origin

func advance(n:int):
	for i in n: game.tick(DT,DT)

# The Toe bone starts at the ball of the foot. Measure the knee along
# the actual shoe heading, allowing room for the front of the kneecap.
func check_support(key_name:String):
	var ankle:=bone("Shoe"+key_name)
	var knee:=bone("Calf"+key_name)
	var heading:=(bone("Toe"+key_name)-ankle).slide(Vector3.UP).normalized()
	var angle:=rad_to_deg((bone("Thigh"+key_name)-knee).angle_to(ankle-knee))
	check(angle>90. and angle<130.,"support knee angle outside range")
	check((knee-ankle).dot(heading)+.073<.218,"support knee past toe")

func check_front(l:Vector3,r:Vector3,delta:Vector3,sign_x:int):
	var toe_l:=(bone("ToeL")-l).slide(Vector3.UP).normalized()
	var toe_r:=(bone("ToeR")-r).slide(Vector3.UP).normalized()
	var lead_toe:=toe_l if sign_x<0 else toe_r
	check(lead_toe.dot(delta.slide(Vector3.UP).normalized())>.995,"lead toe lost the shuttle")
	if sign_x<0:
		check(toe_r.dot(Vector3.FORWARD.rotated(Vector3.UP,-deg_to_rad(15.)))>.999,"right foot must open slightly")
		check(r.z-l.z>.16 and r.z-l.z<.22,"left-front stagger")
	else:
		check(toe_l.dot(Vector3.FORWARD.rotated(Vector3.UP,PI*.25))>.999,"left foot should open 45 degrees")
		check(l.z-r.z>.2,"right-front stagger")
	var hips:=bone("ThighR")-bone("ThighL")
	check(hips.normalized().dot((r-l).normalized())>.998,"hips out of line with stance")
	var chest:int=a.bones["Chest"]
	var facing:Vector3=a.rig.get_bone_global_pose(chest).basis*a.rest[chest].transposed()*Vector3.FORWARD
	check(facing.x*sign_x>.20 and facing.x*sign_x<.43 and facing.z<0.,"excessive or missing chest turn")
	var kl:=bone("CalfL")
	var kr:=bone("CalfR")
	var left:=rad_to_deg((bone("ThighL")-kl).angle_to(l-kl))
	var right:=rad_to_deg((bone("ThighR")-kr).angle_to(r-kr))
	if sign_x<0:
		check(right>150. and right<166. and left>109. and left<125.,"soft right extension and left knee cushioning")
	else:
		check(left>140. and left<165. and right>109. and right<125.,"left extension and right knee cushioning")

func direction_keys():
	var valid:=[[KEY_A,KEY_W],[KEY_D,KEY_W],[KEY_A,KEY_S],[KEY_D,KEY_S],[KEY_A],[KEY_D],[KEY_A,KEY_S],[KEY_D,KEY_S]]
	for i in 8:
		for code in [KEY_A,KEY_D,KEY_W,KEY_S,KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN]:
			game.split_feed(i)
			var k:int=game.ARROW_AIM.get(code,code)
			var tag:=" drill %d key %s"%[i+1,OS.get_keycode_string(code)]
			key(code)
			check(game.on_route()==(k in valid[i]),"direction mismatch"+tag)
			if k not in valid[i]:
				check(game.wrong_step!=null and a.footwork.direction==game.MOVE_AXIS[k],"wrong split axis"+tag)
			key(code,false)
	# A wrong read commits the hop. Even a tap during flight must wait
	# for the outside plant and weight transfer before starting back.
	for code in [KEY_D,KEY_S,KEY_RIGHT,KEY_DOWN]:
		game.split_feed(0)
		advance(60)
		var start:Vector3=a.position
		var clock:float=game.ball.elapsed
		key(code)
		advance(12)
		var axis:=Vector3.RIGHT if code in [KEY_D,KEY_RIGHT] else Vector3.BACK
		check(a.position==start and a.footwork.direction==axis and minf(bone("ShoeL").y,bone("ShoeR").y)>.14,"wrong key must hop")
		check(game.ball.elapsed==clock and game.wrong_step==a.footwork,"wrong key resumed feed")
		key(KEY_W)
		key(KEY_W,false)
		advance(36)
		check(not game.on_route() and (a.position-start).normalized().is_equal_approx(axis),"instant correction")
		for j in 100:
			advance(1)
			if game.on_route(): break
		check(game.foot_phase==game.FootPhase.SPLIT and a.footwork.replant and a.position.distance_to(start)>.08,"corrected split origin")
		key(code,false)

func brake_trial(frames:int,dt:float)->Vector2:
	game.split_feed(0)
	advance(60)
	key(KEY_D)
	for i in frames: game.tick(dt,dt)
	var w=a.footwork
	var at:float=a.position.x
	var shoe:Vector3=a.to_global(bone("ShoeR"))
	key(KEY_A)
	key(KEY_A,false)
	key(KEY_D,false)
	var elapsed:=0.
	var stopped:=0.
	var peak:=0.
	var prev:=at
	while game.wrong_step!=null and elapsed<.6:
		game.tick(dt,dt)
		elapsed+=dt
		check(a.position.x>=prev-.0001,"premature reversal")
		prev=a.position.x
		if frames==72 and dt==DT:
			check(shoe.distance_to(a.to_global(bone("ShoeR")))<.005,"outside shoe slipped while braking")
		peak=maxf(peak,w.side_load)
		if w.stop_span>0. and w.stop_age>=w.stop_span: stopped+=dt
	check(stopped>.035 and peak>.45 and game.on_route(),"missing brake or transfer")
	var end:float=a.position.x
	for i in 55: game.tick(dt,dt)
	check(a.position.x<end-.03,"failed to push back toward the shuttle")
	return Vector2(elapsed,end-at)

func inspect(i:int,auto:bool):
	game.assist=auto
	key(KEY_1+i)
	var start:Vector3=a.position
	var delta:Vector3=game.landing-a.reach_center()
	var sign_x:=1 if i%2 else -1
	check(delta.x*sign_x>1. and (delta.z<-.5 if i<2 else (delta.z>.5 if i<4 else absf(delta.z)<.001)),"wrong feed")
	key(KEY_J)
	key(KEY_J,false)
	advance(160)
	check(game.foot_phase==game.FootPhase.WAIT and game.slot<0 and not a.footwork.active,"premature split")
	var wrong:=KEY_LEFT if sign_x>0 else KEY_D
	key(wrong,true,true)
	key(wrong,false)
	advance(50)
	check(not game.on_route() and a.footwork.active and a.footwork.push==sign_x and a.position==start,"wrong Shift must hold the keyed split")
	game.split_feed(i)
	advance(60)
	var code:=KEY_RIGHT if sign_x>0 else KEY_A
	key(code,true,true)
	var w=a.footwork
	check(game.foot_phase==game.FootPhase.SPLIT and w.split_only and w.age==0.,"correct key did not start")
	if auto: key(code,false)
	advance(9)
	check(minf(bone("ShoeR").y,bone("ShoeL").y)>.14,"no hop")
	key(KEY_UP)
	key(KEY_UP,false)
	for frame in 40:
		advance(1)
		if i<2 and w.age>=w.split_time*.86:
			check_support("L" if i==0 else "R")
	var l:=bone("ShoeL")
	var r:=bone("ShoeR")
	var h:=bone("Hip")
	var front:=l.z-r.z
	var torso:=bone("Neck")-h
	var pitch:=rad_to_deg(atan2(-torso.z,torso.y))
	if i<2:
		check(pitch>11. and pitch<15.,"net split should lean slightly forward")
	else:
		check(pitch<9.,"net lean leaked into side or rear split")
	if auto: print("feed ",i+1," delta ",delta," L ",l," R ",r," hip ",h)
	check(w==a.footwork and game.foot_phase==game.FootPhase.PLANTED and w.push==-sign_x,"load or state")
	check(absf(l.y-.11)<.004 and absf(r.y-.11)<.004 and l.x<r.x,"plant")
	if i<2:
		check_front(l,r,delta,sign_x)
	else:
		check((front*sign_x<-.2 if i<4 else absf(front)<.003),"foot order")
		check(h.x*sign_x<-.02 and h.dot(w.direction)<-.02,"wrong push weight")
	check(not w.closing and w.distance==0. and w.lunge==0. and start==a.position,"continued to run")
	var p:Vector3=game.ball.p
	var frozen:=[]
	for b in a.rig.get_bone_count(): frozen.append(a.rig.get_bone_global_pose(b))
	for k in [KEY_A,KEY_RIGHT,KEY_BACKSPACE,KEY_J,KEY_F]:
		key(k)
		key(k,false)
	advance(720)
	key(code,false)
	check(game.phase==game.PLAY and p==game.ball.p and a.footwork==w and start==a.position and game.slot<0,"did not hold")
	for b in a.rig.get_bone_count():
		check(frozen[b]==a.rig.get_bone_global_pose(b),"bone changed after landing")

# Measure the actual grip and head bones in each receiver's own frame.
func check_high_guard(b,label:String):
	var grip:Transform3D=b.rig.get_bone_global_pose(b.bones["Grip"])
	var skull:Vector3=b.rig.get_bone_global_pose(b.bones["Head"]).origin
	var rim:=grip*Vector3(0,.665,0)
	if b.footwork.rear_smash and b.kind==game.F.SMASH:
		# The one-step guard is already up before a normal jump's guard.
		# During the drop the rim passes behind the head in the rear view.
		# Check the whole racket in 3D, including the frame radius.
		var closest:=Geometry3D.get_closest_point_to_segment(skull,grip.origin,rim)
		check(closest.distance_to(skull)>.25,"rear racket too close to head"+label)
		if b.time_to<.27:
			if b.time_to<=.21: check(grip.basis.y.y<.35,"rear drop not underway"+label)
			return
		if b.time_to<=.30:
			check(absf(rad_to_deg(atan2(-grip.basis.y.z,grip.basis.y.y))-15.)<.5,"rear guard pitch"+label)
	var nearest:=Geometry3D.get_closest_point_to_segment(skull,grip.origin,rim)
	check(nearest.distance_to(skull)>.25,"racket near head during approach"+label)
	if b.time_to>=.44:
		var elevation:=rad_to_deg(asin(grip.basis.y.y))
		check(elevation>24. and elevation<68.,"moving guard elevation"+label)
		var line:Vector3=b.shoulder_position-b.rig.get_bone_global_pose(b.bones.ArmL).origin
		if b.footwork.age>.16 and atan2(line.z,line.x)>deg_to_rad(65.) and b.stroke_hand>0:
			var id:int=b.bones.HandR
			var hand:Basis=b.rig.get_bone_global_pose(id).basis*b.rest[id].transposed()
			if b.footwork.guard_progress()>.92:
				check(grip.basis.z.z>.68,"sideways guard did not turn to net"+label)
			check(hand.x.dot(grip.basis.z)>.999,"palm separated from strings"+label)
			check(hand.y.slide(grip.basis.y).normalized().dot(-grip.basis.x)>.999,"thumb web slipped"+label)
	else:
		# The airborne smash starts dropping before the standing stroke.
		var jumping:bool=b.kind==game.F.SMASH and b.position.y>0.
		var ready:float=b.Stroke.SMASH_GUARD if jumping else b.Stroke.GUARD_READY
		var drop:float=b.Stroke.SMASH_DROP if jumping else b.SWING_LEAD
		if b.time_to>=drop and b.time_to<=ready:
			check(absf(rad_to_deg(atan2(-grip.basis.y.z,grip.basis.y.y))-15.)<.5,"late guard pitch"+label)

func approach(i:int,radius:float,dt:float):
	a.reach_radius=radius
	key(KEY_1+i)
	advance(52)
	var origin:Vector3=a.position
	var target:Vector3=game.landing.slide(Vector3.UP)
	var span:=target.distance_to(origin)
	var code:=KEY_LEFT if i%2==0 else KEY_RIGHT
	key(code)
	key(code,false)
	var w=a.footwork
	key(KEY_V)
	key(KEY_V,false)
	check(is_equal_approx(game.playback_rate(),.25),"quarter-speed drill")
	key(KEY_V)
	key(KEY_V,false)
	var label:=" feed %d radius %.2f dt %.4f"%[i+1,radius,dt]
	var covered:=span<=radius
	if i in [2,3]: target=game.intercept.slide(Vector3.UP)
	var prior:=origin
	var previous:={}
	var raised:=[false,false]
	var swings:=[0,0]
	var contacts:=[]
	var marks:=[]
	var first_peak:=0.
	var compression:=1.
	var second_peak:=0.
	var max_turn:=0.
	var right_support:=Vector3.ZERO
	var prior_hip:Vector3=a.to_global(bone("Hip"))
	var prior_shoe:Vector3=a.to_global(bone("ShoeR"))
	var prior_turn:float=-w.opening_pelvis
	var onset:=INF
	var last_ankles:=[bone("ShoeL"),bone("ShoeR")]
	var last_lift:=[0.,0.]
	var heel:=Vector3.ZERO
	var heel_first:=false
	for j in ceili(1.6/dt):
		game.tick(dt,dt)
		if j==8:
			key(KEY_UP)
			key(KEY_UP,false)
		check(w==a.footwork,"second key reset the plan"+label)
		check(a.position.distance_to(prior)<=game.run_speed(0)*dt+.001,"root snap"+label)
		check(a.position.distance_to(game.destination)<=prior.distance_to(game.destination)+.0001,"overshoot"+label)
		prior=a.position
		if w.age<w.split_time: check(origin==a.position,"ran before planting"+label)
		if w.distance>.001: onset=minf(onset,w.age-w.split_time)
		for k in 2:
			var ankle:=bone("ShoeL" if k==0 else "ShoeR")
			check(ankle.distance_to(last_ankles[k])<dt*19.,"ankle snap"+label)
			last_ankles[k]=ankle
			if w.age>=w.split_time:
				if ankle.y>.116: last_lift[k]=w.age
				if ankle.y>.145 and not raised[k]:
					raised[k]=true
					swings[k]+=1
				if ankle.y<.119 and raised[k]:
					raised[k]=false
					contacts.append(k)
					marks.append(a.to_global(ankle))
		if i in [2,3] and w.rear_forehand: check_high_guard(a,label)
		if i==2 and w.age>=w.split_time:
			var hip:=bone("Hip").y
			if w.distance<.18:
				if right_support==Vector3.ZERO: right_support=a.to_global(bone("ShoeR"))
				check(right_support.distance_to(a.to_global(bone("ShoeR")))<.005,"right push slipped"+label)
			if w.distance<w.cross_mark*.85: first_peak=maxf(first_peak,hip)
			elif w.distance<w.cross_mark+.17: compression=minf(compression,hip)
			else: second_peak=maxf(second_peak,hip)
			var socket:=bone("ThighR")-bone("ThighL")
			var angle:=atan2(socket.z,socket.x)
			max_turn=maxf(max_turn,angle)
			# Measure the actual pelvis and shoe, not the root. A constant
			# root speed can hide a pause when an IK target is blended out.
			var pelvis:Vector3=a.to_global(bone("Hip"))
			var shoe:Vector3=a.to_global(bone("ShoeR"))
			if w.distance>.10 and w.distance<w.pivot_end*.85:
				check(angle-prior_turn>deg_to_rad(190.)*dt,"turn lag during push"+label)
			if w.distance>.14 and w.distance<w.pivot_release+.12:
				var step:float=w.cruise*dt
				check((pelvis-prior_hip).dot(w.route)>step*.72,"pelvis stalled during turn"+label)
				if w.distance>.38:
					check((shoe-prior_shoe).dot(w.route)>step*1.25,"passing leg stalled"+label)
			prior_hip=pelvis
			prior_shoe=shoe
			prior_turn=angle
		for name in ["Hip","Chest","ThighL","ThighR","CalfL","CalfR","ShoeL","ShoeR"]:
			var q:Quaternion=a.rig.get_bone_global_pose(a.bones[name]).basis.get_rotation_quaternion()
			if previous.has(name): check(q.angle_to(previous[name])<deg_to_rad(15.)*dt/DT,"rotation spike "+name+label)
			previous[name]=q
		if w.closing and w.elapsed_close>=w.duration*.77:
			var idx:int=a.bones["ShoeR"]
			var rot:Basis=a.rig.get_bone_global_pose(idx).basis*a.rest[idx].transposed()
			var base:Vector3=a.to_global(bone("ShoeR")+rot*Vector3(0,-.11,.085))
			var knee:=bone("CalfR")
			var flex:=rad_to_deg((bone("ThighR")-knee).angle_to(bone("ShoeR")-knee))
			check(flex>90. and flex<=140.1,"overextended or folded plant"+label)
			check((bone("ShoeR")-knee).dot(w.reach)>0.,"ankle behind knee"+label)
			if heel==Vector3.ZERO: heel=base
			check(absf(base.y)<.003 and heel.distance_to(base)<.008,"heel slide or penetration"+label)
			heel_first=heel_first or bone("ToeR").y>.066
		if game.foot_phase==game.FootPhase.PLANTED: break
	check(game.foot_phase==game.FootPhase.PLANTED and a.covers(target),"did not finish in range"+label)
	check(absf(bone("ShoeL").y-.11)<.005 and absf(bone("ShoeR").y-.11)<.005,"hovering foot"+label)
	if covered:
		check(origin==a.position and swings==[0,0],"extra step inside radius"+label)
	else:
		check(onset<.035,"pause after opening"+label)
		if i in [2,3]:
			if i==3: check(w.long_cross and swings==[2,2],"forehand crossover count"+label)
			else:
				check(w.left_cross and contacts==[0,1,0,1],"pad, drive, cross and confirm "+str(contacts)+label)
				if marks.size()==4:
					check(marks[0].distance_to(marks[2])>2.40 and marks[1].distance_to(marks[3])>1.40,"short overhead steps"+label)
				check(max_turn>deg_to_rad(75.),"missing hip turn"+label)
				check(minf(first_peak,second_peak)>compression+.045,"missing rebound"+label)
				check(w.age>.90 and w.age<1.10,"overhead tempo"+label)
			check(a.position.z>target.z+.035 and a.position.x<target.x,"forehand behind shuttle"+label)
			check(bone("ShoeR").z>bone("ShoeL").z+.30,"wrong rear stance"+label)
		else:
			check(absf(a.position.distance_to(target)-radius+.06)<.002,"ran past the edge"+label)
		if i<=3:
			check(last_lift[1]>last_lift[0]+.02,"right foot must plant last"+label)
		if i<2: check(heel_first,"right heel must lead"+label)
		if i in [4,5] and is_equal_approx(radius,1.5):
			var side:="L" if i==4 else "R"
			var lead:=bone("Shoe"+side)
			var trail:=bone("ShoeR" if i==4 else "ShoeL")
			var knee:=bone("Calf"+side)
			var flex:=rad_to_deg((bone("Thigh"+side)-knee).angle_to(lead-knee))
			check((a.to_global(lead)-origin).dot(w.direction)>1.0,"short lateral plant"+label)
			check((lead-trail).dot(w.direction)>1.15,"trailing foot chased the lead"+label)
			check(flex>100. and flex<130.,"lateral knee must absorb the plant"+label)
		if w.pattern==a.Footwork.DIRECT:
			check(swings[0]<=1 and swings[1]<=1,"extra stride"+label)
		if i<2: check(w.lunge>.99 and (bone("ShoeR")-bone("ShoeL")).dot(w.reach)>.95,"no right lunge"+label)
		if i in [2,3] and w.pattern==a.Footwork.CHASSE:
			check(swings[0]+swings[1]<=3,"extra chase landing"+label)
	var end:Vector3=a.position
	advance(720)
	var can_play:bool=not w.split_only and (w.rear_forehand or w.net)
	check(end==a.position and a.covers(target if can_play else game.ball.p) and game.phase==game.PLAY,"lost coverage"+label)

func finish_drill(i:int,jump:bool,queued:bool,high:=false):
	game.assist=true
	game.split_feed(i)
	advance(48)
	var direction:=KEY_LEFT if i%2==0 else KEY_RIGHT
	key(direction)
	key(direction,false)
	var w=a.footwork
	if not queued: advance(250)
	var code:=KEY_SPACE if i<2 or jump else KEY_J
	key(code,true,high)
	key(code,false)
	check(not game.charging,"drill charge stuck after release")
	var set_at:=Vector3.ZERO
	var lifted:=false
	var bent:=false
	var floor_time:=0.
	var plant_low:=INF
	var plant_height:=0.
	var left_support:=Vector3.ZERO
	var rear_load:=Vector3.ZERO
	var drop_hip:=Vector3.ZERO
	var drop_elbow:=Vector3.ZERO
	var carry_depth:float=-INF
	var last_hand:=Vector3.ZERO
	var guide_height:=0.
	for j in 680:
		advance(1)
		if code==KEY_J and w.rear_forehand:
			var left:Vector3=a.shape.get_bone_global_pose(a.bones.ArmL).origin
			var joint:Vector3=a.shape.get_bone_global_pose(a.bones.WristL).origin
			var hand:Vector3=a.shape.get_bone_global_pose(a.bones.HandL).origin
			var angle:=rad_to_deg((left-joint).angle_to(hand-joint))
			if last_hand!=Vector3.ZERO:
				check(hand.distance_to(last_hand)<.065,"left hand jumped on forehand preparation")
			last_hand=hand
			if w.planted and a.stroke_time<=-.44:
				check(joint.y<hand.y and hand.y<left.y and angle<105.,"missing relaxed left guard")
			if a.stroke_time>=-.22 and a.stroke_time<=-.19:
				var right:Vector3=a.shape.get_bone_global_pose(a.bones.ArmR).origin
				check(left.y>right.y+.04 and hand.y>left.y+.22,"left shoulder did not lead the lift")
				check(angle>=130. and angle<=150.,"guide arm too straight or tucked")
				guide_height=hand.y
			if game.rally:
				check(hand.y<left.y and hand.y<guide_height-.32,"left arm did not pull down through contact")
		if code==KEY_J and w.rear_forehand and a.stroke_time<=-.22:
			var shoulder:Vector3=a.shape.get_bone_global_pose(a.bones.ArmR).origin
			var across:Vector3=shoulder-a.shape.get_bone_global_pose(a.bones.ArmL).origin
			var grip:Vector3=a.shape.get_bone_global_pose(a.bones.Grip).origin-shoulder
			if atan2(across.z,across.x)>deg_to_rad(65.):
				check(grip.dot(across.slide(Vector3.UP).normalized())>.14,"forehand guard folded across chest")
			if game.drill_playing and a.stroke_time<=-.44:
				carry_depth=grip.z
			if carry_depth!=-INF and a.stroke_time>-.44:
				check(grip.z>carry_depth-.025 and grip.z<carry_depth+.12,"extra backswing during guard lift")
		# A queued jump used to stand up during the last shoe swing,
		# before the old fully-planted check started sampling.
		if jump and not lifted and w.finish>(.28 if queued else .99) and a.launch_time<-.10:
			var height:=bone("Hip").y
			if plant_low==INF: plant_height=height
			plant_low=minf(plant_low,height)
			check(height<plant_low+.005,"second dip between confirmation step and jump")
			var right:Vector3=a.shape.get_bone_global_pose(a.bones.ArmR).origin
			var left:Vector3=a.shape.get_bone_global_pose(a.bones.ArmL).origin
			var across:=(right-left).slide(Vector3.UP).normalized()
			var hand:Vector3=a.shape.get_bone_global_pose(a.bones.Grip).origin
			var free:Vector3=a.shape.get_bone_global_pose(a.bones.HandL).origin
			check(hand.z>right.z+.06 and (hand-right).dot(across)>.14,"jump reset the racket guard")
			check((left-free).dot(across)>.14,"jump folded the free arm")
		if game.drill_playing:
			check(a.footwork==w,"shot restarted split")
			if set_at==Vector3.ZERO: set_at=a.position
			if a.knee_bend>.04: bent=true
			if a.position.y>.01: lifted=true
			if not lifted: floor_time+=DT
			if high:
				var t:float=a.stroke_time
				if t<-.22 and t>-.27:
					left_support=a.to_global(bone("ShoeL"))
					rear_load=bone("Hip")
				if absf(t+.10)<DT*.5:
					drop_hip=bone("Hip")
					drop_elbow=a.shape.get_bone_global_pose(a.bones.WristR).origin
				if t>=-.10 and t<=0.:
					var spine:=bone("Neck")-bone("Hip")
					check(absf(spine.z)<.055,"clear leaned during pronation")
					check(absf(bone("CalfL").z-bone("ShoeL").z)<.10,"front shin pitched forward")
					var elbow:Vector3=a.shape.get_bone_global_pose(a.bones.WristR).origin
					check(elbow.distance_to(drop_elbow)<.03,"visible elbow moved during clear pronation")
					var wrist:Vector3=a.shape.get_bone_global_pose(a.bones.HandR).origin
					check(absf(wrist.x-elbow.x)<.06,"clear forearm flared sideways")
					check(a.sweet_spot.x<drop_elbow.x+.03,"clear racket swung outside elbow")
			check((a.position-set_at).slide(Vector3.UP).length()<.002,"drift after right plant")
		if game.rally: break
	check(game.rally==1 and game.last_jump==jump,"missing drill contact "+str(i))
	if code==KEY_J:
		check(carry_depth>.08,"racket hand not drawn back on the side step")
		check(a.struck_kind==(game.F.CLEAR if high else game.F.FLAT_CLEAR),"wrong clear in rear drill")
	check(lifted==jump and (not jump or (bent and floor_time>.145)),"jump before plant")
	if jump and queued: check(plant_height-plant_low>.045,"missing load on final step")
	check(a.to_global(a.sweet_spot).distance_to(game.start)<.003,"off strings in drill")
	if high:
		var hip:=bone("Hip")
		var head:Vector3=a.shape.get_bone_global_pose(a.bones.Head).origin
		var contact:Vector3=a.sweet_spot-head
		check(contact.x>.10 and contact.x<.38 and contact.z>-.25 and contact.z<0.,"clear too far from head")
		check(drop_elbow.y>head.y+.04,"clear elbow below head at drop")
		var shoulder:Vector3=a.shape.get_bone_global_pose(a.bones.ArmR).origin
		var elbow:Vector3=a.shape.get_bone_global_pose(a.bones.WristR).origin
		var wrist:Vector3=a.shape.get_bone_global_pose(a.bones.HandR).origin
		var bend:=rad_to_deg((shoulder-elbow).angle_to(wrist-elbow))
		check(absf(bend-135.)<5.,"visible clear elbow angle %.1f"%bend)
		check((wrist-elbow).angle_to(Vector3.UP)<deg_to_rad(15.),"clear forearm did not rise vertically")
		check(rear_load.z>.06 and rear_load.x>.05 and hip.x<0. and hip.z<0.,"missing transfer to left foot")
		check(hip.y>rear_load.y+.055 and bone("ShoeR").y>.14,"missing rear leg extension")
		check(hip.distance_to(drop_hip)<.035,"hips surged between drop and contact")
		var rear:Vector3=a.to_global(bone("ShoeR"))
		check(rear.z>left_support.z+.26,"rear foot came through before contact")
		# The automatic return can lift the support once push_at is reached.
		advance(18)
		check(a.to_global(bone("ShoeL")).distance_to(left_support)<.01,"left support moved in follow-through")
		advance(17)
		check(a.to_global(bone("ShoeR")).z<rear.z-.18,"missing follow-through step")
	if i<2:
		var foot:Vector3=a.to_global(bone("ShoeR"))
		var hip:=bone("Hip")
		check((bone("ShoeR")-bone("CalfR")).dot(w.reach)>0.,"knee passed the ankle at contact")
		# Check the heel and hip at push-off, after the loaded leg has
		# absorbed the lunge. Even a long step must release promptly.
		check(w.push_at()>.18 and w.push_at()<.55,"lunge recovery deadline")
		advance(ceili((w.release_at()+.045)/DT))
		check(a.position.distance_to(set_at)<.001,"ran before front leg push")
		check(a.to_global(bone("ShoeR")).distance_to(foot)<.004,"racket foot lifted too early")
		check((bone("Hip")-hip).dot(w.reach)<-.02,"no push from front leg")
		advance(ceili((w.push_at()+.16-a.strike_age)/DT))
		var gap:=set_at.distance_to(game.return_mark)
		check(a.position.distance_to(game.return_mark)<=maxf(.001,gap-.1),"no recovery toward near base")

# Feed exactly the same shuttle in each player's local coordinate system.
# Measure the real feet and strings through the return, including landing.
func overhead(number:int,team:int,dt:float,auto:bool):
	game.assist=auto
	game.split_only=true
	var code:=KEY_1+number-1
	key(code)
	key(code,false)
	var b=game.players[maxi(team,0)]
	var side:int=b.side
	var china:=number==8
	var direction:=KEY_RIGHT if china else KEY_LEFT
	if team>=0:
		var p:Vector3=game.ball.p
		var v:Vector3=game.ball.v
		game.split_only=false
		game.reset()
		b.serving=false
		b.position=game.BASE_MARK*side
		game.phase=game.PLAY
		game.receiver=team
		game.ball=game.F.new(Vector3(p.x*side,p.y,p.z*side),Vector3(v.x*side,v.y,v.z*side))
		game.plan()
		if team==1:
			for frame in ceili(game.reaction/dt)+2:
				if not game.reading_return: break
				game.tick(dt,dt)
	else:
		check(game.drill_number==number,"wrong practice feed")
		if not china: check(game.landing.x>-.99 and game.landing.z<5.2,"Malay feed too deep")
		key(direction,true,true)
		key(direction,false)
		advance(80)
		check(b.footwork.split_only and b.position==game.BASE_MARK,"shift must only split")
		key(code)
		key(code,false)
	if team!=1:
		if not auto or team<0: advance(48)
		if not auto or team<0:
			key(direction)
			key(direction,false)
		if china:
			check(not game.jump_order and not b.footwork.china_jump,"route automatically jumped")
			key(KEY_SPACE)
			key(KEY_SPACE,false)
			check(game.slot<0 and not game.jump_order,"Space before selection started China jump")
		if team==0 or china:
			# This probe measures the grounded Malay plant. An immediate
			# manual stroke now requests the airborne version in step.gd.
			if team==0 and not auto and not china:
				for i in ceili((game.REAR_CHORD+.01)/dt): game.tick(dt,dt)
			key(KEY_I if china else KEY_J)
			key(KEY_I if china else KEY_J,false)
		if china:
			check(game.jump_order==(team==0),"wrong live or single-feed jump rule")
			key(KEY_SPACE)
			key(KEY_SPACE,false)
	var w=b.footwork
	var tag:=" feed %d team %d dt %.4f auto %s"%[number,team,dt,auto]
	check(w.china_jump==china and w.malay_pad!=china,"wrong route"+tag)
	check(w.push==(-1 if china else 1),"wrong push"+tag)
	var pad:=false
	var hip_with_pad:=false
	var planted:=[Vector3.ZERO,Vector3.ZERO]
	var bearing:=[Vector3.ZERO,Vector3.ZERO]
	var toes:=[Vector3.ZERO,Vector3.ZERO]
	var held:=0.
	var turn:=false
	var air:=false
	var anchor:=Vector3.ZERO
	var contact:=false
	var past:=Vector3.ZERO
	var first:=0
	var mark:=Vector3.ZERO
	for frame in ceili(2.6/dt):
		game.tick(dt,dt)
		var left:Vector3=b.rig.get_bone_global_pose(b.bones["ShoeL"]).origin
		var right:Vector3=b.rig.get_bone_global_pose(b.bones["ShoeR"]).origin
		if not game.rally and b.approaching and b.time_to>=.19: check_high_guard(b,tag)
		if not game.rally and b.approaching and b.time_to<.19:
			var skull:Vector3=b.rig.get_bone_global_pose(b.bones["Head"]).origin
			if china:
				check(b.sweet_spot.x>skull.x,"right-side loop crossed the head"+tag)
			else:
				check(b.elbow_position.x>=b.shoulder_position.x-.01,"upper arm tilted left"+tag)
		if w.age>=w.split_time and anchor==Vector3.ZERO: anchor=b.to_global(right)
		if not china and w.distance>.08 and w.distance<.18 and left.y>.14:
			pad=anchor.distance_to(b.to_global(right))<.012
			var thigh:Vector3=b.rig.get_bone_global_pose(b.bones["ThighR"]).origin
			var knee:Vector3=b.rig.get_bone_global_pose(b.bones["CalfR"]).origin
			var line:Vector3=thigh-b.rig.get_bone_global_pose(b.bones["ThighL"]).origin
			var rotation:float=w.opening_pelvis-atan2(-line.z,line.x)
			var flex:=(thigh-knee).angle_to(right-knee)
			hip_with_pad=hip_with_pad or (pad and rotation>deg_to_rad(20.) and flex<deg_to_rad(135.))
		if not china and not game.rally and w.distance>=w.length-.0001:
			for i in 2:
				var suffix:="L" if i==0 else "R"
				var shoe:int=b.bones["Shoe"+suffix]
				var pose:Transform3D=b.rig.get_bone_global_pose(shoe)
				var axis:Vector3=-(pose.basis*b.rest[shoe].transposed()).z
				var toe:Vector3=b.rig.get_bone_global_pose(b.bones["Toe"+suffix]).origin
				if held==0.:
					planted[i]=b.to_global(pose.origin)
					bearing[i]=axis
					toes[i]=b.to_global(toe)
				if b.time_to>.255:
					check(axis.angle_to(bearing[i])<deg_to_rad(1.),"shoe twisted while waiting"+tag)
					check(b.to_global(pose.origin).distance_to(planted[i])<.004,"plant slid"+tag)
				elif b.time_to<.20:
					check(b.to_global(toe).distance_to(toes[i])<.005,"toe drift on release"+tag)
			held+=dt
		if w.turn<-.63: turn=true
		if china and b.position.y>.008:
			var horizontal:Vector3=b.position.slide(Vector3.UP)*side
			if air: check(horizontal.x>past.x and horizontal.z>past.z,"airborne turn"+tag)
			air=true
			past=horizontal
		if game.rally>0 and not contact:
			contact=true
			check(b.struck_hand==1 and b.around_head!=china,"wrong hand"+tag)
			check(b.to_global(b.sweet_spot).distance_to(game.start)<.003,"missed strings"+tag)
			check(air==china and (not china or b.position.y>.27),"wrong elevation"+tag)
			if not china:
				var head:Vector3=b.rig.get_bone_global_pose(b.bones["Head"]).origin
				var elbow:Vector3=b.elbow_position
				var angle:float=(b.shoulder_position-elbow).angle_to(b.grip_position-elbow)
				check(angle>deg_to_rad(155.) and elbow.x>=b.shoulder_position.x-.01,"overhead elbow"+tag)
				check(b.grip_position.x>head.x and b.sweet_spot.x<head.x,"only the racket should cross"+tag)
			mark=b.position
		if contact and china and first==0 and b.position.y<.002:
			if right.y<.119: first=1 if left.y>.138 else -1
		if contact and b.strike_age>=.47: break
	check(contact and turn,"no contact or side turn"+tag)
	if china:
		check(first==1 and b.position.y<.001 and (b.position.x-mark.x)*side>.4,"right foot must land first"+tag)
	else:
		check(pad,"no grounded right push during left pad"+tag)
		check(hip_with_pad,"hip must turn during the pad with the right knee flexed"+tag)
		check(held>.27,"no stable Malay stance"+tag)
	if team<0:
		advance(80)
		check(game.drill_done() and game.rally==1,"drill should hold after landing"+tag)
		key(KEY_SPACE)
		key(KEY_SPACE,false)
		check(game.rally==0 and game.drill_number==number,"drill replay"+tag)

# Ordinary rackets can produce these trajectories without drill mode.
# Measure the rig in court space. A rotating heel is allowed, a sliding
# forefoot or a turn completed in the air is not.
func pivot_check(number:int,nearby:bool,dt:float):
	game.split_feed(number-1)
	advance(48)
	if nearby:
		a.position+=Vector3(-.15,0,.65)
		a.pose(0.)
	game.start_drill(false)
	var w=a.footwork
	var label:=" feed %d fixed %s dt %.4f"%[number,nearby,dt]
	check(w.left_pivot and w.fixed_left==nearby,"wrong pivot choice"+label)
	var anchor:=Vector3.ZERO
	var start_yaw:=0.
	var turned:=0.
	var orbit:=Vector3.ZERO
	var arc:=0.
	var low:=INF
	var rebound:=0.
	var right_air:=false
	var first_leg:=Vector3.ZERO
	var swing_arc:=0.
	var leftward:=0.
	for frame in ceili(.7/dt):
		game.tick(dt,dt)
		if w.age<w.split_time or w.distance<w.pad_end: continue
		if w.distance>w.pivot_release and not nearby: break
		var toe:Vector3=a.to_global(bone("ToeL"))
		var line:=bone("ThighR")-bone("ThighL")
		var bearing:=atan2(line.z,line.x)
		var hip:=bone("Hip")
		var radial:Vector3=(a.to_global(hip)-toe).slide(Vector3.UP)
		var leg:Vector3=(a.to_global(bone("ShoeR"))-toe).slide(Vector3.UP)
		if anchor==Vector3.ZERO:
			anchor=toe
			start_yaw=bearing
			orbit=radial
			first_leg=leg
		swing_arc=maxf(swing_arc,first_leg.angle_to(leg))
		if w.distance<=w.pivot_end:
			leftward=maxf(leftward,first_leg.x-leg.x)
		check(toe.distance_to(anchor)<.003,"left forefoot drift"+label)
		turned=maxf(turned,bearing-start_yaw)
		arc=maxf(arc,orbit.angle_to(radial))
		right_air=right_air or bone("ShoeR").y>.20
		low=minf(low,hip.y)
		rebound=maxf(rebound,hip.y-low)
		if nearby and w.distance>=w.length-.001: break
	check(right_air and turned>deg_to_rad(48.) and arc>deg_to_rad(45.),"missing loaded pivot"+label)
	check(swing_arc>deg_to_rad(52.),"right foot did not sweep around the left"+label)
	if not nearby:
		check(leftward>.20 and start_yaw+turned>deg_to_rad(85.),"pivot went straight back"+label)
	check(rebound>.065,"no rebound off the left leg"+label)

func attacking_clear(auto_move:bool,position:Vector3):
	game.split_only=false
	game.assist=auto_move
	game.reset()
	game.phase=game.PLAY
	game.receiver=0
	a.serving=false
	a.position=position
	game.ball=game.F.shot(Vector3(1.14,2.42,-4.85),game.F.CLEAR,-1,.11,1.,.20)
	game.plan(game.F.CLEAR)

func check_jump_choice():
	for auto_move in [false,true]:
		attacking_clear(auto_move,game.BASE_MARK)
		if not auto_move:
			key(KEY_D)
			key(KEY_D,false)
		key(KEY_J)
		key(KEY_J,false)
		check(not game.jump_order,"clear forced a jump")
		var high:=0.
		for frame in 400:
			advance(1)
			high=maxf(high,a.position.y)
			if game.rally: break
		check(game.rally==1 and not game.last_jump and high==0. and a.position.z>4.,"ground retreat missed attacking clear")
	# Same position and shuttle. Only the approach direction changes.
	for velocity in [Vector3(1,0,1),Vector3.LEFT,Vector3.FORWARD,Vector3.BACK]:
		attacking_clear(false,game.BASE_MARK)
		key(KEY_D)
		key(KEY_D,false)
		advance(6)
		a.approach_velocity=velocity
		key(KEY_I)
		var power:float=game.power
		key(KEY_SPACE)
		key(KEY_SPACE,false)
		check(a.footwork.china_jump==(velocity.x>0.) and game.on_route(),"jump direction "+str(velocity))
		check(game.charging and game.power==power and game.slot==4,"Space changed charge")
		key(KEY_I,false)
		for frame in 360:
			advance(1)
			if game.rally: break
		check(game.rally==1 and a.to_global(a.sweet_spot).distance_to(game.start)<.003,"missed moving contact")
	attacking_clear(true,game.BASE_MARK)
	advance(60)
	var w=a.footwork
	var start:Vector3=a.position
	var age:float=w.age
	key(KEY_I)
	key(KEY_I,false)
	key(KEY_SPACE)
	key(KEY_SPACE,false)
	check(a.footwork==w and w.china_jump and w.age==age and a.position==start,"restarted split")
	advance(1)
	check(a.position.x>start.x and a.position.z>start.z,"lost retreat momentum")
	key(KEY_BACKSPACE)
	key(KEY_BACKSPACE,false)
	check(not game.jump_order and not a.footwork.china_jump and game.on_route(),"cancel kept China jump")
	key(KEY_J)
	key(KEY_J,false)
	for frame in 360:
		advance(1)
		if game.rally: break
	check(game.rally==1 and not game.last_jump,"failed to resume ground retreat")

func rally_clear(team:int):
	game.split_only=false
	game.assist=true
	game.reset()
	var b=game.players[team]
	var side:int=b.side
	game.phase=game.PLAY
	game.receiver=team
	b.serving=false
	b.position=game.BASE_MARK*side
	var source:=Vector3(1.14*side,2.42,-4.85*side)
	game.ball=game.F.shot(source,game.F.CLEAR,-side,.11*side,1.,.20)
	game.plan()
	if team==1: advance(ceili(game.reaction/DT)+1)
	if team==0: key(KEY_RIGHT)
	if team==0:
		key(KEY_RIGHT,false)
		key(KEY_I)
		key(KEY_I,false)
		check(b.footwork.china_jump and game.jump_order,"automatic China jump missing")
		key(KEY_SPACE)
		key(KEY_SPACE,false)
	check(b.footwork.china_jump,"standard attacking clear must allow China jump")
	for tick_no in 520:
		advance(1)
		if game.rally>0: break
	check(game.rally==1 and b.position.y>.27,"ordinary rally interception")
	# Return the ball immediately, before the striker has finished landing.
	game.ball=game.F.shot(source,game.F.CLEAR,-side,.08*side,.1,.43)
	game.receiver=team
	game.plan()
	if team==0:
		key(KEY_RIGHT)
		key(KEY_RIGHT,false)
	var old=b.footwork
	check(game.waiting_to_land or (team==1 and game.reading_return and game.needs_support(1)),"overlapping approach")
	advance(38)
	check(b.position.y>.01 and b.footwork==old,"second feed interrupted flight")
	advance(130)
	check((b.footwork!=old or (game.close_ball and b.covers(game.landing))) and b.position.y<.001 and not game.waiting_to_land,"lost approach after landing")

func run():
	game=load("res://tour.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.random.seed=72
	if capture: game.automation=true
	a=game.players[0]
	game.players[1].height_m=1.94
	game.apply_stride(a,{"push_strength":.8})
	game.menu.transition(game.menu.HOME,game.Tour.PRACTICE)
	for k in [KEY_ENTER,KEY_DOWN,KEY_DOWN,KEY_ENTER]:
		key(k)
		key(k,false)
	check(game.inspecting_split() and not game.menu.visible,"footwork menu entry")
	check(is_equal_approx(game.players[1].height_m,game.profiles[1].height*.01) and a.push_strength==game.push_strength,"profile leaked into practice")
	var radius:float=a.reach_radius
	direction_keys()
	var slow:=brake_trial(45,DT)
	var fast:=brake_trial(72,DT)
	check(fast.x>slow.x+.05 and fast.y>slow.y+.13,"speed must increase stopping time and distance")
	check(fast.distance_to(brake_trial(36,DT*2.))<.025,"frame rate changed the reversal")
	print("Correction (seconds, metres) slow ",slow," fast ",fast)
	for dt in [DT,DT*2.]:
		for size in [.5,1.15,1.50,2.0]:
			for i in 6: approach(i,size,dt)
	for size in [.50,1.15,2.0]:
		a.reach_radius=size
		finish_drill(0,false,true)
		finish_drill(1,false,true)
		finish_drill(3,true,true)
	a.reach_radius=radius
	for queued in [false,true]:
		finish_drill(0,false,queued)
		finish_drill(1,false,queued)
		finish_drill(2,false,queued)
		finish_drill(2,false,queued,true)
		finish_drill(2,true,queued)
		finish_drill(3,false,queued)
		finish_drill(3,false,queued,true)
		finish_drill(3,true,queued)
	for auto in [true,false]:
		for i in 6:
			inspect(i,auto)
			if capture and auto:
				if i==0: key(KEY_Z)
				game._process(0.)
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("res://build/split%d.png"%(i+1))
	if capture:
		key(KEY_Z)
		game._process(0.)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://build/split-top.png")
	key(KEY_SPACE)
	key(KEY_SPACE,false)
	check(game.phase==game.READY,"reset")
	key(KEY_SPACE)
	key(KEY_SPACE,false)
	for i in 1400:
		advance(1)
		if game.rally==1 and game.slot<0: key(KEY_J)
		if game.inspecting_split(): break
	check(game.inspecting_split() and game.slot<0,"incoming after real serve")
	advance(200)
	var depth:=KEY_DOWN if game.landing.z>a.reach_center().z else KEY_UP
	key(depth,true,true)
	advance(120)
	check(game.foot_phase==game.FootPhase.PLANTED and a.footwork.distance==0.,"serve split did not hold")
	key(depth,false)
	key(KEY_G)
	check(not game.split_only and game.phase==game.READY,"return to play")
	key(KEY_G,false)
	key(KEY_G,true,true)
	check(game.split_only and game.inspecting_split() and not game.multi,"toggle back to split")
	for number in [7,8]:
		for team in [-1,0,1]:
			overhead(number,team,DT,true)
			overhead(number,team,DT*2.,false)
	for dt in [DT,DT*2.]:
		pivot_check(3,false,dt)
		pivot_check(7,false,dt)
		pivot_check(7,true,dt)
	check_jump_choice()
	for team in 2: rally_clear(team)
	print("Split tests failed: ",errors)
	quit(int(errors>0))
