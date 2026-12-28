extends SceneTree
const Receive=preload("support/receive.gd")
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

func feed(s:int,x:float,z:float,power:=.66):
	game.reset()
	game.phase=game.PLAY
	game.receiver=0
	game.assist=false
	a.serving=false
	game.ball=F.shot(Vector3(s*1.14,2.42,-4.85),F.CLEAR,-1,s*.32,0.,power)
	game.plan()
	a.position=Vector3(game.landing.x-s*x,0,game.landing.z-z)
	a.pose(0.)
	game.plan()
	Receive.read_ball(game)

func shoe(side:String)->Vector3:
	return a.rig.get_bone_global_pose(a.bones["Shoe"+side]).origin

func advance(n:int):
	for i in n: game.tick(DT,DT)

func split(s:int,z:float,level:=false):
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
	advance(ceili(w.split_time/DT)-10)
	check(a.position.distance_to(start)<.001,"moved before landing")
	var diff:=shoe("R")-shoe("L")
	check(diff.x>.19 and w.load>.94,"no split or no pressure")
	if level:
		check(w.parallel and not w.rear and w.entry==W.STANDARD,"side mistaken for corner")
		check(absf(diff.z)<.01 and absf(diff.y)<.01 and diff.x>.60,"lateral stance must be level")
		for side in ["L","R"]:
			var toe:Vector3=a.rig.get_bone_global_pose(a.bones["Toe"+side]).origin
			check(W.flat(toe-shoe(side)).normalized().dot(Vector3.FORWARD)>.998,"toes should face net")
		var hip:Vector3=a.rig.get_bone_global_pose(a.bones["Hip"]).origin
		check(hip.x*s<-.025,"must load opposite foot")
		var support:="R" if s<0 else "L"
		var lead:="L" if s<0 else "R"
		var plant:Vector3=a.to_global(shoe(support))
		while w.distance<.085 and w.age<.28: advance(1)
		check(plant.distance_to(a.to_global(shoe(support)))<.01,"push foot slid")
		check(shoe(lead).y>shoe(support).y+.025,"side foot should lift first")
	elif s<0 and z<0.:
		check(diff.z>.15 and diff.z<.25,"left-front stance needs a short stagger")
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
	feed(-1,left,3.75 if mixed else 2.45)
	if entry==W.BACK_TURN: game.locked_hand=game.BACKHAND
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
		if i+1==ceili(w.split_time/DT): fixed=a.to_global(r)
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

func await_correction():
	check(game.wrong_step!=null and not game.on_route(),"correction skipped braking")
	for i in 140:
		advance(1)
		if game.wrong_step==null: break
	check(game.foot_phase==game.FootPhase.SPLIT and a.footwork.replant,"missing corrected plant")

