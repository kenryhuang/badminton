extends SceneTree
const F=preload("res://flight.gd")
const DT=1.0/120

class MatchProbe:
	extends "res://match.gd"
	var events:Array=[]
	func play_sound(idx:int,variant:=-1):
		super.play_sound(idx,variant)
		# Observe the same call that triggers the live audio player.
		events.append([idx,players[0].strike_age,players[1].strike_age])

var errors:=0
func check(ok:bool,label:String):
	if not ok:
		push_error(label)
		errors+=1

func _initialize(): call_deferred("run")

func tap(g,key:int):
	var e:=InputEventKey.new()
	e.keycode=key
	e.pressed=true
	g._input(e)

func check_lead(ms:int,rate:float,slow:bool):
	var g:=MatchProbe.new()
	root.add_child(g)
	g.set_process(false)
	g.set_physics_process(false)
	g.random.seed=157
	g.server=0
	g.reset()
	g.speed=rate
	g.review_swing=slow
	g.audio_lead_ms=ms
	g.wind_up(false)
	var played_at:=-1
	var leads:=[]
	for tick in 2400:
		var before:=g.rally
		var audio_count:=g.events.size()
		g._physics_process(DT)
		if g.events.size()>audio_count:
			check(played_at==-1,"impact played twice")
			played_at=tick
		if g.rally!=before:
			var lead:=(tick-played_at)*DT*1000.
			leads.append(roundi(lead))
			check(played_at>=0 and absf(lead-ms)<10.,"unexpected lead %s vs %s"%[lead,ms])
			played_at=-1
			if g.rally==2: g.begin_charge(4)
			if g.rally==3: g.meet=100
		if g.phase==g.OVER: break
	print("Lead ",ms," ms / speed ",rate," / slow ",slow," / actual ",leads)
	check(g.events.size()==3 and g.events[0][0]==0 and g.events[1][0]==0 and g.events[2][0]==1,"compensated sounds")
	check(g.phase==g.OVER and g.result=="落地" and g.last.ends_with("杀球"),"timing changed gameplay")
	g.reset()
	g.events.clear()
	g.wind_up(false)
	for i in 5: g._physics_process(DT)
	g.reset()
	check(g.events.is_empty() and not g.sound_sent,"reset queued an impact")
	g.phase=g.PLAY
	g.receiver=0
	g.slot=4
	g.locked_hand=1
	g.meet=.01
	g.reaction=-.1
	g.intercept=g.players[0].position+Vector3(2.,1.,0.)
	g.cue_impact(DT,DT)
	check(g.events.is_empty(),"unreachable shot queued an impact")
	g.free()

func run():
	var g:=MatchProbe.new()
	root.add_child(g)
	g.set_process(false)
	g.set_physics_process(false)
	g.random.seed=157
	g.server=0
	g.reset()
	g.wind_up(false)
	var checked:=0
	for tick in 1200:
		var before:=g.rally
		g.tick(DT,DT)
		check(g.events.size()==g.rally,"sound without contact or contact without sound")
		if g.rally!=before:
			var player:int=1-g.receiver
			var a=g.players[player]
			check(g.events.size()>before and g.events[before][player+1]==0.,"audio outside contact step")
			check(a.to_global(a.sweet_spot).distance_to(g.start)<.003,"contact pose mismatch")
			checked+=1
			if g.rally==2: g.begin_charge(4)
			if g.rally==3: g.meet=100
		if g.phase==g.OVER: break
	check(g.phase==g.OVER and g.result=="落地" and checked==3,"serve, AI, smash, landing")
	check(g.events.size()==3 and g.events[0][0]==0 and g.events[1][0]==0 and g.events[2][0]==1,"wrong impact sounds")
	g.reset()
	g.finish(true,"触网未过")
	check(g.events.size()==3,"point-end sound")
	g.auto_lead_ms=20
	tap(g,KEY_0)
	tap(g,KEY_EQUAL)
	check(g.audio_lead_ms==30,"earlier")
	tap(g,KEY_MINUS)
	check(g.audio_lead_ms==20,"later")
	tap(g,KEY_EQUAL)
	tap(g,KEY_0)
	check(g.audio_lead_ms==20,"automatic")
	check_lead(20,1.,false)
	check_lead(20,.82,false)
	check_lead(80,.82,true)
	print("Audio timing tests failed: ",errors)
	quit(mini(1,errors))
