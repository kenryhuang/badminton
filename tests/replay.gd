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

func mouse(x:float,y:float,down:=true):
	var e:=InputEventMouseButton.new()
	e.button_index=MOUSE_BUTTON_LEFT
	e.position=Vector2(x,y)
	e.pressed=down
	g._input(e)

func drag(x:float,y:float):
	var e:=InputEventMouseMotion.new()
	e.button_mask=MOUSE_BUTTON_MASK_LEFT
	e.position=Vector2(x,y)
	g._input(e)

func click(x:float,y:float):
	mouse(x,y)
	mouse(x,y,false)

func review_controls():
	var r=g.replay
	var last:int=r.frames.size()-1
	var hit:int=r.markers.back()
	var start:float=r.frames[0].time
	var x:float=60.+1320.*(r.frames[hit].time-start)/r.duration
	var sounds:int=g.events.size()
	click(720,710)
	check(r.paused,"mouse pause")
	tap(KEY_U)
	click(720,710)
	check(r.paused,"hidden replay button handled click")
	tap(KEY_U)
	tap(KEY_Q)
	click(720,710)
	check(r.paused,"settings click reached replay")
	tap(KEY_ESCAPE)
	click(720,710)
	check(not r.paused,"mouse play")
	click(roundf(x),760)
	check(r.paused and r.cursor==hit and r.point==r.frames[hit].point,"click recorded contact")
	check(r.shot==r.frames[hit].shot and r.velocity==r.frames[hit].velocity,"contact metadata")
	click(560,710)
	check(r.cursor==hit-1 and r.point==r.frames[hit-1].point,"previous button")
	click(875,710)
	check(r.cursor==hit and r.point==r.frames[hit].point,"next button")
	tap(KEY_LEFT)
	check(r.cursor==hit-1 and r.paused,"previous frame shortcut")
	tap(KEY_RIGHT)
	check(r.cursor==hit and r.paused,"next frame shortcut")
	mouse(720,760)
	check(absf(r.time-r.duration*.5)<.025,"timeline midpoint")
	drag(1320,620)
	check(r.time>r.duration*.9 and not g.settings.opened,"drag intercepted by settings")
	drag(1430,610)
	check(r.active and r.cursor==last and r.time==r.duration,"drag beyond end")
	drag(5,600)
	mouse(5,600,false)
	check(r.cursor==0 and r.time==0. and r.paused,"drag before start")
	check(r.shot.is_empty() and r.initial_speed==0. and not r.player,"old hit after rewind")
	var rotate:=InputEventMouseMotion.new()
	rotate.button_mask=MOUSE_BUTTON_MASK_RIGHT
	rotate.relative=Vector2(40,10)
	var camera:Transform3D=g.arena.cam.transform
	g._input(rotate)
	check(g.arena.cam.transform!=camera and r.cursor==0 and r.paused,"paused camera drag")
	tap(KEY_HOME)
	tap(KEY_LEFT)
	g._process(1.)
	check(r.cursor==0 and r.active and g.events.size()==sounds,"scrub played sound or advanced")
	click(roundf(x),760)
	tap(KEY_LEFT)
	tap(KEY_ENTER)
	g._process(.05/r.RATE)
	check(g.events.size()==sounds+1 and g.events.back()==r.frames[hit].clip,"resumed cue after rewind")
	tap(KEY_RIGHT)
	check(r.paused,"stepping while playing must pause")
	click(1380,760)
	tap(KEY_RIGHT)
	g._process(10.)
	check(r.active and r.paused and r.cursor==last,"last frame should stay visible")
	click(720,710)
	check(r.active and not r.paused and r.time==0.,"play from manually selected last frame")
	g._process(.1)
	click(1110,710)
	check(r.active and not r.paused and r.time==0.,"mouse restart")
	click(1280,710)
	check(not r.active and g.phase==g.OVER,"mouse exit")

func check_swing_frames(r):
	# Compaction can run at any tick, even just before a new strike.
	var copy=g.Replay.new()
	copy.frames=r.frames.slice(0,r.markers.back())
	copy.markers=r.markers.slice(0,-1)
	var tail=copy.frames.slice(-12)
	copy.compact()
	check(copy.frames.slice(-12)==tail,"lost pending racket drop during compaction")
	copy.frames=r.frames.duplicate()
	copy.markers=r.markers.duplicate()
	var hit:int=r.markers.back()
	var swing=r.frames.slice(hit-22,hit+7)
	copy.compact()
	var index:int=copy.markers.back()
	check(copy.frames.size()<r.frames.size(),"compaction did not free space")
	check(copy.frames.slice(index-22,index+7)==swing,"lost jump smash poses during compaction")

