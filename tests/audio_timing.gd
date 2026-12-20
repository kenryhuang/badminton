extends SceneTree
const F=preload("res://flight.gd")
const DT=1.0/120

class MatchProbe:
	extends "res://match.gd"
	var events:Array=[]
	func play_sound(idx:int,volume_db:float):
		super.play_sound(idx,volume_db)
		# Observe the same call that triggers the live audio player.
		events.append([idx,players[0].strike_age,players[1].strike_age,sounds[idx].volume_db])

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

func check_contact_sound(g,idx:int):
	var a=g.players[1-g.receiver]
	var expected:int=g.impact_sound(a.struck_kind,a.struck_power,g.last_jump)
	check(g.events.size()>idx and g.events[idx][0]==expected,"sound mismatch for "+F.NAMES[a.struck_kind])
	# An early cue can predict a held charge within one physics tick.
	var expected_db:float=g.FULL_POWER_DB[a.struck_kind]-g.HIT_DYNAMIC_RANGE_DB*(1.-a.struck_power)
	check(g.events.size()>idx and absf(g.events[idx][3]-expected_db)<.2,"volume mismatch for "+F.NAMES[a.struck_kind])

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
			check_contact_sound(g,before)
			var lead:=(tick-played_at)*DT*1000.
			leads.append(roundi(lead))
			check(played_at>=0 and absf(lead-ms)<10.,"unexpected lead %s vs %s"%[lead,ms])
			played_at=-1
			if g.rally==2: g.begin_charge(4)
			# A braking opponent can replan meet. End this fixture after three hits.
			if g.rally==3: g.earliest_hit=100
		if g.phase==g.OVER: break
	print("Lead ",ms," ms / speed ",rate," / slow ",slow," / actual ",leads)
	check(g.events.size()==3,"compensated sounds")
	check(g.phase==g.OVER and g.result=="落地" and g.players[0].struck_kind==F.SMASH,"timing changed gameplay")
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
			check_contact_sound(g,before)
			var player:int=1-g.receiver
			var a=g.players[player]
			check(g.events.size()>before and g.events[before][player+1]==0.,"audio outside contact step")
			check(a.to_global(a.sweet_spot).distance_to(g.start)<.003,"contact pose mismatch")
			checked+=1
			if g.rally==2: g.begin_charge(4)
			# A braking opponent can replan meet. End this fixture after three hits.
			if g.rally==3: g.earliest_hit=100
		if g.phase==g.OVER: break
	check(g.phase==g.OVER and g.result=="落地" and checked==3,"serve, AI, smash, landing")
	check(g.events.size()==3,"wrong impact sounds")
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
	g.server=0
	for short_serve in [true,false]:
		g.reset()
		g.events.clear()
		g.audio_lead_ms=20
		g.wind_up(short_serve,.92)
		g.serve_clock=.01
		g.cue_impact(DT,DT)
		var kind:=F.SHORT if short_serve else F.SERVE
		check(g.events.size()==1 and g.events[0][0]==g.impact_sound(kind,.92,false),"serve cue")
		var serve_db:=-10.96 if short_serve else -5.96
		check(g.events.size()==1 and is_equal_approx(g.events[0][3],serve_db),"serve volume")
	# Sweep every stroke, including a soft hit after a loud one.
	var full_db:={}
	for kind in F.NAMES.size():
		var previous:=-INF
		for percent in 101:
			g.play_impact(kind,percent*.01,false)
			var db:float=g.sounds[g.last_impact].volume_db
			check(db>previous and db<=0.,"non-increasing or boosted volume for "+F.NAMES[kind])
			previous=db
		full_db[kind]=previous
		check(is_equal_approx(previous,g.FULL_POWER_DB[kind]),"full power volume for "+F.NAMES[kind])
		g.play_impact(kind,0.,false)
		check(is_equal_approx(g.sounds[g.last_impact].volume_db,previous-12.),"soft hit volume")
	check(is_zero_approx(full_db[F.SMASH]) and full_db[F.NET]<=full_db[F.SMASH]-12.,"full net shot too loud relative to smash")
	check(full_db[F.LIFT]<full_db[F.CLEAR],"strokes sharing a recording lost their volume difference")
	check_lead(20,1.,false)
	check_lead(20,.82,false)
	check_lead(80,.82,true)
	print("Audio timing tests failed: ",errors)
	quit(mini(1,errors))
