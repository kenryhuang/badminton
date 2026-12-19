extends Node3D
const Court=preload("res://court.gd")
const F=preload("res://flight.gd")
const MultiBall=preload("res://multiball.gd")
var multi:MultiBall
const Stamina=preload("res://stamina.gd")
const Athlete=preload("res://athlete.gd")
const Arena=preload("res://arena.gd")
const Replay=preload("res://replay.gd")
const Tour=preload("res://tour.gd")
const Menu=preload("res://menu.gd")
const Settings=preload("res://settings.gd")
@export var launch_tour:=false
var menu
var settings:=Settings.new()
var tour
var profiles:=[]
# Store fractions for compatibility with saved tournaments.
var energy:=[1.,1.]
@export_group("练习赛初始体力")
@export_range(1,100,1) var player_stamina:=Stamina.DEFAULT_CAPACITY
@export_range(1,100,1) var opponent_stamina:=Stamina.DEFAULT_CAPACITY
@export_group("")
var save_ok:=true
var rest_clock:=0.
var replay:=Replay.new()
const Hud=preload("res://hud.gd")
const SLOTS=[KEY_SPACE,KEY_J,KEY_K,KEY_L,KEY_I,KEY_O]
const CHARGE_SECONDS:=.60
const FORWARD_SWING:=.108
const TIMING_DROP:=.20
const STANCE_GAP:=.47
const ROUND_HEAD_LIMIT:=1.0
var round_head:=false
var approach_options:Array=[]
var route_name:=""
var route_start:=Vector3.ZERO
var return_mark:=Vector3.ZERO
@export_group("步伐调节")
@export var tactical_return:=false
@export_range(.8,1.2,.01) var chasse_frequency:=1.
@export_range(.8,1.2,.01) var crossover_length:=1.
@export_range(2.,8.,.1) var max_step_hz:=6.0
@export_range(.75,1.35,.01) var push_strength:=1.
@export_range(.75,1.35,.01) var braking_strength:=1.
const FOREHAND:=1
const BACKHAND:=-1
const BACKHAND_SPEED:=.85
const READY=0
const PLAY=1
const OVER=2
var phase:=READY
var pose_view:=0
var serve_clock:=-1.0
var serve_short:=false
var serve_strength:=.5
var earliest_hit:=0.0
var players=[]
var arena
var hud
var ball
var scores:=[0,0]
var server:=0
var receiver:=1
var winner:=0
var rally:=0
var best:=0
var result:=""
var slot:=-1
var charging:=false
var power:=.5
var last_power:=-1.0
var assist:=true
# Drill keys only affect this visit. Settings always persist the match defaults.
class Guides:
	var shuttle:=true
	var player:=true
	var rig:=false

var match_guides:=Guides.new()
var guides:=match_guides
var guide:bool:
	get: return guides.shuttle
	set(value): guides.shuttle=value
var player_guide:bool:
	get: return guides.player
	set(value): guides.player=value
var show_rig:bool:
	get: return guides.rig
	set(value): guides.rig=value
var pause:=false
var panels_visible:=true
var landing:=Vector3.ZERO
var prediction=[]
var apex:=0.0
var intercept:=Vector3.ZERO
var destination:=Vector3.ZERO
var meet:=0.0
var reaction:=0.0
var expected_velocity:=Vector3.ZERO
var planned_hand:=FOREHAND
var locked_hand:=0
var candidates:Array=[]
var drive_samples:Array=[]
var defense_samples:Array=[]
var ai_drive:=false
var timing_points:Array=[]
var timing_choice:=-1
var timing_default:Array=[]
var selected:=0
var last:=""
var launch:=0.0
var pitch:=0.0
var start:=Vector3.ZERO
var timer:=0.0
var delay:=0.0
var trail_time:=0.
# One input belongs to one shot. Horizontal steering blends the default
# line toward a sideline. Positive depth is toward the far baseline.
const TAP_STEP:=.08
const HOLD_DELAY:=.12
const START_CHORD:=.070
var start_key:=0
var start_left:=0.
const STEER_KEYS=[KEY_A,KEY_D,KEY_W,KEY_S]
const MOVE_AXIS={KEY_A:Vector3.LEFT,KEY_D:Vector3.RIGHT,KEY_W:Vector3.FORWARD,KEY_S:Vector3.BACK}
const ARROW_AIM={KEY_LEFT:KEY_A,KEY_RIGHT:KEY_D,KEY_UP:KEY_W,KEY_DOWN:KEY_S}
var aim:=0.0
var depth_aim:=0.0
@export_group("角色臂展（米）")
@export_range(.5,2.,.01) var player_reach:float=Athlete.DEFAULT_REACH
@export_range(.5,2.,.01) var opponent_reach:float=Athlete.DEFAULT_REACH
const NORMAL_REACH=2.44
const JUMP_REACH=2.98
const JUMP_G=Athlete.JUMP_G
@export_group("玩家跨步")
@export_range(1.20,2.30,.01) var player_height_m:=1.80
@export_range(.25,1.20,.01) var player_step_ratio:=1.0
var step_queued:=false
var step_chosen:=false
var step_used:=false
var step_hint:=""
var step_distance:=0.
var high_points:Array=[]
var jump_order:=false
var jump_queued:=false
var jump_time:=2.0
var jump_height:=0.0
var jump_hint:=""
var last_jump:=false
var steer_keys:Dictionary={}
# A held return direction can keep moving, but is not a new read or aim.
var carrying_return:=false
var queued_wrong_key:=0
enum FootPhase { RECOVER, WAIT, SPLIT, TRAVEL, PLANTED, FREE }
var foot_phase:=FootPhase.WAIT
# While waiting for a valid read, the feet may already be committed.
var wrong_step:Athlete.Footwork
var wrong_hold:=false
var correction_key:=0
var correction_hold:=false
var split_only:=false:
	set(value):
		if split_only==value: return
		split_only=value
		if not value: multi=null
		if settings.is_inside_tree(): settings.queue_redraw()
		guides=Guides.new() if value else match_guides
		if value: show_rig=true
var drill_choice:=0
var drill_charge_key:=0
var drill_playing:=false
var defense_drill:=false
enum DrillFeed { TECHNIQUE, LIVE, DIAGONAL }
var drill_feed:=DrillFeed.TECHNIQUE
var split_camera:=0
var drill_number:=0
var waiting_to_land:=false
const MALAY_DRILL:=7
const CHINA_DRILL:=8
const BASE_MARK:=Vector3(0,0,3.19)
var aim_path:=PackedVector3Array()
var aim_velocity:=Vector3.ZERO
var aim_kind:=F.CLEAR
var aim_result:=""
var preview_wait:=0.0
var speed:=1.0
var review_swing:=false
enum HitSound { TOUCH, OPEN, TAP, CRACK, BOOM, WHIP }
const HIT_SAMPLES:=[
	preload("res://audio/normal1.wav"),
	preload("res://audio/normal2.wav"),
	preload("res://audio/normal3.wav"),
	preload("res://audio/hard1.wav"),
	preload("res://audio/hard2.wav"),
	preload("res://audio/hard3.wav"),
]
# Gain relative to each recording at full charge. Strokes can share a
# sample while making very different amounts of noise at the strings.
const FULL_POWER_DB:={
	F.NET:-12., F.CROSS:-11., F.SHORT:-10.,
	F.BLOCK:-8., F.DROP:-7., F.SLICE:-5.5, F.LIFT:-6., F.SERVE:-5.,
	F.CLEAR:-4., F.DRIVE:-3., F.KILL:-2., F.SMASH:0.,
}
const HIT_DYNAMIC_RANGE_DB:=12.0
var sounds:Array[AudioStreamPlayer]=[]
var last_impact:=-1
var last_impact_db:=0.0
const SYNC_FILE:="user://audio_sync.cfg"
const MAX_LEAD_MS:=200
var auto_lead_ms:=0
var audio_lead_ms:=0
var sound_sent:=false
var automation:=false
var recording:=false
var random=RandomNumberGenerator.new()

func _ready():
	get_window().title="AERO v%s · 羽球巡回赛"%ProjectSettings.get_setting("application/config/version")
	random.randomize()
	arena=Arena.new()
	add_child(arena)
	for team in [1,-1]:
		var player=Athlete.new(team)
		apply_stride(player,{})
		player.reach_radius=player_reach if team==1 else opponent_reach
		if team==1:
			player.height_m=player_height_m
			player.step_ratio=player_step_ratio
		add_child(player)
		players.append(player)
	hud=Hud.new()
	var layer=CanvasLayer.new()
	add_child(layer)
	layer.add_child(hud)
	hud.game=self
	settings.game=self
	settings.load_preferences()
	create_audio()
	configure_audio_timing()
	reset()
	if OS.get_cmdline_user_args().has("--record"):
		recording=true
		automation=true
		random.seed=52
	if OS.get_cmdline_user_args().has("--preview"):
		preview()
	if OS.get_cmdline_user_args().has("--test-rallies"):
		trial()
	if launch_tour and not recording and not OS.get_cmdline_user_args().has("--preview") and not OS.get_cmdline_user_args().has("--test-rallies"):
		menu=Menu.new()
		menu.game=self
		layer.add_child(menu)
		menu.open_home()
		menu.visibility_changed.connect(settings.queue_redraw)
	layer.add_child(settings)

func apply_stride(a,p:Dictionary):
	a.chasse_frequency=clampf(p.get("chasse_frequency",chasse_frequency),.8,1.2)
	a.crossover_length=clampf(p.get("crossover_length",crossover_length),.8,1.2)
	a.max_step_hz=clampf(p.get("max_step_hz",max_step_hz),2.,8.)
	a.push_strength=clampf(p.get("push_strength",push_strength),.75,1.35)
	a.braking_strength=clampf(p.get("braking_strength",braking_strength),.75,1.35)

func apply_profile(i:int,p:Dictionary):
	var a=players[i]
	apply_stride(a,p)
	a.height_m=p.height*.01
	a.reach_radius=p.reach*.01
	a.uniform(p.kit,p.trim)

func play_event(event):
	split_only=false
	tour=event
	var d:Dictionary=tour.d
	d.active=true
	profiles=[tour.profile(0),tour.profile(tour.rival())]
	for i in 2: apply_profile(i,profiles[i])
	scores=d.score.duplicate()
	energy=d.energy.duplicate()
	# A normal point resumes directly at READY when reloading the draw.
	if d.get("pending_rest",false): recover_stamina("")
	server=d.server
	best=0
	pause=false
	arena.set_venue(d.venue,d.end==1)
	reset()
	if d.pause_kind!="":
		phase=OVER
		winner=server
		result="赛事续打"
		rest_clock=60. if d.pause_kind=="interval" else 120.
	save_event()

func save_event():
	if not tour: return
	tour.d.energy=energy.duplicate()
	if menu: save_ok=tour.save_progress()

func stamina_capacity(i:int)->int:
	if tour: return profiles[i].stamina
	return player_stamina if i==0 else opponent_stamina

func stamina_ratio(i:int)->float:
	return 1. if split_only else energy[i]

func spend(i:int,points:float):
	if split_only: return
	energy[i]=maxf(0.,energy[i]-points/stamina_capacity(i))

func recover_stamina(rest:String):
	if split_only: return
	for i in 2: energy[i]=Stamina.recovered(energy[i],rest)
	if tour: tour.d.erase("pending_rest")

func continue_point():
	if tour:
		if tour.d.pause_kind=="match":
			tour.advance()
			save_ok=tour.save_progress() if menu else true
			if menu: menu.show_draw(tour)
			return
		var rest:String=tour.d.pause_kind
		recover_stamina(rest)
		tour.resume_play()
		scores=tour.d.score.duplicate()
		if rest!="": arena.set_venue(tour.d.venue,tour.d.end==1)
		save_event()
	else:
		recover_stamina("")
	reset(true)

func run_speed(i:int)->float:
	if multi and i==1: return 6.2
	var base:float=profiles[i].speed if tour else (5.58 if i==0 else 3.7)
	return base*Stamina.speed_factor(stamina_ratio(i))

func return_speed(i:int)->float:
	if tour: return run_speed(i)*.86
	return (3.94 if i==0 else 3.27)*Stamina.speed_factor(stamina_ratio(i))

func height_delta(i:int)->float:
	return players[i].height_m-1.80

func jump_base(i:int)->float:
	return 2.37+height_delta(i)

func one_step_return(i:int)->bool:
	var w=players[i].footwork
	return (w.defense and w.active and not w.struck) or (i==0 and step_chosen and step_distance>0.)

func stroke_speed(i:int,kind:int,strength:float,hand:int,origin:=Vector3.ZERO)->float:
	var base:=F.contact_speed(origin,kind,strength)
	if tour and kind in [F.SMASH,F.KILL,F.CLEAR,F.DRIVE,F.LIFT]:
		var bonus:=clampf((profiles[i].power-84)*.0035,-.12,.07)
		# Taper positive bonuses near the ceiling so the last bit of charge still counts.
		var gain:=minf(base*bonus,(F.MAX_KMH/3.6-base)*.5)
		base+=gain
	if kind in [F.DRIVE,F.BLOCK] and origin!=Vector3.ZERO and one_step_return(i):
		if kind==F.BLOCK:
			# A short block can borrow some of the incoming shuttle's energy.
			var rebound:=minf(7.,.47*expected_velocity.length())*(1.-strength)
			base=sqrt(base*base+rebound*rebound)
		base=minf(base,F.defense_speed_limit(origin,kind,strength))
	if hand==BACKHAND and kind<F.SERVE: base*=BACKHAND_SPEED
	return base*Stamina.power_factor(stamina_ratio(i),kind)

