extends SceneTree
const Receive=preload("support/receive.gd")
const F=preload("res://flight.gd")
const W=preload("res://footwork.gd")
var g
var a
var failures:=0

func _initialize(): call_deferred("run")

func check(ok:bool,label:String):
	if ok: return
	failures+=1
	push_error(label)

func tap(code:int,shift:=false,ctrl:=false):
	var event:=InputEventKey.new()
	event.keycode=code
	event.shift_pressed=shift
	event.ctrl_pressed=ctrl
	event.pressed=true
	g._input(event)
	event.pressed=false
	g._input(event)

func bone(label:String)->Vector3:
	return a.to_global(a.rig.get_bone_global_pose(a.bones[label]).origin)

func shown(label:String)->Vector3:
	return a.to_global(a.shape.get_bone_global_pose(a.bones[label]).origin)

func setup(auto_move:bool):
	g.reset()
	g.phase=g.PLAY
	g.receiver=0
	g.assist=auto_move
	g.random.seed=47
	a.serving=false

func malay(dt:float,radius:float):
	setup(false)
	g.ball=F.shot(Vector3(-1.14,2.42,-4.85),F.CLEAR,-1,-.11,1.,.20)
	g.plan(F.CLEAR)
	a.position=W.flat(g.landing)-Vector3(-1.22,0,1.06).normalized()*radius
	a.pose(0.)
	g.plan(F.CLEAR)
	for i in roundi(.15/dt): g.tick(dt,dt)
	tap(KEY_A)
	tap(KEY_I)
	check(not g.jump_order,"Malay jump before Space")
	tap(KEY_SPACE)
	var w=a.footwork
	check(w.malay_jump,"missed manual rear chord")
	var load:=0.
	var overlap:=false
	var support:=INF
	var catch:=INF
	var width:=0.
	var shift:=0.
	var hip:=0.
	var previous:=Vector3.ZERO
	var hip_speed:=0.
	var planted:=Vector3.ZERO
	var slip:=0.
	for i in ceili(2.5/dt):
		if g.rally==0:
			g.tick(dt,dt)
		else:
			# Keep the same landing even for an unreturned winner. Feed a
			# controlled block below, independent of the AI's shot choice.
			g.update_jump(dt)
			a.step_balance(dt,false,Vector3.ZERO,Vector3.ZERO,0.)
			a.pose(dt)
		if not g.rally:
			if w.distance>0. and w.distance<w.pad_end and w.shoes[1].y>W.FLOOR+.005: overlap=true
			if a.position.y<.001 and w.finish>.8 and bone("ShoeR").y<.12: load+=dt
			continue
		if g.rally!=1: break
		if previous!=Vector3.ZERO: hip_speed=maxf(hip_speed,bone("Hip").distance_to(previous)/dt)
		previous=bone("Hip")
		if support==INF and bone("ShoeL").y<.118:
			support=a.strike_age
			hip=bone("Hip").x
		if support!=INF and catch==INF and bone("ShoeR").y<.118:
			catch=a.strike_age
			width=bone("ShoeR").x-bone("ShoeL").x
		if bone("ShoeL").y<.112:
			if planted==Vector3.ZERO: planted=bone("ShoeL")
			slip=maxf(slip,planted.distance_to(bone("ShoeL")))
		if a.strike_age>=a.landing_span+.145:
			shift=bone("Hip").x-hip
			break
	print("Malay r=%.2f v=%s pad=%.3f overlap=%s load=%.3f left=%.3f right=%.3f width=%.3f hip=%.3f"%[radius,w.malay_velocity,w.pad_end,overlap,load,support,catch,width,shift])
	check(g.rally>=1 and w.exchange and support<catch,"missing scissor contact")
	check(support>=.17 and support<=.235,"late first landing after overhead")
	if radius>1.5:
		check(overlap,"pad waited for a separate right swing")
		check(load>.115 and load<.23,"right plant outside takeoff window")
		check(width>.90 and width<1.24 and catch-support>.085 and catch-support<.18,"narrow or simultaneous landing")
		check(shift>.04,"no hip transfer into court")
		print("Landing hip peak %.2f slip %.4f"%[hip_speed,slip])
		check(hip_speed<6. and slip<.015,"landing discontinuity")
		follow_block(dt)
	else:
		check(width<.90,"short overhead forced into wide landing")

