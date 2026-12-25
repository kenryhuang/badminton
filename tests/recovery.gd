extends SceneTree
const F=preload("res://flight.gd")
const DT:=1./240.
var g
var a
var failures:=0

func _initialize(): call_deferred("run")

func check(ok:bool,label:String):
	if ok: return
	failures+=1
	if failures<16: push_error(label)

func key(k:int,down:=true):
	var event:=InputEventKey.new()
	event.keycode=k
	event.pressed=down
	g._input(event)

func send(from:Vector3,kind:int,auto_move:=true):
	g.reset()
	g.random.seed=47
	g.assist=auto_move
	g.phase=g.PLAY
	g.receiver=0
	a.serving=false
	a.position=from
	a.pose(0.)
	g.ball=F.new(from+Vector3(.44,2.36,-.51),Vector3.ZERO)
	g.fire(0,kind,1,.20 if kind==F.DROP else .62)
	a.pose(DT)
	check(a.footwork.push_at()<.1,"balanced support "+F.NAMES[kind])

func shoe(n:String)->Vector3:
	return a.to_global(a.rig.get_bone_global_pose(a.bones[n]).origin)

func visible_bone(n:String)->Vector3:
	return a.to_global(a.shape.get_bone_global_pose(a.bones[n]).origin)

func rear_pass(side:int):
	send(g.BASE_MARK+Vector3(-side*2.42,0.,0.),F.CLEAR)
	var snapshot
	var feet:=[]
	var hip:=Vector3.ZERO
	var clearance:=INF
	var spacing:=INF
	for i in 420:
		g.movement(DT)
		a.pose(DT)
		if not a.recovery.active: continue
		if a.recovery.settle==0. and a.recovery.progress>.35 and a.recovery.progress<.75:
			var pose=a.shape.cross_pose
			check(pose!=null and pose.flex>0. and pose.chasse_flex==0. and pose.body==Vector3.ZERO and pose.roll==0.,"chasse balance leaked into rear pass")
		var left:=visible_bone("ShoeL")
		var right:=visible_bone("ShoeR")
		spacing=minf(spacing,left.distance_to(right))
		if left.x-right.x<.04: continue
		# Moving right, the left shoe crosses behind. Moving left, the
		# right shoe crosses behind. The near player faces negative Z.
		clearance=minf(clearance,(left.z-right.z)*side)
		if snapshot==null:
			snapshot=g.Replay.Pose.new(a)
			feet=[left,right]
			hip=visible_bone("Hip")
	check(clearance>.15 and clearance<INF,"missing rear pass "+str(side))
	check(spacing>.21,"ankles collided during pass")
	if snapshot!=null:
		snapshot.apply(a,snapshot,0.)
		check(visible_bone("Hip").distance_to(hip)<.001,"lost weight transfer in replay")
		check(visible_bone("ShoeL").distance_to(feet[0])<.001 and visible_bone("ShoeR").distance_to(feet[1])<.001,"lost crossover in replay")

func sample(x:int,z:int,kind:int)->float:
	var start:Vector3=g.BASE_MARK+Vector3(2.*x,0.,2.*z)
	send(start,kind)
	var mark:Vector3=g.return_mark
	var offset:Vector3=mark-g.BASE_MARK
	check(absf(offset.x-.222*x)<.025 and absf(offset.z-.30*z)<.025,"wrong near centre "+str(start))
	var peak:=0.
	var first:=INF
	var crossed:=false
	var plants:=0
	var last:=false
	for i in 600:
		var before:Vector3=a.position
		g.movement(DT)
		a.pose(DT)
		var speed:=before.distance_to(a.position)/DT
		if speed>.001: first=minf(first,i*DT)
		peak=maxf(peak,speed)
		var left:=shoe("ShoeL")
		var right:=shoe("ShoeR")
		if i>70 and right.x<left.x-.04: crossed=true
		if right.y>.145 and not last: plants+=1
		last=right.y>.145
	check(first<.10,"delayed departure")
	check(a.position.distance_to(mark)<.005,"failed to settle")
	if x: check(absf(shoe("ShoeR" if x<0 else "ShoeL").x)<.035,"inside shoe missed line")
	if z==0:
		check(crossed==(x>0 and kind==F.CLEAR),"wrong foot order "+F.NAMES[kind])
		print(F.NAMES[kind]," first ",first," peak ",peak," right swings ",plants)
	return peak

