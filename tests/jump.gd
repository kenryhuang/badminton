extends SceneTree
const Receive=preload("support/receive.gd")
const F=preload("res://flight.gd")
const DT=1./120
var g
var errors:=0
func _initialize(): call_deferred("run")
func key(code:int,pressed:=true):
	var e:=InputEventKey.new()
	e.keycode=code
	e.pressed=pressed
	g._input(e)

func check(ok:bool,msg:String):
	if not ok:
		errors+=1
		push_error(msg)

func feed(depth:float,x:=.45,kind:=F.CLEAR):
	g.server=1
	g.reset()
	g.phase=g.PLAY
	g.receiver=0
	g.random.seed=157
	g.players[0].position=Vector3(0,0,3.65)
	var p:=Vector3(.15,2.42,-4.5)
	# Deterministic feeds specified by launch inputs, with approximate depths.
	var force:float=.38 if kind==F.DROP else (.185 if depth<5. else (.5 if depth<6. else .81))
	g.ball=F.shot(p,kind,-1,.11 if x>0 else -.29,0,force)
	g.plan()

func nearby(depth:float,x:=.45):
	var auto_move:bool=g.assist
	g.assist=false
	feed(depth,x)
	g.assist=auto_move
	var player=g.players[0]
	player.position=Vector3(g.landing.x-.47,0.,g.landing.z+.24)
	g.plan()
	Receive.read_ball(g)
	check(g.close_ball and not g.on_route(),"standing shot started feet")

func take(depth:float,jump:bool,direction:int,x:=.45)->Vector3:
	nearby(depth,x)
	var a=g.players[0]
	key(KEY_I)
	var hand:int=g.locked_hand
	for i in 36: g.tick(DT,DT)
	key(KEY_I,false)
	if direction: key(direction)
	if jump:
		key(KEY_SPACE)
		key(KEY_SPACE,false)
		check(g.jump_order,"missed jump order at %.2f"%depth)
		check(g.slot==4 and is_equal_approx(g.power,.5) and g.locked_hand==hand,"space changed shot")
	var y0:=0.0
	for i in 580:
		if g.phase!=g.PLAY or g.receiver==1: break
		if i==55 and direction: key(direction,false)
		g.tick(DT,DT)
		check(absf(a.position.y-y0)<.036,"vertical pop")
		y0=a.position.y
	check(g.receiver==1 and g.rally==1 and g.last_jump==jump,"missing contact")
	check(a.to_global(a.sweet_spot).distance_to(g.start)<.003,"racket missed the shuttle")
	check(a.position.y>.27 if jump else a.position.y==0,"unexpected vertical offset")
	check(not g.ball.hit_net and g.landing.z<0,"shot in net")
	var result:=Vector3(g.start.y,-g.landing.z,g.pitch)
	print("jump" if jump else "stand"," feed %.2f key %s  contact %.3f depth %.3f angle %.2f speed %.1f"%[depth,direction,g.start.y,-g.landing.z,g.pitch,g.launch])
	for i in 67: g.tick(DT,DT)
	check(a.position.y==0 and a.knee_bend<.001,"landing failed")
	return result

func check_takeoff(code:int):
	feed(6.12)
	if code==KEY_J: nearby(6.12)
	Receive.read_ball(g)
	key(code)
	key(KEY_SPACE)
	key(KEY_SPACE,false)
	var a=g.players[0]
	var bone:=func(name:String)->Vector3: return a.rig.get_bone_global_pose(a.bones[name]).origin
	var set_height:=0.
	var plant_low:=INF
	var knee_min:=180.
	var lowest:=INF
	var bent:={}
	var extended:=false
	var arched:=false
	for i in 580:
		g.tick(DT,DT)
		if g.receiver==1: break
		var t:float=a.launch_time
		if (a.footwork.finish>.99 or (g.close_ball and t>-.245)) and t<-.10:
			var height:float=bone.call("Hip").y
			var knee:Vector3=bone.call("CalfR")
			var thigh:Vector3=bone.call("ThighR")
			var ankle:Vector3=bone.call("ShoeR")
			var angle:=rad_to_deg((thigh-knee).angle_to(ankle-knee))
			plant_low=minf(plant_low,height)
			knee_min=minf(knee_min,angle)
			check(height<plant_low+.005 and angle<knee_min+2.,"reloaded after right-foot plant")
		if t<-.25: continue
		var hip:Vector3=bone.call("Hip")
		if t<-.24: set_height=hip.y
		if t<0.:
			lowest=minf(lowest,hip.y)
			for side in ["L","R"]:
				var ankle:Vector3=bone.call("Shoe"+side)
				var knee:Vector3=bone.call("Calf"+side)
				var thigh:Vector3=bone.call("Thigh"+side)
				var angle:=rad_to_deg((thigh-knee).angle_to(ankle-knee))
				check(absf(ankle.y-.11)<.001,"foot slid off ground during load")
				if absf(t+.10)<.005:
					check(angle>105. and angle<130.,"missing or excessive knee flexion")
					bent[side]=angle
				if t>-.009:
					check(bent.has(side) and angle>bent[side]+22.,"knees did not extend before takeoff")
					extended=true
		elif t>.1 and a.stroke_time<-.15:
			var neck:Vector3=bone.call("Neck")
			if neck.z-hip.z>.20 and hip.y>.84 and a.foot_mix<.01: arched=true
	key(code,false)
	check(set_height-lowest>.065 and set_height-lowest<.105,"missing shallow countermovement")
	check(plant_low<INF and extended and arched and g.last_jump,"incomplete jump preparation or arch")