func reset(keep_stamina:=false):
	wrong_step=null
	if not tour and not split_only and not keep_stamina: energy.fill(1.)
	route_name=""
	approach_options.clear()
	return_mark=BASE_MARK
	waiting_to_land=false
	drill_number=0
	drill_choice=0
	drill_playing=false
	defense_drill=false
	drill_feed=DrillFeed.TECHNIQUE
	split_camera=0
	replay.stop(self)
	replay.clear()
	sound_sent=false
	step_used=false
	jump_order=false
	jump_queued=false
	last_jump=false
	jump_time=2.0
	jump_height=0
	high_points.clear()
	defense_samples.clear()
	drive_samples.clear()
	ai_drive=false
	planned_hand=FOREHAND
	round_head=false
	pose_view=0
	phase=READY
	foot_phase=FootPhase.WAIT
	serve_clock=-1
	rally=0
	last=""
	launch=0
	clear_choice()
	last_power=-1.0
	timer=0
	delay=0
	for i in 2:
		var a=players[i]
		a.reset_motion()
		a.serving=i==server
		a.position=Vector3(a.side*(.79 if scores[server]%2==0 else -.79),0,a.side*(3.65 if i==server else 3.91))
		a.pose(0)
	var s=players[server]
	ball=F.new(s.to_global(Vector3(.206,1.09,-.575)),Vector3.ZERO)
	arena.tail.clear()
	trail_time=0.
	arena.update_view(self,0)

func aiming()->bool:
	return (phase==READY and server==0 and (slot>=0 or serve_clock>=0)) or (phase==PLAY and slot>=0)

func cancel_china_plant():
	var a=players[0]
	a.footwork.active=false
	a.footwork.china_jump=false
	a.knee_bend=0.
	a.launch_time=-1.
	route_name=""

func clear_choice(keep_route:=false,keep_directions:=false):
	start_key=0
	var retain:=keep_route and phase==PLAY and receiver==0 and on_route() and not step_chosen
	if retain and not timing_default.is_empty() and not jump_order:
		set_contact(timing_default)
	timing_points.clear()
	timing_default=[]
	timing_choice=-1
	if phase==PLAY and receiver==0 and not retain and not assist: waiting_to_land=false
	if phase==PLAY and receiver==0 and on_route() and not retain:
		foot_phase=FootPhase.WAIT
		var w=players[0].footwork
		if w.defense:
			if w.age<=w.drive_start: step_used=false
			w.defense=false
		players[0].approaching=false
		players[0].prep=0.
	# A queued step can be withdrawn. A step already taken counts for
	# the rally even if the player reselects the stroke.
	if step_used and step_chosen and players[0].step_time==0.:
		step_used=false
		players[0].step_duration=0.
	step_queued=false
	step_chosen=false
	step_hint=""
	step_distance=0.
	jump_queued=false
	jump_hint=""
	if jump_order:
		var w=players[0].footwork
		var grounded_china:bool=w.china_jump and players[0].position.y<=0.
		if grounded_china: cancel_china_plant()
		jump_order=false
		if jump_time<0 and players[0].position.y<=0 and not players[0].jump_active:
			jump_time=2
			players[0].knee_bend=0
			players[0].launch_time=-1.
		if phase==PLAY and receiver==0:
			plan_stance(stance_for(players[0]))
			if grounded_china and retain:
				begin_route(0)
				players[0].footwork.age=minf(w.age,players[0].footwork.split_time)
	if not keep_directions: steer_keys.clear()
	carrying_return=false
	queued_wrong_key=0
	aim=0
	depth_aim=0
	aim_path.clear()
	preview_wait=0
	locked_hand=0
	slot=-1
	power=.5
	charging=false
	drill_charge_key=0

func cancel_shot(resume_movement:bool):
	# Keep the held directions so the same fingers can go straight from
	# aiming back to moving, even when the stroke key is still held.
	if phase==PLAY and receiver==0: sound_sent=false
	clear_choice(assist and not resume_movement,true)
	if not resume_movement or phase!=PLAY: return
	# Give the direction keys to the player until the next selection or
	# return, without changing the match's assistance preference.
	foot_phase=FootPhase.FREE
	if receiver==0:
		earliest_hit=0.
		players[0].approaching=false
		players[0].prep=0.
		approach_options.clear()
		route_name=""
		plan_stance(stance_for(players[0]))
		selected=F.choose(0,intercept,expected_velocity)

# The first key acts immediately. Only a second, overlapping key may
# complete the start, using wall time so slow motion feels the same.
func remember_start(key:int):
	start_key=key
	start_left=START_CHORD

# Switch held movement keys to steering once. A direction used to start
# a simultaneous stroke is consumed until its next press.
func start_aim():
	if aiming(): return
	end_carried_return()
	if foot_phase==FootPhase.FREE:
		foot_phase=FootPhase.WAIT if receiver==0 else FootPhase.RECOVER
	if start_key in STEER_KEYS or ARROW_AIM.has(start_key):
		steer_keys.erase(start_key)
		start_key=0
	for key in steer_keys:
		steer_keys[key]=0.0
		adjust_angle(key,0.0)

func begin_charge(which:int):
	start_aim()
	preview_wait=0
	slot=which
	power=0.0
	charging=true
	if phase==PLAY and receiver==0:
		if locked_hand==0: lock_stance()
		elif timing_choice<0:
			if not timing_default.is_empty() and timing_default[2]>=ball.elapsed+delay+FORWARD_SWING:
				set_contact(timing_default)
			manual_intercept()
			plan_timing()
		selected=F.choose(slot,intercept,expected_velocity)

func _notification(what):
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		start_key=0
		steer_keys.clear()
		if charging: clear_choice()

func inspecting_split()->bool:
	return split_only and not multi and not drill_playing and phase==PLAY and receiver==0 and not tour

# Eight reproducible opponent feeds. Use the actual flight solver and plan()
# for every feed, including a lateral ball intercepted well before landing.
func split_feed(index:int,feed:=DrillFeed.TECHNIQUE):
	if tour or index<0 or index>=CHINA_DRILL: return
	multi=null
	var view:=split_camera
	split_only=true
	server=0
	reset()
	split_camera=view
	drill_number=index+1
	drill_feed=feed
	var diagonal:=feed==DrillFeed.DIAGONAL
	var side:=1 if index%2 else -1
	var front:=index<2
	var source:=Vector3(side*1.42,1.13,-1.26) if front else Vector3(side*1.14,2.42,-4.85)
	var power_ratio:float
	var kind:=F.NET if front else F.CLEAR
	defense_drill=drill_number>=5 and feed!=DrillFeed.TECHNIQUE
	if defense_drill:
		# Shift with the feed number sends the shot to the front corner.
		var wide:=drill_number>=MALAY_DRILL
		kind=F.SMASH if wide else F.DRIVE
		if diagonal:
			source=Vector3(side*1.12,2.60 if wide else 1.71,-5.45)
			power_ratio=.30 if wide else .36
		else:
			source=Vector3(side*2.48,2.60,-4.35) if wide else Vector3(side*2.24,1.71,-4.)
			power_ratio=.48 if wide else .60
		ball=F.shot(source,kind,-1,0.,-.8 if wide and not diagonal else 0.,power_ratio)
	elif drill_number==MALAY_DRILL:
		# Keep the shuttle just left of the head, inside the overhead lane.
		source.x=-.70
		power_ratio=.14
		ball=F.shot(source,F.CLEAR,-1,-.05,.43,power_ratio)
	elif drill_number==CHINA_DRILL:
		# A flatter attacking clear reaches the right shoulder on the jump.
		power_ratio=.20
		ball=F.shot(source,F.CLEAR,-1,.11,1.,power_ratio)
	else:
		# Keep the lateral feeds level with the base mark.
		power_ratio=[.34,.66,.006][index>>1]
		var depth:float=-.026 if index in [4,5] else 0.
		ball=F.shot(source,kind,-1,side*(.18 if front else .32),depth,power_ratio)
	start=source
	pitch=rad_to_deg(asin(ball.v.normalized().y))
	phase=PLAY
	receiver=0
	last="网前球" if front else F.NAMES[kind]
	launch=ball.v.length()*3.6
	var a=players[0]
	a.serving=false
	a.position=BASE_MARK
	if defense_drill and diagonal: a.position.z=4.75
	players[1].position=Vector3(source.x+.44,0.,source.z-.52)
	players[1].strike(source,FOREHAND,kind,power_ratio,ball.v)
	plan(kind)
	a.pose(0.)
	players[1].pose(0.)
	arena.update_view(self,0.)

# A rear forehand needs room behind the overhead contact. Other drills
# stop at the edge of the reach circle around the ground target.
func overhead_drill()->bool:
	return split_only and not defense_drill and drill_number>=MALAY_DRILL and phase==PLAY and not tour

func china_drill()->bool:
	return overhead_drill() and drill_number==CHINA_DRILL

func single_shot_drill()->bool:
	return overhead_drill() or (defense_drill and split_only and phase==PLAY and not tour)

func showing_drill()->bool:
	return inspecting_split() or single_shot_drill()

func drill_done()->bool:
	return single_shot_drill() and rally==1 and players[0].strike_age>=maxf(.49,players[0].footwork.landing_ready)

# Reaction is a deadline on the incoming shuttle's clock. A late split
# only spends the time still outstanding, even after a long recovery.
func ai_split_delay()->float:
	return maxf(0.,reaction-ball.elapsed-delay)

func needs_support(index:int)->bool:
	var a=players[index]
	if landing_jump(a): return true
	var w=a.footwork
	if index==0 and inspecting_split(): return false
	return w.struck and a.struck_kind<F.SERVE and a.strike_age<w.restart_at

# Both players see their own right as +X and their baseline as +Z.
# Test the descending flight against time to plant, not just the landing.
func rear_sample(a,jumping:bool)->Array:
	var index:=0 if a.side>0 else 1
	var player_jump:=jumping and index==0
	var moving:bool=player_jump and on_route() and a.footwork.active and not a.footwork.struck
	var heading:=Vector3.ZERO
	if player_jump:
		# Prefer actual motion once the feet have started. During the
		# split, the chosen approach already determines the push direction.
		if a.approach_velocity.length()>.35:
			heading=a.approach_velocity.normalized()
		elif moving and not a.footwork.planted and a.footwork.age<a.footwork.drive_start+a.footwork.lead_time:
			heading=a.footwork.route
		if not heading.is_zero_approx() and (heading.x<.18 or heading.z<.05): return []
	var samples:=high_points if jumping else candidates
	var target_height:float=(2.74 if jumping else 2.32)+height_delta(index)
	var best:=[]
	var best_error:=INF
	var speed:=run_speed(index)
	var offset:=Vector3(.43,0.,-.19) if jumping else Vector3(-.34,0.,-.22)
	offset=offset.limit_length(a.reach_radius-.025)
	for sample in samples:
		var p:Vector3=sample[0]
		if sample[1].y>=0. or p.y<2.02 or absf(p.y-target_height)>=best_error: continue
		if player_jump and (sample[2]<earliest_hit or sample[2]>=meet): continue
		var local:=Athlete.Footwork.flat(a.to_local(p))
		if local.z<.09 or (local.x<.82 if jumping else local.x>-.20): continue
		var path:=local-offset
		var span:=path.length()
		var eta:float=sample[2]-ball.elapsed-delay
		var split:=Athlete.Footwork.split_duration(eta,span/speed) if index==0 else ai_split_delay()
		var remaining:=0.
		if jumping:
			# One push must reach the apex and still leave room to land.
			if not heading.is_zero_approx() and heading.dot(path.normalized())<.65: continue
			if moving: split=maxf(0.,a.footwork.split_time-a.footwork.age)
			var height:=p.y-jump_base(index)
			var rise:=sqrt(2.*height/JUMP_G)
			var push:=eta-split-rise
			if push<.115 or push>1.18 or span>1.62 or path.x<.40: continue
			var window:=rise+minf(push,.174)*.5
			if span/window>minf(speed*1.25,5.25): continue
			remaining=eta-rise-maxf(.115,2.*(span/minf(speed*1.25,5.25)-rise))
			var end:Vector3=Athlete.Footwork.flat(a.position)*a.side+path*(1.+(rise+Athlete.Footwork.landing_brake(span/window,a.braking_strength)*.5)/window)
			if absf(end.x)>3.17 or end.z>7.15: continue
		else:
			if span<.76 or span>2.52 or eta<split+span/speed+.14: continue
		best_error=absf(p.y-target_height)
		best=[p,sample[1],sample[2],Athlete.Footwork.flat(p)-offset*a.side,remaining]
	return best

# Work in the receiver's court coordinates. At each height compare the
# time to reach a hitting stance with the actual flight time left.
func plan_running_contact(index:int)->bool:
	var a=players[index]
	var side:int=a.side
	var start_pos:=Athlete.Footwork.flat(a.position)
	var delta:Vector3=(landing-a.reach_center())*side
	if delta.z<.32 or Athlete.Footwork.is_lateral(delta.x,delta.z): return false
	var left:=delta.x<-.10
	var speed:=run_speed(index)
	var ideal:=jump_base(index)
	var hand_lock:=locked_hand if index==0 else 0
	var radius:float=a.reach_radius
	var top:Dictionary={}
	var options:Array=[]
	for mode in 3:
		if mode==1 and not left: continue
		var label:String=["侧身正手","头顶正手","就近接球"][mode]
		var h:int=BACKHAND if mode==2 and left else FOREHAND
		if hand_lock!=0 and hand_lock!=h: continue
		var best:Dictionary={}
		for sample in candidates:
			var p:Vector3=sample[0]
			var velocity:Vector3=sample[1]
			var when:float=sample[2]
			var eta:float=when-ball.elapsed-delay
			if velocity.y>=0. or p.y<=1.80 or p.y>ideal+.075 or eta<=.04 or when<earliest_hit: continue
			if p.z*side<start_pos.z*side-.15: continue
			var mark:=Vector3.ZERO
			if mode==2:
				mark=reach_mark(a,p,h)
			else:
				var space:=Vector3(.47,0.,-.52) if mode==0 else Vector3(-.40,0.,-.42)
				mark=Athlete.Footwork.flat(p)-space.limit_length(maxf(.1,radius-.115))*side
			var gap:=start_pos.distance_to(mark)
			var run:=approach_time(a,gap,speed)
			var setup:=Athlete.Footwork.split_duration(eta,run) if index==0 else ai_split_delay()
			var ready:=Athlete.Footwork.preparation(p.y,velocity.length()) if mode!=2 else .018
			var stop:float=.077*(.34/a.push_strength+.66/a.braking_strength)
			var need:=setup+run+minf(stop,.28*run)+ready
			var reason:=""
			if absf(mark.x)>2.76 or mark.z*side>6.93 or mark.z*side<.62: reason="边线空间不足"
			elif Athlete.Footwork.flat(p-mark).length()>radius+.001: reason="超出接球范围"
			elif eta<need: reason="时间不足"
			var score:float=-absf(ideal-p.y)-.065*eta+[.12,.078,0.][mode]
			var ok:=reason.is_empty()
			if not best.is_empty() and ((best.ok and not ok) or (best.ok==ok and best.score>=score)): continue
			best={"mode":mode,"label":label,"hand":h,"point":p,"mark":mark,"velocity":velocity,
				"when":when,"need":need,"eta":eta,"run":need-ready,"reason":reason,"score":score,"ok":ok}
		if best.is_empty(): continue
		options.append(best)
		if best.ok and (top.is_empty() or best.score>top.score): top=best
	if index==0: approach_options=options
	if top.is_empty(): return false
	for choice in options:
		choice.chosen=choice.mode==top.mode
		if choice.ok and not choice.chosen:
			choice.reason="触球点较低" if choice.point.y<top.point.y-.06 else ("优先侧身" if top.mode==0 else "优先头顶")
	planned_hand=top.hand
	a.hand=planned_hand
	round_head=top.mode==1
	destination=top.mark
	intercept=top.point
	expected_velocity=top.velocity
	meet=top.when
	if index==0: route_name=top.label if planned_hand>0 else "反手转身"
	return true