# A tap preserves the route and support delay while changing the tempo.
func compare_return(from:Vector3,kind:int,code:int):
	var arrived:=[-1,-1]
	var goal:=Vector3.ZERO
	for auto_move in [true,false]:
		send(from,kind,auto_move)
		if auto_move: goal=g.return_mark
		check(g.return_mark==goal,"manual target differs")
		if not auto_move:
			key(code)
			key(code,false)
		for i in 600:
			var supported:bool=a.strike_age>=a.footwork.push_at()
			g.movement(DT)
			a.pose(DT)
			if not supported: check(a.position.is_equal_approx(from),"left before push-off")
			var index:=0 if auto_move else 1
			if arrived[index]<0 and a.position.distance_to(goal)<.005: arrived[index]=i
			check(Geometry3D.get_closest_point_to_segment(a.position,from,goal).distance_to(a.position)<.001,"changed return route")
			if not auto_move and a.recovery.active: check(not a.recovery.crossing,"expected manual chasse")
		check(a.position.distance_to(g.return_mark)<.005,"missed ideal return "+str(from))
	check(arrived[1]>=0 and arrived[1]<arrived[0],"no faster return "+F.NAMES[kind])

func clear_matches_drop():
	var frames:Array[Vector3]=[]
	var error:=0.
	for kind in [F.DROP,F.CLEAR]:
		send(Vector3(2.3,0.,5.9),kind,false)
		# Equalize time and stamina. The initial feet still reflect each
		# stroke's follow-through, so compare the shoes after the first pair.
		a.recovery.available=2.
		g.energy[0]=1.
		a.conditioning(0.)
		key(KEY_A)
		key(KEY_A,false)
		for i in 440:
			g.movement(DT)
			a.pose(DT)
			var frame:=[a.position,Vector3(a.recovery.speed,a.recovery.progress,a.recovery.span),shoe("ShoeL"),shoe("ShoeR")]
			if kind==F.DROP: frames.append_array(frame)
			else:
				for j in (4 if a.recovery.progress>=1. else 2):
					error=maxf(error,frames[4*i+j].distance_to(frame[j]))
		check(a.position.distance_to(g.return_mark)<.005,"medium chasse did not finish")
	check(error<.0001,"clear and drop differed by "+str(error)+" m")

func held_return(kind:int,code:int,reply:bool,practice:bool):
	if practice: g.start_multi(g.MultiBall.ATTACK)
	send(Vector3(1.5,0.,4.1),kind,false)
	if practice: g.multi.queue_feed(g)
	var r=a.recovery
	var target:Vector3=r.target
	var direction:Vector3=g.MOVE_AXIS[g.ARROW_AIM.get(code,code)]
	key(code)
	var passed:=false
	var swings:=0
	var last:=0.
	for i in 880:
		g.move_return(0,g.movement_keys(),DT)
		a.pose(DT)
		if a.position.distance_to(target)<.002: passed=true
		if not r.continuing: continue
		check(passed and r.target==target and g.return_mark==target,"skipped or changed recommended mark")
		check(r.crossing==(kind==F.LIFT),"held return changed gait")
		var delta:Vector3=a.position-target
		check(delta.slide(direction).length()<.003 and delta.dot(direction)>0.,"held heading")
		if r.progress<last: swings+=1
		last=r.progress
		if swings>0 and r.progress>.32: break
	check(swings>0 and r.continuing,"did not carry into another stride")
	var release:Vector3=a.position
	if reply:
		g.phase=g.PLAY
		g.receiver=0
		g.ball=F.shot(Vector3(1.42,1.13,-1.26),F.NET,-1,.18,0.,.34)
		g.plan(F.NET)
		check(not g.return_requested and g.movement_keys().is_zero_approx(),"old direction carried into reply")
	else: key(code,false)
	for i in 72:
		g.movement(DT)
		a.pose(DT)
	var stop:Vector3=a.position
	check(stop.distance_to(release)<.4,"extra stride after release or reply")
	for i in 36:
		g.movement(DT)
		a.pose(DT)
	check(stop.is_equal_approx(a.position) and not g.on_route(),"continued without fresh direction")
	if reply:
		key(code,false)
		key(KEY_D)
		key(KEY_D,false)
		check(g.on_route(),"fresh start blocked")
	g.multi=null
	g.split_only=false

