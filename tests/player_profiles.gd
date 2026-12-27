extends SceneTree
const Receive=preload("support/receive.gd")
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
	Receive.read_ball(g)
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

func receive_smash(lane:float,remaining:=1.)->float:
	g.reset()
	g.energy[1]=remaining
	g.receiver=0
	g.phase=g.PLAY
	g.rally=2
	var a=g.players[1]
	a.serving=false
	# A deeper stance still allows a block after a full read and swing.
	a.position=Vector3(lane,0.,-4.5)
	a.pose(0.)
	var start:Vector3=a.position
	var old=a.footwork
	g.ball=F.new(Vector3(0.,2.42,4.5),Vector3.ZERO)
	# A hard smash keeps the wide lane out of reach even for speed specialists.
	g.fire(0,F.SMASH,1,.90)
	var read:float=g.reaction
	var choice:=[]
	var decision:=-1.
	var moved:=-1.
	for frame in 240:
		var now:float=g.ball.elapsed+g.delay
		g.tick(F.DT,F.DT)
		if g.phase!=g.PLAY or g.receiver!=1: break
		if now<read:
			check(g.ai_choice.is_empty() and not a.approaching and a.footwork==old and a.position==start,"early return")
		elif choice.is_empty():
			choice=g.ai_choice.duplicate()
			decision=now
		else: check(choice==g.ai_choice,"rolled another shot during preparation")
		if moved<0. and a.position.distance_to(start)>.001: moved=now
	check(decision>=read and decision<read+F.DT+.0001,"read deadline")
	if absf(lane)<1.6:
		check(g.rally==4 and a.hit.z<-.06 and not choice.is_empty() and a.struck_kind==choice[0],"missed front interception")
		check(a.to_global(a.sweet_spot).distance_to(g.start)<.005,"block off the strings")
	else:
		check(moved>decision and g.phase==g.OVER and g.rally==3,"late reach got a second chance behind the body")
	print("Opponent ",g.profiles[1].style," reserves ",remaining," lane ",lane," decision ",decision," moved ",moved," front ",-a.hit.z if g.rally==4 else 0.)
	return decision

func practice_fast_returns():
	g.random.seed=5
	g.menu.transition(g.menu.HOME,Tour.PRACTICE)
	g.menu.accept()
	g.menu.select_option(g.menu.Drill.DUEL)
	g.menu.accept()
	check(not g.menu.visible and g.tour==null and g.multi==null,"practice menu entry")
	g.speed=1.
	for kind in [F.SMASH,F.DRIVE]:
		for close in [true,false]:
			g.server=0
			g.reset()
			g.phase=g.PLAY
			g.receiver=0
			g.rally=2
			var a=g.players[1]
			a.position=Vector3(-.50,0.,-3.5 if close else -4.5)
			a.pose(0.)
			var depth:=2.5 if close or kind==F.DRIVE else 4.5
			g.players[0].serving=false
			g.players[0].position=Vector3(-.4,0.,depth+.5)
			g.ball=F.new(Vector3(0.,2.42 if kind==F.SMASH else 1.68,depth),Vector3.ZERO)
			g.fire(0,kind,1,.60)
			var read:float=g.reaction
			var decision:=-1.
			var actual:=-1.
			var previous:Vector3=a.to_global(a.sweet_spot)
			var peak:=0.
			for frame in 300:
				g._physics_process(F.DT)
				var tip:Vector3=a.to_global(a.sweet_spot)
				peak=maxf(peak,tip.distance_to(previous))
				previous=tip
				if g.rally==4:
					actual=(frame+1)*F.DT
					break
				if g.phase==g.OVER: break
				if decision<0. and a.approaching: decision=frame*F.DT
			if close:
				check(g.phase==g.OVER and actual<0. and not g.sound_sent,"instant rebound on a passing shot")
			else:
				check(decision>=read and read>.125 and actual-decision>=g.FORWARD_SWING,"cut short the read or swing")
				check(a.struck_kind==F.BLOCK and a.hit.z<-.06 and peak<.20,"compact block jumped or played a full swing")
				check(previous.distance_to(g.start)<.005,"missed the actual strings")
			print("Practice ",F.NAMES[kind]," read ",read," start ",decision," return ",actual," peak step ",peak)

func opponents():
	g.random.seed=149
	var presets:=[]
	for id in Tour.HEROES.size(): presets.append(Tour.hero(id))
	for i in 4:
		var local:=Tour.hero(i)
		g.practice_profiles(local)
		g.reset()
		var other:Dictionary=g.profiles[1]
		check(other.name!=local.name and other in presets,"practice opponent")
		check(g.run_speed(1)==other.speed and g.players[1].reach_radius==Tour.coverage(other),"practice physical limits")
		receive_smash(-1.25)
	var event:=Tour.new()
	event.new_event(Tour.OPEN,0,0)
	event.file_path=OS.get_environment("TEMP").path_join("aero-opponents-%d.save"%OS.get_process_id())
	var rival:int=event.rival()
	var reads:=[]
	for i in 4:
		var preset:=Tour.hero(i)
		event.d.roster[rival].type=i
		event.d.roster[rival].style=preset.style
		g.play_event(event)
		for field in Tour.ATTRIBUTES: check(g.profiles[1][field]==preset[field],"opponent "+field)
		check(g.players[1].height_m==preset.height*.01 and g.players[1].weight_kg==preset.weight,"opponent body")
		reads.append(receive_smash(1.25))
		receive_smash(-2.55)
		check(receive_smash(0.,.20)>reads[i],"fatigue did not delay reaction")
		var a=g.players[1]
		var behind:Vector3=a.position+Vector3(0.,.94,-.3)
		check(g.in_reach(1,behind,0.) and not g.can_return(1,behind,0.),"backwards pickup")
	check(reads[2]<reads[1],"agility did not shorten reaction")
	g.tour=null
	DirAccess.remove_absolute(event.file_path)

func controls():
	var m=g.menu
	m.open_home()
	var file:=OS.get_environment("TEMP").path_join("aero-players-%d.cfg"%OS.get_process_id())
	m.book.path=file
	m.transition(m.HOME,Tour.PRACTICE)
	tap(KEY_ENTER)
	tap(KEY_DOWN)
	tap(KEY_TAB)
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
	check(m.page==m.PRACTICE and m.focus==m.Drill.MULTI,"player selection restored practice focus")
	tap(KEY_ENTER)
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
	check(g.multi.feeds>=3 and g.multi.hits>0 and g.stamina_ratio(0)<.99 and g.stamina_ratio(1)<1.,"drill did not accumulate")
	tap(KEY_R)
	check(g.stamina_ratio(0)==1. and g.stamina_ratio(1)==1. and g.multi.feeds==0,"restart did not restore energy")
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
	practice_fast_returns()
	opponents()
	controls()
	print("player_profiles tests failed: ",errors)
	quit(mini(errors,1))
