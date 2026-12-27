extends SceneTree
const Receive=preload("support/receive.gd")
const F=preload("res://flight.gd")
const DT:=1./120.
var g
var errors:=0

func _initialize(): call_deferred("run")

func check(ok:bool,label:String):
	if not ok:
		errors+=1
		push_error(label)

func press(code:int,down:=true):
	var event:=InputEventKey.new()
	event.keycode=code
	event.pressed=down
	g._input(event)

func feed(guided:=false,preselect:=false,read:=true):
	g.reset()
	g.phase=g.PLAY
	g.assist=guided
	g.players[0].position=Vector3(0.,0.,3.65 if guided else 5.15)
	if preselect:
		g.receiver=1
		press(KEY_J)
		press(KEY_3)
		check(g.timing_points.is_empty(),"selected timing before a return")
	g.receiver=0
	g.ball=F.shot(Vector3(.3,2.42,-4.5),F.CLEAR,-1,0.,0.,.5)
	g.plan()
	if read: Receive.read_ball(g)

func play_to_contact():
	for i in 420:
		if g.rally or g.phase!=g.PLAY: break
		g.tick(DT,DT)

func exercise(index:int,guided:bool):
	feed(guided,index==1)
	if index!=1:
		press(KEY_3)
		check(g.timing_choice==-1,"timing without shot")
		press(KEY_J)
	check(g.timing_open() and g.timing_points.size()==3,"missing timing options")
	if g.timing_points.size()!=3: return
	var hand:int=g.locked_hand
	var route=g.players[0].footwork
	var options:Array=g.timing_points.duplicate()
	for i in 72:
		if g.power>=.5-.00001: break
		g.tick(F.DT,F.DT)
	press(KEY_D)
	press(KEY_D,false)
	var aim:float=g.aim
	press(KEY_3)
	check(g.charging and g.timing_choice==2,"timing while charging")
	press(KEY_J,false)
	press(KEY_1+index)
	var chosen:Array=options[index]
	check(g.timing_choice==index and g.intercept==chosen[0] and g.meet==chosen[2],"wrong sample")
	check(g.expected_velocity==chosen[1] and g.expected_velocity.y<0.,"wrong velocity")
	check(g.aim==aim and g.locked_hand==hand and is_equal_approx(g.power,.5),"lost shot inputs")
	check(g.players[0].footwork==route,"restarted footwork")
	g.update_aim_preview(0.)
	var predicted:Vector3=g.aim_velocity
	check(g.aim_path[0]==chosen[0],"stale preview origin")
	var feed_ball=g.ball
	play_to_contact()
	check(g.rally==1 and g.start==chosen[0] and is_equal_approx(feed_ball.elapsed,chosen[2]),"contact missed chosen sample")
	check(predicted.distance_to(g.ball.v)<.05,"preview drift")
	check(g.timing_points.is_empty() and g.timing_choice==-1,"timing carried over")
	print("guided ",guided," option ",index+1," at ",feed_ball.elapsed," position ",g.start," pitch ",g.pitch)

func net_approach(depth:float):
	g.reset()
	g.phase=g.PLAY
	g.receiver=0
	g.assist=true
	g.players[0].position=Vector3(0.,0.,depth)
	g.ball=F.shot(Vector3(1.42,1.13,-1.26),F.NET,-1,.18,0.,.34)
	g.plan()
	Receive.read_ball(g)
	press(KEY_K)
	var early:Vector3=g.intercept
	if depth>3.:
		check(not g.timing_open() and g.timing_choice==0,"long run left time to choose")
		check(g.meet>=g.time_to_plant(),"hit before the last step")
		press(KEY_3)
		check(g.intercept==early,"delayed rushed return")
	else:
		check(g.timing_open(),"same net feed should allow a choice from nearby")
		press(KEY_2)
		check(g.timing_choice==1 and g.intercept.y<early.y,"could not wait at the net")
	var planned:Vector3=g.intercept
	play_to_contact()
	check(g.rally==1 and g.start==planned,"missed net contact")