func check_early_smash():
	# The descending shuttle first enters reach between two 60 Hz samples.
	nearby(6.12)
	var a=g.players[0]
	var first:float=g.rear_points.front()[2]
	key(KEY_I)
	key(KEY_SPACE)
	key(KEY_SPACE,false)
	check(g.jump_order and is_equal_approx(g.meet,first),"early smash skipped reachable apex")
	var lift:float=g.meet-sqrt(2.*g.jump_height/g.JUMP_G)
	var axes:Array[Vector3]=[]
	var gap:=0.
	var windup_gap:=0.
	var previous:Vector3
	for j in 650:
		g.tick(F.DT,F.DT)
		var shown:Vector3=a.shape.get_bone_global_pose(a.bones.Grip).basis.y
		if a.stroke_time>=-.225 and a.stroke_time<-.10:
			windup_gap=maxf(windup_gap,rad_to_deg(previous.angle_to(shown)))
		previous=shown
		if g.ball.elapsed>lift+F.DT and not g.rally:
			check(a.position.y>0.,"late takeoff after early order")
		if a.stroke_time>=-.100001:
			var axis:Vector3=a.rig.get_bone_global_pose(a.bones.Grip).basis.y
			# Cover all four possible render phases at 60 Hz.
			if axes.size()>=4: gap=maxf(gap,rad_to_deg(axes[-4].angle_to(axis)))
			axes.append(axis)
		if g.rally: break
	key(KEY_I,false)
	check(g.last_jump and axes.size()==25 and axes.front().y<-.8,"incomplete drop to contact")
	check(windup_gap<11.,"skipped a phase of the airborne drop: %.1f degrees per tick"%windup_gap)
	check(gap<38.,"jump smash skipped through upward swing: %.1f degrees per frame"%gap)
	check(a.to_global(a.sweet_spot).distance_to(g.start)<.003,"early smash missed shuttle")

# Keep the previous stroke and the interrupted recovery alive. A fresh
# stationary feed cannot reproduce a return brake resuming at toe-off.
func check_smash_after_return(late:bool):
	g.reset()
	g.random.seed=47
	g.assist=false
	g.phase=g.PLAY
	g.receiver=0
	var a=g.players[0]
	a.serving=false
	a.position=Vector3(1.45,0.,4.5)
	a.pose(0.)
	g.ball=F.new(a.position+Vector3(.44,2.36,-.51),Vector3.ZERO)
	g.fire(0,F.FLAT_CLEAR,1,.4)
	a.pose(F.DT)
	var requested:=false
	for i in 650:
		g.tick(F.DT,F.DT)
		if g.receiver==0 or g.phase!=g.PLAY: break
		if not requested and not g.reading_return and g.meet-g.ball.elapsed<.26:
			key(KEY_W)
			key(KEY_W,false)
			requested=true
	check(g.rally==2 and a.recovery.interrupted and not g.smash_points.is_empty(),"expected a clear during recovery")
	if g.smash_points.is_empty(): return
	var high:Array=g.smash_points.front()
	var rise:=sqrt(2.*(high[0].y-g.jump_base(0))/g.JUMP_G)
	var deadline:float=high[2]-rise+a.LOAD_START
	while g.ball.elapsed<deadline+(.04 if late else -.10) and g.phase==g.PLAY: g.tick(F.DT,F.DT)
	check(g.close_ball and not g.needs_support(0) and g.ball.v.y<0.,"expected settled feet under descending clear")
	key(KEY_SPACE)
	key(KEY_I)
	key(KEY_SPACE,false)
	key(KEY_I,false)
	check(g.jump_order!=late,"wrong launch after interrupted return")
	var contact:float=g.meet
	var drift:=0.
	var dropped:=false
	var swung:=false
	var airborne:=0
	for i in 260:
		g.tick(F.DT,F.DT)
		if g.receiver!=0 or g.phase!=g.PLAY: break
		if a.position.y<=.001: continue
		airborne+=1
		drift=maxf(drift,absf(a.stroke_time+contact-g.ball.elapsed))
		var shaft:Vector3=a.shape.get_bone_global_pose(a.bones.Grip).basis.y
		if shaft.y<-.8: dropped=true
		if dropped and shaft.y>.25: swung=true
	check(g.rally==3 and g.last_jump!=late and a.struck_kind==F.SMASH,"lost smash after recovery")
	check(airborne==0 if late else (airborne>70 and swung and drift<.00001),"return brake froze airborne swing")