# Scan the incoming path, not the eventual floor mark. The arm may
# prepare during the push, so their time requirements overlap.
func try_defense(index:int)->bool:
	if defense_samples.is_empty() or waiting_to_land: return false
	var a=players[index]
	if landing_jump(a) or a.position.y>.001: return false
	if index==0 and (step_used or step_queued or jump_order or jump_queued or step_chosen): return false
	var center:Vector3=a.reach_center()
	var radius:float=a.reach_radius
	var strength:float=a.push_strength*Stamina.speed_factor(stamina_ratio(index))
	var opening:=clampf(.078/sqrt(strength),.068,.115)
	if index==1: opening=maxf(opening,ai_split_delay())
	var speed:float=Athlete.STEP_SPEED*run_speed(index)/5.58*a.push_strength
	var now:float=ball.elapsed+delay
	var best:=INF
	var pick:=[]
	var goal:=Vector3.ZERO
	var limit:float=a.step_limit()
	var attempt:=false
	var central:bool=absf(landing.x-center.x)<Athlete.Footwork.CENTRAL_HALF_WIDTH and a.covers(landing)
	for sample in defense_samples:
		var p:Vector3=sample[0]
		var eta:float=sample[2]-now
		if eta<=0.: continue
		var delta:=Athlete.Footwork.flat(p-center)
		var gap:=delta.length()
		# A drive through the torso needs no lunge. Later, compact samples
		# off the centre line must not veto an earlier diagonal pickup.
		if absf(delta.x)<Athlete.Footwork.CENTRAL_HALF_WIDTH:
			if gap<=minf(.98,radius*.72) and p.y>.50: return false
			if central and a.can_intercept(p,landing,eta): return false
		if gap<.10: continue
		var required:=maxf(0.,gap-radius)
		if required>limit: continue
		var budget:=clampf((eta-opening-Athlete.Footwork.DRIVE_LOSS)*speed,0.,limit)
		var late:bool=eta<opening+.10 or required>budget or sample[2]<maxf(reaction+.05,earliest_hit)
		# A manual direction commits the rescue even when late. Automatic
		# planners can still choose an ordinary reach or a longer route.
		if late and (index==1 or (assist and not inspecting_split())): continue
		var stride:=minf(limit,maxf(.12,gap-minf(1.04,radius*.78)))
		if not late: stride=minf(budget,stride)
		var mark:=center+delta*(stride/gap)
		if absf(mark.x)>3.23 or mark.z*a.side<.36 or mark.z*a.side>7.21: continue
		var target:=F.drive_height(p) if index==0 and slot==3 else 1.26
		var cost:=.46*absf(p.y-target)+.36*stride+.65*eta+.28*maxf(0.,delta.z*a.side)
		cost+=.9*maxf(0.,gap-stride-1.13)
		# On a narrow diagonal, take the shuttle ahead of the hip instead
		# of waiting for it to pass alongside or behind the player.
		cost+=.50*maxf(0.,.74+delta.z*a.side)*(1.-smoothstep(1.30,1.95,absf(delta.x)))
		if late:
			# Keep a spatially possible attempt even when no sample is on
			# time. The movement clock must never speed up to hit this point.
			cost+=10.+maxf(0.,required-budget)+maxf(0.,opening+.10-eta)*speed
		if cost<best:
			best=cost
			attempt=late
			pick=sample
			goal=mark
	if pick.is_empty(): return false
	set_contact(pick)
	destination=goal
	round_head=false
	planned_hand=BACKHAND if (intercept.x-center.x)*a.side<0. else FOREHAND
	a.hand=planned_hand
	a.footwork=Athlete.Footwork.new()
	a.footwork.begin_defense(a,intercept,goal,meet-now,opening,speed)
	meet=maxf(meet,now+a.footwork.impact_at)
	a.approaching=true
	a.target=a.to_local(intercept)
	a.time_to=meet-now
	if index==0:
		route_start=center
		route_name="一步接球"
		approach_options.clear()
		foot_phase=FootPhase.SPLIT
		step_used=true
		step_distance=a.footwork.length
		step_hint=("极限救球 %.2f 米" if attempt else "蹬跨接球 %.2f 米")%step_distance
	return true

func begin_route(index:int,landing_target:=false):
	if multi and index==1:
		multi.plan_coach(self)
		return
	var a=players[index]
	if not landing_target and try_defense(index): return
	var delta:Vector3=Athlete.Footwork.flat(landing-a.reach_center())*a.side
	var jumping:=delta.x>0.
	var candidate:=[]
	if index==0:
		route_start=a.position
		route_name=""
		approach_options.clear()
	# Player movement always starts grounded. Only a jump request may
	# convert the right-rear approach to a China jump. The AI chooses its own.
	var skip_special:=index==0 and (jump_order or step_queued or jumping)
	if not landing_target and a.position.y<=.001 and a.hand==FOREHAND and delta.z>.30 and not Athlete.Footwork.is_lateral(delta.x,delta.z):
		if not skip_special and (jumping or delta.x>=-ROUND_HEAD_LIMIT):
			candidate=rear_sample(a,jumping)
	if landing_target:
		# A frozen reach drill tests coverage of the landing, not an earlier hit.
		intercept=landing
		destination=reach_mark(a,intercept)
		expected_velocity=Vector3.ZERO
	elif candidate.is_empty() and not (index==0 and (step_queued or jump_order)):
		plan_running_contact(index)
	elif not candidate.is_empty():
		round_head=not jumping
		if index==0: route_name="马来步"
		intercept=candidate[0]
		expected_velocity=candidate[1]
		meet=candidate[2]
		destination=candidate[3]
	var eta:float=meet-ball.elapsed-delay
	if landing_target:
		# The frozen net drill starts the swing only after the plant.
		# Keep the preparation window used by play_drill_shot().
		if drill_number in [1,2] and not candidates.is_empty():
			var last_contact:float=candidates[-1][2]-ball.elapsed-delay
			eta=minf(eta,last_contact-.135-.025)
		eta=maxf(eta,a.position.distance_to(destination)/run_speed(index)+.19)
	var pad:=not candidate.is_empty() and not jumping
	a.plan_footwork(landing,intercept,destination,reaction if index==0 else ai_split_delay(),eta,run_speed(index),expected_velocity.length(),pad)
	if index==0:
		if a.footwork.entry_speed>0.:
			foot_phase=FootPhase.TRAVEL
			route_name="跳杀上网"
		for choice in approach_options:
			if choice.get("chosen",false):
				choice.run=a.footwork.drive_start+a.footwork.lead_time
				choice.need=choice.run+(Athlete.Footwork.preparation(intercept.y,expected_velocity.length()) if choice.mode!=2 else .018)
	if index==1 and candidate.is_empty():
		# Commit a planned drive before lowering its contact. Re-rolling
		# the shot at the new height could turn the same drive into a clear.
		var state:int=random.state
		ai_drive=ai_stroke(intercept,expected_velocity)[0]==F.DRIVE
		random.state=state
		if ai_drive:
			var pick:=drive_contact(1)
			if not pick.is_empty(): set_contact(pick)
	if candidate.is_empty(): return
	if jumping:
		var height:=intercept.y-jump_base(index)
		a.footwork.plan_china(eta,sqrt(2.*height/JUMP_G),Athlete.Footwork.flat(a.to_local(destination)))

# The key that starts a drill can differ from the assigned stroke slot.
func charge_drill(key:int):
	drill_charge_key=key
	charging=key!=0
	power=0.

func start_drill(hold:bool,key:=0):
	var a=players[0]
	start_approach(hold)
	if not hold and (defense_drill or china_drill()):
		drill_playing=true
		return
	if not hold and overhead_drill():
		drill_playing=true
		locked_hand=planned_hand
		slot=1
		charge_drill(key)
		selected=F.choose(slot,intercept,expected_velocity)
		return
	a.approaching=true
	a.time_to=1.
	a.prep=0.
	a.strike_age=10.
	a.run=0.
	a.stride=Vector3.ZERO
	a.split_stance=0.

# Keep the same footwork object, support position and live flight when
# the player elects to play out a drill. No second hop or teleport.
func play_drill_shot():
	var a=players[0]
	var rear:bool=a.footwork.rear_forehand
	for sample in candidates:
		var p:Vector3=sample[0]
		var eta:float=sample[2]-ball.elapsed-delay
		if eta<.135 or not a.can_intercept(p,landing,eta): continue
		if rear and not is_equal_approx(sample[2],meet): continue
		intercept=p
		expected_velocity=sample[1]
		meet=sample[2]
		planned_hand=a.hand
		locked_hand=a.hand
		slot=(4 if rear else 1) if drill_choice==KEY_SPACE else SLOTS.find(drill_choice)
		drill_playing=true
		if rear and slot==4: request_jump()
		return
	drill_choice=0

func live_net_drill()->bool:
	return split_only and drill_feed==DrillFeed.LIVE and drill_number in [1,2]

func split_input(key:int,hold:bool,technique:=false)->bool:
	if multi or not split_only or tour or pause: return false
	if key>=KEY_1 and key<=KEY_8:
		var feed:=DrillFeed.TECHNIQUE if technique else DrillFeed.LIVE
		if hold and key>=KEY_5: feed=DrillFeed.DIAGONAL
		split_feed(key-KEY_1,feed)
		return true
	if not showing_drill(): return false
	var can_combine:=defense_drill or live_net_drill() or china_drill()
	if foot_phase==FootPhase.WAIT and can_combine and key in SLOTS and key!=KEY_SPACE:
		remember_start(key)
		return true
	if key in STEER_KEYS or ARROW_AIM.has(key):
		if foot_phase==FootPhase.WAIT:
			steer_keys[key]=0.
			var stroke:=start_key
			var held:=START_CHORD-start_left
			read_direction(key,hold)
			if on_route() and not hold and can_combine:
				remember_start(key)
				if stroke in SLOTS:
					drill_playing=true
					begin_charge(SLOTS.find(stroke))
					power=held/CHARGE_SECONDS
		return true
	if key==KEY_Z:
		arena.close_view.select(Arena.FOLLOW)
		split_camera=(split_camera+1)%3
		arena.update_view(self,0.)
		return true
	if drill_done() and key==KEY_SPACE:
		split_feed(drill_number-1,drill_feed)
		return true
	# The right rear feed uses the same shot and jump inputs as a rally.
	if china_drill() and drill_playing and receiver==0 and key in SLOTS: return false
	# The direction already chose the feet and started the flight.
	# A stroke changes the arm and charge only, even on the same tick.
	if key in SLOTS and receiver==0 and on_route() and not players[0].footwork.split_only:
		if defense_drill or (live_net_drill() and foot_phase!=FootPhase.PLANTED):
			drill_playing=true
			begin_charge(1 if live_net_drill() and key==KEY_SPACE else SLOTS.find(key))
			drill_charge_key=key
			return true
	if not inspecting_split():
		if overhead_drill() and receiver==0 and key in [KEY_SPACE,SLOTS[slot]]:
			charge_drill(key)
		return key in SLOTS or key in [KEY_F,KEY_BACKSPACE]
	var w=players[0].footwork
	if foot_phase!=FootPhase.WAIT and not w.split_only and ((w.rear_forehand and key in [KEY_SPACE,KEY_J]) or (w.net and key in SLOTS)):
		drill_choice=key
		charge_drill(key)
		return true
	if key==KEY_SPACE and foot_phase==FootPhase.PLANTED:
		reset()
		return true
	return key in SLOTS or key in [KEY_F,KEY_BACKSPACE]

# Use the same displacement and support clock in drills and rallies.
# The frame containing the split landing can include part of the first push.
func move_approach(a,mark:Vector3,rate:float,dt:float):
	var remaining:=Athlete.Footwork.flat(mark-a.position).length()
	var travel:float=a.footwork.travel_dt(dt,meet-ball.elapsed-delay,remaining,rate)
	a.move_to(mark,rate*travel/dt,dt)

func update_approach(a,dt:float,eta:float,rate:float):
	var w=a.footwork
	w.update(a,dt,intercept,destination,eta,rate)
	if a.side!=1 or w.age<w.split_time: return
	var arrived:=Athlete.Footwork.flat(destination-a.position).length()<.001
	var supported:bool=w.age>=w.land_at if w.defense else (not w.closing or w.elapsed_close>=w.duration)
	foot_phase=FootPhase.PLANTED if arrived and supported else FootPhase.TRAVEL