func change_during_step():
	feed(false,false,false)
	var a=g.players[0]
	a.position=Vector3(-1.8,0.,g.landing.z)
	g.plan()
	Receive.read_ball(g)
	press(KEY_RIGHT)
	press(KEY_RIGHT,false)
	press(KEY_J)
	press(KEY_1)
	for i in 360:
		g.tick(DT,DT)
		if a.footwork.distance>0.: break
	var before:float=a.footwork.distance
	press(KEY_3)
	var target:Vector3=g.intercept
	check(before>0. and g.timing_choice==2,"could not wait for a lower point on a step")
	g.tick(DT,DT)
	check(a.footwork.distance>before,"step froze on retiming")
	play_to_contact()
	check(g.rally==1 and g.start==target,"step missed retimed point")

func drive_return(guided:bool,late:=false):
	feed(guided)
	var high:Vector3=g.intercept
	if late:
		while g.ball.elapsed<252*DT: g.tick(DT,DT)
	press(KEY_L)
	press(KEY_L,false)
	g.power=.5
	var point:Vector3=g.intercept
	check(absf(point.y-F.drive_height(point))<.025 and point.y<high.y-.45,"did not wait for drive height")
	check(g.meet>=g.earliest_hit,"late drive ignored swing time")
	g.update_aim_preview(1.)
	var forecast:Vector3=g.aim_velocity
	play_to_contact()
	check(g.rally==1 and g.start==point and g.players[0].struck_kind==F.DRIVE,"drive missed scheduled contact")
	check(forecast.distance_to(g.ball.v)<.05,"drive preview changed")
	var path=F.new(g.start,g.ball.v)
	while not (path.landed or path.hit_net) and path.net_height<0.: path.step()
	var gap:float=path.net_height-F.tape(path.p.x)
	check(gap>.05 and gap<.12 and absf(g.pitch)<2.,"drive passed too high or hit tape")
	print("Drive guided ",guided," late ",late," height %.3f pitch %.2f clearance %.3f"%[g.start.y,g.pitch,gap])

func low_net_return(side:int,key:int,frames:int)->float:
	g.reset()
	g.phase=g.PLAY
	g.receiver=0
	g.assist=false
	var a=g.players[0]
	a.serving=false
	a.position=Vector3(-.57*side,0.,4.9)
	g.ball=F.shot(Vector3(1.42*side,1.13,-1.26),F.NET,-1,.18*side,0.,.34)
	g.plan(F.NET)
	for i in 43: g.tick(DT,DT)
	press(KEY_W)
	press(KEY_W,false)
	press(key)
	for i in frames: g.tick(DT,DT)
	press(key,false)
	g.update_aim_preview(1.)
	var preview:Vector3=g.aim_velocity
	play_to_contact()
	var tag:=" %s hand %d held %d frames"%[char(key),side,frames]
	check(g.rally==1 and g.start.y<.65 and a.struck_hand==side,"wrong low contact"+tag)
	check(a.struck_kind==(F.NET if key==KEY_K else F.CROSS),"wrong touch"+tag)
	check(is_equal_approx(g.last_power,frames*DT/g.CHARGE_SECONDS),"lost charge"+tag)
	check(preview.distance_to(g.ball.v)<.005,"touch preview changed"+tag)
	var f=F.new(g.start,g.ball.v)
	while not (f.landed or f.hit_net) and f.elapsed<4.: f.step()
	check(f.landed and f.p.z<0. and not F.Court.singles_out(f.p),"missed low return"+tag)
	if key==KEY_O: check(f.p.x*side<0.,"cross failed to change sides"+tag)
	return -f.p.z

func switch_drive():
	feed(true)
	var original:Vector3=g.intercept
	press(KEY_L)
	press(KEY_J)
	check(g.intercept==original,"drive height leaked into clear")
	press(KEY_L)
	press(KEY_1)
	check(g.timing_choice==0 and g.intercept.y>2.,"explicit height lost to automatic drive")
	press(KEY_BACKSPACE)
	check(g.intercept==original,"cancel did not restore original high point")
	# Even a textbook China-jump feed starts as an ordinary retreat.
	g.reset()
	g.phase=g.PLAY
	g.receiver=0
	g.assist=true
	g.players[0].position=g.BASE_MARK
	g.ball=F.shot(Vector3(1.14,2.42,-4.85),F.CLEAR,-1,.11,1.,.20)
	g.plan()
	Receive.read_ball(g)
	var retreat=g.players[0].footwork
	check(retreat.active and not retreat.china_jump and not g.jump_order,"automatic jump before selection")
	for i in 6: g.tick(DT,DT)
	press(KEY_L)
	check(not g.jump_order and g.players[0].footwork==retreat and retreat.age>.04 and g.intercept.y<1.72,"drive restarted split or jumped")
	play_to_contact()
	check(g.rally==1 and g.players[0].struck_kind==F.DRIVE and not g.last_jump,"missed grounded drive")