func manual_keys():
	# Either component of a diagonal starts the same full approach.
	for side in [-1,1]:
		var lateral:=KEY_LEFT if side<0 else KEY_RIGHT
		var wrong:=KEY_D if side<0 else KEY_A
		for dz in [-1.65,2.7]:
			var depth:=KEY_UP if dz<0. else KEY_DOWN
			var reverse:=KEY_DOWN if dz<0. else KEY_UP
			for width in [.42,2.1]:
				feed(side,width,dz)
				key(lateral)
				key(lateral,false)
				check(game.foot_phase==game.FootPhase.SPLIT,"lateral tap missed diagonal")
				var target:Vector3=game.destination
				var push:int=a.footwork.push
				for code in [depth,KEY_W if dz<0. else KEY_S]:
					feed(side,width,dz)
					key(code)
					key(code,false)
					advance(3)
					check(game.foot_phase==game.FootPhase.SPLIT and a.footwork.age>0.,"depth tap missed diagonal")
					check(a.footwork.push==push and game.destination.is_equal_approx(target),"key changed the route")
			# Leave space behind the player for a real backward push.
			feed(side,.42,dz,.45 if dz<0. else .66)
			var start:Vector3=a.position
			key(reverse)
			advance(6)
			check(game.wrong_step!=null and a.footwork.direction.z*dz<0. and a.position==start,"wrong depth split")
			key(depth)
			key(depth,false)
			key(reverse,false)
			await_correction()
			check((a.position.z-start.z)*dz<0.,"did not commit to opposite depth")
			feed(side,.42,dz)
			start=a.position
			key(wrong)
			advance(6)
			check(a.footwork.active and a.footwork.direction.x*side<0. and a.position==start,"wrong side split")
			key(lateral)
			key(lateral,false)
			key(wrong,false)
			await_correction()
			var from:Vector3=a.position
			check((from.x-start.x)*side<0. and a.footwork.push==-side,"correction while wrong key held")
			advance(3)
			check(a.position.is_equal_approx(from) and a.footwork.age>0.,"tap did not keep split")
			feed(side,.14,dz)
			start=a.position
			key(reverse)
			advance(4)
			key(reverse,false)
			check(not game.on_route() and a.footwork.direction.z*dz<0.,"opposite depth near centre")
			feed(side,.14,dz)
			key(lateral)
			advance(4)
			key(lateral,false)
			if dz>0.:
				# A high shuttle just off the centre line still accepts the
				# matching side of the rear jump chord.
				check(game.on_route() and game.rear_direction and game.wrong_step==null,"narrow rear diagonal")
				continue
			check(not game.on_route() and a.footwork.direction.x*side>0.,"near-centre lateral split")
			key(depth)
			key(depth,false)
			await_correction()
	# Even with no remaining runway, land both shoes inside the stance.
	feed(1,.42,-1.65)
	a.position.z=7.21
	a.pose(0.)
	game.plan()
	Receive.read_ball(game)
	key(KEY_S)
	key(KEY_S,false)
	advance(120)
	check(game.wrong_step==null and is_equal_approx(a.position.z,7.21),"edge brake moved beyond the boundary")
	check(absf(shoe("L").y-W.FLOOR)<.002 and absf(shoe("R").y-W.FLOOR)<.002,"edge brake left a hanging foot")
	# Moving the centre alone must change the input lane. A key held
	# across the boundary must not start the approach without a press.
	feed(1,.22,1.7)
	a.weight_offset=Vector3(-.19,0,0)
	key(KEY_RIGHT)
	key(KEY_RIGHT,false)
	check(a.footwork.active,"ignored actual weight centre")
	feed(1,.39,1.7)
	key(KEY_UP)
	a.weight_offset=Vector3(.18,0,0)
	advance(1)
	check(not game.on_route(),"held key started a route")
	key(KEY_UP,false)
	key(KEY_S)
	advance(1)
	key(KEY_S,false)
	await_correction()
	check(W.start_axes(Vector3(0,0,-.4))==Vector3.FORWARD,"straight front")
	check(W.start_axes(Vector3(.35,0,1.))==Vector3.BACK,"inside central lane")
	check(W.start_axes(Vector3(.36,0,-4.))==Vector3(1,0,-1),"outside central lane")
	check(W.start_axes(Vector3(-.1,0,0))==Vector3.LEFT,"level ball")
	check(W.start_axes(Vector3.ZERO)==Vector3.ZERO,"ball on centre")

func clear_pressure():
	# Hold the same bearing while changing time and distance.
	feed(1,2.1,2.45)
	a.hand=1
	var route:=Vector3(.55,0,.835).normalized()
	for span in [2.50,3.10,3.68,3.70,4.60,5.90,6.15]:
		var mark:Vector3=a.position+route*span
		var high:=mark+Vector3(.47,2.37,-.52)
		for slow in [true,false]:
			var w=W.new()
			w.begin(a,mark,high,mark,.095,span/5.5+(.99 if slow else .18),5.5)
			check(w.long_cross==slow,"clear timing selection")
			if not slow: continue
			var prev:=[w.split_foot(-1),w.split_foot(1)]
			for n in range(1,ceili(span/.01)+1):
				w.distance=minf(span,n*.01)
				for i in 2:
					var shoe:Vector3=w.moving_foot(i*2-1,w.distance)
					check(shoe.distance_to(prev[i])<.05,"broken crossover path")
					prev[i]=shoe
				check(prev[0].distance_to(prev[1])>.19,"overlap during crossover")
			check(prev[1].distance_to(W.REAR_STANCE)<.001,"wrong final confirmation")

func run():
	game=load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	a=game.players[0]
	manual_keys()
	for s in [-1,1]:
		for z in [-1.,-.40,.40,2.]: split(s,z)
		for z in [-.30,0.,.30]: split(s,z,true)
		check(W.is_lateral(2.5*s,.50) and not W.is_lateral(.15*s,.35),"side bearing")
		check(not W.is_lateral(0.,.1*s),"straight feed cannot be lateral")
	rear(.7,W.MALAY,false)
	rear(2.1,W.BACK_TURN,false)
	rear(2.1,W.BACK_TURN,true)
	feed(-1,.7,2.)
	game.assist=false
	key(KEY_LEFT)
	check(a.footwork.entry==W.MALAY,"manual retreat can still reach an overhead")
	key(KEY_LEFT,false)
	feed(-1,.7,2.)
	game.candidates=[[a.position+Vector3(-.62,2.1,1.9),Vector3.ZERO,.24]]
	check(game.stance_for(a)==-1,"too late to get under a high return")
	game.assist=false
	key(KEY_A)
	advance(ceili(a.footwork.split_time/DT)+5)
	key(KEY_A,false)
	check(a.footwork.active and a.position.z>game.landing.z-2.,"manual start")
	check(W.choose_pattern(2.26,.49)==W.CHASSE and W.choose_pattern(2.26,.90)==W.CROSSOVER,"flight time must affect footwork")
	clear_pressure()
	print("Start tests failed: ",errors)
	quit(int(errors>0))