func tick_split(dt:float):
	if dt<=0. or foot_phase not in [FootPhase.SPLIT,FootPhase.TRAVEL]: return
	var a=players[0]
	var w=a.footwork
	if w.split_only:
		var step:=minf(dt,w.split_time-w.age)
		w.update(a,step,landing,a.position,1.,0.)
		a.pose(step)
		if w.age>=w.split_time: foot_phase=FootPhase.PLANTED
		return
	var elapsed:float=w.age+dt-w.drive_start
	var rate:=run_speed(0)
	move_approach(a,destination,rate,dt)
	a.step_balance(dt,false,intercept,landing,1.)
	# Set the racket while travelling, without triggering a swing or
	# locking the legs before the player has finished the last stride.
	var progress:=smoothstep(0.,w.lead_time,elapsed)
	var shot:=F.NET if w.net else (F.CLEAR if w.rear else F.DRIVE)
	var target:=intercept
	if not w.rear: target.y=.72 if w.net else 1.15
	a.prepare(target,a.hand,lerpf(.62,.44 if w.rear_forehand else .20,progress),shot,power,false)
	var eta:float=meet-ball.elapsed-delay
	update_approach(a,dt,maxf(0.,eta-dt) if live_net_drill() else maxf(.75,eta),rate)
	# A queued drill smash can prepare the final plant before the
	# shuttle is in reach. The actual jump still needs a valid sample.
	a.pose(dt,drill_choice==KEY_SPACE)
	players[1].pose(dt)

# One session preference for matches, drills and replays. Menu controls stay accessible.
func panels_hidden()->bool:
	return not panels_visible and not (menu and menu.visible)

func start_multi(mode:=0,side:=-1):
	if tour: return
	split_only=true
	multi=MultiBall.new()
	multi.mode=mode
	multi.fixed_side=side
	reset(true)
	if mode!=MultiBall.MENU: multi.queue_feed(self,true)
	else:
		for a in players: a.serving=false

func multi_input(key:int)->bool:
	if not multi: return false
	if key>=KEY_1 and key<=KEY_8:
		start_multi(key-KEY_1+1,multi.fixed_side)
		return true
	if key==KEY_R:
		start_multi(multi.mode,multi.fixed_side)
		return true
	if key==KEY_N and multi.fixed():
		start_multi(multi.mode,-multi.fixed_side)
		return true
	if key==KEY_G: return false
	if key==KEY_Z:
		arena.close_view.select(Arena.FOLLOW)
		split_camera=(split_camera+1)%3
		arena.update_view(self,0.)
		return true
	if phase!=READY: return false
	if key in STEER_KEYS or ARROW_AIM.has(key):
		if multi.mode!=MultiBall.MENU: steer_keys[key]=0.
		return true
	return key in SLOTS or key==KEY_F

func _input(event):
	if event is InputEventKey and event.pressed and not event.echo and event.alt_pressed and event.keycode in [KEY_ENTER,KEY_KP_ENTER]:
		var w=get_window()
		w.mode=Window.MODE_WINDOWED if w.mode==Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
		return
	if settings.handle(event): return
	if menu and menu.visible:
		menu.handle(event)
		return
	if multi and multi.mode==MultiBall.MENU and not pause and event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		var pick:int=hud.training_pick(event.position)
		if pick: start_multi(pick)
		return
	if not pause and arena.camera_input(self,event): return
	if not event is InputEventKey or event.echo: return
	var key=event.physical_keycode if event.physical_keycode in STEER_KEYS else event.keycode
	if not event.pressed:
		if key==start_key: start_key=0
		steer_keys.erase(key)
		if charging and key==(drill_charge_key if drill_charge_key!=0 else SLOTS[slot]):
			charging=false
			if phase==READY:
				if pause: clear_choice()
				else: wind_up(slot==2,power)
		return
	if key==KEY_U:
		panels_visible=not panels_visible
		settings.hovered=false
		settings.queue_redraw()
		hud.queue_redraw()
		return
	if key==KEY_B:
		show_rig=not show_rig
		hud.queue_redraw()
		return
	if replay.active:
		if key in [KEY_SPACE,KEY_ESCAPE]: replay.stop(self)
		elif key==KEY_R: replay.begin(self)
		return
	if phase==OVER and key==KEY_R and not event.shift_pressed:
		if not pause and winner==0: replay.begin(self)
		return
	if pause and key==KEY_H and menu:
		menu.open_home()
		return
	if key in [KEY_ESCAPE,KEY_P]:
		start_key=0
		steer_keys.clear()
		pause=not pause
		return
	if key in [KEY_EQUAL,KEY_PLUS,KEY_MINUS,KEY_0] and not event.alt_pressed:
		change_audio_lead(key)
		return
	if not pause and multi_input(key): return
	if key==KEY_R:
		if tour or multi: return
		pause=false
		scores=[0,0]
		best=0
		server=0
		reset()
	if pause: return
	if key==KEY_G and not tour:
		if event.shift_pressed:
			split_feed(0,DrillFeed.LIVE)
		elif split_only:
			split_only=false
			reset(true)
		else: start_multi()
		return
	if split_input(key,event.shift_pressed,event.ctrl_pressed): return
	if key in [KEY_1,KEY_2,KEY_3]:
		start_key=0
		choose_timing(key-KEY_1)
		return
	if key==KEY_F and phase==PLAY and slot>=0:
		start_key=0
		if receiver==0: request_step()
		elif not jump_queued: step_queued=true
		return
	if key in STEER_KEYS or ARROW_AIM.has(key):
		if phase==PLAY or (phase==READY and server==0):
			end_carried_return()
			if start_key in SLOTS and charging and foot_phase==FootPhase.WAIT and matches_landing(key):
				# Re-evaluate the hand at the moving contact, as for direction first.
				start_key=0
				locked_hand=0
				read_direction(key)
				lock_stance()
				selected=F.choose(slot,intercept,expected_velocity)
				return
			steer_keys[key]=0.0
			if aiming():
				start_key=0
				adjust_angle(key,0.0)
			elif phase==PLAY and receiver==0 and foot_phase==FootPhase.WAIT:
				read_direction(key)
				if on_route() or waiting_to_land: remember_start(key)
		return
	if serve_clock>=0: return
	# Act only on the modifier's own key-down edge, never on Shift+WASD
	# in the split-step drill or on an already held Shift when reselecting.
	if key==KEY_SHIFT and event.location!=KEY_LOCATION_RIGHT and (not split_only or multi!=null) and slot>=0:
		cancel_shot(true)
		return
	if key==KEY_Z and phase==READY:
		arena.close_view.select(Arena.FOLLOW)
		pose_view=(pose_view+1)%3
		arena.place_camera(self)
		return
	if key==KEY_TAB:
		var enabled:=not (guide or player_guide)
		settings.apply_options(enabled,enabled,assist)
	if key==KEY_M: settings.apply_options(guide,player_guide,not assist)
	if key==KEY_V: review_swing=not review_swing
	if key==KEY_T and not split_only: speed=1.0 if speed<1 else .82
	if key==KEY_BACKSPACE:
		if not split_only or multi: cancel_shot(false)
		return
	if phase==OVER and timer>.28 and key==KEY_SPACE:
		continue_point()
		return
	if phase==READY:
		if key==KEY_SPACE or (server==1 and key in [KEY_J,KEY_K]):
			if server==0: start_aim()
			charging=false
			slot=0 if server==0 else -1
			power=.5
			wind_up(false)
		elif key in [KEY_J,KEY_K]:
			begin_charge(SLOTS.find(key))
		return
	if phase==PLAY and key in SLOTS:
		if key!=KEY_SPACE:
			var can_start:=receiver==0 and not assist and slot<0 and foot_phase==FootPhase.WAIT and wrong_step==null and not waiting_to_land
			begin_charge(SLOTS.find(key))
			if can_start: remember_start(key)
			else: start_key=0
		# Only a new press after a stroke was selected requests a jump.
		elif slot>0:
			start_key=0
			if receiver==0: request_jump()
			elif not step_queued: jump_queued=true

func adjust_angle(key:int,held_delta:float):
	if ARROW_AIM.has(key):
		if steer_keys.has(ARROW_AIM[key]): return
		key=ARROW_AIM[key]
	# The key-down edge also catches taps shorter than one physics tick.
	var step:=TAP_STEP if held_delta==0 else held_delta*3.2
	if key==KEY_A or key==KEY_D:
		aim=clampf(aim+(-step if key==KEY_A else step),-1,1)
		if (steer_keys.has(KEY_A) or steer_keys.has(KEY_LEFT)) and (steer_keys.has(KEY_D) or steer_keys.has(KEY_RIGHT)): aim=0
	else:
		depth_aim=clampf(depth_aim+(-step if key==KEY_S else step),-1,1)
		if (steer_keys.has(KEY_W) or steer_keys.has(KEY_UP)) and (steer_keys.has(KEY_S) or steer_keys.has(KEY_DOWN)): depth_aim=0
	if held_delta==0: preview_wait=0

# Preview the intended support position. At impact only the current centre
# of weight counts, even if the last step has not reached its target.
func contact_offset(index:int,p:Vector3,preview:bool)->Vector2:
	var a=players[index]
	var eta:float=meet-ball.elapsed-delay if preview else 0.
	if eta<=0.:
		var gap:Vector3=(p-a.reach_center())*a.side
		return Vector2(gap.x,gap.z)
	if a.footwork.defense and a.footwork.active and not a.footwork.struck:
		return Vector2(p.x-destination.x,p.z-destination.z)*a.side
	if index==0 and step_chosen and step_distance>0.:
		return Vector2(p.x-a.step_to.x,p.z-a.step_to.z)
	# Express the future contact and landing in the current stance so the
	# same weight transfer is used for preview and reach planning.
	var travel:=Vector3.ZERO
	if a.jump_active:
		travel=a.jump_velocity*minf(eta,maxf(0.,a.jump_duration-a.launch_time))
	elif index==0 and jump_order and not a.footwork.china_jump:
		var rise:=sqrt(2.*jump_height/JUMP_G)
		if on_route():
			travel=Athlete.Footwork.flat(destination-a.position).limit_length(run_speed(0)*maxf(0.,eta-rise))
		travel+=a.takeoff_velocity(p,a.position+travel,rise)*rise
	elif index==1 or (on_route() and not step_chosen):
		travel=Athlete.Footwork.flat(destination-a.position).limit_length(run_speed(index)*eta)
	var local:Vector3=a.contact_offset(p,landing,eta,travel)
	return Vector2(local.x,local.z)

func shot_direction(index:int,p:Vector3,kind:int,steer:float,depth:float,preview:bool,speed:=0.,strength:=.5)->Vector3:
	var a=players[index]
	if multi:
		if index==1: return multi.feed_velocity(p).normalized()
		if multi.guided(kind): return multi.control_velocity(p,steer,strength,kind).normalized()
	var jump:bool=jump_order if index==0 else a.footwork.china_jump
	var offset:=contact_offset(index,p,preview) if kind<F.SERVE else Vector2.ZERO
	return F.direction(p,kind,a.side,steer,depth,jump and (preview or a.position.y>.12),offset,speed,one_step_return(index),strength)

func stroke_flight(index:int,origin:Vector3,kind:int,strength:float,steer:float,depth:float,preview:bool,hand:=0):
	if multi:
		if index==1: return F.new(origin,multi.feed_velocity(origin))
		if multi.guided(kind): return F.new(origin,multi.control_velocity(origin,steer,strength,kind),multi.control_cut(kind,strength))
	if hand==0: hand=locked_hand if index==0 and locked_hand!=0 else planned_hand
	var speed:=stroke_speed(index,kind,strength,hand,origin)
	var axis:=shot_direction(index,origin,kind,steer,depth,preview,speed,strength)
	return F.new(origin,axis*speed,strength if kind==F.SLICE else 0.)

func player_flight(origin:Vector3,kind:int,strength:float):
	return stroke_flight(0,origin,kind,strength,aim,depth_aim,true)

func update_aim_preview(dt:float):
	# A preselected shot has no contact point until the AI has returned.
	if not aiming() or (phase==PLAY and (receiver!=0 or meet<maxf(earliest_hit,ball.elapsed))):
		aim_path.clear()
		return
	preview_wait-=dt
	if preview_wait>0: return
	preview_wait=1.0/30
	var serving:=phase==READY
	var origin:Vector3=ball.p if serving else intercept
	var kind:=F.choose(slot,intercept,expected_velocity)
	var strength:=power
	if serving:
		kind=F.SHORT if (serve_short if serve_clock>=0 else slot==2) else F.SERVE
		if serve_clock>=0: strength=serve_strength
	aim_kind=kind
	var ghost=player_flight(origin,kind,strength)
	aim_velocity=ghost.v
	aim_path.clear()
	aim_path.append(origin)
	for i in 1200:
		ghost.step()
		if ghost.landed or ghost.hit_net: break
		if i%10==9: aim_path.append(ghost.p)
	aim_path.append(ghost.p)
	aim_result="可能下网" if ghost.hit_net or ghost.p.z>=0 else ("可能出界" if Court.singles_out(ghost.p) else "预计落点")

	if serving and tour and not ghost.hit_net and Court.service_out(ghost.p,1,scores[0]): aim_result="发球区外"

func wind_up(short_serve:bool,strength:=.5):
	pose_view=0
	preview_wait=0
	serve_clock=.235
	serve_strength=strength
	serve_short=short_serve
	if server==1:
		var state:int=random.state
		serve_short=random.randf()<.43
		random.state=state

func serve(short_serve:bool,force_ratio:=.5):
	var short_ball:=short_serve if server==0 else random.randf()<.43
	fire(server,F.SHORT if short_ball else F.SERVE,1,force_ratio)

func fire(index:int,kind:int,h:int,force_ratio:float,steer:=0.,depth:=0.):
	if index==1: drill_number=0
	var a=players[index]
	var origin:Vector3=ball.p
	var outgoing=stroke_flight(index,origin,kind,force_ratio,aim if index==0 else steer,depth_aim if index==0 else depth,false,h)
	# Charge the stroke after launch so a preview never pays for a swing.
	spend(index,Stamina.shot_cost(kind,force_ratio))
	var vector:Vector3=outgoing.v
	if multi: multi.after_stroke(self,index,kind)
	last_power=force_ratio if index==0 and (slot>0 or drill_charge_key!=0) else -1.0
	if recording: print("DEMO ",timer," ",index," ",F.NAMES[kind]," ",origin," ",vector.length()*3.6)
	last_jump=(jump_order if index==0 else a.footwork.china_jump) and a.position.y>.12
	if index==0: jump_order=false
	a.strike(origin,h,kind,force_ratio,vector)
	if not sound_sent: play_impact(kind,force_ratio,last_jump)
	sound_sent=false
	phase=PLAY
	ball=outgoing
	receiver=1-index
	rally+=1
	launch=vector.length()*3.6
	start=origin
	pitch=rad_to_deg(asin(vector.normalized().y))
	last=("正手" if h==1 else "反手")+F.NAMES[kind]
	if kind>=F.SERVE: last=F.NAMES[kind]
	if last_jump:
		last=("正手" if h==1 else "反手")+("跳杀" if kind in [F.SMASH,F.KILL] else "腾空"+F.NAMES[kind])
	arena.tail.clear()
	trail_time=0.
	# A selected angle and locked power survive the opponent's contact.
	# Release the shot lock at our contact. Keys still down can drive
	# manual recovery as soon as the support foot can push again.
	if index==0: clear_choice(false,not assist)
	preview_wait=0
	plan(kind)

