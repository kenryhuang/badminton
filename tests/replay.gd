extends SceneTree
const F=preload("res://flight.gd")
const DT=1./120
var g
var errors:=0

class Probe:
	extends "res://match.gd"
	var events:Array[int]=[]
	func play_sound(index:int,volume_db:float):
		super.play_sound(index,volume_db)
		events.append(index)

func _initialize(): call_deferred("run")

func check(ok:bool,label:String):
	if not ok:
		errors+=1
		if errors<6: push_error(label)

func tap(k:int,shift:=false):
	var e:=InputEventKey.new()
	e.keycode=k
	e.shift_pressed=shift
	e.pressed=true
	g._input(e)
	e.pressed=false
	g._input(e)

func run():
	g=Probe.new()
	root.add_child(g)
	g.set_physics_process(false)
	g.set_process(false)
	g.random.seed=343
	g.audio_lead_ms=20
	tap(KEY_SPACE)
	for i in 2000:
		if g.phase==g.OVER: break
		if g.phase==g.PLAY and g.receiver==0 and g.slot<0:
			g.begin_charge(4)
			g.request_jump()
			g.aim=.6
			g.depth_aim=-.9
		g.tick(DT,DT)
	check(g.phase==g.OVER and g.winner==0 and g.last_jump,"expected jump winner")
	if errors: quit(1); return
	for i in 85: g.tick(DT,DT)
	g._process(.02)
	var snapshot:=[g.players[0].position,g.players[1].position,g.ball.p,g.timer,g.random.state,g.best,g.rally,g.scores.duplicate(),g.energy.duplicate()]
	var hip:Transform3D=g.players[0].rig.get_bone_global_pose(g.players[0].bones["Grip"])
	var r=g.replay
	var live_hit:int=g.events.back()
	var live_db:float=g.sounds[live_hit].volume_db
	g.sounds[live_hit].volume_db=-30.
	check(live_hit==g.impact_sound(F.SMASH,g.players[0].struck_power,true),"live jump smash")
	g.events.clear()
	tap(KEY_C)
	var court:Transform3D=g.arena.cam.transform
	tap(KEY_R)
	check(r.active and g.arena.cam.projection==Camera3D.PROJECTION_ORTHOGONAL,"side view")
	tap(KEY_B)
	check(g.show_rig and r.active,"rig in replay")
	tap(KEY_B)
	check(not g.show_rig and r.active,"hide rig in replay")
	check(g.arena.cam.global_basis.z.x>.9 and g.arena.cam.global_basis.x.z<-.99,"wrong direction")
	check(r.markers.size()==1 and r.duration>.6 and r.duration<1.5,"clip bounds")
	if errors: quit(1); return
	var hit=r.frames[r.markers[0]]
	var stamp:float=hit.time-r.frames[0].time
	check(hit.clip==live_hit,"wrong recorded smash sample")
	check(is_equal_approx(hit.volume_db,live_db),"wrong recorded smash volume")
	check(r.duration-stamp>=.50,"replay cut off the landing")
	g._process(.4)
	check(is_equal_approx(r.time,.10),"expected quarter-speed replay")
	g._process((stamp-.025-r.time)/r.RATE)
	check(g.events.is_empty() and g.players[0].position.y>.1,"jump preparation")
	g._process(.025/r.RATE+.000001)
	check(g.events==[live_hit] and r.shot==g.last,"hit cue")
	check(g.sounds[live_hit].stream==g.HIT_SAMPLES[live_hit],"replay changed the sample")
	check(is_equal_approx(g.sounds[live_hit].volume_db,live_db),"replay changed the volume")
	var a=g.players[0]
	var tip:Vector3=a.to_global(a.grip_socket.transform*Vector3(0,.535,0))
	check(tip.distance_to(hit.point)<.005 and g.arena.bird.position.distance_to(hit.point)<.005,"missed recorded contact")
	var time:float=r.time
	tap(KEY_U)
	check(g.panels_hidden() and r.active and r.time==time,"compact replay lost position")
	tap(KEY_C)
	check(g.arena.cam.basis.z.y>.95,"overhead replay")
	tap(KEY_C)
	check(g.arena.cam.projection==Camera3D.PROJECTION_PERSPECTIVE and g.arena.cam.position.z>a.position.z,"follow replay")
	check(r.time==time and g.events==[live_hit] and g.arena.bird.position==r.point,"switch restarted clip")
	tap(KEY_HOME)
	check(g.arena.cam.projection==Camera3D.PROJECTION_ORTHOGONAL,"replay default")
	tap(KEY_I)
	tap(KEY_M)
	g._physics_process(DT)
	check(g.assist and g.slot==-1 and g.timer==snapshot[3],"live actions leaked into replay")
	tap(KEY_R)
	check(r.active and r.time==0 and r.cursor==0,"restart")
	g._process(r.duration/r.RATE+.01)
	check(r.point.is_equal_approx(g.ball.p) and g.events==[live_hit,live_hit],"last frame or repeated audio")
	g._process(r.HOLD+.01)
	check(not r.active and g.arena.cam.projection==Camera3D.PROJECTION_PERSPECTIVE and g.arena.ring.visible,"camera restore")
	check(g.panels_hidden(),"replay exit lost score only mode")
	tap(KEY_U)
	check(court.is_equal_approx(g.arena.cam.transform),"lost match camera after replay")
	check(hip.is_equal_approx(a.rig.get_bone_global_pose(a.bones["Grip"])),"pose restore")
	tap(KEY_R)
	tap(KEY_Q)
	tap(KEY_ENTER)
	tap(KEY_DOWN)
	tap(KEY_ENTER)
	g._process(.5)
	check(r.active and r.time==0 and not g.guide and not g.player_guide,"settings freeze replay")
	tap(KEY_ESCAPE)
	tap(KEY_SPACE)
	check(not r.active and not g.arena.ring.visible,"respect hidden rings after replay")
	for key in [KEY_SPACE,KEY_ESCAPE]:
		tap(KEY_R)
		g._process(.1)
		tap(key)
		check(not r.active and not g.pause and g.phase==g.OVER,"early exit")
	check(snapshot==[g.players[0].position,g.players[1].position,g.ball.p,g.timer,g.random.state,g.best,g.rally,g.scores,g.energy] and g.server==0,"match changed")
	tap(KEY_SPACE)
	check(g.phase==g.READY and g.server==0 and r.frames.is_empty(),"stale score replay")
	# A missed AI serve also wins the point, with no preceding player stroke.
	g.server=1
	g.reset()
	g.wind_up(false,0.)
	for i in 500:
		g.tick(DT,DT)
		if g.phase==g.OVER: break
		if g.rally==1: break
	g.ball=F.new(Vector3(0,.9,-1),Vector3(0,0,13))
	for i in 40:
		g.tick(DT,DT)
		if g.phase==g.OVER: break
	tap(KEY_R)
	check(r.active and r.markers.size()==1 and not r.frames[r.markers[0]].player,"opponent net fault")
	if errors: quit(1); return
	var serve_hit=r.frames[r.markers[0]]
	var serve_db:float=g.sounds[serve_hit.clip].volume_db
	g.sounds[serve_hit.clip].volume_db=0.
	g._process(r.duration/r.RATE+.01)
	check(serve_db < -12. and is_equal_approx(g.sounds[serve_hit.clip].volume_db,serve_db),"soft serve replay volume")
	tap(KEY_SPACE)
	g.reset()
	g.wind_up(true,0.)
	for i in 500:
		g.tick(DT,DT)
		if g.phase==g.OVER: break
	check(g.phase==g.OVER and g.winner==1,"missed short serve")
	var score:Array=g.scores.duplicate()
	tap(KEY_R)
	check(not r.active and g.scores==score,"R after loss")
	tap(KEY_R,true)
	check(g.phase==g.READY and g.scores==[0,0] and r.frames.is_empty(),"explicit reset")
	print("Replay tests failed: ",errors)
	quit(mini(1,errors))
