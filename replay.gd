extends RefCounted
## Visual snapshots only. Playback never advances the shuttle, AI, RNG or score.
const RATE:=.25
const LEAD_IN:=.55
const HOLD:=.65
const LIMIT:=2400

class Pose:
	var position:Vector3
	var hip:Vector3
	var rotations:Array[Quaternion]=[]

	func _init(a):
		position=a.position
		hip=a.rig.get_bone_pose_position(a.bones["Hip"])
		for i in a.rig.get_bone_count():
			rotations.append(a.rig.get_bone_pose_rotation(i))

	func apply(a,other:Pose,t:float):
		a.position=position.lerp(other.position,t)
		a.rig.set_bone_pose_position(a.bones["Hip"],hip.lerp(other.hip,t))
		for i in rotations.size():
			a.rig.set_bone_pose_rotation(i,rotations[i].slerp(other.rotations[i],t))
		a.grip_socket.transform=a.rig.get_bone_global_pose(a.bones["Grip"])

class Frame:
	var time:float
	var point:Vector3
	var velocity:Vector3
	var players:Array[Pose]
	var clip:=-1
	var shot:=""
	var player:=false

	func _init(game,stamp:float):
		time=stamp
		point=game.ball.p
		velocity=game.ball.v
		players=[Pose.new(game.players[0]),Pose.new(game.players[1])]

var frames:Array[Frame]=[]
var active:=false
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

func capture(game,dt:float,hit:bool):
	var stamp:float=0. if frames.is_empty() else frames.back().time+dt
	var frame:=Frame.new(game,stamp)
	if hit:
		frame.player=game.receiver==1
		frame.shot=game.last
		frame.clip=game.impact_sound(game.players[1-game.receiver].struck_kind,game.last_power,game.last_jump)
		if frame.player:
			# Retain the approach to the last player stroke and any CPU reply.
			var first:=0
			while first<frames.size() and frames[first].time<stamp-LEAD_IN: first+=1
			if first>0: frames=frames.slice(first)
	if frames.size()>=LIMIT: frames=frames.slice(LIMIT/4)
	frames.append(frame)

func begin(game):
	if frames.size()<2 or game.phase!=game.OVER or game.winner!=0: return
	if not active:
		saved=Frame.new(game,0)
	active=true
	time=0.
	cursor=0
	sound_cursor=0
	shot=""
	duration=frames.back().time-frames.front().time
	markers.clear()
	for i in frames.size():
		var f:=frames[i]
		if f.clip>=0: markers.append(i)
	game.arena.prepare_replay(frames)
	advance(game,0.)

func stop(game):
	if not active: return
	active=false
	for i in 2: saved.players[i].apply(game.players[i],saved.players[i],0.)
	saved=null
	game.arena.end_replay(game)
	game.hud.queue_redraw()

func advance(game,dt:float):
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
		game.play_sound(cue.clip)
		sound_cursor+=1
	var a:=frames[cursor]
	var b:=frames[mini(cursor+1,frames.size()-1)]
	var t:=clampf((stamp-a.time)/maxf(.00001,b.time-a.time),0,1)
	for i in 2: a.players[i].apply(game.players[i],b.players[i],t)
	point=a.point.lerp(b.point,t)
	# A contact reverses the velocity instantaneously.
	velocity=a.velocity if b.clip>=0 else a.velocity.lerp(b.velocity,t)
	for index in markers:
		if index>cursor: break
		var hit:=frames[index]
		shot=hit.shot
		player=hit.player
		initial_speed=hit.velocity.length()*3.6
	game.arena.show_replay(point,velocity)
	game.arena.place_camera(game)
	game.hud.queue_redraw()