func follow_block(dt:float):
	var source:=Vector3(-1.80,1.04,-3.9)
	g.ball=F.new(source,g.MultiBall.arc(source,Vector3(-1.96,0.,1.12),.32))
	g.receiver=0
	g.plan(F.BLOCK)
	var origin:Vector3=a.position
	check(not g.on_route(),"manual launch before key")
	tap(KEY_W)
	tap(KEY_J)
	var before:=[bone("ShoeL"),bone("ShoeR"),bone("Hip")]
	var peak:=0.
	var hip_peak:=0.
	var hop:=0.
	var split:=0.
	for i in ceili(1.6/dt):
		g.tick(dt,dt)
		if g.phase!=g.PLAY or g.rally>1: break
		if not g.on_route():
			before=[bone("ShoeL"),bone("ShoeR"),bone("Hip")]
			continue
		var w=a.footwork
		split=w.split_time
		if w.age<split+.016:
			var now:=[bone("ShoeL"),bone("ShoeR"),bone("Hip")]
			hop=maxf(hop,minf(now[0].y,now[1].y)-W.FLOOR)
			for j in 2: peak=maxf(peak,now[j].distance_to(before[j])/dt)
			hip_peak=maxf(hip_peak,now[2].distance_to(before[2])/dt)
			before=now
	print("Block chase step %.3f hip %.2f ankle %.2f hop %.3f path %s rally %d"%[split,hip_peak,peak,hop,a.position-origin,g.rally])
	check(split>0. and split<=.067 and hop<.014,"double jump after wide landing")
	check(peak<10. and hip_peak<6.,"discontinuous restart from wide landing")
	check(g.rally==2 and a.position.x<-.65,"detour or missed straight block")

func exchange(dt:float,kind:int):
	setup(true)
	var front:=kind in [F.LIFT,F.NET,F.BLOCK,F.CROSS]
	a.position=Vector3(-1.76,0.,1.50 if front else 5.60)
	a.pose(0.)
	g.ball=F.new(a.position+Vector3(.44,1.18 if front else 2.36,-.51),Vector3.ZERO)
	g.fire(0,kind,1,.20 if kind==F.DROP else .62)
	var started:=false
	var speed:=0.
	var width:=0.
	var time:=0.
	var gap:=0.
	var split:=0.
	var visible_gap:=0.
	var slide:=0.
	var prev:=[shown("ShoeL"),shown("ShoeR")]
	for i in ceili(5./dt):
		var old:Vector3=a.position
		if g.rally==1:
			width=bone("ShoeR").x-bone("ShoeL").x
			gap=old.distance_to(a.recovery.target)
			time=g.ball.elapsed
		g.tick(dt,dt)
		if g.phase!=g.PLAY: break
		if g.rally==1:
			speed=old.distance_to(a.position)/dt
			var now:=[shown("ShoeL"),shown("ShoeR")]
			if g.meet-g.ball.elapsed<.16:
				# The display rig smooths travel, but must finish its shift
				# before the directional split inherits this stance.
				if g.meet-g.ball.elapsed<.032:
					visible_gap=maxf(visible_gap,shown("Hip").distance_to(bone("Hip")))
				for j in 2:
					if maxf(prev[j].y,now[j].y)<.112:
						slide=maxf(slide,prev[j].distance_to(now[j]))
			prev=now
		elif g.rally==2:
			if not started and g.on_route():
				split=a.footwork.split_time
				started=true
			if g.slot<0: tap(KEY_J)
		else: break
	print("%s return=%.3f gap=%.3f speed=%.2f width=%.3f split=%.3f rally=%s"%[F.NAMES[kind],time,gap,speed,width,split,g.rally])
	check(g.rally==3,"failed third shot "+F.NAMES[kind])
	if kind in [F.CLEAR,F.FLAT_CLEAR,F.LIFT]: check(gap<.06,"missed comfortable base "+F.NAMES[kind])
	if kind==F.SMASH: check(gap>.25,"unrealistic full return")
	check(speed<1.25,"running through opponent contact "+F.NAMES[kind])
	check(width>.53,"no prepared stance "+F.NAMES[kind])
	check(visible_gap<.045,"display hip missed catch "+str(visible_gap))
	check(slide<.012,"closing shoe slid "+str(slide))
	if started: check(split<.075,"full extra split "+F.NAMES[kind])