func reversed_return():
	send(Vector3(-1.55,0.,4.2),F.DROP,false)
	key(KEY_D)
	var r=a.recovery
	for i in 480:
		g.movement(DT)
		a.pose(DT)
		if r.continuing and r.progress>.45: break
	check(r.continuing,"return did not continue")
	var from:Vector3=a.position
	key(KEY_D,false)
	key(KEY_A)
	var plants:=0
	for i in 160:
		var before:Vector3=a.position
		g.movement(DT)
		a.pose(DT)
		if before.is_equal_approx(a.position) and maxf(shoe("ShoeL").y,shoe("ShoeR").y)<.115: plants+=1
		if a.position.x<before.x-.00001: check(plants>=10,"reversed before settling")
	check(a.position.x<from.x-.25,"held return did not restart")
	key(KEY_A,false)

func rightward_chasse():
	for z in [0.,1.9]:
		for kind in [F.CLEAR,F.LIFT]:
			for manual in [false,true]:
				send(g.BASE_MARK+Vector3(-2.32,0.,z),kind,not manual)
				if manual:
					key(KEY_D)
					key(KEY_D,false)
				var opening:=0.
				var follow:=0.
				var r=a.recovery
				for i in 600:
					g.movement(DT)
					a.pose(DT)
					if not r.active: continue
					check(not r.crossing and r.lead==1,"left court return must open right")
					var left:=visible_bone("ShoeL")
					var right:=visible_bone("ShoeR")
					check(right.x>left.x+.10,"left ankle passed right during chasse")
					if r.progress<.65: opening=maxf(opening,right.y)
					if r.progress>.43: follow=maxf(follow,left.y)
				check(opening>.14 and follow>.14,"missing push or gather")
				check(a.position.distance_to(g.return_mark)<.005,"rightward chasse missed target")

func diagonal_pass(side:int):
	send(g.BASE_MARK+Vector3(-side*2.,0.,2.),F.CLEAR)
	var clearance:=INF
	for i in 450:
		g.movement(DT)
		a.pose(DT)
		if not a.recovery.active: continue
		var nearest:=Geometry3D.get_closest_points_between_segments(
			visible_bone("ShoeL"),visible_bone("CalfL"),
			visible_bone("ShoeR"),visible_bone("CalfR"))
		clearance=minf(clearance,nearest[0].distance_to(nearest[1]))
	check(clearance>.09 and clearance<INF,"shins too close on diagonal return")

func chasse_balance(side:int,z:int,kind:int):
	var x:=2.42 if z==0 else 2.
	send(g.BASE_MARK+Vector3(-side*x,0.,z),kind)
	var low:=INF
	var high:=-INF
	var stretch:=0.
	var peak:=0.
	var prev:=0.
	var error:=0.
	for i in 480:
		g.movement(DT)
		a.pose(DT)
		var r=a.recovery
		if not r.active: continue
		for n in ["Grip","HandR"]:
			error=maxf(error,visible_bone(n).distance_to(shoe(n)))
		check(not r.crossing,"expected chasse return")
		for n in ["ShoeL","ShoeR"]:
			error=maxf(error,visible_bone(n).distance_to(shoe(n)))
		var hip:=visible_bone("Hip")
		var spine:=hip.distance_to(visible_bone("Chest"))
		# Compare the exact same bent torso without the balance pass.
		# The strike itself changes the distance from hip to chest.
		var pose=a.shape.cross_pose
		a.shape.follow(true)
		var unshifted:=visible_bone("Hip").distance_to(visible_bone("Chest"))
		stretch=maxf(stretch,absf(spine-unshifted))
		a.shape.follow(true,0.,pose)
		# Measure the transfer between the two strides, excluding the
		# initial follow-through and the rise into the ready position.
		if r.progress<.65 or r.progress>=r.pairs-.20: continue
		low=minf(low,hip.y)
		high=maxf(high,hip.y)
		if prev!=0.: peak=maxf(peak,absf(hip.y-prev)/DT)
		prev=hip.y
	check(error<.0001,"return changed a pinned anchor")
	check(stretch<.0001,"waist stretched across foot exchange")
	check(high-low>.009 and high-low<.052 and peak<1.15,"uneven or rigid weight transfer "+str([side,z,kind,high-low,peak]))

