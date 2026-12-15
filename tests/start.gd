extends SceneTree
const F=preload("res://flight.gd")
const W=preload("res://footwork.gd")
const DT:=1./240.
var game
var a
var errors:=0

func _initialize(): call_deferred("run")

func check(ok:bool,label:String):
	if not ok:
		push_error(label)
		errors+=1

func key(code:int,down:=true):
	var event:=InputEventKey.new()
	event.keycode=code
	event.pressed=down
	game._input(event)

func feed(s:int,x:float,z:float):
	game.reset()
	game.phase=game.PLAY
	game.receiver=0
	game.assist=true
	a.serving=false
	game.ball=F.shot(Vector3(s*1.14,2.42,-4.85),F.CLEAR,-1,s*.32,0.,.66)
	game.plan()
	a.position=Vector3(game.landing.x-s*x,0,game.landing.z-z)
	a.pose(0.)
	game.plan()

func shoe(side:String)->Vector3:
	return a.rig.get_bone_global_pose(a.bones["Shoe"+side]).origin

func advance(n:int):
	for i in n: game.tick(DT,DT)

func split(s:int,z:float):
	feed(s,1.6,z)
	var start:Vector3=a.position
	advance(42)
	check(not a.footwork.active and start.is_equal_approx(a.position),"ran before first input")
	var code:=KEY_LEFT if s<0 else KEY_D
	key(code)
	var w=a.footwork
	check(w.active and w.push==-s and w.age==0.,"input did not start split")
	key(code,false)
	advance(10)
	key(KEY_UP)
	key(KEY_UP,false)
	check(w==a.footwork and w.age>0.,"second key restarted split")
	advance(13)
	var diff:=shoe("R")-shoe("L")
	check(diff.x>.19 and w.load>.94,"no split or no pressure")
	if z==0.:
		check(absf(diff.z)<.01,"lateral stance must be level")
	else:
		check(diff.z*s*signf(z)>.22,"wrong leading foot")
	var chest:int=a.bones["Chest"]
	var facing:Vector3=a.rig.get_bone_global_pose(chest).basis*a.rest[chest].transposed()*Vector3.FORWARD
	check(facing.x*s>.20,"chest did not turn on split")
	game.begin_charge(1)
	key(KEY_RIGHT)
	advance(3)
	key(KEY_RIGHT,false)
	check(a.footwork==w,"aim restarted split")

func rear(left:float,entry:int,mixed:bool):
	feed(-1,left,3.2 if mixed else 2.45)
	key(KEY_A)
	key(KEY_A,false)
	var w=a.footwork
	check(w.entry==entry and w.push==1,"rear corner choice")
	check((w.pattern==W.CHASSE_CROSS)==mixed,"mixed selection")
	var padded:=false
	var passed:=false
	var together:=false
	var front_arc:=false
	var fixed:Vector3
	var gap:=INF
	for i in 560:
		if i==180:
			game.begin_charge(1)
			game.charging=false
		advance(1)
		if game.rally or game.phase!=game.PLAY: break
		var l:=shoe("L")
		var r:=shoe("R")
		gap=minf(gap,l.distance_to(r))
		if i==23: fixed=a.to_global(r)
		if w.distance>.10 and w.distance<.2 and l.y>.148 and fixed.distance_to(a.to_global(r))<.012: padded=true
		if a.pivot>.25 and a.pivot<.75 and r.z<l.z-.12 and r.y>.16: front_arc=true
		var along:float=(r-l).dot(w.route)
		if w.distance>.55 and w.distance<.78 and absf(along)<.14: together=true
		if together and w.distance>1.1 and w.distance<1.9 and along>.25: passed=true
	print("rear ",left," route ",w.entry," gait ",w.pattern," gap ",gap," hit ",a.struck_hand)
	check(game.rally==1 and gap>.19,"rear approach contact or foot collision")
	if entry==W.MALAY:
		check(padded and a.struck_hand==1 and a.around_head,"left pad then overhead")
	else:
		check(front_arc and a.struck_hand==-1 and a.pivot>.9,"turn from front to backhand")
	if mixed: check(together and passed,"feet must close before passing")

func run():
	game=load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	a=game.players[0]
	for s in [-1,1]:
		for z in [-1.,0.,2.]: split(s,z)
	rear(.7,W.MALAY,false)
	rear(2.1,W.BACK_TURN,false)
	rear(2.1,W.BACK_TURN,true)
	feed(-1,.7,2.)
	game.assist=false
	key(KEY_DOWN)
	check(a.footwork.entry==W.MALAY,"manual retreat can still reach an overhead")
	key(KEY_DOWN,false)
	feed(-1,.7,2.)
	game.candidates=[[a.position+Vector3(-.62,2.1,1.9),Vector3.ZERO,.24]]
	check(game.stance_for(a)==-1,"too late to get under a high return")
	game.assist=false
	key(KEY_S)
	advance(24)
	key(KEY_S,false)
	check(a.footwork.active and a.position.z>game.landing.z-2.,"manual start")
	check(W.choose_pattern(2.26,.49)==W.CHASSE and W.choose_pattern(2.26,.90)==W.CROSSOVER,"flight time must affect footwork")
	print("Start tests failed: ",errors)
	quit(int(errors>0))