# Start from the actual base. Do not move the player to the estimated
# landing circle after reading the feed.
func rear_route(dt:float,goal:Vector3,code:int,delay:float,flat_clear:=false):
	setup(false)
	a.position=g.BASE_MARK
	a.pose(0.)
	var source:=Vector3(.15,2.48,-4.95)
	if flat_clear:
		g.ball=F.shot(Vector3(-1.2,2.37,-5.25),F.FLAT_CLEAR,-1,-.3,.91,.50)
		g.plan(F.FLAT_CLEAR)
	else:
		g.ball=F.new(source,g.MultiBall.arc(source,goal,.14,true))
		g.plan(F.CLEAR)
	var land:Vector3=g.landing
	for i in roundi(.17/dt): g.tick(dt,dt)
	var initial_hip:=shown("Hip").y
	tap(code)
	var w=a.footwork
	var low_hand:=-1.
	var low_hip:=INF
	for i in 16:
		g.tick(delay/16.,delay/16.)
		if shown("Hip").y<low_hip:
			low_hip=shown("Hip").y
			low_hand=shown("Grip").y-low_hip
	var t:float=w.age
	tap(KEY_I)
	tap(KEY_SPACE)
	var label:=str([land,code,delay])
	print("Route ",label," chord=",g.rear_chord," jump=",g.jump_order," malay=",w.malay_jump," time=",g.meet," mark=",g.destination," height=",g.jump_height," step=",w.length)
	check(w==a.footwork and w.age==t,"restarted first step "+label)
	check(g.jump_order and w.malay_jump,"lost rear jump from base "+label)
	if not w.malay_jump: return
	var right_plants:=0
	var push_on_right:=false
	var plant_time:=-1.
	var stride_time:=0.
	var raised:=false
	var lift:=0.
	var left:=INF
	var right:=INF
	var drawn:=false
	var drop:=false
	var extend:=false
	var peak:=0.
	var last:=Vector3.ZERO
	var stance:=Vector3.ZERO
	var stride:=0.
	var carry:=-1.
	var load_hand:=-1.
	var lift_angle:=-1.
	var ready_height:float=shown("Grip").y-shown("Hip").y
	for i in ceili(3./dt):
		g.tick(dt,dt)
		if g.rally==0:
			var eta:float=g.meet-g.ball.elapsed-g.delay
			var shaft:Vector3=a.shape.get_bone_global_pose(a.bones.Grip).basis.y
			var hand_height:=shown("Grip").y-shown("Hip").y
			if w.distance<.035 and shown("Hip").y<low_hip:
				low_hip=shown("Hip").y
				low_hand=hand_height
			if w.distance>=.50*w.length and carry<0.:
				carry=hand_height
				lift_angle=rad_to_deg(asin(shaft.y))
			if eta>=.315: load_hand=hand_height
			if eta<.42 and eta>.24 and shaft.y>.65: drawn=true
			if eta<.20 and eta>.09 and shaft.y<-.50: drop=true
			if eta<.05 and eta>.015 and drop and shaft.y>.15: extend=true
			if eta<.33 and last!=Vector3.ZERO: peak=maxf(peak,shaft.angle_to(last)/dt)
			last=shaft
			if a.position.y>.001: lift=maxf(lift,eta)
			elif w.age>w.split_time:
				var shoe:=shown("ShoeR")
				if a.launch_time>-.065 and shoe.y<.12 and shown("ShoeL").y>.17: push_on_right=true
				if shoe.y>.148: raised=true
				if raised and shoe.y<.119:
					if right_plants:
						stride=W.flat(shoe-stance).length()
						stride_time=plant_time-eta
					plant_time=eta
					stance=shoe
					right_plants+=1
					raised=false
		elif g.rally==1:
			if a.strike_age<=dt+.0001:
				check(g.last_jump and a.struck_hand==1 and a.around_head,"lost round head hit")
				check(a.to_global(a.sweet_spot).distance_to(g.start)<.005,"missed strings")
			if shown("ShoeL").y<.118: left=minf(left,a.strike_age)
			if shown("ShoeR").y<.118:
				right=a.strike_age
				break
		if g.phase!=g.PLAY: break
	print("Rear sequence ",right_plants," plants stride %.3f air %.3f + %.3f right %.3f rotation %.2f guard/drop/release "%[stride,lift,left,right,peak],[drawn,drop,extend])
	print("Guard order %.3f / %.3f / %.3f / %.3f, mid angle %.1f"%[ready_height,low_hand,carry,load_hand,lift_angle])
	check(ready_height<.18 and low_hand<.16,"raised hand during split "+label)
	check(initial_hip-low_hip>.065,"missing compression on the split "+label)
	check(carry>low_hand+.08 and carry<.46 and lift_angle>30. and lift_angle<62.,"missing progressive draw "+label)
	check(load_hand>carry+.10 and load_hand>.48,"last support did not set racket "+label)
	check(drawn and drop and extend and peak<48.,"broken smash preparation "+label)
	check(push_on_right and plant_time-lift>.105 and plant_time-lift<.235,"missing right support "+label)
	check(lift>=.16 and lift<=.23 and left>=.17 and left<=.235 and right>left and right<.41,"air clock "+label)
	if w.length>2.2:
		print("Stride interval %.3f right support %.3f"%[stride_time,plant_time-lift])
		check(w.left_cross and right_plants==2 and stride>(1. if flat_clear else 1.25),"fragmented retreat "+label)
		check(stride_time>.21 and stride_time<.44,"crossing tempo "+label)
	else:
		check(not w.left_cross and right_plants==1,"extra closing step "+label)

