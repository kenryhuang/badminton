extends SceneTree
const M=preload("res://multiball.gd")
const F=preload("res://flight.gd")
const DT:=1./120.
var g
var errors:=0

func _initialize(): call_deferred("run")
func check(ok:bool,why:String):
	if ok: return
	errors+=1
	if errors<=10: push_error(why)

func tap(k:int,shift:=false):
	var e:=InputEventKey.new()
	e.keycode=k
	e.shift_pressed=shift
	e.pressed=true
	g._input(e)
	e.pressed=false
	g._input(e)

func feed_set(mode:int):
	var m=M.new()
	m.rng.seed=239+mode
	m.mode=mode
	var lanes:={}
	var count:=6 if mode==4 else (4 if mode in [3,6] else 2)
	for i in count:
		m.choose_feed()
		lanes[m.label]=true
		var f=F.new(m.source,m.feed_velocity(m.source))
		var at_mid:=Vector3.ZERO
		for j in 900:
			f.step()
			if f.p.z>3.15 and at_mid==Vector3.ZERO: at_mid=f.p
			if f.landed or f.hit_net: break
		check(f.landed and not f.hit_net and not F.Court.singles_out(f.p),"illegal feed "+m.label)
		if mode in [6,7]:
			check(absf(at_mid.x-m.target.x)<.09,"wrong drive or smash lane")
			if mode==6: check(f.peak<=m.source.y+.01,"rising smash")
		else:
			check(f.p.distance_to(m.target)<.08,"missed feed "+m.label)
		if mode in [1,2,5,8]: check(f.peak>4. and f.p.z>5.5,"short clear")
	check(lanes.size()==count,"missing directions "+str(mode))

func session(i:int):
	tap(KEY_1+i-1)
	var m=g.multi
	check(m.mode==i and g.phase==g.READY,"select "+str(i))
	m.rng.seed=873
	var net:=false
	var returns:=0
	var prev:=0
	var stopped:=false
	for j in 3300:
		g.tick(DT,DT)
		if m.fixed() and g.players[1].position.distance_to(m.station())>.002: stopped=true
		if g.phase==g.PLAY and g.receiver==0 and g.slot==-1:
			check(g.landing.z>.10 and not F.Court.singles_out(g.landing),"bad feed in "+str(i))
			if i==8:
				if m.kind==F.BLOCK: net=true
				check((m.kind==F.BLOCK)==m.net_follow,"combination phase")
			if i==4 and m.kind==F.BLOCK:
				check(g.intercept.z>2.50 and g.intercept.y<1.60,"waist intercepted too early")
			var slot:int=[0,1,2,2,2,4,2,3,2 if m.net_follow else 4][i]
			tap(g.SLOTS[slot])
			g.power=.64 if i==1 else .5
			if i in [1,7,8]: g.aim=-.55*signf(g.intercept.x)
			if i==2: g.aim=-1. if returns%2==0 else 1.
		if g.phase==g.PLAY and prev!=g.rally and g.receiver==1:
			returns+=1
			if m.fixed(): check(g.landing.distance_to(m.control_target(g.start,0.))<.08,"lost fixed target")
			if i==2: check(absf(g.landing.x)>1.7 and absf(g.landing.z)<1.8,"short target")
		prev=g.rally
		if m.feeds>=5: break
	check(not stopped,"coach moved off station")
	check(m.feeds>=5 and returns>=2 and m.hits>=2,"failed to continue "+str(i))
	if i==8: check(net,"missing block after smash")
	print("Practice ",i," feeds ",m.feeds," hits ",m.hits," best ",m.longest)

func run():
	g=load("res://tour.tscn").instantiate()
	g.settings.file_path=""
	root.add_child(g)
	g.set_process(false)
	g.set_physics_process(false)
	tap(KEY_G)
	check(g.multi!=null and g.multi.mode==0 and not g.menu.visible,"G menu")
	var click:=InputEventMouseButton.new()
	click.position=g.hud.training_rect(5).get_center()
	click.button_index=MOUSE_BUTTON_LEFT
	click.pressed=true
	g._input(click)
	check(g.multi.mode==6,"click to select")
	g.scores=[4,7]
	var energy:Array=g.energy.duplicate()
	g.assist=true
	for i in range(1,9):
		feed_set(i)
		session(i)
	tap(KEY_3)
	tap(KEY_N)
	check(g.multi.fixed_side==1 and g.players[1].position.x>0.,"switch station")
	tap(KEY_P)
	var delay:float=g.multi.delay
	g._physics_process(.1)
	check(delay==g.multi.delay,"pause advanced feed")
	tap(KEY_P)
	tap(KEY_5)
	g.assist=false
	for j in 900:
		g.tick(DT,DT)
		if g.multi.feeds>=2: break
	check(g.multi.feeds==2 and g.multi.hits==0,"miss must refeed")
	check(not g.on_route(),"automatic start in manual mode")
	tap(KEY_DOWN)
	check(g.on_route(),"manual start missed")
	tap(KEY_R)
	check(g.multi.mode==5 and g.multi.feeds==0,"reset")
	tap(KEY_G)
	check(g.multi==null and not g.split_only and g.scores==[4,7] and g.energy==energy,"drill leaked into match")
	tap(KEY_G,true)
	check(g.inspecting_split() and g.multi==null,"single feed shortcut")
	print("Multiball tests failed: ",errors)
	quit(mini(1,errors))

