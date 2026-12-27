extends SceneTree
const Receive=preload("support/receive.gd")
const F=preload("res://flight.gd")
const W=preload("res://footwork.gd")
var game
var player
var failures:=0

func _initialize(): call_deferred("run")

func check(ok:bool,label:String):
	if not ok:
		failures+=1
		push_error(label)

func bone(n:String)->Vector3:
	return player.rig.get_bone_global_pose(player.bones[n]).origin

# Compare the same flight from several starts. Distances are measured
# from the base, independent of the weight transfer inside the stance.
const DT:=1./240.

func receive(s:int,z:float,radius:float,dt:float)->float:
	game.reset()
	game.phase=game.PLAY
	game.receiver=0
	game.assist=true
	player.serving=false
	player.reach_radius=radius
	var start:=Vector3(s*(1.02 if z<2.5 else .4),0,z)
	# Place the short lunge just outside the landing circle.
	if z==2.16: start.x=s*.27
	player.position=start
	player.pose(0.)
	game.ball=F.shot(Vector3(s*1.42,1.13,-1.26),F.NET,-1,s*.18,0,.35 if z==2.16 else .34)
	if z==2.16: game.ball=Receive.net_feed(s,true)
	game.plan()
	Receive.read_ball(game)
	game.begin_charge(1)
	game.charging=false
	var w=player.footwork
	var path:float=game.destination.distance_to(start)
	var gap:float=W.flat(game.intercept-game.destination).length()
	var tag:=" side %d z %.2f radius %.2f"%[s,z,radius]
	var still:bool=player.covers(game.landing)
	check(game.on_route()!=still,"wrong standing decision"+tag)
	check((player.can_intercept(game.intercept,game.landing,game.meet) if still else gap<=radius+.001),"destination outside reach"+tag)
	if not still: check(gap>=radius-.064 and gap<=radius+.001,"did not stop at circle"+tag)
	var feet:=[]
	var drift:=0.
	var last:=start
	var peak:=0.
	var first_speed:=-1.
	var final_speed:=0.
	var low:=10.
	var high:=0.
	var swings:=0
	var raised:=false
	var launch:=INF
	var arrive:=INF
	var tuck_peak:=-INF
	var peak_time:=0.
	var plant_time:=INF
	var plant_angle:=0.
	var final_angle:=0.
	var heel:Vector3
	for i in ceili(2./dt):
		game.tick(dt,dt)
		var speed:float=player.position.distance_to(last)/dt
		last=player.position
		peak=maxf(peak,speed)
		if speed>.001:
			if first_speed<0.: first_speed=speed
			final_speed=speed
		if w.distance>=.10: launch=minf(launch,w.age)
		if w.distance>=path-.005: arrive=minf(arrive,w.age)
		if w.age>=w.split_time:
			var l:=bone("ShoeL")
			var r:=bone("ShoeR")
			if w.closing and w.pattern==W.DIRECT:
				var thigh:=bone("ThighR")
				var knee:=bone("CalfR")
				var angle:=rad_to_deg((thigh-knee).angle_to(r-knee))
				check(absf(thigh.distance_to(knee)-.42)<.001 and absf(r.distance_to(knee)-.42)<.001,"changed leg length"+tag)
				# Measure shin lag along the approach. Knee height alone
				# also changes with the pelvis on a backhand crossover.
				var lag:float=(knee-r).dot(w.reach)
				if r.y>.15 and lag>tuck_peak:
					tuck_peak=lag
					peak_time=w.age
				if w.heel_roll>.9 and is_inf(plant_time):
					plant_time=w.age
					plant_angle=angle
				if w.lunge>.94 and r.y<.113:
					if heel==Vector3.ZERO: heel=player.to_global(r)
					check(heel.distance_to(player.to_global(r))<.012,"sliding heel"+tag)
				final_angle=angle
			if feet.is_empty(): feet=[l,r]
			drift=maxf(drift,maxf(feet[0].distance_to(l),feet[1].distance_to(r)))
			if r.y>.155 and not raised:
				swings+=1
				raised=true
			if r.y<.13: raised=false
			if w.age<w.split_time+.02: low=minf(low,bone("Hip").y)
			elif w.age<w.split_time+.17: high=maxf(high,bone("Hip").y)
		if game.rally or game.phase!=game.PLAY: break
	print(tag," run %.3f gap %.3f swings %d drift %.3f hip %.3f speed %.3f/%.3f/%.3f"%[path,gap,swings,drift,high-low,first_speed,peak,final_speed])
	check(game.rally==1 and player.to_global(player.sweet_spot).distance_to(game.start)<.003,"missed strings"+tag)
	check(absf(w.distance-path)<.002 and peak<game.run_speed(0)+.002,"missed mark or speed limit"+tag)
	if still:
		check(path<.001 and not w.closing and swings==0 and drift<.02,"extra step inside circle"+tag)
	elif z<2.8:
		check(w.pattern==W.DIRECT and swings==1,"extra stride"+tag)
		check(first_speed<peak*.35 and final_speed<peak*.35,"abrupt push or stop"+tag)
		check(high-low>.035,"no rebound"+tag)
		check(launch<=.15 and arrive<.31,"slow first push"+tag)
		check(tuck_peak>.065 and plant_time>peak_time+.035 and not is_inf(plant_time),"knee must lead shin"+tag)
		check(plant_angle>final_angle+10. and plant_angle<165.,"no knee absorption"+tag)
		check(heel!=Vector3.ZERO,"missing heel plant"+tag)
	return path

func run():
	game=load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	player=game.players[0]
	for s in [-1,1]:
		for dt in [DT,DT*2.]:
			receive(s,1.9,1.5,dt)
			receive(s,2.38,1.5,dt)
			receive(s,2.16,1.5,dt)
			var normal:=receive(s,2.98,1.5,dt)
			var short_arm:=receive(s,2.98,1.15,dt)
			check(short_arm>normal+.08,"ignored reach setting")
	print("Elastic tests failed: ",failures)
	quit(int(failures>0))