func practice_jump(dt:float,automatic:bool,feed:int,direction:int,space_first:=false):
	g.assist=automatic
	g.split_only=true
	var china:=feed==KEY_8
	var shift:=feed==KEY_7 and direction==KEY_S
	tap(feed,shift,not shift)
	check(g.china_drill() if china else g.malay_drill(),"wrong rear feed")
	for i in ceili(.2/dt): g.tick(dt,dt)
	tap(direction)
	var w=a.footwork
	check(not g.jump_order and g.on_route(),"practice changed the direction start")
	if space_first: tap(KEY_SPACE)
	var stroke:=InputEventKey.new()
	stroke.keycode=KEY_I
	stroke.pressed=true
	g._input(stroke)
	check(not g.jump_order and g.selected==F.SMASH,"I must select a grounded smash")
	# The flatter right feed needs an earlier push than the left.
	for i in roundi((.12 if china else .24)/dt): g.tick(dt,dt)
	var elapsed:float=w.age
	var power:float=g.power
	check(not g.jump_order and power>.1,"unexpected takeoff or missing charge")
	if not space_first:
		tap(KEY_SPACE)
		check(g.jump_order and g.charging and g.power==power,"Space lost the smash charge")
		check(w.china_jump if china else w.malay_jump,"wrong jump route")
		if not china:
			check(w.pattern==W.DIRECT and not w.left_cross and g.destination.x<0. and g.destination.z>g.BASE_MARK.z,"not a single left rear step")
	stroke.pressed=false
	g._input(stroke)
	check(not g.charging and w==a.footwork and elapsed==w.age,"restarted approach or held charge")
	var left:=INF
	var right:=INF
	var height:=0.
	var last_grip:Vector3=a.grip_position
	var head:int=a.bones.Head
	for i in ceili(2.5/dt):
		g.tick(dt,dt)
		if china and not space_first and g.rally==0:
			var facing:Basis=a.rig.get_bone_global_pose(head).basis*a.rest[head].transposed()
			check(-facing.z.y<sin(deg_to_rad(30.)),"China jump tipped head back with chest")
			if a.time_to>.25:
				check(a.grip_position.distance_to(last_grip)<.08,"China jump reset the racket arm")
				var span:=bone("HandL").distance_to(a.to_global(a.grip_position))
				check(span>.85,"China jump closed arms during draw")
				last_grip=a.grip_position
			if a.time_to>.23 and a.time_to<.30:
				var width:=bone("ForearmL").distance_to(bone("ForearmR"))
				check(width>.94 and a.grip_position.y>1.42,"China jump needs a wide high guard")
		if g.rally==1:
			if china and not space_first and height==0.:
				var width:=shown("ShoeR").x-shown("ShoeL").x
				var hip:float=shown("Hip").y-a.position.y
				check(width>.86 and hip>.83,"China jump folded at contact")
				check(a.to_global(a.sweet_spot).distance_to(g.start)<.003,"China jump missed the strings")
			height=maxf(height,a.position.y)
			if shown("ShoeL").y<.118: left=minf(left,a.strike_age)
			if shown("ShoeR").y<.118: right=minf(right,a.strike_age)
		if g.drill_done(): break
	check(g.drill_done() and g.last_jump!=space_first and a.struck_kind==F.SMASH,"wrong practice shot")
	if space_first: check(height<.001,"early Space queued a jump")
	elif china:
		check(height>.65 and height<.70,"China jump must meet the high feed at the apex")
		check(right>.35 and right<.42 and right<left and left<INF,"China jump landing")
	else:
		check(a.around_head and height>.17,"missing airborne overhead smash")
		check(left>=.17 and left<=.235 and left<right and right<INF,"Malay jump landing")
	tap(KEY_SPACE)
	check(g.overhead_drill() and g.rally==0 and not g.jump_order,"practice retry lost rear feed")
	g.split_only=false