func interrupted_return(kind:int,phase:float,early:bool,dt:float):
	send(Vector3(-2.,0.,5.6),kind,false)
	key(KEY_D)
	var r=a.recovery
	for i in 360:
		g.movement(dt)
		a.pose(dt)
		if r.progress>=phase: break
	var old=a.footwork
	var origin:Vector3=a.position
	var feet:=[shoe("ShoeL"),shoe("ShoeR")]
	var last:=feet.duplicate()
	var shown:=[visible_bone("ShoeL"),visible_bone("ShoeR")]
	g.receiver=0
	g.ball=F.shot(Vector3(1.42,1.13,-1.26),F.NET,-1,.18,0.,.34)
	g.plan()
	check(not g.on_route() and not g.return_requested,"held return launched next shot")
	key(KEY_D,false)
	if early:
		key(KEY_W)
		key(KEY_W,false)
	var peak:=0.
	var slip:=0.
	var age:=0.
	while age<.32:
		g.tick(dt,dt)
		if g.on_route(): break
		age+=dt
		for j in 2:
			var foot:=shoe("ShoeL" if j==0 else "ShoeR")
			peak=maxf(peak,foot.distance_to(last[j])/dt)
			if feet[j].y<=.111:
				slip=maxf(slip,feet[j].distance_to(foot))
				slip=maxf(slip,shown[j].distance_to(visible_bone("ShoeL" if j==0 else "ShoeR")))
			last[j]=foot
	var travel:float=origin.distance_to(a.position)
	check(age>=.03 and travel>.003 and travel<.55,"missing or excessive step completion")
	check(peak<14. and slip<.005,"interrupted foot popped or support slipped")
	check(maxf(last[0].y,last[1].y)<.117,"split before both shoes landed")
	check(last[0].distance_to(last[1])>.20,"gathered onto support shoe")
	if not early:
		var stop:Vector3=a.position
		for i in 24: g.tick(dt,dt)
		check(a.position.is_equal_approx(stop) and not g.on_route(),"kept returning without a new press")
		key(KEY_W)
		key(KEY_W,false)
	check(g.on_route() and old!=a.footwork,"new direction lost after landing")

func left_rear_clear():
	g.reset()
	g.assist=false
	g.phase=g.PLAY
	g.receiver=0
	a.serving=false
	a.position=Vector3(0.,0.,3.12)
	a.pose(0.)
	g.ball=F.shot(Vector3(-1.14,2.42,-4.85),F.CLEAR,-1,-.32,0.,.66)
	g.plan()
	key(KEY_LEFT)
	key(KEY_LEFT,false)
	key(KEY_J)
	for i in 900:
		if i==48: key(KEY_J,false)
		if g.receiver==1 or g.phase!=g.PLAY: break
		g.tick(DT,DT)
	check(g.receiver==1 and a.footwork.exchange and a.position.x< -2.,"missing rear scissor")
	key(KEY_RIGHT)
	key(KEY_RIGHT,false)
	for i in 42: g.tick(DT,DT)
	check(a.recovery.active and not a.recovery.crossing and shoe("ShoeR").y<.115,"scissor froze during return")

