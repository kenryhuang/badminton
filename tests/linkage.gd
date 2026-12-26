extends SceneTree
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

func tap(code:int):
	var event:=InputEventKey.new()
	event.keycode=code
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
		if not g.on_route(): continue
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

func run():
	g=load("res://main.tscn").instantiate()
	g.settings.file_path=""
	root.add_child(g)
	g.set_process(false)
	g.set_physics_process(false)
	a=g.players[0]
	for dt in [1./120.,1./240.]:
		for radius in [.461,1.62]: malay(dt,radius)
		for kind in [F.CLEAR,F.FLAT_CLEAR,F.LIFT,F.DROP,F.SLICE,F.SMASH,F.DRIVE,F.NET,F.BLOCK,F.CROSS]:
			exchange(dt,kind)
	print("Linkage tests failed: ",failures)
	quit(int(failures>0))