# Replay the manual scissor and the flat-clear recovery from the match
# camera. Measure the skinned joints on both sides of the hand-off.
func return_sequence(dt:float,manual:bool):
	setup(not manual)
	if not manual: g.random.seed=9
	a.position=g.BASE_MARK
	a.pose(0.)
	g.players[1].position=Vector3(0,0,-3.35)
	g.ball=F.shot(Vector3(-1.2,2.37,-5.25),F.FLAT_CLEAR,-1,-.3,.91,.50)
	g.plan(F.FLAT_CLEAR)
	var start:=roundi(.17/dt)
	var last:=0
	var previous:=Vector3.ZERO
	var grip:=Vector3.ZERO
	var turn:=0.
	var hand_speed:=0.
	var pause:=0.
	var idle:=0.
	var rebound:=0.
	var min_hand:=INF
	var shared:=false
	var caught:=false
	var target:=1 if manual else 7
	var ankle_speed:=0.
	var feet:=[shown("ShoeL"),shown("ShoeR")]
	for i in ceili((3.1 if manual else 12.)/dt):
		if manual:
			if i==start: tap(KEY_A)
			if i==start+roundi(.067/dt):
				tap(KEY_I)
				tap(KEY_SPACE)
		elif g.receiver==0 and g.slot<0 and i>=start:
			tap([KEY_J,KEY_J,KEY_K,KEY_J,KEY_I,KEY_J][g.rally/2])
		var pos:Vector3=a.position
		g.tick(dt,dt)
		if g.phase!=g.PLAY: break
		if not manual and g.rally>=9:
			# A drive to the backhand can leave the right foot across
			# the left when the opponent blocks straight back.
			var now:=[shown("ShoeL"),shown("ShoeR")]
			if last>=9:
				for j in 2: ankle_speed=maxf(ankle_speed,now[j].distance_to(feet[j])/dt)
			feet=now
		if last!=g.rally:
			last=g.rally
			if last==target and manual: tap(KEY_W)
			if last==target+1:
				caught=maxf(shown("ShoeL").y,shown("ShoeR").y)<.13
				if manual:
					tap(KEY_W)
					tap(KEY_J)
			if last>=(3 if manual else 11): break
		if last==target+1:
			if not a.footwork.struck and a.footwork.shared_support>.8: shared=true
			if a.adjustment!=null and a.adjustment.path.shared_support>.8: shared=true
			continue
		if last!=target: continue
		var age:float=a.strike_age
		var arm:=shown("Grip")-shown("Hip")
		var axis:=W.flat(shown("ArmR")-shown("ArmL"))
		if age>.42 and age<.63:
			turn=maxf(turn,rad_to_deg(axis.angle_to(previous)))
			hand_speed=maxf(hand_speed,arm.distance_to(grip)/dt)
		if not manual and age>.19 and age<.40:
			min_hand=minf(min_hand,arm.y)
			rebound=maxf(rebound,arm.y-min_hand)
		if age>.75 and not a.recovery.closing:
			idle=idle+dt if pos.distance_to(a.position)<.04*dt else 0.
			pause=maxf(pause,idle)
		previous=axis
		grip=arm
	print("Return ",target," Hz ",roundi(1./dt)," turn %.2f grip %.2f rebound %.3f idle %.3f planted %s shared %s"%[turn,hand_speed,rebound,pause,caught,shared])
	check(last>=(3 if manual else 11),"return did not link to next shot")
	if not manual:
		print("Drive to block ankle speed ",ankle_speed)
		check(ankle_speed<15.,"defensive feet snapped through the return")
	check(turn<12. and hand_speed<6.,"old draw resumed during recovery")
	check(rebound<.095,"hand rebounded after overhead")
	check(pause<.06,"stopped before closing split")
	check(caught and shared,"last landing did not supply the next split")

