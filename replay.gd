extends RefCounted
## Visual snapshots only. Playback never advances the shuttle, AI, RNG or score.
const RATE:=.25
const LEAD_IN:=.55
const HOLD:=.65
const MAX_HITS:=6
const LIMIT:=2400

class Pose:
	var position:Vector3
	var hip:Vector3
	var wrist:Vector3
	var dive_mix:=0.
	var elbow_hold:=0.
	var activation:Vector3
	var cross_pose
	var rotations:Array[Quaternion]=[]

	func _init(a):
		position=a.position
		hip=a.rig.get_bone_pose_position(a.bones["Hip"])
		wrist=a.rig.get_bone_pose_position(a.bones.HandR)
		if a.dive!=null: dive_mix=a.dive.pose_mix
		elbow_hold=a.elbow_hold
		cross_pose=a.shape.cross_pose
		# Only three effort curves are needed alongside the motion bones.
		activation=a.shape.activation
		for i in a.shape.motion_ids:
			rotations.append(a.rig.get_bone_pose_rotation(i))

	func apply(a,other:Pose,t:float):
		a.position=position.lerp(other.position,t)
		a.rig.set_bone_pose_position(a.bones["Hip"],hip.lerp(other.hip,t))
		a.rig.set_bone_pose_position(a.bones.HandR,wrist.lerp(other.wrist,t))
		for i in rotations.size():
			a.rig.set_bone_pose_rotation(a.shape.motion_ids[i],rotations[i].slerp(other.rotations[i],t))
		a.grip_socket.transform=a.rig.get_bone_global_pose(a.bones["Grip"])
		var cross
		if cross_pose!=null or other.cross_pose!=null:
			var neutral=a.shape.Crossover.new()
			cross=(cross_pose if cross_pose!=null else neutral).blend(other.cross_pose if other.cross_pose!=null else neutral,t)
		a.shape.follow(true,lerpf(dive_mix,other.dive_mix,t),cross,lerpf(elbow_hold,other.elbow_hold,t),
				activation.lerp(other.activation,t))

class Frame:
	var time:float
	var point:Vector3
	var velocity:Vector3
	var players:Array[Pose]
	var clip:=-1
	var volume_db:=0.0
	var shot:=""
	var player:=false

	func _init(game,stamp:float):
		time=stamp
		point=game.ball.p
		velocity=game.ball.v
		players=[Pose.new(game.players[0]),Pose.new(game.players[1])]

var frames:Array[Frame]=[]
var active:=false
var paused:=false
var scrubbing:=false
var recorded:=0.
var cursor:=0
var time:=0.
var duration:=0.
var saved:Frame
var shot:=""
var player:=false
var initial_speed:=0.
var velocity:=Vector3.ZERO
var point:=Vector3.ZERO
var sound_cursor:=0
var markers:Array[int]=[]

func clear():
	frames.clear()
	markers.clear()
	saved=null
	active=false
	paused=false
	scrubbing=false
	recorded=0.

func available()->bool:
	return not markers.is_empty() and frames.size()>1 and frames.back().time>frames.front().time

# Discard the oldest strike, keeping up to half a second of approach
# before the next. A rapid exchange must never show a seventh contact.
func trim_oldest():
	var first:int=markers.pop_front()+1
	var start:=frames[markers[0]].time-LEAD_IN
	while first<markers[0] and frames[first].time<start: first+=1
	frames=frames.slice(first)
	for i in markers.size(): markers[i]-=first

# Thin the flight between strokes, never the drop, swing or turnover.
# Keep the newest windup too, since the next hit may be one tick away.
func compact():
	var kept:Array[Frame]=[]
	var hit:=0
	var through:=-INF
	for i in frames.size():
		if hit<markers.size() and markers[hit]==i:
			markers[hit]=kept.size()
			hit+=1
			through=frames[i].time+.075
		elif i%2 and frames[i].time>through:
			var next:float=frames[markers[hit]].time if hit<markers.size() else frames.back().time
			if frames[i].time<next-.19: continue
		kept.append(frames[i])
	frames=kept

