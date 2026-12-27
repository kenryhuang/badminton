extends SceneTree
const Tour=preload("res://tour.gd")
const Court=preload("res://court.gd")
var errors:=0
var g

func _initialize(): call_deferred("run")

func check(ok:bool,note:String):
	if ok: return
	errors+=1
	if errors<12: push_error(note)

func tap(k:int):
	var e:=InputEventKey.new()
	e.keycode=k
	e.pressed=true
	g._input(e)
	e.pressed=false
	g._input(e)

func finish_sets(t,win:bool):
	for side in [0,1,0 if win else 1]:
		for i in 21:
			t.point(side)
			if i==10:
				check(t.d.pause_kind=="interval","interval")
				t.resume_play()
		if t.d.pause_kind=="game": t.resume_play()
	check(t.d.pause_kind=="match","end")
	t.advance()

func progress(mode:int,lose_at:int):
	var t=Tour.new()
	t.new_event(mode,0,1)
	var level:=0
	var seen=[]
	for i in (5 if mode==0 else 4):
		var opponent=t.rival()
		check(opponent>0 and (i==4 or not opponent in seen),"duplicate pairing")
		seen.append(opponent)
		var p=t.profile(opponent)
		check(p.level>level,"opponent level")
		level=p.level
		finish_sets(t,lose_at!=i)
		if t.d.done: break
	check(t.d.done,"did not finish")
	if lose_at<0:
		check(t.d.outcome=="冠军","champion")
		check(t.d.results.size()==15,"incomplete draw")
		check(t.d.history.size()==(5 if mode==0 else 4),"history")
	else: check(t.d.outcome!="冠军","elimination")

func test_ties():
	var t=Tour.new()
	t.new_event(0,0,0)
	t.record(0,1,[[21,19],[21,19]])
	t.record(1,2,[[21,11],[21,12]])
	t.record(2,0,[[21,18],[21,18]])
	for i in 3: t.record(i,3,[[21,0],[21,0]])
	var rows=t.standings(0)
	check(rows[0].id==1 and rows[1].id==0,"three-way points")
	t.d.results.clear()
	t.record(1,0,[[21,19],[21,19]])
	t.record(0,2,[[21,2],[21,2]])
	t.record(2,1,[[21,0],[21,0]])
	t.record(0,3,[[21,0],[21,0]])
	t.record(1,3,[[21,19],[21,19]])
	t.record(3,2,[[21,0],[21,0]])
	check(t.standings(0)[0].id==1,"two-way head to head")