func long_rally():
	g.server=0
	g.reset()
	g.random.seed=343
	g.events.clear()
	var r=g.replay
	var hits:=[]
	var points:=[]
	var dt:=F.DT
	tap(KEY_SPACE)
	for i in 12000:
		if g.phase==g.OVER: break
		if g.phase==g.PLAY and g.receiver==0 and g.slot<0 and g.rally<9:
			tap(KEY_J)
			g.power=.50
		var before:int=g.rally
		g.tick(dt,dt)
		if g.rally>before:
			hits.append(g.last_impact)
			points.append(g.ball.p)
	check(g.phase==g.OVER and g.winner==1 and hits.size()>6,"expected a long rally won by the opponent")
	if hits.size()<=6: return
	g.events.clear()
	tap(KEY_R)
	check(r.active and r.markers.size()==6 and r.frames.size()<=r.LIMIT,"last three exchanges")
	if not r.active or r.markers.size()!=6: return
	var first:float=r.frames[0].time
	check(r.frames[r.markers[0]].time-first<=r.LEAD_IN+.001,"kept earlier strokes")
	for i in 6:
		var frame=r.frames[r.markers[i]]
		check(frame.point==points[-6+i] and frame.clip==hits[-6+i],"wrong recorded hit "+str(i))
		check(frame.player==((hits.size()-6+i)%2==0),"wrong recorded hitter")
		g._process((frame.time-first-r.time)/r.RATE+.000001)
		check(r.point.distance_to(frame.point)<.001 and r.player==frame.player,"lost contact in replay")
		check(g.events==hits.slice(-6,hits.size()-5+i),"missing or duplicate replay cue")
	tap(KEY_ENTER)
	tap(KEY_R)
	check(r.active and not r.paused and r.time==0.,"restart a paused replay")
	click(720,760)
	check(r.paused and absf(r.time-r.duration*.5)<.025,"seek in trimmed rally")
	click(60,760)
	check(r.cursor==0 and r.time==0. and r.point==r.frames[0].point,"trimmed start offset")
	tap(KEY_ESCAPE)
	check(not r.active and not r.paused and not g.pause,"exit a paused replay")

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
		if g.phase==g.PLAY and g.receiver==0 and not g.reading_return and g.slot<0:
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
	var lens:Projection=g.arena.cam.get_camera_projection()
	tap(KEY_R)
	check(r.active and g.arena.cam.projection==Camera3D.PROJECTION_ORTHOGONAL,"side view")
	tap(KEY_B)
	check(g.show_rig and r.active,"rig in replay")
	tap(KEY_B)
	check(not g.show_rig and r.active,"hide rig in replay")
	check(g.arena.cam.global_basis.z.x>.9 and g.arena.cam.global_basis.x.z<-.99,"wrong direction")
	check(r.markers.size()==3 and r.frames[0].time==0. and r.duration>4.,"short rally should include serve and reply")
	if errors: quit(1); return
	var cues:=[r.frames[r.markers[0]].clip,r.frames[r.markers[1]].clip,live_hit]
	var hit=r.frames[r.markers.back()]
	check_swing_frames(r)
	var stamp:float=hit.time-r.frames[0].time
	check(hit.clip==live_hit,"wrong recorded smash sample")
	check(is_equal_approx(hit.volume_db,live_db),"wrong recorded smash volume")
	check(r.duration-stamp>=.50,"replay cut off the landing")
	g._process(.4)
	check(is_equal_approx(r.time,.10),"expected quarter-speed replay")
	g._process((stamp-.025-r.time)/r.RATE)
	check(g.events==cues.slice(0,2) and g.players[0].position.y>.1,"jump preparation")
	tap(KEY_ENTER)
	var frozen:=[r.time,r.cursor,r.point,r.sound_cursor,g.players[0].position,g.arena.bird.position]
	g._process(30.)
	g._physics_process(DT)
	check(r.active and r.paused and not g.pause and g.events==cues.slice(0,2),"pause advanced sounds")
	check(frozen==[r.time,r.cursor,r.point,r.sound_cursor,g.players[0].position,g.arena.bird.position],"pause advanced frames")
	tap(KEY_KP_ENTER)
	check(not r.paused and r.active,"keypad Enter did not resume")
	g._process(.025/r.RATE+.000001)
	check(g.events==cues and r.shot==g.last,"hit cue")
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
	check(r.time==time and g.events==cues and g.arena.bird.position==r.point,"switch restarted clip")
	tap(KEY_HOME)
	check(g.arena.cam.projection==Camera3D.PROJECTION_ORTHOGONAL,"replay default")
	tap(KEY_I)
	tap(KEY_M)
	g._physics_process(DT)
	check(g.assist and g.slot==-1 and g.timer==snapshot[3],"live actions leaked into replay")
	tap(KEY_R)
	check(r.active and r.time==0 and r.cursor==0,"restart")
	g._process(r.duration/r.RATE+.01)
	check(r.point.is_equal_approx(g.ball.p) and g.events==cues+cues,"last frame or repeated audio")
	tap(KEY_ENTER)
	g._process(3.)
	check(r.paused and r.active,"pause on the last frame")
	tap(KEY_ENTER)
	g._process(r.HOLD+.01)
	check(not r.active and g.arena.cam.get_camera_projection()==lens and g.arena.ring.visible,"camera restore")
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
	tap(KEY_R)
	review_controls()
	if r.active: tap(KEY_ESCAPE)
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
	check(r.active and r.markers.size()==1 and g.scores==score,"R after loss")
	g._process(r.duration/r.RATE+r.HOLD+.01)
	check(not r.active and g.scores==score and g.server==1,"replay changed opponent point")
	tap(KEY_R,true)
	check(g.phase==g.READY and g.scores==[0,0] and r.frames.is_empty(),"explicit reset")
	long_rally()
	print("Replay tests failed: ",errors)
	quit(mini(1,errors))
