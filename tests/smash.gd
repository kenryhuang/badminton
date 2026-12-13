extends SceneTree
const F=preload("res://flight.gd")
var errors:=0

func check(ok:bool,label:String):
	if not ok:
		errors+=1
		push_error(label)

func measure(p:Vector3,kind:int,steer:float,power:float,lateral:float)->Vector2:
	var goal:=F.player_depth(p,kind,steer,power,p.y>2.68)
	var b=F.shot(p,kind,1,lateral,0,1.,power,goal)
	var speed:float=b.v.length()
	var crossing:=0.
	while not (b.landed or b.hit_net) and b.elapsed<3:
		b.step()
		if b.net_height>=0 and crossing==0: crossing=b.elapsed
	check(b.landed and absf(b.p.z+goal)<.045 and absf(b.p.x-lateral)<.045,"missed target %s, %s"%[goal,b.p])
	check(b.v.length()<speed*.45,"insufficient deceleration")
	return Vector2(speed,crossing)

func _initialize(): call_deferred("run")

func run():
	for p in [Vector3(.43,2.395,3.83),Vector3(.43,2.94,3.64)]:
		var baseline:=measure(p,F.DRIVE,0,.5,.23)
		var smash:=measure(p,F.SMASH,0,.5,.23)
		print("contact %.2f m, smash %.0f km/h to net %.1f ms"%[p.y,smash.x*3.6,smash.y*1000])
		check(smash.x>baseline.x*1.4 and smash.y<baseline.y*.94,"smash must beat a high drive")
		for x in [-2.38,.23,2.38]:
			for steer in [-1.,0.,1.]:
				var previous:=0.
				for charge in [.15,.5,1.]:
					var shot:=measure(p,F.SMASH,steer,charge,x)
					check(shot.x>previous,"charge lost")
					previous=shot.x
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	check(game.impact_sound(F.DRIVE,-1.,false)==0,"automatic shot")
	check(game.impact_sound(F.CLEAR,.14,false)==0,"tap")
	check(game.impact_sound(F.CLEAR,.5,false)==1,"half charge")
	check(game.impact_sound(F.DRIVE,1.,false)==1,"full charge")
	check(game.impact_sound(F.SMASH,.05,false)==1,"tap smash")
	check(game.impact_sound(F.SMASH,-1.,false)==1,"AI smash")
	check(game.impact_sound(F.KILL,-1.,true)==1,"jump kill")
	var ordinary:AudioStreamWAV=game.sounds[0].stream
	var hash:=HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(ordinary.data)
	check(ordinary.mix_rate==24000 and hash.finish().hex_encode()=="dee63789aae44ac3843be705c36395073834afc81142a7a9737687dda309d21d","original ordinary impact changed")
	var sound:AudioStreamWAV=game.sounds[1].stream
	var pcm:=sound.data
	var peak:=0
	var energy:=0.
	var early:=0.
	for i in pcm.size()/2:
		var sample:=pcm.decode_s16(2*i)
		peak=maxi(peak,absi(sample))
		energy+=sample*sample
		if i<sound.mix_rate*.01: early+=sample*sample
	check(sound.get_length()<.05 and peak>27000 and peak<32000 and early>.9*energy,"smash transient too weak, clipped or too long")
	print("Smash tests failed: ",errors)
	quit(mini(1,errors))