func test_game():
	var m=g.menu
	m.saved=null
	m.transition(m.HOME)
	for k in [KEY_DOWN,KEY_ENTER,KEY_RIGHT,KEY_ENTER,KEY_RIGHT]: tap(k)
	check(m.page==m.VENUE and m.hero_id==1 and m.focus==1,"select")
	var t=Tour.new()
	t.new_event(1,1,1)
	t.file_path=OS.get_environment("TEMP").path_join("aero-test-%d.save"%OS.get_process_id())
	m.show_draw(t)
	tap(KEY_ENTER)
	check(not m.visible and g.players[0].visible and g.players[1].visible and g.hud.visible,"match visible")
	check(g.players[0].reach_radius==1.61 and g.run_speed(0)==4.22,"attributes")
	var v=g.player_flight(Vector3(0,2.4,4),g.F.SMASH,.5).v.length()
	check(v>g.F.launch_speed(g.F.SMASH,.5),"power bonus")
	var full:float=g.player_flight(Vector3(0,2.4,4),g.F.SMASH,1.).v.length()
	check(is_equal_approx(full*3.6,350.),"tournament smash speed limit")
	check(full>g.player_flight(Vector3(0,2.4,4),g.F.SMASH,.99).v.length(),"late charge still matters")
	g.spend(0,.5)
	check(g.run_speed(0)<4.22,"fatigue")
	check(g.panels_hidden() and not g.assist,"tour starts manual and compact")
	tap(KEY_M)
	tap(KEY_Q)
	tap(KEY_M)
	g.settings.toggle(2)
	g.settings.apply_options(true,true,true)
	tap(KEY_ESCAPE)
	check(not g.assist,"competition allowed assistance")
	tap(KEY_U)
	check(not g.panels_hidden(),"tour U cannot show panels")
	tap(KEY_U)
	var first_end=t.d.end
	for side in [0,1,0]:
		for i in 21:
			g.receiver=1-side
			if i in [10,20]:
				g.replay.capture(g,.01,true)
				g.replay.capture(g,.01,false)
			g.finish(false,"落地")
			g.timer=.4
			check(g.panels_hidden(),"tour point restored panels")
			if i==10:
				check(t.d.pause_kind=="interval","11")
				var copy=Tour.new()
				copy.file_path=t.file_path
				check(copy.load_progress() and copy.d==t.d,"saved progress")
			if i==20:
				check(t.d.pause_kind==("match" if t.d.sets.size()==3 else "game"),"game")
			if i in [10,20]:
				var rest:float=g.rest_clock
				tap(KEY_R)
				tap(KEY_ENTER)
				g._physics_process(2.)
				g._process(2.)
				check(g.replay.active and g.replay.paused and g.rest_clock==rest,"replay skipped tournament break")
				tap(KEY_SPACE)
				check(not g.replay.active and g.phase==g.OVER and g.winner==side,"replay advanced tournament")
			tap(KEY_SPACE)
			if i<20: check(g.server==side and g.scores[side]==i+1,"serve")
			if i==10 and t.d.sets.size()==2: check(t.d.end!=first_end,"decider ends")
	check(m.visible and t.d.round==1,"advance from match")
	tap(KEY_ENTER)
	tap(KEY_ESCAPE)
	tap(KEY_H)
	check(m.page==m.HOME and m.focus==3,"home resume")
	tap(KEY_ENTER)
	tap(KEY_ENTER)
	check(g.tour==t and g.tour.d.round==1 and g.panels_hidden() and not g.assist,"resume")
	tap(KEY_ESCAPE)
	tap(KEY_H)
	tap(KEY_UP)
	tap(KEY_ENTER)
	check(m.visible and m.page==m.PRACTICE and m.focus==m.Drill.GUIDE,"practice submenu")
	tap(KEY_ESCAPE)
	check(m.page==m.HOME and m.focus==Tour.PRACTICE and m.saved==t,"practice back lost event")
	tap(KEY_ENTER)
	tap(KEY_UP)
	check(m.focus==m.Drill.DUEL,"practice wrap")
	tap(KEY_ENTER)
	check(not m.visible and not g.tour and g.players[0].visible,"practice")
	check(g.assist and not g.panels_hidden(),"practice inherited tournament restrictions")
	DirAccess.remove_absolute(t.file_path)

func run():
	g=load("res://tour.tscn").instantiate()
	root.add_child(g)
	g.set_physics_process(false)
	g.set_process(false)
	var t=Tour.new()
	t.new_event(1,1,1)
	for i in 29:
		t.point(0)
		if i==10: t.resume_play()
		t.point(1)
		check(t.d.pause_kind=="","deuce")
	t.point(1)
	check(t.d.games==[0,1] and t.d.score==[29,30],"cap")
	t.resume_play()
	check(t.d.score==[0,0] and t.d.server==1,"serve next")
	t.d.score=[21,20]
	t.point(0)
	check(t.d.games==[1,1],"two clear")
	for side in [-1,1]:
		for i in [0,1]:
			var x=side*(1 if i==1 else -1)
			check(not Court.service_out(Vector3(x,0,-side*1.98),side,i),"service line")
			check(Court.service_out(Vector3(x,0,-side*1.96),side,i),"short")
			check(Court.service_out(Vector3(-x,0,-side*3.),side,i),"wrong court")
	for mode in [0,1]:
		for n in 15: progress(mode,-1)
		progress(mode,3)
		progress(mode,4 if mode==0 else 0)
	t.new_event(0,0,0)
	for j in 3: finish_sets(t,false)
	check(t.d.outcome=="小组赛止步","group elimination")
	test_ties()
	test_game()
	print("Tour tests failed: ",errors)
	quit(errors)