func capture(game,dt:float,hit:bool):
	if not frames.is_empty():
		recorded+=dt
		# Slow motion adds wall ticks without extending the rally.
		if not hit and game.phase!=game.OVER and recorded-frames.back().time<1./240.-.000001: return
	if hit and markers.size()==MAX_HITS: trim_oldest()
	if frames.size()>=LIMIT: compact()
	var frame:=Frame.new(game,recorded)
	if hit:
		markers.append(frames.size())
		frame.player=game.receiver==1
		frame.shot=game.last
		frame.clip=game.last_impact
		frame.volume_db=game.last_impact_db
	frames.append(frame)

func begin(game):
	if game.phase!=game.OVER or not available(): return
	if not active:
		saved=Frame.new(game,0)
	active=true
	paused=false
	scrubbing=false
	time=0.
	cursor=0
	sound_cursor=0
	shot=""
	duration=frames.back().time-frames.front().time
	game.arena.prepare_replay(frames)
	advance(game,0.)

func stop(game):
	if not active: return
	active=false
	paused=false
	scrubbing=false
	for i in 2: saved.players[i].apply(game.players[i],saved.players[i],0.)
	saved=null
	game.arena.end_replay(game)
	game.hud.queue_redraw()

func toggle(game):
	# A manual seek can park exactly at the end. The timed hold after
	# uninterrupted playback still resumes its countdown to the score.
	if paused and time==duration:
		begin(game)
		return
	paused=not paused
	game.hud.queue_redraw()

func seek_frame(game,index:int):
	if not active: return
	paused=true
	cursor=clampi(index,0,frames.size()-1)
	var stamp:=frames[cursor].time
	time=stamp-frames[0].time
	# Seeking is silent. Resume with the first strike strictly after this pose.
	sound_cursor=markers.bsearch(cursor,false)
	show_frame(game,stamp)

func seek_fraction(game,fraction:float):
	if not active: return
	# The frame budget can thin out older poses. Search their actual timestamps.
	var stamp:=frames[0].time+clampf(fraction,0.,1.)*duration
	var lo:=0
	var hi:=frames.size()-1
	while lo<hi:
		var mid:=(lo+hi)>>1
		if frames[mid].time<stamp: lo=mid+1
		else: hi=mid
	if lo>0 and stamp-frames[lo-1].time<frames[lo].time-stamp: lo-=1
	seek_frame(game,lo)

func advance(game,dt:float):
	if paused: return
	time+=dt*RATE
	if time>=duration+HOLD*RATE:
		stop(game)
		return
	var stamp:float=frames.back().time if time>=duration else frames.front().time+time
	while cursor+1<frames.size() and frames[cursor+1].time<=stamp:
		cursor+=1
	# Cue the recorded strike once, with the same output lead as live play.
	while sound_cursor<markers.size():
		var cue:=frames[markers[sound_cursor]]
		if cue.time>stamp+game.audio_lead_ms*.001*RATE: break
		if cue.clip>=0: game.play_sound(cue.clip,cue.volume_db)
		sound_cursor+=1
	show_frame(game,stamp)

func show_frame(game,stamp:float):
	var a:=frames[cursor]
	var b:=frames[mini(cursor+1,frames.size()-1)]
	var t:=clampf((stamp-a.time)/maxf(.00001,b.time-a.time),0,1)
	for i in 2: a.players[i].apply(game.players[i],b.players[i],t)
	point=a.point.lerp(b.point,t)
	# A contact reverses the velocity instantaneously.
	velocity=a.velocity if b.clip>=0 else a.velocity.lerp(b.velocity,t)
	var count:=markers.bsearch(cursor,false)
	if count>0:
		var hit:=frames[markers[count-1]]
		shot=hit.shot
		player=hit.player
		initial_speed=hit.velocity.length()*3.6
	else:
		shot=""
		player=false
		initial_speed=0.
	game.arena.show_replay(point,velocity)
	game.arena.place_camera(game)
	game.hud.queue_redraw()