func check_vertical_smash():
	var a=g.players[0]
	var assist:bool=g.assist
	g.assist=false
	for depth in [1.1,3.05]:
		for backhand in [false,true]:
			for late in [false,true]:
				g.reset()
				g.phase=g.PLAY
				g.receiver=0
				g.ball=F.new(Vector3(.1,8.0,depth),Vector3(0.,-.01,.16))
				g.plan(F.CLEAR)
				a.position=g.landing.slide(Vector3.UP)
				a.pose(0.)
				g.plan(F.CLEAR)
				Receive.read_ball(g)
				if backhand:
					key(KEY_D)
					key(KEY_D,false)
				var high:Array=g.smash_points.front()
				var rise:=sqrt(2.*(high[0].y-g.jump_base(0))/g.JUMP_G)
				var deadline:float=high[2]-rise+a.LOAD_START
				while g.ball.elapsed<deadline+(.04 if late else -.05): g.tick(F.DT,F.DT)
				key(KEY_SPACE)
				key(KEY_SPACE,false)
				key(KEY_I)
				key(KEY_I,false)
				var tag:=" vertical z %.2f backhand %s late %s"%[depth,backhand,late]
				check(g.locked_hand==(-1 if backhand else 1),"wrong hand"+tag)
				check(g.jump_order!=late,"wrong jump decision"+tag)
				if not late: check(is_equal_approx(g.meet,high[2]),"lowered contact"+tag)
				var drop:=false
				var release:=false
				var peak:=0.
				for i in 250:
					g.tick(F.DT,F.DT)
					peak=maxf(peak,a.position.y)
					if g.rally: break
					if a.position.y<=.001: continue
					var shaft:Vector3=a.shape.get_bone_global_pose(a.bones.Grip).basis.y
					if shaft.y<-.6: drop=true
					if drop and shaft.y>.20: release=true
				check(g.rally==1 and g.last_jump!=late and a.struck_kind==(F.KILL if depth<2.18 else F.SMASH),"lost return"+tag)
				check(peak==0. if late else (drop and release and peak>.55),"incomplete jump swing"+tag)
				if backhand and not late: check(a.recovering_backhand(),"missing landing"+tag)
	g.assist=assist