func run():
	g=load("res://main.tscn").instantiate()
	g.settings.file_path=""
	root.add_child(g)
	g.set_process(false)
	g.set_physics_process(false)
	a=g.players[0]
	reversed_return()
	rightward_chasse()
	rear_pass(-1)
	for side in [-1,1]:
		diagonal_pass(side)
		for z in [0,2,-2]:
			for kind in [F.DROP,F.SMASH]:
				chasse_balance(side,z,kind)
	left_rear_clear()
	clear_matches_drop()
	for kind in [F.SMASH,F.CLEAR,F.LIFT]:
		for code in [KEY_A,KEY_UP]:
			held_return(kind,code,false,false)
			held_return(kind,code,true,code==KEY_UP)
	for shot in [F.SMASH,F.DRIVE,F.SLICE]:
		for code in [KEY_A,KEY_W]: compare_return(Vector3(2.30,0.,5.9),shot,code)
	for dt in [DT,2.*DT]:
		for kind in [F.CLEAR,F.SMASH]:
			interrupted_return(kind,.18,false,dt)
			interrupted_return(kind,.54,true,dt)
			interrupted_return(kind,.73,false,dt)
			interrupted_return(kind,1.25,true,dt)
	send(Vector3(-2.,0.,5.6),F.CLEAR,false)
	key(KEY_A)
	key(KEY_A,false)
	for i in 90: g.tick(DT,DT)
	check(a.position.is_equal_approx(Vector3(-2.,0.,5.6)),"wrong tap started a return")
	for x in [-1,0,1]:
		for z in [-1,0,1]:
			if not (x or z): continue
			sample(x,z,F.SMASH)
			var from:Vector3=g.BASE_MARK+Vector3(2.*x,0.,2.*z)
			var across:=KEY_D if x<0 else KEY_A
			var depth:=KEY_DOWN if z<0 else KEY_UP
			compare_return(from,F.CLEAR,across if x else depth)
			compare_return(from,F.SMASH,depth if z else across)
	# Keep the original receiving pace for the tempo comparison. A fast
	# receiver can make even the drop require an urgent recovery.
	var pace:float=g.players[1].pace
	g.players[1].pace=3.7
	var slow:=sample(-1,0,F.CLEAR)
	var regular:=sample(-1,0,F.DROP)
	check(regular>slow,"ordinary chasse did not speed up from clear")
	for shot in [F.SMASH,F.SLICE]:
		check(sample(-1,0,shot)>regular*1.1,"fast reply needs faster feet")
	g.players[1].pace=pace
	send(g.BASE_MARK+Vector3(-.12,0.,.15),F.SMASH)
	check(a.position.is_equal_approx(g.return_mark),"stepped away inside ready stance")
	var w=a.footwork
	var ready:float=w.push_at()
	w.absorb(a,Vector3.ZERO,Vector3(.35,1.66,-1.44))
	var leaning:float=w.push_at()
	w.absorb(a,Vector3.FORWARD*4.,Vector3(.35,1.66,-1.44))
	check(ready<leaning and leaning<w.push_at(),"front lean and momentum did not increase delay")
	send(Vector3(-2.,0.,1.3),F.CLEAR,false)
	var start:Vector3=a.position
	for i in 60: g.tick(DT,DT)
	check(a.position.is_equal_approx(start),"manual return without direction")
	key(KEY_D)
	key(KEY_S)
	for i in 72: g.tick(DT,DT)
	check(a.position.x>start.x+.2 and a.position.z>start.z+.2,"manual return did not start")
	key(KEY_D,false)
	key(KEY_S,false)
	g.start_multi(g.MultiBall.ATTACK)
	send(Vector3(-2.,0.,5.6),F.SMASH,false)
	key(KEY_D)
	key(KEY_D,false)
	g.multi.queue_feed(g)
	for i in 120: g.tick(DT,DT)
	check(a.position.x>-1.5 and a.position.z<5.1,"lost return across feed")
	send(Vector3(-2.,0.,5.6),F.SMASH,false)
	g.multi.queue_feed(g)
	key(KEY_W)
	key(KEY_W,false)
	for i in 120: g.tick(DT,DT)
	check(a.position.x>-1.5 and a.position.z<5.1,"ignored tap between feeds")
	print("Recovery tests failed: ",failures)
	quit(int(failures>0))