func stance_for(a)->int:
	var dx:float=(landing.x-a.reach_center().x)*a.side
	if dx>=0.: return FOREHAND
	if dx < -ROUND_HEAD_LIMIT: return BACKHAND
	# Test the remaining incoming path, not its apex on the opponent's side.
	# A low left drive still needs the backhand. Once locked, never reclassify.
	var first:=maxf(reaction+.05,ball.elapsed+delay+(FORWARD_SWING if slot>=0 else F.DT))
	var dz:float=(landing.z-a.reach_center().z)*a.side
	var left_rear:=dz>0. and not Athlete.Footwork.is_lateral(dx,dz)
	if a.side<0 and not left_rear: return BACKHAND
	for sample in candidates:
		var p:Vector3=sample[0]
		if sample[2]<first or p.y<=1.80: continue
		# A left rear overhead needs time to pad, turn and get under the shuttle.
		# The last reachable high sample is the deadline, not the landing time.
		if left_rear:
			var travel:=Vector2(p.x-a.position.x,p.z-a.position.z).length()
			var run_time:=maxf(0.,travel-.62)/run_speed(receiver)
			var available:float=sample[2]-ball.elapsed-delay
			var setup:float=(Athlete.Footwork.split_duration(available,run_time) if a.side>0 else ai_split_delay())+.085
			if available<setup+run_time: continue
		# The player can still run until shot selection freezes manual travel.
		if a.side>0 and not assist and not on_route() and (slot>=0 or not left_rear) and not a.can_intercept(p,landing,sample[2]-ball.elapsed): continue
		return FOREHAND
	return BACKHAND

func wants_round_head(a,h:int)->bool:
	return h==FOREHAND and (landing.x-a.reach_center().x)*a.side<0.

# Only a new press can start a route. A held wrong key cannot block
# a correction or trigger a split when the player's centre moves.
func matches_landing(key:int)->bool:
	var delta:Vector3=landing-players[0].reach_center()
	return Athlete.Footwork.start_axes(delta).dot(MOVE_AXIS[ARROW_AIM.get(key,key)])>0.

func end_carried_return():
	if not carrying_return: return
	steer_keys.clear()
	carrying_return=false

func read_direction(key:int,hold:=false):
	if step_chosen: return
	var correct:=matches_landing(key)
	if waiting_to_land:
		if queued_wrong_key==0 or not correct: return
		queued_wrong_key=0
		waiting_to_land=false
	var a=players[0]
	# During a held return the player may have run past the old centre.
	# Read braking and direction at the new key press, not at opponent contact.
	if wrong_step==null and not assist and not inspecting_split() and a.footwork.struck and a.struck_kind<F.SERVE:
		var target:Vector3=landing if correct else a.reach_center()+MOVE_AXIS[ARROW_AIM.get(key,key)]
		a.footwork.plan_restart(a,target)
	if correct:
		if wrong_step!=null:
			if correction_key==0:
				correction_key=key
				correction_hold=hold
		elif inspecting_split():
			steer_keys.clear()
			start_drill(hold,key)
		else:
			start_approach()
		return
	if wrong_step!=null: return
	if needs_support(0):
		queued_wrong_key=key
		waiting_to_land=true
		return
	begin_misread(key,hold)

func begin_misread(key:int,hold:bool):
	var a=players[0]
	wrong_step=Athlete.Footwork.new()
	wrong_step.begin_wrong_step(a,MOVE_AXIS[ARROW_AIM.get(key,key)])
	wrong_hold=hold
	correction_key=0
	correction_hold=false
	a.footwork=wrong_step
	a.approaching=true
	a.time_to=1.
	a.prep=0.

# Use the same support clock on a live flight and on a paused drill feed.
# Do not plan a contact until we know where and when the player can turn.
func advance_misread(dt:float):
	var a=players[0]
	var w:=wrong_step
	if wrong_hold and correction_key==0:
		w.update(a,dt,landing,a.position,1.,0.)
		return
	var held:=correction_key==0 and not aiming() and movement_keys().dot(w.direction)>0.
	var room:float=a.position.distance_to(manual_mark(a.position,w.direction))
	var settled:=w.advance_wrong_step(a,dt,held,landing-a.reach_center(),run_speed(0),room)
	if locked_hand==0 and not inspecting_split():
		var hand:=stance_for(a)
		if hand!=planned_hand or wants_round_head(a,hand)!=round_head: plan_stance(hand)
	if not settled: return
	wrong_step=null
	a.approaching=false
	if correction_key!=0:
		if inspecting_split():
			var down:=steer_keys.has(correction_key)
			steer_keys.clear()
			start_drill(correction_hold,correction_key if down else 0)
		else:
			start_approach()
		# Inherit the planted ankles. Only a low adjustment is needed now.
		var next=a.footwork
		if next!=w and next.active:
			next.replant=true
			next.amount=1.
			next.shoes.assign(next.initial)
			next.angles.assign(next.start_angle)
			next.knee_yaw.assign(next.start_angle)
	if not inspecting_split() and slot>=0:
		if not on_route():
			manual_intercept()
			plan_timing()
		if jump_queued: request_jump()
		if step_queued: request_step()

func manual_mark(origin:Vector3,axis:Vector3)->Vector3:
	var mark:=origin+axis
	mark.x=clampf(mark.x,-3.23,3.23)
	mark.z=clampf(mark.z,.36,7.21)
	return mark

func movement_keys()->Vector3:
	var keys:=Vector3.ZERO
	for arrow in ARROW_AIM:
		if not (steer_keys.has(arrow) or steer_keys.has(ARROW_AIM[arrow])): continue
		keys+=MOVE_AXIS[ARROW_AIM[arrow]]
	return keys

func on_route()->bool:
	return foot_phase in [FootPhase.SPLIT,FootPhase.TRAVEL,FootPhase.PLANTED]

# Assistance supplies the start signal only. A manual tap or drill uses
# the same split, hand selection and stride plan from the current feet.
func start_approach(hold_split:=false):
	if receiver!=0 or foot_phase!=FootPhase.WAIT or step_chosen: return
	if wrong_step!=null:
		correction_key=-1
		return
	if needs_support(0):
		waiting_to_land=true
		return
	var a=players[0]
	foot_phase=FootPhase.SPLIT
	var landing_target:=inspecting_split() and not single_shot_drill() and not live_net_drill() and drill_number not in [3,4]
	if hold_split or (landing_target and a.covers(landing)):
		destination=a.position
		a.footwork=Athlete.Footwork.new()
		a.footwork.split_only=true
		a.footwork.planted=not hold_split
		a.footwork.begin_split(a,landing)
		return
	if landing_target:
		planned_hand=stance_for(a)
		a.hand=planned_hand
	elif not jump_order:
		plan_stance(stance_for(a) if locked_hand==0 else locked_hand)
	begin_route(0,landing_target)
	if not a.footwork.active: foot_phase=FootPhase.WAIT
	if locked_hand!=0: plan_timing()

func plan(incoming_kind:=-1):
	start_key=0
	wrong_step=null
	waiting_to_land=false
	drill_choice=0
	drill_playing=false
	foot_phase=FootPhase.WAIT if receiver==0 else FootPhase.RECOVER
	if inspecting_split():
		# Preselected shots and held recovery keys cannot start the split.
		clear_choice()
	queued_wrong_key=0
	carrying_return=false
	if receiver==0 and slot<0:
		carrying_return=not assist and players[0].footwork.struck and not steer_keys.is_empty()
		if not carrying_return: steer_keys.clear()
	step_used=false
	earliest_hit=0.0
	var ghost=F.new(ball.p,ball.v,ball.cut)
	reaction=.095 if receiver==0 else random.randf_range(.14,.27)
	if multi and receiver==1: reaction=.078
	if tour and receiver==1: reaction=lerpf(.33,.12,(profiles[1].level-58)/39.)+random.randf_range(-.026,.026)
	candidates.clear()
	defense_samples.clear()
	# Direct feeds have no stroke metadata. Match play also rules out
	# drops and high clears that start fast but give time to run.
	var speed:float=ball.v.length()
	var fast:bool=incoming_kind in [F.DRIVE,F.SMASH] or (speed>=100./3.6 and ball.v.y<speed*.18)
	fast=fast and (not split_only or multi!=null or (defense_drill and receiver==0))
	fast=fast and incoming_kind in [-1,F.DRIVE,F.SMASH,F.KILL]
	drive_samples.clear()
	ai_drive=false
	high_points.clear()
	var samples=[]
	var step:=0
	# Keep the same low-ball samples even if M changes during the flight.
	var low_contact:=receiver==0
	while not (ghost.landed or ghost.hit_net) and ghost.elapsed<5:
		ghost.step()
		step+=1
		if fast and ghost.p.z*players[receiver].side>=.32 and ghost.p.y>=.23 and ghost.p.y<=1.95 and (incoming_kind==F.DRIVE or ghost.v.y<0.):
			defense_samples.append([ghost.p,ghost.v,ghost.elapsed])
		# Keep the 240 Hz samples around tape height without changing
		# the established overhead and jump selection grids.
		if ghost.v.y<0. and ghost.p.z*players[receiver].side>=2.18 and ghost.p.y>=.27 and ghost.p.y<=2.62+height_delta(receiver):
			if step%4==0 or absf(ghost.p.y-F.drive_height(ghost.p))<.20:
				drive_samples.append([ghost.p,ghost.v,ghost.elapsed])
		if step%4:
			if low_contact and ghost.p.z>.32 and ghost.p.y>=.20 and ghost.p.y<.65:
				candidates.append([ghost.p,ghost.v,ghost.elapsed])
			continue
		samples.append(ghost.p)
		var p:Vector3=ghost.p
		if p.z*players[receiver].side<.32 or p.y<(.20 if low_contact else .27): continue
		if p.y>=2.68+height_delta(receiver) and p.y<=JUMP_REACH+height_delta(receiver) and ghost.v.y<0:
			high_points.append([p,ghost.v,ghost.elapsed])
		if p.y>(NORMAL_REACH if receiver==0 else 2.62)+height_delta(receiver): continue
		candidates.append([p,ghost.v,ghost.elapsed])
	landing=ghost.p
	if multi and receiver==0 and multi.fixed():
		# On a diagonal push the shuttle crosses the centre before it
		# enters its assigned lane. Keep the intended corner or side.
		var zone:=multi.target
		var lane:=[]
		for sample in candidates:
			var p:Vector3=sample[0]
			if absf(zone.x-p.x)>.91: continue
			if multi.kind==F.BLOCK and (p.z<2.60 or p.y>1.55): continue
			if multi.kind==F.NET and p.z<.52: continue
			lane.append(sample)
		if not lane.is_empty(): candidates=lane
	apex=ghost.peak
	prediction.clear()
	for i in 31:
		if samples.size()>1: prediction.append(samples[floori((i+1)*samples.size()/32.0)])
	# Wait for the incoming flight before committing a pre-held shot.
	if inspecting_split():
		destination=players[0].position
		meet=ghost.elapsed
		return
	var receiving=players[receiver]
	if receiving.footwork.struck and receiving.struck_kind<F.SERVE:
		receiving.footwork.plan_restart(receiving,landing)
	if receiver==1 or not assist or needs_support(0):
		plan_stance(stance_for(players[receiver]))
	if receiver==0:
		approach_options.clear()
		route_name=""
		if assist or (carrying_return and movement_keys().z<0. and receiving.footwork.follows_block(receiving,landing)):
			start_approach()
		if slot>=0: lock_stance()
		if jump_queued: request_jump()
		if step_queued: request_step()
	selected=F.choose(maxi(0,slot),intercept,expected_velocity)
	if receiver==1:
		waiting_to_land=needs_support(1)
		if not waiting_to_land: begin_route(1)
	# Move slightly toward the straight reply, and cover the net after a short ball.
	return_mark=BASE_MARK*players[1-receiver].side
	if multi and receiver==0:
		return_mark=multi.coach_base()
	elif tactical_return:
		var depth:=clampf((absf(intercept.z)-3.5)*.145,-.33,.29)
		var rush:=smoothstep(12.,30.,expected_velocity.length())
		return_mark.x=clampf(lerpf(landing.x,intercept.x,.72)*.22,-.52,.52)
		return_mark.z+=players[1-receiver].side*(depth-.14*rush)

func stance_mark(p:Vector3,hand:int,team:int)->Vector3:
	var side:=hand*team
	var body_x:=p.x-STANCE_GAP*side
	body_x=minf(body_x,landing.x) if side>0 else maxf(body_x,landing.x)
	if team==1 and round_head and p.y>1.80:
		# Stay just to the right of the shuttle instead of running under it.
		body_x=p.x+clampf(players[0].position.x-landing.x,.0,.43)
	var space:=lerpf(.92,.51,smoothstep(1.33,2.12,p.y))
	return Vector3(clampf(body_x,-2.76,2.76),0,team*clampf(absf(p.z)+space,.62,6.93))

# F chooses a single grounded step for this return. Plan against the
# incoming samples, since the shuttle is still moving before it lands.
func request_step():
	if waiting_to_land or wrong_step!=null:
		if not jump_queued: step_queued=true
		return
	var already_chosen:=step_chosen
	plan_step()
	if step_chosen and not already_chosen: plan_timing()