func check_smash_window():
	# The same feed passes over the front court at jump height but
	# reaches the standing strike farther back, past the short line.
	var a=g.players[0]
	var assist:bool=g.assist
	g.assist=false
	for wait in [-1,0,88,110,197,222]:
		# A lower feed still permits a natural single-foot jump. On the
		# high feed, tick 88 used to buy a late jump by lowering contact.
		var low_feed:bool=wait==-1
		g.server=1
		g.reset()
		g.phase=g.PLAY
		g.receiver=0
		g.ball=F.new(Vector3(.47,2.2 if low_feed else 2.4,-2.),Vector3(0,5.2 if low_feed else 6.25,8. if low_feed else 8.6))
		g.plan()
		a.position=Vector3(0,0,g.landing.z+.1)
		g.plan()
		for i in maxi(0,wait): g.tick(F.DT,F.DT)
		Receive.read_ball(g)
		key(KEY_I)
		key(KEY_SPACE)
		key(KEY_SPACE,false)
		var label:=" (input tick %d)"%wait
		check(g.jump_order==(wait<=0),"wrong jump fallback"+label)
		if g.jump_order:
			var rise:=sqrt(2.*g.jump_height/g.JUMP_G)
			var load:float=g.meet-g.ball.elapsed-rise
			check(rise>=a.Stroke.SMASH_GUARD and g.meet-rise>=g.descent_at-F.DT,"takeoff before descent or too short"+label)
			check(load>=-a.LOAD_START,"cut into takeoff load"+label)
			check(g.jump_height<.40 if low_feed else g.jump_height>.55,"jump height ignored feed"+label)
		var axes:Array[Vector3]=[]
		var peak:=0.
		var single_support:=false
		var bone:=func(name:String)->Vector3: return a.shape.get_bone_global_pose(a.bones[name]).origin
		for i in 320:
			g.tick(F.DT,F.DT)
			peak=maxf(peak,a.position.y)
			if low_feed and a.launch_time>-.05 and a.launch_time<0.:
				var right:Vector3=bone.call("ShoeR")
				var left:Vector3=bone.call("ShoeL")
				if right.y<.12 and left.y>.20 and bone.call("Hip").x>.065: single_support=true
			axes.append(a.shape.get_bone_global_pose(a.bones.Grip).basis.y)
			if g.rally: break
		key(KEY_I,false)
		check(g.rally==1 and g.last_jump==(wait<=0),"wrong smash contact"+label)
		if low_feed:
			check(single_support,"low smash did not push off the right foot")
			check(bone.call("CalfR").z<bone.call("CalfL").z-.08,"missing airborne leg exchange")
		if wait>0 and wait<222:
			check(bone.call("Hip").y>.85,"grounded smash collapsed at contact"+label)
			for side in ["L","R"]:
				var shin:Vector3=bone.call("Shoe"+side)-bone.call("Calf"+side)
				check(shin.z<(.105 if side=="L" else .175),"shin pitched forward "+side+label)
			check(absf(bone.call("ShoeL").y-.11)<.006,"lost front support"+label)
		if wait>0: check(peak==0.,"hopped on a late ball"+label)
		check(a.to_global(a.sweet_spot).distance_to(g.start)<.003,"missed strings"+label)
		if wait==222:
			# The last reachable overhead is too low to wait another 80 ms.
			check(a.struck_kind==F.SMASH and g.start.y<2.1,"lost quick standing return")
			var low:=1.
			for axis in axes: low=minf(low,axis.y)
			check(axes.front().y>.5 and low<-.8 and axes.back().y>.5,"late smash skipped guard or drop")
			continue
		check(axes.size()>=46,"cut off elbow lead"+label)
		if axes.size()<46: continue
		check(axes[-46].y>0. and axes[-25].y<-.8 and axes[-1].y>0.,"missing overhead drop and release"+label)
		# Compare the displayed racket to the saved pose, not just the clock.
		for offset in [45,24,12,0]:
			var pose=g.replay.frames[g.replay.markers.back()-offset].players[0]
			pose.apply(a,pose,0.)
			var axis:Vector3=a.shape.get_bone_global_pose(a.bones.Grip).basis.y
			check(axis.distance_to(axes[-1-offset])<.001,"replay changed swing"+label)
	# A late rear chord used to schedule a 21 cm hop with just 207 ms
	# in ascent, taking off after the raised guard should be in place.
	for side in [1,-1]:
		nearby(6.12)
		a.position=g.landing.slide(Vector3.UP)-Vector3(1.22*side,0,1.06).normalized()*.94
		g.plan()
		for i in (440 if side>0 else 390): g.tick(F.DT,F.DT)
		var direction:=KEY_D if side>0 else KEY_A
		key(direction)
		key(direction,false)
		key(KEY_I)
		key(KEY_I,false)
		check(not g.jump_order and a.adjustment!=null,"late rear hop replaced standing adjustment")
		for i in 210:
			g.tick(F.DT,F.DT)
			if g.rally: break
		check(g.rally==1 and not g.last_jump,"missed grounded rear return")
	g.assist=assist

func check_standing_smash():
	nearby(6.12)
	key(KEY_I)
	key(KEY_SPACE)
	key(KEY_SPACE,false)
	var a=g.players[0]
	var low:=INF
	var entry:=0.
	for i in 480:
		g.tick(DT,DT)
		if a.launch_time>=a.PUSH_START: break
		if a.launch_time<-.40: continue
		var height:float=a.rig.get_bone_global_pose(a.bones.Hip).origin.y
		if low==INF: entry=height
		low=minf(low,height)
		check(height<low+.005,"standing smash rose before compression")
		check(a.grip_position.x>a.shoulder_position.x+.18,"standing smash closed the guard")
	check(entry-low>.02 and entry-low<.105,"missing single standing load")
	key(KEY_I,false)

func check_late_load():
	nearby(6.12)
	key(KEY_I)
	var a=g.players[0]
	for i in 320:
		var window:Dictionary=g.jump_window()
		if not window.sample.is_empty() and window.remaining<.018: break
		g.tick(DT,DT)
	var hip:int=a.bones["Hip"]
	var prior:float=a.rig.get_bone_global_pose(hip).origin.y
	key(KEY_SPACE)
	key(KEY_SPACE,false)
	check(g.jump_order,"last available jump")
	for i in 24:
		g.tick(DT,DT)
		if a.position.y>0.: break
		var height:float=a.rig.get_bone_global_pose(hip).origin.y
		check(absf(height-prior)<.025,"abrupt hip displacement after late jump order")
		prior=height
	key(KEY_I,false)