func front_return(dt:float,lane:int,code:int,z:float,move_back:=true):
	setup(false)
	a.position=Vector3(0.,0.,z)
	g.players[1].position=Vector3(0,0,-3.35)
	a.pose(0.)
	g.ball=Receive.net_feed(lane)
	g.plan(F.NET)
	tap(KEY_W)
	tap(code)
	var tag:="front %d Hz %d %d %.2f"%[roundi(1./dt),lane,code,z]
	var left:=Vector3.ZERO
	var right:=Vector3.ZERO
	var follow:=0.
	var slide:=0.
	var unweighted:=0.
	var air:=0.
	var rise:=0.
	var speed:=0.
	var prior:=0.
	var release:=INF
	var low:=INF
	var bounce:=0.
	var reach:=0.
	var previous:=[]
	var ankle_speed:=0.
	for i in ceili(3./dt):
		g.tick(dt,dt)
		if g.phase!=g.PLAY or g.rally>=2: break
		if not g.rally:
			if a.footwork.closing and a.time_to<.075:
				low=minf(low,shown("Hip").y)
				reach=maxf(reach,W.flat(shown("Grip")-shown("ArmR")).length())
			continue
		var age:float=a.strike_age
		var l:=shown("ShoeL")
		var r:=shown("ShoeR")
		var hip:=shown("Hip")
		if left==Vector3.ZERO:
			left=l
			if move_back: tap(KEY_S)
			check(a.to_global(a.sweet_spot).distance_to(g.start)<.005,"contact "+tag)
		if age>.40 and not previous.is_empty():
			ankle_speed=maxf(ankle_speed,maxf(l.distance_to(previous[0]),r.distance_to(previous[1]))/dt)
		previous=[l,r]
		if age<.10: right=r
		if age<.05: bounce=maxf(bounce,hip.y-low)
		if age>.10:
			if age<.24: slide=maxf(slide,r.distance_to(right))
			if age<.30: follow=maxf(follow,(l-left).dot(a.footwork.reach))
			if W.flat(r-right).length()>.06: release=minf(release,age)
			rise=maxf(rise,(hip.y-prior)/dt)
			if age<.62: speed=maxf(speed,absf(hip.y-prior)/dt)
			var support:=minf(minf(l.y,r.y)-W.FLOOR,minf(shown("ToeL").y,shown("ToeR").y)-.041)
			air=air+dt if support>.012 else 0.
			unweighted=maxf(unweighted,air)
		prior=hip.y
	print(tag," gather %.3f slide %.3f release %.3f air %.3f rise %.2f speed %.2f bounce %.3f"%[follow,slide,release,unweighted,rise,speed,bounce])
	check(reach>.45 and bounce<.06,"late reach or double dip "+tag)
	check(g.rally>=2,"missed reply "+tag)
	check(follow>.14 and slide<.02,"trailing foot must follow over planted heel "+tag)
	check(release>.23 and release<.49,"late or premature right push "+tag)
	check(unweighted<.105,"lost both supports "+tag)
	check(rise<2.35 and speed<2.8,"hip pop "+tag)
	check(ankle_speed<12.,"shoe snapped on handoff "+tag)

func run():
	g=load("res://main.tscn").instantiate()
	g.settings.file_path=""
	root.add_child(g)
	g.set_process(false)
	g.set_physics_process(false)
	a=g.players[0]
	for hz in [60,120,240]:
		for lane in [-1,1]:
			front_return(1./hz,lane,KEY_K,3.19)
			front_return(1./hz,lane,KEY_J,4.6)
			if hz==240:
				front_return(1./hz,lane,KEY_J,3.19,false)
				front_return(1./hz,lane,KEY_L,3.19)
				front_return(1./hz,lane,KEY_O,3.19)
				front_return(1./hz,lane,KEY_K,5.9)
		return_sequence(1./hz,true)
	return_sequence(1./240.,false)
	for dt in [1./120.,1./240.]:
		for feed in [KEY_7,KEY_8]:
			var side:=KEY_A if feed==KEY_7 else KEY_D
			practice_jump(dt,false,feed,side)
			practice_jump(dt,true,feed,KEY_S)
			practice_jump(dt,false,feed,side,true)
		for key in [KEY_A,KEY_S]:
			rear_route(dt,Vector3(-2.08,0.,5.96),key,.067)
		rear_route(dt,Vector3(-1.62,0.,5.10),KEY_A,.14)
		rear_route(dt,Vector3.ZERO,KEY_A,.067,true)
		rear_route(dt,Vector3(-2.08,0.,5.96),KEY_A,.141)
		for radius in [.461,1.62]: malay(dt,radius)
		for kind in [F.CLEAR,F.FLAT_CLEAR,F.LIFT,F.DROP,F.SLICE,F.SMASH,F.DRIVE,F.NET,F.BLOCK,F.CROSS]:
			exchange(dt,kind)
	print("Linkage tests failed: ",failures)
	quit(int(failures>0))
