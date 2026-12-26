extends SceneTree

const F=preload("res://flight.gd")
var samples:Array
# Receiver's approximate position at the opponent's stroke. Canonical
# court orientation matches the shot samples. Only the 20.98 smash fell.
const STARTS:=[Vector2(.20,3.20),Vector2(.0,3.70),Vector2(.25,3.35),
	Vector2(.48,3.85),Vector2(-.12,3.80),Vector2(.17,3.80),Vector2(-.17,3.75),
	Vector2(1.08,3.30),Vector2(.62,3.85),Vector2(-.36,3.30)]
var g
var errors:=0
func _initialize(): call_deferred("run")

func trial(i:int,dt:float):
	var row=samples[i]
	g.reset()
	g.random.seed=343
	g.phase=g.PLAY
	g.receiver=1
	var a=g.players[1]
	a.serving=false
	a.position=Vector3(STARTS[i].x,0.,-STARTS[i].y)
	a.pose(0.)
	g.ball=F.shot(row[1],row[2],1,row[3],row[4],row[5],row[6]==0.)
	g.plan(row[2])
	var read:float=g.reaction
	var origin:Vector3=a.position
	var dx:=0.
	var start:=-1.
	var speed:=0.
	var t:=0.
	var kind:=""
	var early:=false
	var path:=0.
	for tick in ceili(3./dt):
		var old:Vector3=a.position
		if not g.reading_return:
			var w=a.footwork
			kind="def" if w.defense else ("jump" if w.china_jump else "run")
		if t<read-.00001 and (not g.ai_choice.is_empty() or path>.00001): early=true
		g.tick(dt,dt)
		t+=dt
		var distance:=Vector2(a.position.x-old.x,a.position.z-old.z).length()
		speed=maxf(speed,distance/dt)
		path+=distance
		dx=maxf(dx,absf(a.position.x-origin.x))
		if start<0. and path>=.035: start=t
		if g.rally or g.phase==g.OVER: break
	print("%s %s read %.3f start %.3f peak %.2f path %.2f time %.3f hit %s dx %.2f"%[row[0],kind,read,start,speed,path,t,g.rally,dx])
	# Start is the first 3.5 cm of horizontal root motion, not the read
	# itself. The jump smash is timed to the floor, all others to contact.
	var missed:bool=row[6]==0.
	if early or start<.18 or start>.36 or speed>4.72 or speed<2. or absf(t-row[8])>.19 or (g.rally==0)!=missed or (missed and g.phase!=g.OVER):
		push_error("Unexpected reception at "+row[0])
		errors+=1
	return Vector2(start,t)

func run():
	g=load("res://main.tscn").instantiate()
	g.settings.file_path=""
	root.add_child(g)
	g.set_process(false)
	g.set_physics_process(false)
	# External test scripts sit alongside each other outside the exported pack.
	var folder:String=get_script().resource_path.get_base_dir()
	samples=load(folder.path_join("flight_test.gd")).match_samples()
	for i in STARTS.size():
		var slow:Vector2=trial(i,1./120.)
		var fast:Vector2=trial(i,1./240.)
		if absf(slow.x-fast.x)>.02 or absf(slow.y-fast.y)>.02:
			push_error("Frame-dependent reception at "+samples[i][0])
			errors+=1
	print("pace tests failed: ",errors)
	quit(errors)