func check_late_smash_switch():
	nearby(6.12)
	key(KEY_J)
	key(KEY_SPACE)
	key(KEY_SPACE,false)
	key(KEY_J,false)
	var a=g.players[0]
	for i in 660:
		if g.meet-g.ball.elapsed<.085: break
		g.tick(F.DT,F.DT)
	check(g.jump_order and a.position.y>.1,"missing airborne clear")
	key(KEY_I)
	key(KEY_I,false)
	check(g.slot==1 and g.jump_order,"late smash replaced a stroke in flight")
	for i in 36:
		g.tick(F.DT,F.DT)
		if g.rally: break
	check(g.last_jump and g.rally==1 and a.struck_kind==F.FLAT_CLEAR,"lost original jump contact")

func check_smash_clocks():
	# Both smashes leave the strings at the apex. Let each fly without a receiver.
	var landing:=sqrt(2.*(2.89-g.jump_base(0))/g.JUMP_G)
	for z in [3.,5.66]:
		var f=F.shot(Vector3(0.,2.89,z),F.SMASH,1,0.,0.,1.,true,Vector2(.47,-.59))
		while not f.landed and not f.hit_net and f.elapsed<2.: f.step()
		check(f.landed and not F.Court.singles_out(f.p),"smash must land in court")
		check(f.elapsed<landing if z<4. else f.elapsed>landing,"smash flight vs landing")
		print("Smash depth ",z," floor ",f.elapsed," support ",landing)

func bone_world(a,name:String)->Vector3:
	return a.to_global(a.rig.get_bone_global_pose(a.bones[name]).origin)

func shown_flex(a,side:String)->float:
	var thigh:Vector3=a.shape.get_bone_global_pose(a.bones["Thigh"+side]).origin
	var knee:Vector3=a.shape.get_bone_global_pose(a.bones["Calf"+side]).origin
	var ankle:Vector3=a.shape.get_bone_global_pose(a.bones["Shoe"+side]).origin
	return rad_to_deg((knee-thigh).angle_to(ankle-knee))

func check_prepared_smash(gap:Vector3):
	g.assist=false
	g.reset()
	g.phase=g.PLAY
	g.receiver=0
	var a=g.players[0]
	a.serving=false
	var src:=Vector3(.15,2.48,-4.95)
	g.ball=F.new(src,g.MultiBall.arc(src,Vector3(gap.x,0.,5.96),.14,true))
	g.plan(F.CLEAR)
	a.position=g.landing.slide(Vector3.UP)-gap
	a.pose(0.)
	g.plan(F.CLEAR)
	Receive.read_ball(g)
	var tag:=" prepared smash "+str(gap)
	if gap.z>0.:
		key(KEY_S)
		key(KEY_S,false)
		for i in 300:
			if a.adjustment!=null and a.adjustment.age>=a.adjustment.duration: break
			if g.on_route() and g.time_to_plant()<=.001: break
			g.tick(F.DT,F.DT)
		check(g.rear_direction,"missing rear approach"+tag)
	var base:Vector3=a.position
	key(KEY_I)
	key(KEY_I,false)
	key(KEY_SPACE)
	key(KEY_SPACE,false)
	check(g.jump_order and not a.footwork.china_jump and not a.footwork.malay_jump,"restarted moving jump"+tag)
	var arch:=0.
	var turn:=0.
	var tilt:=0.
	var separation:=0.
	var drift:=0.
	var landed:=false
	var left_at:=-1.
	var right_at:=-1.
	var knee_lead:=0.
	var max_flex:=0.
	var min_flex:=INF
	var cushion:=0.
	var descent
	for i in 650:
		g.tick(F.DT,F.DT)
		var trunk:=bone_world(a,"Neck")-bone_world(a,"Hip")
		if a.launch_time<0. and a.launch_time>-.22:
			turn=maxf(turn,(bone_world(a,"ArmR")-bone_world(a,"ArmL")).z)
		if a.position.y>.1 and not g.rally: arch=maxf(arch,trunk.z)
		if absf(a.stroke_time)<.05: tilt=maxf(tilt,rad_to_deg(trunk.angle_to(Vector3.UP)))
		drift=maxf(drift,a.Footwork.flat(a.position-base).length())
		if not g.rally: continue
		if a.strike_age<=F.DT:
			check(a.to_global(a.sweet_spot).distance_to(g.start)<.003,"missed strings"+tag)
		var feet:=bone_world(a,"ShoeR")-bone_world(a,"ShoeL")
		if a.stroke_time>=a.Stroke.JUMP_SMASH_RELEASE:
			if descent==null and a.stroke_time>=.20: descent=g.replay.frames.back().players[0]
			for side in ["L","R"]:
				var flex:=shown_flex(a,side)
				if a.position.y>0.:
					min_flex=minf(min_flex,flex)
					max_flex=maxf(max_flex,flex)
					check(bone_world(a,"Shoe"+side).y>.108,"foot below floor"+tag)
				else:
					cushion=maxf(cushion,flex)
		if not landed: separation=maxf(separation,a.Footwork.flat(feet).length())
		if a.position.y>0. and a.stroke_time>=a.landing_span-.035:
			knee_lead=shown_flex(a,"R")-shown_flex(a,"L")
		if not landed and a.position.y==0.:
			landed=true
			left_at=a.stroke_time
			check(feet.y>.02 and absf(bone_world(a,"ShoeL").y-.11)<.004,"missing left support"+tag)
		if landed and right_at<0. and bone_world(a,"ShoeR").y<=.113: right_at=a.stroke_time
		if landed and a.stroke_time>a.landing_span+.065: break
	check(knee_lead>2. and knee_lead<5.,"right knee bend"+tag)
	check(right_at-left_at>=.035 and right_at-left_at<=.065,"right foot timing"+tag)
	check(min_flex>1. and max_flex<=10.,"airborne knee flex %.1f to %.1f"%[min_flex,max_flex]+tag)
	check(cushion>25.,"missing landing cushion"+tag)
	check(landed and g.last_jump and g.start.y>2.9,"lost high contact"+tag)
	check(turn>.24 and arch>.18,"missing side-on load or arch"+tag)
	check(tilt<12.,"bent at impact %.1f"%tilt+tag)
	check(drift<.01 and separation<.43,"drift %.2f, feet %.2f"%[drift,separation]+tag)
	check(descent!=null,"missing descent frame"+tag)
	if descent!=null:
		# A short leg used to lock straight when fitting the recorded pose.
		a.shape.configure(1.55,45.,1.59,.74)
		descent.apply(a,descent,0.)
		var flex:=shown_flex(a,"L")
		check(flex>1. and flex<=10.,"replayed knee flex %.1f"%flex+tag)
		a.fit_model()