func plan_step():
	step_queued=false
	if step_chosen or step_used or receiver!=0 or locked_hand==0: return
	var a=players[0]
	if jump_order and a.footwork.china_jump and a.footwork.age<=a.footwork.lift_at-a.footwork.push_time:
		# An explicit ground step can replace the jump before push-off.
		jump_order=false
		cancel_china_plant()
		plan_stance(locked_hand)
	if a.recovering_backhand():
		step_hint="反手落地转身中"
		return
	if jump_order or a.position.y>.001 or jump_time<.45:
		step_hint="腾空中无法跨步"
		return
	if meet-ball.elapsed<a.SWING_LEAD:
		step_hint="已挥拍 · 来不及跨步"
		return
	step_chosen=true
	preview_wait=0.
	var center:Vector3=a.reach_center()
	var delta:=Vector3(landing.x-center.x,0,landing.z-center.z)
	var distance:=delta.length()
	var excess:float=distance-a.reach_radius
	if excess<=.0001:
		step_hint="臂展内 · 原地击球"
		manual_intercept()
		return
	var limit:float=a.step_limit()
	if excess>limit+.0001:
		step_hint="超出一步范围"
		manual_intercept()
		return
	# Intersect each sample's horizontal reach circle with the line
	# toward the landing. Keep only lengths that leave a full swing.
	var direction:=delta/distance
	var step_speed:=Stamina.speed_factor(stamina_ratio(0))
	var preferred:=excess+minf(.58,.38+.33*excess)
	var best:=INF
	var pick:=[]
	var length:=0.
	var too_late:=false
	for sample in candidates:
		var when:float=sample[2]
		if when<ball.elapsed or when<reaction+.05: continue
		var p:Vector3=sample[0]
		if round_head and p.y<=1.8: continue
		var ray:=Vector3(p.x-center.x,0,p.z-center.z)
		var along:=ray.dot(direction)
		var chord_sq:float=a.reach_radius*a.reach_radius-(ray-direction*along).length_squared()
		if chord_sq<0.: continue
		var half_chord:=sqrt(chord_sq)
		var shortest:=maxf(excess,along-half_chord)
		var farthest:=minf(limit,along+half_chord)
		if shortest>farthest+.00001: continue
		var budget:float=a.step_budget(when-ball.elapsed,step_speed)
		if budget<shortest or when<earliest_hit:
			too_late=true
			continue
		var stride:=clampf(preferred,shortest,minf(budget,farthest))
		var end:=center+direction*stride
		if absf(end.x)>3.23 or end.z<.36 or end.z>7.21: continue
		var d:=p-end
		var gap:=Vector2(d.x,d.z).length()
		var height:=lerpf(2.29,1.28,smoothstep(.70,1.40,gap))
		if slot==3: height=F.drive_height(p)
		if absf(p.z)<2.18 and slot in [2,5]: height=1.25
		var cost:=absf(p.y-height)+.14*absf(d.z+.4)+.1*when+.45*absf(preferred-stride)
		if cost<best:
			best=cost
			pick=sample
			length=stride
	if pick.is_empty():
		step_hint="来不及落脚" if too_late else "超出一步范围"
		manual_intercept()
		return
	var goal:=center+direction*length
	intercept=pick[0]
	expected_velocity=pick[1]
	meet=pick[2]
	destination=goal
	selected=F.choose(slot,intercept,expected_velocity)
	step_distance=length
	step_used=true
	a.start_step(goal,step_speed)
	step_hint="跨步 %.2f 米"%length

# Select a real earlier point on the incoming shuttle's descending path.
# The launch must leave enough time to reach the apex and the correct side.
# All times are simulation seconds. Only the HUD converts to wall time.
func jump_window()->Dictionary:
	var window:={"sample":[],"remaining":0.,"reason":"来球偏低","china":false}
	var a=players[0]
	if high_points.is_empty(): return window
	if slot<=0 or jump_order or jump_time<.45 or locked_hand==0 or step_used or landing_jump(a) or a.recovering_backhand():
		window.reason="本拍已跨步" if step_used else "等待准备"
		return window
	window.reason="起跳过晚"
	var w=a.footwork
	var delta:Vector3=landing-a.reach_center()
	if locked_hand==FOREHAND and not step_chosen and delta.x>0. and delta.z>.30 and not Athlete.Footwork.is_lateral(delta.x,delta.z):
		var china:=rear_sample(a,true)
		if not china.is_empty():
			return {"sample":china,"remaining":china[4],"reason":"","china":true}
	var fixed:bool=on_route() and w.rear_forehand
	var manual:=not on_route() and not assist
	for sample in high_points:
		var p:Vector3=sample[0]
		var eta:float=sample[2]-ball.elapsed-delay
		var rise:=sqrt(2.0*(p.y-jump_base(0))/JUMP_G)
		var remaining:=eta-rise-.145
		if remaining<0. or sample[2]>=meet or sample[2]<earliest_hit: continue
		var mark:Vector3=destination if fixed else stance_mark(p,locked_hand,1)
		if manual or step_chosen:
			if not a.can_intercept(p,landing,eta):
				window.reason="站位偏离"
				continue
		else:
			var gap:=Athlete.Footwork.flat(mark-p)
			if absf(gap.x)>.63 or gap.length()>a.reach_radius:
				window.reason="站位偏离"
				continue
			var wait:float=maxf(0.,w.drive_start-w.age) if on_route() else maxf(0.,reaction-ball.elapsed)
			var plant:float=wait+Athlete.Footwork.flat(mark-a.position).length()/run_speed(0)
			if fixed: plant=maxf(plant,w.drive_start+w.lead_time-w.age)
			if plant>remaining:
				window.reason="来不及站稳"
				continue
		if locked_hand==BACKHAND and Athlete.Stroke.family(p,F.choose(slot,p,sample[1]))==Athlete.Stroke.OVERHEAD:
			# The turn can overlap the approach, but not the flight.
			var turn:float=Athlete.BACKHAND_TURN*(1.-a.pivot)+Athlete.BACKHAND_PLANT
			remaining=minf(remaining,eta-rise-turn)
			if remaining<0.:
				window.reason="来不及转身"
				continue
		if window.sample.is_empty(): window.sample=sample
		window.remaining=maxf(window.remaining,remaining)
	if not window.sample.is_empty(): window.reason=""
	return window

func jump_sample()->Array:
	return jump_window().sample

func request_jump():
	if slot<=0: return
	if waiting_to_land or wrong_step!=null:
		if not step_queued: jump_queued=true
		return
	jump_queued=false
	if jump_order: return
	if step_used:
		jump_hint="本拍已跨步"
		return
	var window:=jump_window()
	var sample:Array=window.sample
	if sample.is_empty():
		jump_hint=window.reason
		return
	jump_order=true
	timing_points.clear()
	timing_default=[]
	timing_choice=-1
	intercept=sample[0]
	expected_velocity=sample[1]
	meet=sample[2]
	jump_height=intercept.y-jump_base(0)
	var a=players[0]
	if window.china:
		destination=sample[3]
		var eta:float=meet-ball.elapsed-delay
		if not on_route() or not a.footwork.active or a.footwork.struck:
			a.plan_footwork(landing,intercept,destination,reaction,eta,run_speed(0),expected_velocity.length())
			foot_phase=FootPhase.SPLIT
		a.footwork.plan_china(eta,sqrt(2.*jump_height/JUMP_G),Athlete.Footwork.flat(a.to_local(destination)),a.approach_velocity)
		route_name="中国跳"
		approach_options.clear()
		jump_time=2. # advance_china owns both axes through touchdown.
	else:
		if not (on_route() and a.footwork.rear_forehand):
			destination=stance_mark(intercept,locked_hand,1)
		jump_time=ball.elapsed+delay-meet
	selected=F.choose(slot,intercept,expected_velocity)
	preview_wait=0.0

# Include the unconsumed fraction of the 240 Hz flight tick. At quarter
# speed several animation updates can otherwise share the same flight time.
func update_jump(dt:float):
	if jump_time>=.6: return
	var a=players[0]
	jump_time=ball.elapsed+delay+dt-meet if jump_order else jump_time+dt
	var span:float=a.jump_pose(jump_height,jump_time)
	var forward:=false
	if phase==PLAY and a.footwork.follow_speed>0.:
		if receiver==0:
			forward=waiting_to_land and queued_wrong_key==0 and a.footwork.follows_block(a,landing)
		else:
			forward=return_mark.z<a.position.z-.15 if assist else not aiming() and movement_keys().z<0.
	a.advance_jump(intercept,span,dt,forward)
	if jump_time>span and jump_order:
		jump_order=false
	if jump_time>span+.145 and not a.jump_active:
		a.knee_bend=0
		a.launch_time=-1.
		a.jump_velocity=Vector3.ZERO
		a.jump_brake=0.
		jump_time=2

# Choose the closest base of support for the actual point of contact.
# Keep a little room for braking. High balls need more room overhead and
# cannot be taken a full arm's length behind the shoulder.
func reach_mark(a,p:Vector3,hand:=0)->Vector3:
	var delta:=Athlete.Footwork.flat(p-a.position)
	var high:=smoothstep(1.68,2.32,p.y)
	var radius:float=a.reach_radius
	# Leave the racket shoulder room to reach a high backhand even if
	# a flat drive is chosen late, after the footwork has been locked.
	var overhead_gap:=.75 if (a.hand if hand==0 else hand)==BACKHAND else .94
	var budget:=lerpf(radius,minf(radius,overhead_gap),high)
	var behind:=lerpf(radius,.12,high)
	if delta.length()<=budget and delta.z*a.side<=behind:
		return Athlete.Footwork.flat(a.position)
	var reach:=maxf(.1,budget-.06)
	var offset:=delta.limit_length(reach)
	if offset.z*a.side>behind:
		offset.z=behind*a.side
		var width:=sqrt(maxf(0.,reach*reach-behind*behind))
		offset.x=clampf(delta.x,-width,width)
	var mark:=Athlete.Footwork.flat(p)-offset
	mark.x=clampf(mark.x,-2.76,2.76)
	mark.z=a.side*clampf(mark.z*a.side,.62,6.93)
	return mark

func plan_stance(hand:int):
	var a=players[receiver]
	planned_hand=hand
	if locked_hand==0 or receiver==1: round_head=wants_round_head(a,hand)
	a.hand=hand
	var best_cost:=INF
	intercept=Vector3(0,1,a.side*3)
	expected_velocity=Vector3.ZERO
	destination=a.position
	meet=10
	var guided:=receiver==1 or on_route()
	var credit:float=a.footwork.landing_credit(a,landing)
	for candidate in candidates:
		var p:Vector3=candidate[0]
		var when:float=candidate[2]
		if when<maxf(earliest_hit,ball.elapsed-F.DT): continue
		if round_head and p.y<=1.80: continue
		# The landing point chooses the hand. A diagonal return can be
		# intercepted well before landing, so align the racket at contact.
		var mark:=reach_mark(a,p) if guided else stance_mark(p,hand,a.side)
		var run_time:=approach_time(a,a.position.distance_to(mark),run_speed(receiver))
		var depart:=maxf(reaction,ball.elapsed)
		if receiver==0 and foot_phase==FootPhase.SPLIT:
			depart=ball.elapsed+delay+Athlete.Footwork.split_duration(when-ball.elapsed-delay,run_time,credit)
		# Reserve the acceleration interval only for a real run. Prefer
		# earlier, higher contacts unless a small wait saves a stride.
		var margin:=minf(.04,run_time*.35) if guided else 0.
		var cost:=maxf(0,run_time+depart+margin-when)*7.5+absf(p.y-2.39)*.24+when*.34
		if guided:
			cost+=run_time*.36
			if run_time<.001: cost-=.06
		if cost<best_cost:
			best_cost=cost
			intercept=p
			expected_velocity=candidate[1]
			destination=mark
			meet=when
	if receiver==0 and not guided: manual_intercept()

# At the actual hitting instant use the current weight transfer, never
# a forecast of the feet or a hand-dependent horizontal cutoff.
func in_reach(index:int,p:Vector3,rise:float)->bool:
	var a=players[index]
	if p.z*a.side<.22 or p.y<.19 or p.y-rise>(NORMAL_REACH if index==0 else 2.67)+height_delta(index): return false
	return a.covers(p)

func manual_intercept():
	if ((assist or on_route()) and not step_chosen) or receiver!=0 or jump_order or step_used: return
	var a=players[0]
	var best_cost:=INF
	var first:=maxf(maxf(ball.elapsed+F.DT,earliest_hit),reaction+.05)
	for sample in candidates:
		var when:float=sample[2]
		var p:Vector3=sample[0]
		if round_head and p.y<=1.80: continue
		if when<first: continue
		var offset:Vector3=a.contact_offset(p,landing,when-ball.elapsed)
		if not a.inside_radius(offset): continue
		# A wide return is easier lower down. Height ranks real points on
		# the flight, never cuts a sector out of the horizontal circle.
		var gap:=Vector2(p.x-a.position.x,p.z-a.position.z).length()
		var target:=F.drive_height(p) if slot==3 else lerpf(2.35,1.36,smoothstep(.94,1.66,gap))
		if absf(p.z)<2.18 and slot in [2,5]: target=1.30
		var cost:=absf(p.y-target)+.18*absf(offset.z+.40)+.08*absf(offset.x)+.12*when
		if cost<best_cost:
			best_cost=cost
			intercept=p
			expected_velocity=sample[1]
			meet=when

func lock_stance():
	if locked_hand!=0 or waiting_to_land: return
	locked_hand=planned_hand if on_route() else stance_for(players[0])
	var old_round:=round_head
	if not on_route(): round_head=wants_round_head(players[0],locked_hand)
	# Late key-down still requires an actual forward swing.
	earliest_hit=ball.elapsed+delay+FORWARD_SWING
	if earliest_hit>meet:
		for sample in candidates:
			if sample[2]>=earliest_hit:
				intercept=sample[0]
				expected_velocity=sample[1]
				meet=sample[2]
				break
	if locked_hand!=planned_hand or old_round!=round_head: plan_stance(locked_hand)
	players[0].hand=locked_hand
	manual_intercept()
	plan_timing()

func set_contact(sample:Array):
	intercept=sample[0]
	expected_velocity=sample[1]
	meet=sample[2]
	selected=F.choose(slot,intercept,expected_velocity)
	preview_wait=0.

# The racket can enter the reach circle before the supporting foot lands.
# Keep the last step and braking interval in the approach clock.
# Optimistic bound for candidate selection. The actual alternating
# footprints can tighten this further once the destination is chosen.
func approach_time(a,gap:float,speed:float)->float:
	if gap>Athlete.Footwork.CROSS_RANGE*a.height_m/1.80:
		speed=minf(speed,a.crossover_limit()*a.max_step_hz)
	return gap/maxf(.001,speed)

