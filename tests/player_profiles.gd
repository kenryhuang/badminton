extends SceneTree
const Tour=preload("res://tour.gd")
const Book=preload("res://player_profiles.gd")
const F=preload("res://flight.gd")
const S=preload("res://stamina.gd")
const W=preload("res://footwork.gd")
var g
var errors:=0

func _initialize(): call_deferred("run")

func check(ok:bool,label:String):
	if not ok:
		errors+=1
		push_error(label)

func tap(k:int):
	var e:=InputEventKey.new()
	e.keycode=k
	e.pressed=true
	g._input(e)
	e.pressed=false
	g._input(e)

func sample(p:Dictionary,fraction:=1.)->Dictionary:
	g.practice_profiles(p)
	g.reset()
	g.energy[0]=fraction
	g.phase=g.PLAY
	g.receiver=0
	g.assist=true
	var a=g.players[0]
	a.serving=false
	a.position=g.BASE_MARK
	a.pose(0.)
	g.ball=F.shot(Vector3(-1.14,2.42,-4.85),F.CLEAR,-1,-.32,0.,.66)
	g.plan()
	g.adjust_angle(KEY_D,0.)
	var work=W.new()
	work.last_span=1.25
	work.absorb(a,Vector3.RIGHT*3.,Vector3(.8,.7,-1.25))
	var stats:={"radius":a.reach_radius,"high":g.jump_base(0),"step":a.crossover_limit(),
		"speed":g.run_speed(0),"hz":a.max_step_hz,"charge":g.charge_limit(0),
		"power":g.stroke_speed(0,F.SMASH,1.,1)*3.6,"read":g.reaction,
		"split":a.footwork.split_time,"tap":g.aim,"recover":work.push_at()}
	g.spend(0,1.)
	stats.cost=fraction-g.stamina_ratio(0)
	return stats

func compare():
	var p:=Tour.hero(0)
	var fresh:=sample(p)
	var tired:=sample(p,.20)
	print("Fresh ",fresh," tired ",tired)
	for key in ["speed","hz","power","charge"]:
		check(fresh[key]>tired[key],"fatigue "+key)
	for key in ["tap","read","split","recover"]:
		check(fresh[key]<tired[key],"fatigue "+key)
	for key in ["step","high","radius"]: check(fresh[key]==tired[key],"body changed "+key)
	for change in [["height",188,"high"],["wingspan",194,"radius"],["leg_length",90,"step"],
			["weight",88,"recover"],["power",60,"charge"],["speed",5.4,"hz"],
			["stamina",67,"cost"],["agility",64,"read"],["technique",65,"tap"]]:
		var modified:=p.duplicate()
		modified[change[0]]=change[1]
		var other:=sample(modified)
		var k:String=change[2]
		check(other[k]<fresh[k] if k in ["step","charge"] else other[k]>fresh[k],change[0])
		if k=="charge" or k=="read": check(other.recover>fresh.recover,"recovery "+k)
	check(fresh.radius==1.5 and fresh.radius!=p.wingspan*.01,"span conversion")
	var moving=S.new()
	var delta:=Vector3.RIGHT*.04
	var start:float=moving.measure(delta,.01,1.,72.)
	var steady:float=moving.measure(delta,.01,1.,72.)
	var reverse:float=moving.measure(-delta,.01,1.,72.)
	check(reverse>steady and start>steady and S.shot_cost(F.SMASH,.7)>S.shot_cost(F.BLOCK,.7),"workload")
	var legacy=Tour.new()
	legacy.new_event(Tour.OPEN,1,0)
	for field in ["weight","leg_length","wingspan","agility","technique"]: legacy.d.roster[0].erase(field)
	legacy.d.roster[0].reach=161
	check(legacy.profile(0).wingspan==202,"old radius mistaken for span")

func proportions():
	var a=g.players[0]
	for id in 4:
		var player:=Tour.hero(id)
		g.practice_profiles(player)
		a.rig.reset_bone_poses()
		var sk=a.shape
		sk.follow(false)
		var head:Transform3D=sk.get_bone_global_pose(a.bones.Head)
		var hip:Transform3D=sk.get_bone_global_pose(a.bones.Hip)
		var left:Vector3=sk.get_bone_global_pose(a.bones.ArmL).origin
		var right:Vector3=sk.get_bone_global_pose(a.bones.ArmR).origin
		var arm:=left.distance_to(sk.get_bone_global_pose(a.bones.HandL).origin)
		var span:float=left.distance_to(right)+2.*(arm+.171*sk.hand)
		check(absf(head.origin.y+.259*head.basis.y.length()-player.height*.01)<.001,"standing height")
		check(absf(hip.origin.y-player.leg_length*.01)<.001,"standing hip")
		check(absf(span-player.wingspan*.01)<.001,"fingertip span")
		a.pose(0.)
		for key in ["Grip","HandR","ShoeL","ShoeR","ToeL","ToeR"]:
			var i:int=a.bones[key]
			check(sk.get_bone_global_pose(i).is_equal_approx(a.rig.get_bone_global_pose(i)),"anchor "+key)

func controls():
	var m=g.menu
	m.open_home()
	var file:=OS.get_environment("TEMP").path_join("aero-players-%d.cfg"%OS.get_process_id())
	m.book.path=file
	tap(KEY_C)
	tap(KEY_RIGHT)
	tap(KEY_E)
	tap(KEY_DOWN)
	var shape=g.players[0].shape
	var old_width:float=shape.girth
	tap(KEY_RIGHT)
	check(shape.girth>old_width,"weight preview")
	tap(KEY_ENTER)
	var book=Book.new()
	book.path=file
	book.load_players()
	check(book.practice_id==1 and book.player(1).weight==85 and Tour.hero(1).weight==84,"per-player persistence")
	tap(KEY_E)
	tap(KEY_R)
	check(is_equal_approx(shape.girth,old_width),"reset preview")
	tap(KEY_ESCAPE)
	check(shape.girth>old_width,"cancel preview")
	check(m.book.player(1).weight==85,"cancel reset")
	tap(KEY_ENTER)
	tap(KEY_G)
	tap(KEY_5)
	var a=g.players[0]
	check(a.weight_kg==85 and a.height_m==1.92 and g.stamina_capacity(0)==76,"practice selection")
	var prior:Array=g.energy.duplicate()
	for i in 1800:
		g.tick(1./120.,1./120.)
		if g.phase==g.PLAY and g.receiver==0 and g.slot<0:
			tap(KEY_I)
			g.power=.60
		if g.multi.feeds>=3: break
	print("Drill feeds ",g.multi.feeds," hits ",g.multi.hits," remaining ",g.stamina_ratio(0))
	check(g.multi.feeds>=3 and g.multi.hits>0 and g.stamina_ratio(0)<.99,"drill did not accumulate")
	tap(KEY_R)
	check(g.stamina_ratio(0)==1. and g.multi.feeds==0,"restart did not restore energy")
	g.spend(0,12.)
	tap(KEY_6)
	check(g.stamina_ratio(0)==1.,"new drill did not restore energy")
	tap(KEY_G)
	check(g.energy==prior and g.multi==null,"drill affected match")
	DirAccess.remove_absolute(file)

func run():
	g=load("res://tour.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	g.set_physics_process(false)
	g.menu.hide()
	compare()
	proportions()
	controls()
	print("player_profiles tests failed: ",errors)
	quit(mini(errors,1))