# One feed, three starting depths. Let the normal movement, input and
# racket solver run through the change of possession at the apex.
func directional_jump(depth:float,direction:int,early_reply:=false,held_forward:=false)->float:
	g.assist=false
	feed(4.4)
	var a=g.players[0]
	a.position.z=depth
	g.plan()
	Receive.read_ball(g)
	key(KEY_I)
	key(KEY_SPACE)
	key(KEY_SPACE,false)
	check(g.jump_order,"manual jump rejected")
	var rise:=sqrt(2.*g.jump_height/g.JUMP_G)
	var velocity:=Vector3.ZERO
	var samples:=0
	for i in 430:
		g.tick(DT,DT)
		if a.jump_active:
			if samples==0: velocity=a.jump_velocity
			samples+=1
			check(absf(a.position.z-depth-velocity.z*a.launch_time)<.001,"changed speed during ascent")
		if g.rally or g.phase!=g.PLAY: break
	key(KEY_I,false)
	check(g.last_jump and g.rally==1 and samples>25,"missed moving jump")
	check(a.to_global(a.sweet_spot).distance_to(g.start)<.003,"moving contact missed racket")
	check(signf(velocity.z)==direction and absf(velocity.x)<.001,"wrong takeoff direction")
	var w=a.footwork
	var ready:float=w.push_at()
	var touchdown:=depth+2.*rise*velocity.z
	var stop:float=touchdown+.5*a.jump_brake*velocity.z
	if early_reply:
		if held_forward: key(KEY_W)
		g.assist=not held_forward
		g.receiver=0
		g.ball=F.shot(Vector3(1.42,1.13,-1.26),F.NET,-1,.18,0.,.34)
		g.plan()
		if held_forward:
			check(not g.waiting_to_land and not g.on_route(),"held key bypassed reply")
			key(KEY_W,false)
			key(KEY_W)
		check(g.waiting_to_land,"early block skipped landing")
		if direction<0:
			key(KEY_K)
			key(KEY_K,false)
	else:
		key(KEY_W)
	var anchor:=Vector3.ZERO
	var right_landed:=false
	for i in 100:
		var t:float=a.strike_age
		g.tick(DT,DT)
		if t>=ready: break
		var land:=t-rise
		check(a.footwork==w,"replaced support before recovery")
		if land<0.:
			check(absf(a.position.z-touchdown-velocity.z*land)<.001,"steered in midair")
			check(absf(a.position.y-.5*g.JUMP_G*(rise*rise-t*t))<.001,"wrong vertical acceleration")
		elif direction<0 and early_reply:
			check(a.position.z>=stop-.002 and a.position.z<=touchdown+.002,"landing did not brake")
		elif direction>0:
			var left:=bone_world(a,"ShoeL")
			var right:=bone_world(a,"ShoeR")
			if anchor==Vector3.ZERO:
				anchor=left
				check(absf(left.y-.11)<.004 and right.y>left.y+.02,"left foot did not land first")
				check(left.z-right.z>.40 and right.x-left.x>.38,"feet did not split")
				check(bone_world(a,"Hip").z>a.position.z+.10,"missing rear weight transfer")
				check(bone_world(a,"Thorax").z>bone_world(a,"Hip").z,"missing backward lean")
			if land<.15: check(left.distance_to(anchor)<.005,"left shoe slid while braking")
			if land>.105 and absf(right.y-.11)<.003: right_landed=true
		if land>=a.jump_brake: check(absf(a.position.z-stop)<.001,"ran before the support was ready")
	if direction>0: check(right_landed,"right foot did not settle")
	if early_reply:
		if direction<0:
			var route=a.footwork
			check(route.entry_speed==0. and route.drive_start>0.,"landing replaced split")
			check(route.distance==0. and route.age<=DT*1.01,"ran before opening")
			check(is_equal_approx(route.travel_at(route.lead_time),route.length),"carried speed changed route length")
			if held_forward: key(KEY_W,false)
		for i in 30: g.tick(DT,DT)
		check(not g.waiting_to_land and a.footwork!=w,"no restart after landing")
		if direction<0:
			check(a.position.z<touchdown-.3 and g.depth_aim==0.,"failed to run forward or carried W into aim")
			for i in 200:
				if g.rally>=2 or g.phase!=g.PLAY: break
				g.tick(DT,DT)
			check(g.rally>=2 and a.footwork.struck,"missed net follow-up")
	else:
		key(KEY_W,false)
	print("Jump delta %.3f m, recovery %.3f s"%[touchdown-depth,ready-rise])
	return ready-rise

