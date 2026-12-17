extends SceneTree
const S=preload("res://match.gd").HitSound
const F=preload("res://flight.gd")
var errors:=0

func check(ok:bool,label:String):
	if not ok:
		errors+=1
		push_error(label)

func measure(p:Vector3,kind:int,steer:float,power:float,lateral:float)->Vector2:
	var b=F.shot(p,kind,1,lateral,steer,power,p.y>2.68)
	var speed:float=b.v.length()
	var crossing:=0.
	while not (b.landed or b.hit_net) and b.elapsed<3:
		b.step()
		if b.net_height>=0 and crossing==0: crossing=b.elapsed
	check(b.landed and b.p.z<0 and crossing>0.,"nominal flight in net")
	check(is_equal_approx(speed,F.launch_speed(kind,power)),"angle changed speed")
	check(b.v.length()<speed*.45,"insufficient deceleration")
	return Vector2(speed,crossing)

func _initialize(): call_deferred("run")

func run():
	for p in [Vector3(.43,2.395,3.83),Vector3(.43,2.94,3.64)]:
		var baseline:=measure(p,F.DRIVE,0,.5,.23)
		var smash:=measure(p,F.SMASH,0,.5,.23)
		print("contact %.2f m, smash %.0f km/h to net %.1f ms"%[p.y,smash.x*3.6,smash.y*1000])
		check(smash.x>baseline.x*1.4 and smash.y<baseline.y*.94,"smash must beat a high drive")
		for x in [-.8,.23,.8]:
			for steer in [-1.,0.,1.]:
				var previous:=0.
				for charge in [.15,.5,1.]:
					var shot:=measure(p,F.SMASH,steer,charge,x)
					check(shot.x>previous,"charge lost")
					previous=shot.x
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	var state:int=game.random.state
	var cases:=[
		[F.NET,.64,false,S.TAP], [F.CROSS,.65,false,S.TOUCH], [F.SHORT,.5,false,S.TAP],
		[F.BLOCK,.2,false,S.TAP], [F.DROP,.5,false,S.TOUCH], [F.DROP,.75,false,S.OPEN],
		[F.LIFT,.2,false,S.TOUCH], [F.SERVE,.5,false,S.OPEN], [F.CLEAR,.8,false,S.CRACK],
		[F.DRIVE,.5,false,S.OPEN], [F.DRIVE,.65,false,S.WHIP], [F.KILL,.55,true,S.BOOM],
		[F.SMASH,.2,true,S.OPEN], [F.SMASH,.25,false,S.CRACK], [F.SMASH,.55,false,S.CRACK],
		[F.SMASH,.55,true,S.BOOM], [F.SMASH,.8,false,S.BOOM], [F.NET,1.,false,S.TOUCH],
	]
	var seen:={}
	for repeat in 2:
		for shot in cases:
			var idx:int=game.impact_sound(shot[0],shot[1],shot[2])
			game.play_sound(idx)
			check(game.last_impact==shot[3], "wrong sample for "+F.NAMES[shot[0]])
			seen[idx]=true
	check(seen.size()==6 and game.random.state==state,"sample coverage or simulation RNG changed")
	seen.clear()
	for idx in game.HIT_SAMPLES.size():
		var sound:AudioStreamWAV=game.sounds[idx].stream
		check(sound==game.HIT_SAMPLES[idx],"wrong sample player")
		check(not seen.has(sound.data),"duplicate impact")
		seen[sound.data]=true
		check(sound.format==AudioStreamWAV.FORMAT_16_BITS and sound.mix_rate==48000 and not sound.stereo,"impact format")
		check(sound.get_length()>.09 and sound.get_length()<.20 and sound.loop_mode==AudioStreamWAV.LOOP_DISABLED,"impact tail or loop")
		var pcm:=sound.data
		var peak:=0
		var attack:=0.
		var tail:=0.
		var onset:=-1
		for i in pcm.size()/2:
			var sample:=absi(pcm.decode_s16(2*i))
			peak=maxi(peak,sample)
			if onset<0 and sample>3276: onset=i
			if i<960: attack+=sample*sample
			if i>=pcm.size()/2-960: tail+=sample*sample
		check(onset>=0 and onset<192 and peak<32000,"late or clipped impact")
		check(tail<attack*.001,"abrupt impact ending")
		var level:=linear_to_db(sqrt(attack/960.)/32768.)
		check(absf(level-(-13. if idx>=S.CRACK else -19.))<1.5,"incorrect attack level")
	check(seen.size()==6,"sample count")
	print("Smash tests failed: ",errors)
	quit(mini(1,errors))