func time_to_plant(index:=0)->float:
	var a=players[index]
	if index==0:
		if step_chosen: return maxf(0.,a.step_duration-a.step_time) if step_distance>0. else 0.
		if not on_route(): return 0.
	var w=a.footwork
	var wait:=maxf(0.,w.drive_start-w.age)
	var run:=Athlete.Footwork.flat(destination-a.position).length()/minf(run_speed(index),w.travel_limit)
	return maxf(wait+run,w.drive_start+w.lead_time-w.age)

func timing_reachable(sample:Array,index:=0)->bool:
	var a=players[index]
	var p:Vector3=sample[0]
	var eta:float=sample[2]-ball.elapsed-delay
	if eta<FORWARD_SWING or sample[2]<maxf(earliest_hit,reaction+.05): return false
	if round_head and p.y<=1.80: return false
	var plant:=time_to_plant(index)
	if eta<plant-.000001: return false
	if index==0 and step_chosen and step_distance>0.:
		return eta>=plant+a.SWING_LEAD and a.inside_radius(p-a.step_to)
	var travel:=Vector3.ZERO
	if index==1 or (on_route() and not step_chosen):
		travel=Athlete.Footwork.flat(destination-a.position)
	return a.inside_radius(a.contact_offset(p,landing,eta,travel))

func drive_contact(index:int)->Array:
	var best:=[]
	var error:=INF
	for sample in drive_samples:
		var p:Vector3=sample[0]
		var gap:=absf(p.y-F.drive_height(p))
		if gap>=error or not timing_reachable(sample,index): continue
		error=gap
		best=sample
	return best

# Descending samples are ordered highest first. Keep each point's real
# position, velocity and flight clock together, even on a diagonal drive.
func plan_timing():
	timing_points.clear()
	timing_choice=-1
	timing_default=[]
	if slot<0 or jump_order or waiting_to_land or (split_only and not multi) or sound_sent: return
	if on_route() and players[0].footwork.defense: return
	timing_default=[intercept,expected_velocity,meet]
	# Keep the three manual height choices independent of the default
	# drive point, which can be well below all three overhead samples.
	var drive_planned:=false
	if F.choose(slot,intercept,expected_velocity)==F.DRIVE:
		var drive:=drive_contact(0)
		if not drive.is_empty() and F.choose(slot,drive[0],drive[1])==F.DRIVE:
			set_contact(drive)
			drive_planned=true
	if slot==0: return
	for sample in candidates:
		if sample[1].y>=0. or not timing_reachable(sample): continue
		if timing_points.is_empty():
			var eta:float=sample[2]-ball.elapsed-delay
			var prep:=Athlete.Footwork.preparation(sample[0].y,sample[1].length())
			if eta<maxf(Athlete.SWING_LEAD,time_to_plant()+prep):
				# No time to wait for a preferred height. Take the highest
				# available point without shortening the forward swing.
				if drive_planned: return
				set_contact(sample)
				timing_choice=0
				timing_points.append(sample)
				return
		elif sample[0].y>timing_points[0][0].y-TIMING_DROP*timing_points.size():
			continue
		timing_points.append(sample)
		if timing_points.size()==3: break

func timing_open()->bool:
	return phase==PLAY and receiver==0 and slot>0 and timing_points.size()>1 \
		and not jump_order and not waiting_to_land and not sound_sent \
		and minf(meet,timing_points[0][2])-ball.elapsed-delay>=Athlete.SWING_LEAD

func choose_timing(index:int):
	if not timing_open() or index<0 or index>=timing_points.size(): return
	var sample:Array=timing_points[index]
	if not timing_reachable(sample): return
	timing_choice=index
	set_contact(sample)

func limit_stance(mark:Vector3,current_x:float)->Vector3:
	# Stop at the prepared position. If already inside the racket gap,
	# allow retreat without snapping the player sideways.
	if locked_hand==FOREHAND:
		mark.x=minf(mark.x,maxf(current_x,destination.x))
	elif locked_hand==BACKHAND:
		mark.x=maxf(mark.x,minf(current_x,destination.x))
	return mark

# A lateral jump has its own clock per athlete. Keep travelling after
# impact, including a winner that reaches the floor before the player.
func landing_jump(a)->bool:
	return a.jump_active or (a.footwork.china_jump and a.footwork.active and a.footwork.struck) or (a.landing_span>0. and a.strike_age<a.landing_span and a.position.y>.001)

func advance_china(a,dt:float):
	var w=a.footwork
	var time:float=w.age+dt
	var rise:float=(w.land_at-w.lift_at)*.5
	a.jump_pose(.5*JUMP_G*rise*rise,time-w.lift_at-rise)
	a.move_to(w.origin+w.route*(a.side*w.china_distance(time)),w.air_speed+w.china_speed+.05,dt)
	w.update(a,dt,intercept,a.position,0.,0.)
	if a.side==1 and not w.struck and w.age>=w.split_time and foot_phase!=FootPhase.FREE: foot_phase=FootPhase.TRAVEL

func movement(dt:float):
	# Reading the shot overlaps landing and regaining balance. Preserve
	# the old support feet until the receiver can start a fresh split.
	if waiting_to_land and not needs_support(receiver):
		waiting_to_land=false
		if receiver==0 and queued_wrong_key!=0:
			begin_misread(queued_wrong_key,false)
			queued_wrong_key=0
		elif receiver==0:
			start_approach()
			if slot>=0: lock_stance()
			if jump_queued: request_jump()
			if step_queued: request_step()
		else:
			reaction=maxf(reaction,ball.elapsed+delay+.075)
			plan_stance(stance_for(players[1]))
			begin_route(1)
	if automation and receiver==0 and not inspecting_split() and slot<0:
		start_aim()
		slot=0
	var manual:=Vector3.ZERO if aiming() else movement_keys()
	if receiver==0:
		if slot>=0:
			lock_stance()
		selected=F.choose(maxi(0,slot),intercept,expected_velocity)
	for i in 2:
		var a=players[i]
		var mark:Vector3=a.position
		var rate:=run_speed(i)
		# update_jump owns the root through touchdown and braking. Keep
		# preparing the stroke, but never run toward a new mark in flight.
		if a.jump_active and (i!=receiver or waiting_to_land):
			a.step_balance(dt,false,intercept,landing,0.)
			continue
		if multi and i==1 and receiver==1 and (multi.single() or not multi.valid or meet>=9.):
			a.move_to(a.position,0.,dt)
			a.step_balance(dt,false,intercept,landing,0.)
			continue
		if i==0 and wrong_step!=null:
			advance_misread(dt)
			continue
		# Finish the previous landing and transfer before replacing its
		# feet. Neither held keys nor an aimed stroke may move the root.
		if i==receiver and waiting_to_land:
			if a.footwork.china_jump and a.footwork.active:
				advance_china(a,dt)
			elif a.footwork.coast_time>0.:
				a.footwork.brake_return(a,dt)
				if i==0 and not assist: a.position=manual_mark(a.position,Vector3.ZERO)
			else:
				a.release_step(dt)
				a.move_to(a.position,0.,dt)
			a.step_balance(dt,false,intercept,landing,0.)
			continue
		var stepping:=i==0 and i==receiver and step_chosen and step_distance>0.
		var guided:=i==receiver and (i==1 or (on_route() and not step_chosen))
		if guided:
			if i==0 or ball.elapsed>reaction: mark=destination
		elif i!=receiver and (i==1 or (assist and foot_phase!=FootPhase.FREE)):
			mark=return_mark
			rate=return_speed(i)
			rate*=minf(1.,sqrt(Athlete.Footwork.flat(mark-a.position).length()/.54))
		elif i==0 and not step_chosen and manual!=Vector3.ZERO:
			mark=manual_mark(mark,manual)
		# An early reply changes possession, not the return acceleration.
		if i!=receiver or (i==0 and not guided and a.footwork.struck):
			rate*=a.footwork.return_gain(a.strike_age)
			if a.footwork.follow_speed>0. and a.strike_age>=a.footwork.landing_ready and a.strike_age<a.footwork.landing_ready+.083:
				var toward:Vector3=Athlete.Footwork.flat(mark-a.position).normalized()
				rate=maxf(rate,-toward.z*a.side*a.footwork.follow_speed)
		if i==0 and receiver==0: mark=limit_stance(mark,a.position.x)
		if i==1 and multi and multi.fixed(): mark=multi.station()
		# Do not start running back to base while still descending.
		if i==0 and a.position.y>0 and not jump_order: mark=a.position
		var moved:bool=not mark.is_equal_approx(a.position)
		var defending:bool=guided and a.footwork.defense and not a.footwork.struck
		if a.jump_active:
			moved=false
		elif defending:
			a.footwork.advance_defense(a,dt)
		elif a.footwork.china_jump and a.footwork.active:
			advance_china(a,dt)
			if landing_jump(a):
				a.step_balance(dt,false,intercept,landing,0.)
				continue
		elif stepping:
			# Waiting for a lower contact must not freeze a foot in midair.
			if a.step_time>0. or meet-ball.elapsed<=a.step_duration+a.SWING_LEAD+.01:
				a.advance_step(dt)
				if a.step_time>=a.step_duration: step_hint="右脚已落地"
		else:
			a.release_step(dt)
			if guided:
				move_approach(a,mark,rate,dt)
			else:
				a.move_to(mark,rate,dt)
		if i==0 and receiver==0 and locked_hand==0 and not guided and not inspecting_split():
			var side:=stance_for(a)
			if side!=planned_hand or wants_round_head(a,side)!=round_head: plan_stance(side)
		if i==receiver:
			if i==0 and not guided and slot<0:
				a.step_balance(dt,false,intercept,landing,0.)
				continue
			if i==0 and not guided and not assist and moved:
				manual_intercept()
				selected=F.choose(maxi(0,slot),intercept,expected_velocity)
			var until:float=maxf(meet,earliest_hit)-ball.elapsed-delay-dt
			if not stepping and not defending: a.step_balance(dt,i==1 or locked_hand!=0,intercept,landing,until)
			if i==0:
				var speed:=stroke_speed(0,selected,power,planned_hand,intercept)
				var outgoing:=shot_direction(0,intercept,selected,aim,depth_aim,true,speed,power)
				a.prepare(intercept,planned_hand,until,selected,power,locked_hand!=0,outgoing)
			else:
				# Prepare the same face and stroke that the AI will use on contact.
				var state:int=random.state
				var choice:=ai_stroke(intercept,expected_velocity)
				random.state=state
				var speed:=stroke_speed(1,choice[0],choice[1],planned_hand,intercept)
				var outgoing:=shot_direction(1,intercept,choice[0],choice[2],choice[3],true,speed,choice[1])
				a.prepare(intercept,planned_hand,until,choice[0],choice[1],true,outgoing)
			if guided and not a.footwork.china_jump and not a.jump_active: update_approach(a,dt,until,rate)
		else:
			a.step_balance(dt,false,intercept,landing,0.)

func ai_slot(p:Vector3,roll:float)->int:
	if absf(p.z)<2.18:
		return 4 if p.y>1.97 else (1 if roll<.54 else (5 if roll<.73 else 2))
	if p.y>1.98:
		return 1 if roll<.44 or rally<2 else (2 if roll<.71 else (3 if roll<.83 else 4))
	return 3 if p.y>1.46 and roll<.63 else 1

func return_ball():
	var a=players[receiver]
	var p:Vector3=ball.p
	# Even a reachable smash can pass a player who has not reacted yet.
	if waiting_to_land or a.recovering_backhand() or wrong_step!=null or ball.elapsed<reaction+.05: return
	if tour and rally==1 and receiver==1 and Court.service_out(landing,1,scores[0]): return
	var h:=locked_hand if receiver==0 else planned_hand
	if not in_reach(receiver,p,a.position.y): return
	if receiver==0:
		fire(0,F.choose(slot,p,ball.v),h,power)
		return
	var choice:=ai_stroke(p,ball.v)
	fire(1,choice[0],h,choice[1],choice[2],choice[3])

func ai_stroke(p:Vector3,v:Vector3)->Array:
	if multi: return [multi.kind,.6,0.,0.]
	var roll:=random.randf()
	var kind:=F.DRIVE if ai_drive else F.choose(ai_slot(p,roll),p,v)
	# The opponent chooses the same three controls as the player.
	var direction:float=-signf(p.x) if absf(p.x)>.9 else (-1. if random.randf()<.5 else 1.)
	var steer:=direction*random.randf_range(.32,.77)
	var depth:=random.randf_range(-.17,.17)
	var strength:=random.randf_range(.41,.60)
	match kind:
		F.CLEAR: strength=clampf(.5+.09*(absf(p.z)-4.5),.22,.66)
		F.DRIVE: depth=0.
		F.DROP: strength=clampf(.48+.10*(absf(p.z)-4.),.38,.95)
		F.CROSS: steer=0.
		F.SMASH: strength=.6
	if tour:
		var skill:float=(profiles[1].level-58)/39.
		steer*=.78+.34*skill
		if kind==F.SMASH: strength=.38+.5*skill
		if kind==F.CLEAR: strength=clampf(strength+(84.-profiles[1].power)*.0035+random.randf_range(-.12,.12)*(1.-skill),.2,.84)
	return [kind,strength,steer,depth]

func finish(fault:bool,reason:String):
	if multi:
		if receiver==1 and fault:
			multi.valid=false
			multi.feedback=reason
		multi.restart(self,reason if receiver==1 and fault else ("未接到" if receiver==0 else "回球成功"))
		return
	wrong_step=null
	winner=receiver if fault else 1-receiver
	if tour:
		tour.point(winner)
		if tour.d.pause_kind=="": tour.d.pending_rest=true
		scores=tour.d.score.duplicate()
		rest_clock=60. if tour.d.pause_kind=="interval" else 120.
		save_event()
	else: scores[winner]+=1
	best=maxi(best,rally)
	server=winner
	phase=OVER
	clear_choice()
	result=reason
	timer=0
	for a in players:
		a.prep=0
		a.approaching=false

func playback_rate()->float:
	return .25 if review_swing else speed

func seconds_to_contact()->float:
	return maxf(0.,maxf(earliest_hit,meet)-ball.elapsed-delay)/playback_rate()