func start_return_jump(depth:float,deep:=true):
	g.assist=false
	feed(6.12 if deep else 4.4)
	var a=g.players[0]
	a.position.z=depth
	if deep: a.position.x=g.landing.x-.35
	g.players[1].position=Vector3(.5,0.,-3.8)
	g.plan()
	Receive.read_ball(g)
	key(KEY_I)
	key(KEY_SPACE)
	key(KEY_SPACE,false)
	for i in 430:
		g.tick(DT,DT)
		if g.rally or g.phase!=g.PLAY: break
	key(KEY_I,false)
	check(g.last_jump and g.receiver==1 and a.struck_kind==F.SMASH,"missing jump smash for early reply")

# The opponent can block before either foot lands. A return requested
# after impact has not taken a single step when possession changes.
func check_buffered_return(depth:float,code:int,retarget:=false):
	start_return_jump(depth)
	var a=g.players[0]
	var w=a.footwork
	var stop:float=a.position.z+(a.landing_span+.5*a.jump_brake)*a.jump_velocity.z
	if code:
		key(code)
		if code==KEY_UP: key(code,false)
	for i in 80:
		g.tick(DT,DT)
		if g.receiver==0 or g.phase!=g.PLAY: break
	check(g.receiver==0 and a.position.y>0. and g.matches_landing(KEY_W),"expected a quick block before landing")
	if retarget:
		key(KEY_UP)
		key(KEY_UP,false)
	for i in 100:
		if a.strike_age>=w.push_at()+.115: break
		g.tick(DT,DT)
		if not a.jump_active and a.strike_age<w.push_at():
			check(absf(a.position.z-stop)<.001,"return moved during landing")
	check(g.phase==g.PLAY and g.movement_keys().is_zero_approx(),"old key leaked into steering")
	if retarget:
		check(g.on_route() and a.footwork!=w,"new direction did not take priority")
	else:
		check(not g.on_route() and a.footwork==w,"return automatically launched the next split")
		if code:
			check(a.position.z<stop-.04 and a.recovery.active,"quick block swallowed the queued return")
		else:
			check(absf(a.position.z-stop)<.001,"unrequested return after jump")
	if code: key(code,false)

func check_opposite_reply():
	start_return_jump(4.25,false)
	var a=g.players[0]
	key(KEY_W)
	check(g.return_requested and a.jump_active,"missing airborne return command")
	var z:float=a.position.z
	g.receiver=0
	g.ball=F.shot(Vector3(.15,2.42,-4.5),F.CLEAR,-1,.11,0.,.81)
	g.plan(F.CLEAR)
	Receive.read_ball(g)
	check(not g.close_ball and g.matches_landing(KEY_S),"expected a deep reply")
	for i in 80: g.tick(DT,DT)
	check(not g.on_route() and absf(a.position.z-z)<.001,"ran forward away from the reply")
	key(KEY_W,false)