func high_net_return(guided:bool,side:int):
	g.reset()
	g.phase=g.PLAY
	g.receiver=0
	g.assist=guided
	g.players[0].position=Vector3(-.4*side,0.,3.95)
	g.ball=F.new(Vector3(0.,2.4,-2.),Vector3(0.,6.,5.))
	g.plan(F.LIFT)
	Receive.read_ball(g)
	if not guided:
		press(KEY_W)
		press(KEY_W,false)
	press(KEY_K)
	press(KEY_K,false)
	play_to_contact()
	var a=g.players[0]
	check(g.rally==1 and g.start.y<=1.55 and a.struck_kind==F.NET and a.struck_hand==side,"took front K overhead or wrong side")
	check(not g.last_jump and a.to_global(a.sweet_spot).distance_to(g.start)<.005,"net touch off strings")

func light_returns():
	for guided in [false,true]:
		for side in [1,-1]: high_net_return(guided,side)
	g.reset()
	g.phase=g.PLAY
	g.receiver=0
	for key in [KEY_K,KEY_L]:
		g.slot=g.SLOTS.find(key)
		for hand in [1,-1]:
			for z in [.55,1.4,2.1,3.3,4.1]:
				for y in [.3,.75,1.1,1.45]:
					var p:=Vector3(.4*hand,y,z)
					g.power=0.
					var kind:int=g.player_shot(p,Vector3.DOWN)
					check(kind==(F.NET if key==KEY_K and z<2.18 else F.BLOCK),"wrong short return")
					for steer in [0.,-.65*hand]:
						var f=g.stroke_flight(0,p,kind,0.,steer,0.,true,hand)
						while not f.landed and not f.hit_net and f.elapsed<3.: f.step()
						check(f.landed and f.p.z<0. and f.p.z> -3.5 and f.net_height>1.56,"short return failed %s %s %s"%[char(key),p,steer])
	g.slot=3
	g.power=.55
	check(g.player_shot(Vector3(0,1.62,3.25),Vector3.DOWN)==F.DRIVE,"lost midcourt drive")

func run():
	g=load("res://main.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	g.set_physics_process(false)
	light_returns()
	g.server=1
	for guided in [false,true]:
		for i in 3: exercise(i,guided)
		drive_return(guided)
		drive_return(guided,true)
	switch_drive()
	net_approach(1.1)
	net_approach(3.92)
	for side in [-1,1]:
		for k in [KEY_K,KEY_O]:
			var short_touch:=low_net_return(side,k,22)
			var firm_touch:=low_net_return(side,k,36)
			check(firm_touch>short_touch,"holding a net shot did not increase depth")
	change_during_step()
	feed()
	while g.ball.elapsed<252*DT: g.tick(DT,DT)
	press(KEY_J)
	var first:=[]
	for sample in g.candidates:
		if sample[2]>=g.earliest_hit and sample[1].y<0. and g.players[0].can_intercept(sample[0],g.landing,sample[2]-g.ball.elapsed):
			first=sample
			break
	check(not first.is_empty() and g.intercept==first[0] and not g.timing_open(),"late swing did not prioritize highest reachable sample")
	var high:Vector3=g.intercept
	press(KEY_3)
	play_to_contact()
	check(g.rally==1 and g.start==high,"late input delayed contact")
	feed(true)
	press(KEY_J)
	var original:Vector3=g.intercept
	press(KEY_3)
	press(KEY_BACKSPACE)
	check(g.timing_points.is_empty() and g.intercept==original,"cancel left stale contact")
	press(KEY_I)
	press(KEY_2)
	press(KEY_SPACE)
	var jump:Vector3=g.intercept
	press(KEY_3)
	check(g.jump_order and g.intercept==jump and g.timing_points.is_empty(),"retimed jump")
	feed()
	press(KEY_J)
	press(KEY_3)
	var later:float=g.meet
	while g.timing_open() and g.phase==g.PLAY: g.tick(DT,DT)
	press(KEY_1)
	check(g.meet==later and g.timing_choice==2,"changed point during swing")
	print("Contact timing tests failed: ",errors)
	quit(errors)