func tick(dt:float,wall_dt:float=-1):
	if multi and phase==READY:
		multi.prepare_feed(self,dt)
		return
	if drill_done(): return
	# Count real key time even during slow motion and queued drill footwork.
	var held:=wall_dt if wall_dt>=0 else dt/playback_rate()
	if start_key!=0:
		start_left-=held
		if start_left<=0.: start_key=0
	if charging:
		power=minf(1.0,power+held/CHARGE_SECONDS)
		if power>.99999: power=1.0
	if inspecting_split():
		# Leave the received ball visible until the player presses a key.
		if foot_phase!=FootPhase.WAIT:
			tick_split(dt)
			# Keep the real shuttle in flight until it enters the reach circle.
			var w=players[0].footwork
			var can_play:bool=not w.split_only and (w.rear_forehand or w.net)
			if foot_phase==FootPhase.PLANTED and can_play and drill_choice!=0:
				play_drill_shot()
				if drill_playing: return
			var stopped:bool=ball.landed or ball.hit_net or (foot_phase==FootPhase.PLANTED and (can_play or in_reach(0,ball.p,0.)))
			if (not w.split_only or w.planted) and not stopped:
				delay+=dt
				while delay>=F.DT and not ball.landed and not ball.hit_net:
					delay-=F.DT
					ball.step()
				update_trail(dt)
			return
		if defense_drill or ball.elapsed>=.18:
			if wrong_step!=null:
				advance_misread(dt)
				players[0].pose(dt)
			return
	var capture:=not multi and (phase==PLAY or (phase==READY and serve_clock>=0))
	# A winning smash can reach the floor before the player's second
	# foot lands. Save the remaining live poses with the shuttle at rest.
	if phase==OVER and winner==0 and (players[0].landing_span>0. or players[0].footwork.defense) and players[0].strike_age<maxf(.51,players[0].footwork.landing_ready):
		capture=true
	var before:=rally
	timer+=dt
	var before_player:Vector3=players[0].position
	var before_opponent:Vector3=players[1].position
	update_jump(dt)
	if phase==OVER:
		for a in players:
			if a.footwork.china_jump and a.footwork.active: advance_china(a,dt)
			elif a.landing_span>0.: a.step_balance(dt,false,intercept,landing,0.)
	if aiming():
		for key in steer_keys:
			steer_keys[key]+=held
			if steer_keys[key]>HOLD_DELAY: adjust_angle(key,held)
	if phase==READY:
		var a=players[server]
		if serve_clock>=0:
			serve_clock-=dt
			var service:=F.SHORT if serve_short else F.SERVE
			var outgoing:=F.direction(ball.p,service,1,aim,depth_aim) if server==0 else F.direction(ball.p,service,-1,0.,0.)
			a.prepare(ball.p,1,serve_clock,service,serve_strength,true,outgoing)
			if serve_clock<=0:
				serve_clock=-1
				serve(serve_short,serve_strength)
		else:
			a.prep=power*.65 if charging else 0.0
	elif single_shot_drill() and rally==1:
		var a=players[0]
		if a.footwork.china_jump and a.footwork.active: advance_china(a,dt)
		a.step_balance(dt,false,intercept,landing,0.)
		delay+=dt
		while delay>=F.DT:
			delay-=F.DT
			ball.step()
		update_trail(held)
	elif phase==PLAY:
		movement(dt)
		# Include manual steps, recovery and both jumps, even when movement()
		# returned early during the landing. Use simulated time at every speed.
		for i in 2:
			var w=players[i].footwork
			var cadence:float=w.cadence if i==receiver and w.active and not w.struck and not w.china_jump else 0.
			var delta:Vector3=players[i].position-(before_player if i==0 else before_opponent)
			spend(i,Stamina.movement_cost(delta,dt,cadence))
		delay+=dt
		while delay>=F.DT and phase==PLAY:
			delay-=F.DT
			ball.step()
			if ball.hit_net:
				finish(true,"触网未过")
			elif ball.landed:
				var out:bool=Court.singles_out(ball.p) or ball.p.z*players[receiver].side<=0
				if tour and rally==1 and Court.service_out(ball.p,players[server].side,scores[server]):
					finish(true,"发球区外")
				else: finish(out,"出界" if out else "落地")
			elif ball.elapsed>=maxf(meet,earliest_hit)-.000001 and (receiver==1 or slot>=0):
				return_ball()
				# Leave the shuttle at the strings for the impact frame even
				# when a low scoop fell on an odd 240 Hz trajectory sample.
				if rally!=before: break
		update_trail(held)
	if not (single_shot_drill() and rally==1): cue_impact(dt,held)
	for a in players: a.pose(dt,a.side==1 and jump_order)
	if capture: replay.capture(self,dt,rally!=before)

func update_trail(held:float):
	# Retain the original trail duration at higher motion rates.
	trail_time+=held
	if trail_time>=1./120. or arena.tail.is_empty():
		trail_time=fmod(trail_time,1./120.)
		arena.tail.push_front(ball.p)
		if arena.tail.size()>12: arena.tail.pop_back()

func _physics_process(delta):
	if settings.opened or replay.active or (menu and menu.visible): return
	if tour and phase==OVER and not pause and tour.d.pause_kind in ["game","interval"]:
		rest_clock-=delta
		if rest_clock<=0: continue_point()
	if recording:
		if phase==READY and timer>.95 and serve_clock<0: wind_up((scores[0]+scores[1])%2==1)
		if phase==OVER and timer>1.25: continue_point()
		if phase==PLAY and receiver==0:
			var index:=(floori(rally/2.0)-1)%8
			if slot<0: begin_charge([4,2,5,1,3,4,2,1][index])
			if power>=[.8,.28,.58,.68,.42,1.0,.35,.5][index]: charging=false
			aim=1 if rally%4==2 else -1
	if not pause: tick(delta*playback_rate(),delta)

func _process(dt):
	if settings.opened or (menu and menu.visible): return
	if replay.active:
		replay.advance(self,dt)
		return
	if not pause:
		arena.update_view(self,dt)
		if not inspecting_split(): update_aim_preview(dt)
	hud.queue_redraw()

# Audio is mixed on another clock. Submit only the sound early, never the
# shot itself. The driver does not include extra speaker / wireless delay.
func configure_audio_timing():
	if AudioServer.get_driver_name()=="Dummy" or DisplayServer.get_name()=="headless":
		return
	var driver_ms:=AudioServer.get_output_latency()*1000.
	var block_ms:=float(ProjectSettings.get_setting("audio/driver/output_latency",15))
	auto_lead_ms=clampi(roundi((driver_ms+.5*block_ms+2.)/5.)*5,10,150)
	audio_lead_ms=auto_lead_ms
	var cfg:=ConfigFile.new()
	if cfg.load(SYNC_FILE)==OK:
		audio_lead_ms=clampi(auto_lead_ms+int(cfg.get_value("audio","offset_ms",0)),0,MAX_LEAD_MS)

func change_audio_lead(key:int):
	audio_lead_ms=auto_lead_ms if key==KEY_0 else clampi(audio_lead_ms+(-10 if key==KEY_MINUS else 10),0,MAX_LEAD_MS)
	if DisplayServer.get_name()=="headless" or AudioServer.get_driver_name()=="Dummy": return
	var cfg:=ConfigFile.new()
	cfg.set_value("audio","offset_ms",audio_lead_ms-auto_lead_ms)
	cfg.save(SYNC_FILE)

func cue_impact(dt:float,wall_dt:float):
	if audio_lead_ms==0 or sound_sent or wall_dt<=0 or dt<=0: return
	var lead:=audio_lead_ms*.001
	var rate:=dt/wall_dt
	if phase==READY:
		if serve_clock<=0 or ceilf(serve_clock/dt)*wall_dt>lead+.5*wall_dt: return
		sound_sent=true
		play_impact(F.SHORT if serve_short else F.SERVE,serve_strength,false)
		return
	if phase!=PLAY or (receiver==0 and (slot<0 or locked_hand==0)): return
	# Intercepts are actual trajectory samples. An uncertain or late return
	# falls back to playing in fire() once contact is confirmed.
	var remaining:float=meet-ball.elapsed
	if remaining<=0 or meet<earliest_hit or meet<reaction+.05: return
	var eta:=maxf(0.,remaining-delay)/rate
	if eta>lead: return
	var receiving=players[receiver]
	var rise:float=jump_height if receiver==0 and jump_order else receiving.position.y
	if waiting_to_land or receiving.recovering_backhand() or wrong_step!=null or not in_reach(receiver,intercept,rise): return
	var kind:int=receiving.kind if receiver==1 else F.choose(slot,intercept,expected_velocity)
	var strength:float=receiving.effort if receiver==1 else power
	if receiver==0 and charging: strength=minf(1.,power+eta/CHARGE_SECONDS)
	var jumping:bool=jump_order if receiver==0 else receiving.footwork.china_jump
	sound_sent=true
	play_impact(kind,strength,jumping and rise>.12)

# Charge is relative to the stroke. Even a firm net shot has a soft contact.
func impact_sound(kind:int,strength:float,airborne:bool)->int:
	match kind:
		F.NET,F.CROSS,F.SHORT:
			return HitSound.TAP if strength<.65 else HitSound.TOUCH
		F.DROP,F.SLICE,F.BLOCK:
			if strength<.3: return HitSound.TAP
			return HitSound.TOUCH if strength<.75 else HitSound.OPEN
		F.LIFT,F.SERVE,F.CLEAR:
			if strength<.3: return HitSound.TOUCH
			return HitSound.OPEN if strength<.8 else HitSound.CRACK
		F.DRIVE:
			if strength<.3: return HitSound.TOUCH
			return HitSound.OPEN if strength<.65 else HitSound.WHIP
		F.KILL,F.SMASH:
			if strength<.25: return HitSound.OPEN
			if strength>=(.55 if airborne else .8): return HitSound.BOOM
			return HitSound.CRACK
	return HitSound.TOUCH

func create_audio():
	for clip in HIT_SAMPLES:
		var voice:=AudioStreamPlayer.new()
		voice.stream=clip
		add_child(voice)
		sounds.append(voice)

func play_impact(kind:int,strength:float,airborne:bool):
	# Capture the actual cue even if the shot changes during audio lead.
	last_impact=impact_sound(kind,strength,airborne)
	last_impact_db=FULL_POWER_DB[kind]+lerpf(-HIT_DYNAMIC_RANGE_DB,0.,clampf(strength,0.,1.))
	play_sound(last_impact,last_impact_db)

func play_sound(idx:int,volume_db:float):
	sounds[idx].volume_db=volume_db
	if DisplayServer.get_name()!="headless" and (not automation or recording): sounds[idx].play()

# Per stroke: attempts, net faults and out calls. Count only adjudicated
# faults, since a predicted out ball can be intercepted before it lands.
func print_trial_rates(strokes:Array):
	for team in [0,1,2]:
		print(["脚本方","AI","双方合计"][team],"（含发球）")
		var total:=Vector3i.ZERO
		for kind in F.NAMES.size()+1:
			var row:=total
			if kind<F.NAMES.size():
				row=strokes[0][kind]+strokes[1][kind] if team==2 else strokes[team][kind]
				total+=row
			if row.x==0: continue
			var label:String=F.NAMES[kind] if kind<F.NAMES.size() else "总计"
			print("%s %d 拍  下网 %d (%.2f%%)  出界 %d (%.2f%%)"%[label,row.x,row.y,100.*row.y/row.x,row.z,100.*row.z/row.x])

func trial():
	automation=true
	random.seed=343
	var strokes:=[[],[]]
	for team in strokes:
		team.resize(F.NAMES.size())
		team.fill(Vector3i.ZERO)
	var total:=0
	var counts={}
	var reasons={}
	var worst:=0.0
	var dist_count:=0
	var jumps:=0
	var points:=200
	for i in points:
		reset()
		serve(i%3==0)
		strokes[server][players[server].struck_kind].x+=1
		for j in 14400:
			if phase==OVER: break
			if receiver==0 and slot<0:
				slot=(i+rally)%6
				aim=[-1,1,0,0][(rally/2+i)%4]
				# Also exercise partial turns and combined vertical steering.
				if i>=100:
					aim*=.72
					depth_aim=[.55,0.0,-.55][(i+rally)%3]
				if i%2==0 and slot==4:
					lock_stance()
					request_jump()
			var before=rally
			tick(1.0/120)
			if rally!=before:
				var striker=players[1-receiver]
				strokes[1-receiver][striker.struck_kind].x+=1
				if last_jump: jumps+=1
				var technique:String=("正手" if striker.struck_hand>0 else "反手")+F.NAMES[striker.struck_kind]
				counts[technique]=counts.get(technique,0)+1
				var error:float=striker.to_global(striker.sweet_spot).distance_to(start)
				if error>.005:
					dist_count+=1
					if dist_count<6: print("off centre ",error," ",striker.hit," ",last)
				worst=maxf(worst,error)
		if phase!=OVER:
			print("timeout ",i,rally)
			get_tree().quit(1)
			return
		var kind:int=players[1-receiver].struck_kind
		if result=="触网未过": strokes[1-receiver][kind].y+=1
		elif result=="出界": strokes[1-receiver][kind].z+=1
		reasons[result]=reasons.get(result,0)+1
		total+=rally
	print_trial_rates(strokes)
	print("max contact error ",worst," miss count ",dist_count)
	print(points," points; jumps ",jumps," total ",total," best ",best," score ",scores," ",reasons," ",counts)
	get_tree().quit(0 if total>120 and jumps>0 and dist_count==0 and counts.size()==18 and scores[0]>0 and scores[1]>0 else 2)

func preview():
	automation=true
	random.seed=52
	set_physics_process(false)
	for i in 3: await RenderingServer.frame_post_draw
	await snap("ready")
	begin_charge(1)
	for j in 51: tick(speed/120.0)
	await snap("windup")
	clear_choice()
	serve(false)
	for j in 500:
		if receiver==0:
			if slot<0: begin_charge(4)
			if power>=.7: charging=false
		tick(1.0/120)
		arena.update_view(self,1.0/120)
		if j in [59,155,270,360,417,466]: await snap("rally"+str(j))
	pause=true
	await snap("help")
	get_tree().quit()

func snap(label):
	hud.queue_redraw()
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://build/"+label+".png")