func run():
	g=load("res://main.tscn").instantiate()
	root.add_child(g)
	g.set_physics_process(false)
	g.set_process(false)
	for gap in [Vector3(.47,0.,-.24),Vector3(.6,0.,.5),Vector3(-.6,0.,.5),Vector3(1.2,0.,1.1)]:
		check_prepared_smash(gap)
	var vertical:=directional_jump(4.25,0)
	directional_jump(5.03,-1)
	directional_jump(5.03,-1,true)
	directional_jump(5.03,-1,true,true)
	var backward:=directional_jump(3.11,1)
	check(backward>vertical+.12,"backward landing needs a longer transfer")
	directional_jump(3.11,1,true)
	check_buffered_return(5.22,KEY_W)
	check_buffered_return(6.48,KEY_UP)
	check_buffered_return(5.22,0)
	check_buffered_return(5.22,KEY_W,true)
	check_opposite_reply()
	g.assist=true
	check_early_smash()
	check_smash_after_return(false)
	check_smash_after_return(true)
	g.assist=true
	check_vertical_smash()
	check_smash_window()
	check_smash_clocks()
	for code in [KEY_I,KEY_J]: check_takeoff(code)
	check_standing_smash()
	check_late_load()
	check_late_smash_switch()
	for depth in [4.4,6.12]:
		var ground:=take(depth,false,KEY_S)
		var center:=take(depth,false,0)
		var long_ball:=take(depth,false,KEY_W)
		var steep:=take(depth,true,KEY_S)
		var raised:=take(depth,true,0)
		var deep:=take(depth,true,KEY_W)
		check(ground.y<center.y and center.y<long_ball.y,"stand depth")
		check(steep.y<raised.y and raised.y<deep.y,"jump depth")
		check(steep.x>ground.x+.28 and steep.y<ground.y-1,"high contact and shorter shot")
		check(deep.y-steep.y>long_ball.y-ground.y+.6,"wider jump range")
		check(raised.z<center.z-2 and steep.z<ground.z,"not steeper")
	take(5.5,true,KEY_S,-.6)
	feed(1.2,.32,F.DROP)
	key(KEY_I)
	key(KEY_SPACE)
	check(not g.jump_order and g.slot==4 and g.charging,"low ball should keep original selection")
	nearby(6.12)
	key(KEY_I)
	for i in 600:
		if g.meet-g.ball.elapsed<.14: break
		g.tick(DT,DT)
	key(KEY_SPACE)
	check(not g.jump_order and g.slot==4,"late jump")
	nearby(6.12)
	key(KEY_I)
	key(KEY_SPACE)
	key(KEY_BACKSPACE)
	check(not g.jump_order and g.slot<0 and g.intercept.y<=g.NORMAL_REACH,"cancel")
	# Space may be tapped during a charge, before the opponent makes contact.
	g.server=0
	g.reset()
	g.serve(false)
	key(KEY_I)
	key(KEY_D)
	key(KEY_SPACE)
	key(KEY_SPACE,false)
	check(not g.close_jump and not g.jump_order and g.charging,"preselected jump")
	for i in 600:
		g.tick(DT,DT)
		if g.receiver==0: break
	check(not g.close_jump and g.charging and g.power>.99 and g.aim>.99,"lost charge or aim")
	key(KEY_I,false)
	key(KEY_D,false)
	# Check both the legacy clock and the game's 240 Hz clock. At 1/4
	# speed several distinct skeleton poses must fit in one flight step.
	for hz in [120,240]:
		for rate in [1.,.25]:
			feed(6.12)
			key(KEY_I)
			key(KEY_SPACE)
			key(KEY_SPACE,false)
			var prior:float=-1.
			var samples:=0
			var dt:float=rate/hz
			for i in int(4./dt):
				g.tick(dt,1./hz)
				var t:float=g.players[0].stroke_time
				if t>-.32 and t<-.004:
					if samples>0: check(absf(t-prior-dt)<.00001,"uneven jump clock")
					samples+=1
				prior=t
				if g.receiver==1: break
			check(samples>=floori(.315/dt) and g.last_jump,"jump incomplete")
			var a=g.players[0]
			check(a.to_global(a.sweet_spot).distance_to(g.start)<.003,"high-rate contact")
			print("Jump clock ",hz," Hz at ",rate,"x samples ",samples)
	print("Jump tests failed: ",errors)
	quit(mini(1,errors))
