extends SceneTree
const F=preload("res://flight.gd")
const S=preload("res://stamina.gd")
const Tour=preload("res://tour.gd")
var g
var errors:=0

func _initialize(): call_deferred("run")

func check(ok:bool,label:String):
	if ok: return
	errors+=1
	push_error(label)

func tap(key:int):
	var e:=InputEventKey.new()
	e.keycode=key
	e.pressed=true
	g._input(e)
	e.pressed=false
	g._input(e)

func ground_run(ratio:float,hz:int)->Vector2:
	g.reset()
	g.energy[0]=ratio
	g.phase=g.PLAY
	g.receiver=1
	g.assist=false
	g.ball=F.shot(Vector3(0.,2.4,4.5),F.CLEAR,1,0.,0.,.5)
	g.plan()
	g.steer_keys[KEY_D]=0.
	var x:float=g.players[0].position.x
	for i in int(.25*hz): g.tick(1./hz,1./hz)
	return Vector2(g.players[0].position.x-x,(ratio-g.energy[0])*g.stamina_capacity(0))

func movement():
	var walk:=S.movement_cost(Vector3.RIGHT,1.)
	var sprint:=S.movement_cost(Vector3.RIGHT,.16)
	check(sprint>walk and walk>S.movement_cost(Vector3.ZERO,1.),"sprint load")
	check(is_equal_approx(sprint,2.*S.movement_cost(Vector3.RIGHT*.5,.08)),"substeps")
	check(is_equal_approx(S.movement_cost(Vector3.UP*.5,.2)-S.movement_cost(Vector3.DOWN*.5,.2),1.2),"jump and landing")
	var fresh:=ground_run(1.,120)
	var tired:=ground_run(.2,120)
	check(fresh.x>tired.x and tired.x>0. and fresh.y>tired.y and tired.y>.08*tired.x,"manual movement load")
	check(fresh.distance_to(ground_run(1.,240))<.02,"frame dependent movement")
	g.assist=true

func strokes():
	check(S.shot_cost(F.SMASH,1.)>S.shot_cost(F.SMASH,.3) and S.shot_cost(F.SMASH,.3)>S.shot_cost(F.CLEAR,1.),"smash load")
	check(S.shot_cost(F.CLEAR,1.)>S.shot_cost(F.NET,1.),"net shot load")
	for i in 2:
		var previous:=INF
		for ratio in [1.,.5,.2,0.]:
			g.reset()
			g.phase=g.PLAY
			g.receiver=i
			g.ball=F.new(Vector3(.3,2.37,g.players[i].side*3.6),Vector3.ZERO)
			g.energy[i]=ratio
			var speed:float=g.run_speed(i)
			if i==0:
				g.slot=4
				g.intercept=g.ball.p
				g.expected_velocity=Vector3.DOWN
				g.power=1.
				g.update_aim_preview(1.)
				check(g.aim_kind==F.SMASH and g.energy[i]==ratio,"preview spent energy")
			g.fire(i,F.SMASH,1,1.)
			check(is_equal_approx(g.energy[i],maxf(0.,ratio-2./g.stamina_capacity(i))) and g.energy[1-i]==1.,"stroke payment")
			check(g.launch<previous and g.launch>0.,"shot speed curve")
			previous=g.launch
			if i==0:
				check(g.aim_velocity.is_equal_approx(g.ball.v),"preview differs from actual shot")
				print("Stamina %.0f%% | %.2f m/s | %.1f km/h"%[ratio*100,speed,g.launch])

func backhand():
	for i in 2:
		for ratio in [1.,.5]:
			for kind in F.DATA.size():
				g.reset()
				g.energy[i]=ratio
				var fore:float=g.stroke_speed(i,kind,1.,1)
				var back:float=g.stroke_speed(i,kind,1.,-1)
				check(is_equal_approx(back/fore,.85 if kind<F.SERVE else 1.),"hand factor "+F.NAMES[kind])
				if kind not in [F.SMASH,F.DRIVE]: continue
				g.phase=g.PLAY
				g.receiver=i
				g.intercept=Vector3(-.3,2.37 if kind==F.SMASH else 1.65,3.6)*g.players[i].side
				g.ball=F.new(g.intercept,Vector3.ZERO)
				g.meet=g.ball.elapsed
				g.expected_velocity=Vector3.DOWN
				if i==0:
					g.locked_hand=-1
					g.slot=4 if kind==F.SMASH else 3
					g.power=1.
					g.update_aim_preview(1.)
				g.fire(i,kind,-1,1.)
				check(is_equal_approx(g.launch,back*3.6),"actual backhand speed")
				if i==0: check(g.aim_velocity.is_equal_approx(g.ball.v),"backhand preview differs")
				if ratio==1.: print("Player ",i," ",F.NAMES[kind]," forehand %.1f backhand %.1f"%[fore*3.6,g.launch])

func backhand_net():
	g.reset()
	g.phase=g.PLAY
	g.receiver=0
	g.intercept=Vector3(-.5,1.05,1.5)
	g.players[0].position=Vector3(0.,0.,2.)
	g.ball=F.new(g.intercept,Vector3.DOWN)
	g.meet=0.
	g.expected_velocity=Vector3.DOWN
	g.locked_hand=g.BACKHAND
	g.slot=2
	g.power=.5
	g.update_aim_preview(1.)
	g.fire(0,F.NET,g.BACKHAND,.5)
	check(g.aim_kind==F.NET and g.aim_velocity.is_equal_approx(g.ball.v),"K backhand preview differs")
	check(is_equal_approx(g.ball.v.length(),F.contact_speed(g.start,F.NET,.5)*.85),"net backhand speed")
	while not (g.ball.landed or g.ball.hit_net) and g.ball.elapsed<3.: g.ball.step()
	check(g.ball.landed and g.ball.p.z<0.,"half-power backhand net shot failed to cross")

func practice():
	g.reset()
	g.spend(0,10.)
	g.spend(1,10.)
	check(g.energy[0]<g.energy[1] and is_equal_approx(g.energy[0],66./76.),"individual capacities")
	var saved:Array=g.energy.duplicate()
	g.split_feed(7)
	tap(KEY_RIGHT)
	for i in 200: g.tick(1./120)
	check(g.stamina_ratio(0)==1. and g.energy==saved,"drill drained stamina")
	tap(KEY_G)
	check(not g.split_only and g.stamina_ratio(0)==saved[0],"drill exit refilled stamina")
	g.finish(false,"落地")
	for i in 30: g.tick(1./120)
	check(g.energy==saved,"idle recovery")
	g.continue_point()
	check(g.energy[0]>saved[0] and g.energy[0]<1. and g.energy[1]>saved[1],"point rest")
	g.reset()
	check(g.energy==[1.,1.],"fresh practice")

func tournament():
	var t=Tour.new()
	t.new_event(Tour.OPEN,3,0)
	g.play_event(t)
	check(g.stamina_capacity(0)==99 and g.stamina_capacity(1)==t.profile(t.rival()).stamina,"tour capacity")
	g.energy=[.4,.2]
	g.receiver=1
	g.finish(false,"落地")
	t.file_path=OS.get_environment("TEMP").path_join("aero-energy-%d.save"%OS.get_process_id())
	check(t.save_progress(),"save progress")
	var saved=Tour.new()
	saved.file_path=t.file_path
	check(saved.load_progress(),"reload progress")
	DirAccess.remove_absolute(t.file_path)
	g.continue_point()
	var after:Array=g.energy.duplicate()
	g.play_event(saved)
	check(g.energy==after and g.energy[0]>.4,"missed rest on resume")
	g.play_event(saved)
	check(g.energy==after,"repeated rest on resume")
	for score in [10,20]:
		saved.d.score=[score,1]
		g.energy=[.4,.9]
		g.receiver=1
		g.finish(false,"落地")
		g.play_event(saved)
		check(g.phase==g.OVER and g.energy==[.4,.9],"early break recovery")
		g.continue_point()
		check(is_equal_approx(g.energy[0],.60 if score==10 else .82) and g.energy[1]==1.,"break recovery")

func run():
	g=load("res://main.tscn").instantiate()
	g.player_stamina=76
	g.opponent_stamina=99
	g.settings.file_path=""
	root.add_child(g)
	g.set_process(false)
	g.set_physics_process(false)
	g.random.seed=343
	movement()
	strokes()
	backhand()
	backhand_net()
	practice()
	tournament()
	print("Stamina tests failed: ",errors)
	quit(mini(1,errors))
