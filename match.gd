extends Node3D
const Court=preload("res://court.gd")
const F=preload("res://flight.gd")
const MultiBall=preload("res://multiball.gd")
var multi:MultiBall
const Stamina=preload("res://stamina.gd")
const Athlete=preload("res://athlete.gd")
const Stroke=Athlete.Stroke
const SHORT_CONTACT=Vector3(.206,1.09,-.575)
const Arena=preload("res://arena.gd")
const Replay=preload("res://replay.gd")
const Tour=preload("res://tour.gd")
const Menu=preload("res://menu.gd")
const Settings=preload("res://settings.gd")
const Controller=preload("res://controller.gd")
var controller:=Controller.new()
@export var launch_tour:=false
var menu
var settings:=Settings.new()
var tour
var profiles:=[]
# Store fractions for compatibility with saved tournaments.
var energy:=[1.,1.]
var effort:=[Stamina.new(),Stamina.new()]
@export_group("练习赛初始体力")
@export_range(1,100,1) var player_stamina:=Stamina.DEFAULT_CAPACITY
@export_range(1,100,1) var opponent_stamina:=Stamina.DEFAULT_CAPACITY
@export_group("")
var save_ok:=true
var rest_clock:=0.
var replay:=Replay.new()
const Hud=preload("res://hud.gd")
const HIGH_CLEAR_KEY:=KEY_J | KEY_MASK_SHIFT
const SLOTS=[KEY_SPACE,KEY_J,KEY_K,KEY_L,KEY_I,KEY_O,HIGH_CLEAR_KEY]
const CHARGE_SECONDS:=.60
const FORWARD_SWING:=.108
# A fast return needs a direction read before the racket can start.
const FAST_READ:=.130
const RALLY_READ:=.125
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
var serve_release:=Vector3.ZERO
var receive_load:=0.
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
var assist:=true:
	get: return assist and tour==null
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
var clear_samples:Array=[]
var drive_samples:Array=[]
var defense_samples:Array=[]
var standing_block:=false
var incoming_smash:=false
var incoming_drive:=false
var low_rescue:=false
var dive_requested:=false
var reading_return:=false
var fast_return:=false
var ai_choice:Array=[]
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
const SMASH_CHORD:=.140
var rear_direction:=false
var rear_chord:=false
var rear_takeoff:=false
var rear_gap:=Vector3.ZERO
var rear_straight:=false
var start_key:=0
var start_age:=0.
var start_released:=-1.
const STEER_KEYS=[KEY_A,KEY_D,KEY_W,KEY_S]
const MOVE_AXIS={KEY_A:Vector3.LEFT,KEY_D:Vector3.RIGHT,KEY_W:Vector3.FORWARD,KEY_S:Vector3.BACK}
const ARROW_AIM={KEY_LEFT:KEY_A,KEY_RIGHT:KEY_D,KEY_UP:KEY_W,KEY_DOWN:KEY_S}
var aim:=0.0
var depth_aim:=0.0
@export_group("练习赛默认覆盖半径（米）")
@export_range(.5,2.,.01) var player_reach:float=Athlete.DEFAULT_REACH
@export_range(.5,2.,.01) var opponent_reach:float=Athlete.DEFAULT_REACH
const NORMAL_REACH=2.44
const JUMP_REACH=2.98
const JUMP_G=Athlete.JUMP_G
@export_group("玩家跨步")
@export_range(1.20,2.30,.01) var player_height_m:=1.80
@export_range(.25,1.20,.01) var player_step_ratio:=1.0
var high_points:Array=[]
var smash_points:Array=[]
var descent_at:=0.
var rear_points:Array=[]
var jump_order:=false
var close_jump:=false
var waiting_stationary:=false
var jump_time:=2.0
var jump_height:=0.0
var jump_hint:=""
var last_jump:=false
var steer_keys:Dictionary={}
# A return can still be waiting on a jump landing. Only a fresh press
# after opponent contact can start the next split.
var return_requested:=false
var close_ball:=false
var close_direction:=Vector3.ZERO
var awaiting_direction:=false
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
enum DrillFeed { TECHNIQUE, LIVE, DIAGONAL, REAR_OR_FRONT }
var drill_feed:=DrillFeed.TECHNIQUE
var split_camera:=0
var drill_number:=0
var waiting_to_land:=false
const MALAY_DRILL:=7
const CHINA_DRILL:=8
const CHINA_DRILL_HEIGHT:=.69
const REAR_CENTER_TOLERANCE:=.03
const BASE_MARK:=Court.BASE_MARK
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
	F.BLOCK:-8., F.DROP:-7., F.SLICE:-5.5, F.LIFT:-6., F.PUSH:-6., F.HIGH_LIFT:-5., F.SERVE:-5.,
	F.CLEAR:-4., F.FLAT_CLEAR:-4., F.DRIVE:-3., F.KILL:-2., F.SMASH:0.,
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
		player.pace=Athlete.PRACTICE_SPEED if team==1 else Tour.hero(0).speed
		apply_stride(player,{})
		player.reach_radius=player_reach if team==1 else opponent_reach
		if team==1:
			player.height_m=player_height_m
			player.fit_model()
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
	controller.in_use=not Input.get_connected_joypads().is_empty()
	Input.joy_connection_changed.connect(controller_connection)

func apply_stride(a,p:Dictionary):
	a.chasse_frequency=clampf(p.get("chasse_frequency",chasse_frequency),.8,1.2)
	a.crossover_length=clampf(p.get("crossover_length",crossover_length),.8,1.2)
	a.cadence_limit=clampf(p.get("max_step_hz",max_step_hz),2.,8.)
	a.base_push=clampf(p.get("push_strength",push_strength),.75,1.35)
	a.base_brake=clampf(p.get("braking_strength",braking_strength),.75,1.35)
	a.conditioning(0.)

func apply_profile(i:int,p:Dictionary):
	var a=players[i]
	a.height_m=p.height*.01
	a.weight_kg=p.weight
	a.wingspan_m=p.wingspan*.01
	a.leg_m=p.leg_length*.01
	a.reach_radius=Tour.coverage(p)
	a.power_rating=p.power
	a.agility=p.agility
	a.technique=p.technique
	a.pace=p.speed
	apply_stride(a,p)
	a.uniform(p.kit,p.trim)
	a.fit_model()

func practice_profiles(custom:Dictionary={}):
	var local:=Tour.hero(0) if custom.is_empty() else custom.duplicate()
	if custom.is_empty():
		local.speed=Athlete.PRACTICE_SPEED
		local.technique=84
		local.stamina=player_stamina
	var pool:=[]
	for id in Tour.HEROES.size():
		if Tour.HEROES[id][0]!=local.name: pool.append(id)
	var rival:=Tour.hero(pool[random.randi_range(0,pool.size()-1)])
	profiles=[local,rival]
	for i in 2: apply_profile(i,profiles[i])
	if custom.is_empty():
		players[0].reach_radius=player_reach
		players[0].height_m=player_height_m
		players[0].fit_model()

func play_event(event):
	split_only=false
	tour=event
	panels_visible=false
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
	if not profiles.is_empty(): return profiles[i].stamina
	return player_stamina if i==0 else opponent_stamina

func stamina_ratio(i:int)->float:
	if multi: return multi.energy if i==0 else multi.coach_energy
	return 1. if split_only else energy[i]

func spend(i:int,points:float):
	if multi:
		var remaining:=maxf(0.,stamina_ratio(i)-points/stamina_capacity(i))
		if i==0: multi.energy=remaining
		else: multi.coach_energy=remaining
		return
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
	var base:float=players[i].pace
	return base*Stamina.speed_factor(stamina_ratio(i))

func press_direction(key:int):
	steer_keys[key]=0.
	if assist or receiver!=1 or foot_phase!=FootPhase.RECOVER or aiming(): return
	var a=players[0]
	if not a.footwork.struck: return
	# Either component of a diagonal return commits the full automatic path.
	var direction:Vector3=MOVE_AXIS[ARROW_AIM.get(key,key)]
	var gap:Vector3=a.recovery.target-a.position
	if direction.dot(gap)>.001 or gap.length_squared()<.000001: return_requested=true

func move_return(i:int,manual:Vector3,dt:float):
	var a=players[i]
	var r=a.recovery
	var auto_move:=i==1 or (assist and foot_phase!=FootPhase.FREE)
	var manual_return:bool=i==0 and not assist and return_requested and a.footwork.struck and foot_phase in [FootPhase.RECOVER,FootPhase.WAIT]
	if manual_return:
		auto_move=true
		if manual.is_zero_approx(): r.held_time=0.
		else: r.held_time+=dt/playback_rate()
	# Between feeds, keep both shoes planted until a new movement takes
	# over. Releasing to the idle animation would drag the feet apart.
	if a.footwork.hold_brake() and (auto_move or not manual.is_zero_approx()):
		a.footwork.stop_span=0.
	var rate:=run_speed(i)
	var gain:float=a.footwork.return_gain(a.strike_age,r.return_at) if a.footwork.struck else 1.
	if a.position.y>.001 or a.jump_active: return
	if gain<=0.:
		a.move_to(a.position,0.,dt)
		return
	var goal:Vector3=r.target if a.footwork.struck else BASE_MARK*a.side
	# Use the current interception instead of the shuttle's floor time.
	var eta:=INF
	if auto_move and a.footwork.struck and not r.continuing and (not multi or i==0) and a.struck_kind<F.SERVE:
		if i!=receiver and meet<9. and ball.elapsed>0.:
			eta=maxf(meet,earliest_hit)-ball.elapsed-delay
		if r.closing:
			if i==receiver:
				r.finish(dt)
				a.move_to(a.position,0.,dt)
			else: r.close_return(a,eta,dt)
			return
		if eta<=r.CLOSE_TIME and eta>0. and not r.late_step and (r.active or not manual_return or a.position.distance_to(goal)<.04):
			if r.caught_at>=0. and not r.active and a.strike_age-r.caught_at<.10:
				a.move_to(a.position,0.,dt)
			else: r.close_return(a,eta,dt)
			return
	var carry:=false
	if manual_return:
		# The first leg always ends at the recommended position. After
		# that, each held direction commits only the next pair of steps.
		if r.continuing:
			if (manual.is_zero_approx() or r.interrupted) and r.brake_extension(a,dt): return
			goal=r.goal
		if r.held_time>=HOLD_DELAY:
			var along:=manual.normalized()
			var room:=movement_room(goal,along)
			if room>.08:
				if a.position.distance_squared_to(goal)<.000001:
					var stride:float=(1.30 if r.quick_chasse else 1.04)*a.stride_scale()
					goal+=along*minf(room,minf(stride,a.step_limit()))
					r.begin(a,rate,goal,true,true)
					carry=room>stride+.08
				else:
					carry=r.through_walk or r.axis.dot(along)>.45
	# Free steering keeps each held axis.
	if not auto_move:
		if manual.x==0.: goal.x=a.position.x
		if manual.z==0.: goal.z=a.position.z
	var gap:Vector3=Athlete.Footwork.flat(goal-a.position)
	var away:=manual.x*gap.x<0. or manual.z*gap.z<0.
	if not auto_move and (away or foot_phase==FootPhase.FREE or not a.footwork.struck):
		r.finish(dt)
		a.move_to(manual_mark(a.position,manual),.54*rate*gain,dt)
	elif gap.length_squared()<.000001 or (not r.active and gap.length()<.04) or not a.footwork.struck:
		a.move_to(goal,.54*rate*gain,dt)
		# The clear walk already ended on two supports. Leave them
		# planted until the split instead of shuffling to the idle pose.
		if r.walk_steps>0 and auto_move and i!=receiver:
			if r.through_walk and not r.interrupted:
				r.settle=minf(1.,r.settle+dt/.16)
				if r.settle>=1.: r.through_walk=false
		else: r.finish(dt)
	else:
		if not r.active or r.settle>0. or not r.goal.is_equal_approx(goal): r.begin(a,rate,goal,manual_return,false,eta)
		if manual_return and r.held_time>=HOLD_DELAY: r.walk_on()
		a.move_to(goal,r.return_speed(a,gap.length(),eta,dt,carry)*gain,dt)
		r.advance(a,dt)

func height_delta(i:int)->float:
	var a=players[i]
	return a.height_m-1.80+.36*(a.wingspan_m-1.84)

func jump_base(i:int)->float:
	return 2.37+height_delta(i)

func one_step_return(i:int)->bool:
	if i==1 and fast_return and not ai_choice.is_empty() and ai_choice[0]==F.BLOCK: return true
	if i==0 and players[0].dive!=null and not players[0].dive.struck: return true
	var w=players[i].footwork
	return w.defense and w.active and not w.struck

func manual_jump_attack(index:int)->bool:
	if index!=0 or not jump_order or (assist and not malay_drill()): return false
	var w=players[0].footwork
	return rear_chord or w.china_jump or w.malay_jump

# The meter records usable charge. The rating and current reserves
# limit maximum exertion without lengthening the input window.
func charge_limit(i:int)->float:
	return Stamina.charge_limit(players[i].power_rating,stamina_ratio(i))

func stroke_speed(i:int,kind:int,strength:float,hand:int,origin:=Vector3.ZERO,steer:=0.)->float:
	strength=minf(strength,charge_limit(i))
	var base:=F.contact_speed(origin,kind,strength)
	# The split-step demo also plays a lift on Space, without a J input.
	if i==0 and kind in [F.LIFT,F.PUSH,F.FLAT_CLEAR] and not jump_order and drill_charge_key!=KEY_SPACE and origin!=Vector3.ZERO:
		base=F.quick_j_speed(origin,kind,strength,base)
	if kind==F.DROP and manual_jump_attack(i):
		base=F.rear_drop_speed(origin,steer,base)
	if kind in [F.SMASH,F.KILL,F.CLEAR,F.FLAT_CLEAR,F.DRIVE,F.LIFT,F.HIGH_LIFT,F.PUSH]:
		var bonus:=clampf((players[i].power_rating-84.)*.0035,-.12,.07)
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
	if i==0 and players[0].dive!=null and not players[0].dive.struck:
		# A prone pickup must clear the tape even on a tap. Limit its
		# carry to a defensive block or a short drive.
		var limit:=F.defense_speed_limit(origin,kind,1.)
		return limit*lerpf(.68,.92,strength)
	base*=Stamina.power_factor(stamina_ratio(i),kind)
	if i==0 and slot==F.HIGH_CLEAR_SLOT and kind in [F.CLEAR,F.HIGH_LIFT]:
		base=F.high_clear_speed(origin,base)
	if i==0 and origin!=Vector3.ZERO and kind in [F.NET,F.BLOCK]:
		base=F.short_return_speed(origin,kind,steer,strength,base)
	return base

func reset(keep_stamina:=false):
	dive_requested=false
	return_requested=false
	wrong_step=null
	awaiting_direction=false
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
	close_ball=false
	jump_order=false
	last_jump=false
	jump_time=2.0
	jump_height=0
	high_points.clear()
	smash_points.clear()
	rear_points.clear()
	defense_samples.clear()
	incoming_smash=false
	incoming_drive=false
	drive_samples.clear()
	reading_return=false
	fast_return=false
	ai_choice=[]
	planned_hand=FOREHAND
	round_head=false
	pose_view=0
	phase=READY
	foot_phase=FootPhase.WAIT
	serve_clock=-1
	receive_load=0. if split_only else 1.
	rally=0
	last=""
	launch=0
	clear_choice()
	last_power=-1.0
	timer=0
	delay=0
	for i in 2:
		var a=players[i]
		effort[i].velocity=Vector3.ZERO
		a.conditioning(Stamina.fatigue(stamina_ratio(i)))
		a.reset_motion()
		a.serving=i==server
		a.position=Vector3(a.side*(.79 if scores[server]%2==0 else -.79),0,a.side*(3.65 if i==server else 3.91))
		a.pose(0,false,receive_load if i!=server else 0.)
	var s=players[server]
	ball=F.new(s.to_global(SHORT_CONTACT),Vector3.ZERO)
	arena.tail.clear()
	trail_time=0.
	arena.update_view(self,0)

func aiming()->bool:
	return (phase==READY and server==0 and (slot>=0 or serve_clock>=0)) or (phase==PLAY and slot>=0)

func cancel_china_plant():
	var a=players[0]
	a.footwork.active=false
	a.footwork.china_jump=false
	a.footwork.straight_jump=false
	a.knee_bend=0.
	a.launch_time=-1.
	route_name=""

func clear_choice(keep_route:=false,keep_directions:=false):
	standing_block=false
	start_key=0
	rear_direction=false
	rear_chord=false
	rear_takeoff=false
	var retain:=keep_route and phase==PLAY and receiver==0 and on_route()
	if retain and not timing_default.is_empty() and not jump_order:
		set_contact(timing_default)
	timing_points.clear()
	timing_default=[]
	timing_choice=-1
	if phase==PLAY and receiver==0 and not retain and not assist: waiting_to_land=false
	if phase==PLAY and receiver==0 and on_route() and not retain:
		foot_phase=FootPhase.WAIT
		var w=players[0].footwork
		w.defense=false
		players[0].approaching=false
		players[0].prep=0.
	close_jump=false
	waiting_stationary=false
	jump_hint=""
	if jump_order:
		var w=players[0].footwork
		var grounded_china:bool=w.china_jump and players[0].position.y<=0.
		if grounded_china: cancel_china_plant()
		if w.malay_jump and not players[0].jump_active:
			w.malay_velocity=Vector3.ZERO
			route_name=""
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
	dive_requested=false
	if receiver==0 and players[0].dive!=null:
		clear_choice(true)
		return
	# Outgoing shots can return to walking. When receiving, consume the
	# old aim so that only a new direction can initiate another approach.
	if phase==PLAY and receiver==0: sound_sent=false
	clear_choice(assist and not resume_movement,receiver!=0)
	if not resume_movement or phase!=PLAY: return
	# Give the direction keys to the player until the next selection or
	# return, without changing the match's assistance preference.
	foot_phase=FootPhase.WAIT if receiver==0 else FootPhase.FREE
	if receiver==0:
		close_ball=players[0].covers(landing)
		earliest_hit=0.
		players[0].approaching=false
		players[0].prep=0.
		approach_options.clear()
		route_name=""
		plan_stance(stance_for(players[0]))
		selected=F.choose(0,intercept,expected_velocity)

func manual_smash_return()->bool:
	return incoming_smash and not assist and phase==PLAY and receiver==0 and (not split_only or multi!=null)

# Count wall time. A short defensive tap may end before the player
# picks a side, but it must never start the feet by itself.
func remember_start(key:int):
	start_key=key
	start_age=0.
	start_released=-1.

# Movement belongs to the previous input phase. Aim with a fresh direction.
func start_aim():
	if aiming(): return
	# An incorrect start still owns its movement keys until braking.
	if wrong_step!=null or queued_wrong_key!=0: return
	# Both components of a diagonal launch belong to the feet. Only a
	# fresh press after selecting the stroke should turn the return.
	if phase==PLAY and receiver==0: steer_keys.clear()
	# Finish the current shuffle, but never turn its held keys into aim.
	if receiver==0 and close_ball and not assist:
		if not waiting_to_land: close_direction=Vector3.ZERO
	if foot_phase==FootPhase.FREE:
		foot_phase=FootPhase.WAIT if receiver==0 else FootPhase.RECOVER
	if start_key in STEER_KEYS or ARROW_AIM.has(start_key):
		steer_keys.erase(start_key)
		start_key=0
	for key in steer_keys:
		steer_keys[key]=0.0
		adjust_angle(key,0.0)

# Choose the arc on key-down. J alone ends the charge, even if the
# player has released Shift while waiting for a direction or a hit.
func charge_key()->int:
	var key:int=drill_charge_key if drill_charge_key!=0 else SLOTS[slot]
	return key & ~KEY_MASK_SHIFT

func begin_charge(which:int):
	# A selected stroke takes over from the direction-key teaching clear.
	if malay_drill(): drill_charge_key=0
	if phase==PLAY and players[0].dive!=null:
		if players[0].dive.age>=players[0].dive.impact or which not in [2,3]: return
	# Re-selecting a control stroke before push-off restores the ground
	# trajectory without replaying the start or moving a planted foot.
	if jump_order and slot!=which and not close_ball and receiver==0:
		var a=players[0]
		var w=a.footwork
		var committed:bool=w.malay_jump or (w.china_jump and manual_rear_start())
		if not committed and not a.jump_active and (w.age<w.lift_at-w.push_time if w.china_jump else a.launch_time<-.2):
			var steer:=aim
			var depth:=depth_aim
			clear_choice(true,true)
			aim=steer
			depth_aim=depth
	# A jump already committed to another stroke bypasses jump_window().
	# Keep that stroke if switching to a smash would skip its preparation.
	if receiver==0 and jump_order and which==4 and slot!=which:
		var w=players[0].footwork
		var rear:bool=not assist and (w.malay_jump or w.china_jump)
		var mark:Vector3=destination if on_route() else players[0].position
		if not w.china_jump:
			var rise:=sqrt(2.*jump_height/JUMP_G)
			mark+=players[0].takeoff_velocity(intercept,mark,rise,true)*rise
		# The existing jump already owns the plant and load.
		if smash_margin(0,intercept,meet,mark,0.,0.,rear,w.malay_jump)<0.: return
		w.rear_smash=rear
	if slot<0:
		rear_chord=rear_direction
		rear_direction=false
		if rear_chord: close_jump=false
	start_aim()
	preview_wait=0
	slot=which
	power=0.0
	charging=true
	if phase==PLAY and receiver==0:
		if close_ball and not jump_order and needs_support(0) and not waiting_to_land: wait_for_standing_shot()
		if locked_hand==0: lock_stance()
		elif timing_choice<0:
			if not timing_default.is_empty() and timing_default[2]>=ball.elapsed+delay+FORWARD_SWING:
				set_contact(timing_default)
			manual_intercept()
			plan_timing()
		selected=player_shot(intercept,expected_velocity)
		resolve_jump()

func controller_connection(id:int,connected:bool):
	if not connected and controller.device==id:
		# A normal button-up would launch a serve on disconnect.
		for key in controller.held:
			steer_keys.erase(key)
			if key==(start_key & ~KEY_MASK_SHIFT): start_key=0
		if controller.held.has(KEY_E): dive_requested=false
		if charging and controller.held.has(charge_key()): clear_choice()
		controller.reset()
	show_controller(connected or not Input.get_connected_joypads().is_empty())

func show_controller(enabled:bool):
	if controller.in_use==enabled: return
	controller.in_use=enabled
	if menu: menu.queue_redraw()
	settings.queue_redraw()
	hud.queue_redraw()

func _notification(what):
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		controller.reset()
		replay.scrubbing=false
		dive_requested=false
		start_key=0
		rear_direction=false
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
	defense_drill=drill_number>=5 and feed in [DrillFeed.LIVE,DrillFeed.DIAGONAL]
	if defense_drill:
		# Shift with the feed number sends the shot to the front corner.
		var wide:=drill_number>=MALAY_DRILL
		kind=F.SMASH if wide else F.DRIVE
		if diagonal:
			source=Vector3(side*1.12,2.60 if wide else 1.71,-5.45)
			power_ratio=.30 if wide else .36
		else:
			source=Vector3(side*2.48,2.60,-4.35) if wide else Vector3(side*2.24,1.71,-4.)
			power_ratio=.96 if wide else .82
		ball=F.shot(source,kind,-1,0.,-.8 if wide and not diagonal else 0.,power_ratio)
	elif drill_number==MALAY_DRILL:
		# Keep the shuttle just left of the head, inside the overhead lane.
		source.x=-.70
		power_ratio=.175
		ball=F.shot(source,F.CLEAR,-1,-.05,.43,power_ratio)
	elif drill_number==CHINA_DRILL:
		# A flatter attacking clear reaches the right shoulder on the jump.
		power_ratio=.20
		ball=F.shot(source,F.CLEAR,-1,.11,1.,power_ratio)
	else:
		# Keep the lateral feeds level with the base mark.
		power_ratio=[.34,.66,.1113][index>>1]
		ball=F.shot(source,kind,-1,side*(.18 if front else .32),0.,power_ratio)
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
	return split_only and not multi and not defense_drill and drill_number>=MALAY_DRILL and phase==PLAY and not tour

func china_drill()->bool:
	return overhead_drill() and drill_number==CHINA_DRILL

func malay_drill()->bool:
	return overhead_drill() and drill_number==MALAY_DRILL

func single_shot_drill()->bool:
	return overhead_drill() or (defense_drill and split_only and phase==PLAY and not tour)

func showing_drill()->bool:
	return inspecting_split() or single_shot_drill()

func drill_done()->bool:
	return single_shot_drill() and rally==1 and players[0].strike_age>=maxf(.49,players[0].footwork.landing_ready)

func needs_support(index:int)->bool:
	if reading_return and index==receiver: return true
	var a=players[index]
	if a.dive!=null: return true
	if landing_jump(a): return true
	var w=a.footwork
	if index==0 and inspecting_split(): return false
	return w.struck and (a.struck_kind<F.SERVE or w.coast_time>0.) and a.strike_age<w.restart_at

# Both players see their own right as +X and their baseline as +Z.
# Test the descending flight against time to plant, not just the landing.
func rear_sample(a,jumping:bool,opening_jump:=false,close_split=null)->Array:
	var index:=0 if a.side>0 else 1
	var player_jump:=jumping and index==0
	var moving:bool=player_jump and on_route() and a.footwork.active and not a.footwork.struck
	var heading:=Vector3.ZERO
	var straight:=opening_jump and rear_straight
	if player_jump and not opening_jump:
		# Prefer actual motion once the feet have started. During the
		# split, the chosen approach already determines the push direction.
		if a.approach_velocity.length()>.35:
			heading=a.approach_velocity.normalized()
		elif moving and not a.footwork.planted and a.footwork.age<a.footwork.drive_start+a.footwork.lead_time:
			heading=a.footwork.route
		if not heading.is_zero_approx() and (heading.x<.18 or heading.z<.05): return []
	var attack:=player_jump and slot==4
	var samples:=high_points if jumping else candidates
	var target_height:float=(2.74 if jumping else 2.32)+height_delta(index)
	if attack:
		samples=smash_points
		target_height=jump_base(0)+.54
	if opening_jump:
		samples=rear_points
		target_height=rear_jump_height(a)
	var practice:=player_jump and china_drill()
	if practice:
		# Intercept the descending feed earlier. Keep lower samples available
		# when the player orders the jump too late for the full extension.
		samples=rear_points
		target_height=jump_base(0)+CHINA_DRILL_HEIGHT
	var best:=[]
	var best_error:=INF
	var speed:=run_speed(index)
	var offset:=Vector3(.43,0.,-.19) if jumping else Vector3(-.34,0.,-.22)
	if practice: offset=Vector3(.54,0.,-.24)
	offset=offset.limit_length(a.reach_radius-.025)
	for sample in samples:
		var p:Vector3=sample[0]
		if sample[1].y>=0. or p.y<2.02 or absf(p.y-target_height)>=best_error: continue
		if jumping and p.y<jump_base(index)+.19: continue
		if player_jump and (sample[2]<earliest_hit or sample[2]>=meet): continue
		var local:=Athlete.Footwork.flat(a.to_local(p))
		var spacing:=offset
		if straight:
			# Move along the centre lane. Leave room for the second half of
			# the flight and the landing brake, even on a very deep clear.
			var back:=maxf(.10,local.z+(.24 if attack else .12))
			spacing=local-Vector3.BACK*back
		elif opening_jump and (close_split!=null or local.x<.75):
			spacing=close_rear_spacing(local,1)
		elif opening_jump:
			# A flat clear can still be in front of the shoulder at the
			# apex. Keep a real rearward push and a reachable forehand.
			spacing.z=minf(spacing.z,local.z-.16)
			spacing.x=minf(spacing.x,local.x-.41)
			spacing=rear_jump_spacing(local,spacing)
		elif local.z<.09 or (local.x<.82 if jumping else local.x>-.20): continue
		if opening_jump:
			# On a long retreat meet the shuttle closer to overhead. This
			# preserves space to brake behind the contact on landing.
			spacing.z=lerpf(spacing.z,-.045,smoothstep(1.05,1.75,local.z))
			if not a.inside_radius(spacing): continue
		var path:=local-spacing
		var span:=path.length()
		var eta:float=sample[2]-ball.elapsed-delay
		var split:float=Athlete.Footwork.remaining_split(a,Athlete.Footwork.split_duration(eta,span/speed)*a.reaction_scale())
		var remaining:=0.
		var gather:=0.
		if jumping:
			# One push must reach the apex and still leave room to land.
			if not heading.is_zero_approx() and heading.dot(path.normalized())<.65: continue
			if moving: split=maxf(0.,a.footwork.split_time-a.footwork.age)
			if close_split!=null: split=close_split.split_time
			var height:=p.y-jump_base(index)
			var rise:=sqrt(2.*height/JUMP_G)
			var push:=eta-split-rise
			if (not attack and push<.115) or (not opening_jump and (push>1.18 or span>1.62)): continue
			if attack and sample[2]-rise<descent_at-F.DT: continue
			if not opening_jump and path.x<.40: continue
			var window:=rise+clampf(push,.115,.174)*.5
			if opening_jump:
				# Use the spare time before push-off for a short approach.
				# Only the airborne part of the distance repeats on descent.
				gather=Athlete.Footwork.china_step(span,a.step_limit(),push-.174)
				if span-gather>a.step_limit()+.001: continue
			var drift:=span-gather
			if drift/window>minf(speed*1.25,5.25): continue
			var load:=maxf(.115,2.*(drift/minf(speed*1.25,5.25)-rise))
			remaining=eta-rise-load
			if attack:
				remaining=smash_margin(index,p,sample[2],a.position+path,split,load,rear_chord)
				if (practice or opening_jump) and remaining<0.: continue
			var air_speed:=drift/window
			var end:Vector3=Athlete.Footwork.flat(a.position)*a.side+path+path.normalized()*air_speed*(rise+Athlete.Footwork.landing_brake(air_speed,a.braking_strength)*.5)
			if absf(end.x)>3.17 or end.z>7.15: continue
		else:
			if span<.76 or span>2.52 or eta<split+span/speed+.14: continue
		best_error=absf(p.y-target_height)
		best=[p,sample[1],sample[2],Athlete.Footwork.flat(p)-spacing*a.side,remaining]
		if opening_jump: best.append(gather)
	# Rank by contact geometry even when the preferred push is late.
	if attack and not best.is_empty() and best[4]<0.: return []
	return best

# Estimate the cost of a candidate before committing the feet. Score the
# actual run, cadence, last reach and the turn back towards base. Waiting
# at the mark dissipates momentum. Contact height and deadlines are scored
# separately so a cheap but late stance cannot win.
func route_cost(index:int,mark:Vector3,point:Vector3,budget:float)->float:
	var a=players[index]
	var travel:=Athlete.Footwork.flat(mark-a.position)
	var distance:=travel.length()
	var speed:=run_speed(index)
	var seconds:=maxf(.001,maxf(approach_time(a,distance,speed),budget))
	var pace:=distance/seconds
	var stride:float=maxf(.1,a.crossover_limit())
	var steps:=ceili(distance/stride)
	var work:=Stamina.movement_cost(travel,seconds,pace/(speed*.86))-.025*seconds
	var arm:Vector3=Athlete.Footwork.flat(point-mark)*a.side
	var reach:=smoothstep(.70,1.,arm.length()/a.reach_radius)
	var load:=.12*reach+.20*smoothstep(.10,.95,arm.z)
	var back:=Athlete.Footwork.flat(BASE_MARK*a.side-mark)
	var reverse:=maxf(0.,-travel.normalized().dot(back.normalized()))
	load+=.11*reverse*smoothstep(2.5,5.5,pace)
	return .12*work+.008*steps+.24*load/a.braking_strength+.006*back.length()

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
			var setup:float=Athlete.Footwork.remaining_split(a,Athlete.Footwork.split_duration(eta,run)*a.reaction_scale())
			var ready:=Athlete.Footwork.preparation(p.y,velocity.length()) if mode!=2 else .018
			var stop:=Athlete.Footwork.run_margin(a,run,false)
			var need:=setup+run+stop+ready
			var reason:=""
			if absf(mark.x)>2.76 or mark.z*side>6.93 or mark.z*side<.62: reason="边线空间不足"
			elif Athlete.Footwork.flat(p-mark).length()>radius+.001: reason="超出接球范围"
			elif eta<need: reason="时间不足"
			var cost:=route_cost(index,mark,p,eta-setup-ready)
			var score:float=-absf(ideal-p.y)-.065*eta+[.12,.078,0.][mode]-cost
			var ok:=reason.is_empty()
			if not best.is_empty() and ((best.ok and not ok) or (best.ok==ok and best.score>=score)): continue
			best={"mode":mode,"label":label,"hand":h,"point":p,"mark":mark,"velocity":velocity,
				"cost":cost,"when":when,"need":need,"eta":eta,"run":need-ready,"reason":reason,"score":score,"ok":ok}
		if best.is_empty(): continue
		options.append(best)
		if best.ok and (top.is_empty() or best.score>top.score): top=best
	if index==0: approach_options=options
	if top.is_empty(): return false
	# Choose the route before refining the last step. When there is
	# time to set up, leave the shuttle above the racket shoulder even
	# if the shot key comes after the plant. Keep late pickups unchanged.
	if index==0 and top.mode==0 and not jump_order and slot in [-1,F.HIGH_CLEAR_SLOT]:
		var closer:=Athlete.Footwork.flat(top.point)-Vector3(.24,0.,-.30)
		var extra:=approach_time(a,start_pos.distance_to(closer),speed)
		extra-=approach_time(a,start_pos.distance_to(top.mark),speed)
		if top.eta>=top.need+.10+maxf(extra,0.) and absf(closer.x)<=2.76 and closer.z>=.62:
			top.mark=closer
	for choice in options:
		choice.chosen=choice.mode==top.mode
		if choice.ok and not choice.chosen:
			choice.reason="触球点较低" if choice.point.y<top.point.y-.06 else ("优先侧身" if top.mode==0 else ("优先头顶" if top.mode==1 else "优先就近"))
	planned_hand=top.hand
	a.hand=planned_hand
	round_head=top.mode==1
	destination=top.mark
	intercept=top.point
	expected_velocity=top.velocity
	meet=top.when
	if index==0: route_name=top.label if planned_hand>0 else "反手转身"
	return true

func defense_urgency(index:int)->float:
	if index!=0 or not manual_smash_return(): return 0.
	return smoothstep(.12,.21,ball.elapsed+delay)

func defense_opening(index:int)->float:
	var strength:float=players[index].push_strength*Stamina.speed_factor(stamina_ratio(index))
	var opening:=clampf(.078*players[index].reaction_scale()/sqrt(strength),.064,.14)
	# A ready player reading a late smash uses the low split. No part
	# of this step runs before the manual key press.
	return lerpf(opening,maxf(.060,opening-.018),defense_urgency(index))

func defense_speed(index:int)->float:
	var speed:float=Athlete.STEP_SPEED*run_speed(index)/Athlete.PRACTICE_SPEED*players[index].push_strength
	# Keep the low stance until the direction is committed.
	return speed*.67 if fast_return else speed

# Scan the incoming path, not the eventual floor mark. The arm may
# prepare during the push, so their time requirements overlap.
func try_defense(index:int)->bool:
	if defense_samples.is_empty() or waiting_to_land: return false
	var a=players[index]
	if landing_jump(a) or a.position.y>.001: return false
	if index==0 and jump_order: return false
	# Keep room for the forearm. A lunge toward a ball that can already
	# be blocked in front only brings the shuttle closer to the shoulder.
	if fast_return and meet<9. and a.covers(intercept) and intercept.z-a.position.z>=.38:
		return false
	var center:Vector3=a.reach_center()
	var radius:float=a.reach_radius
	var opening:=Athlete.Footwork.remaining_split(a,defense_opening(index))
	var speed:=defense_speed(index)
	var now:float=ball.elapsed+delay
	var best:=INF
	var pick:=[]
	var goal:=Vector3.ZERO
	var limit:float=a.step_limit()
	var attempt:=false
	var central:bool=absf(landing.x-center.x)<Athlete.Footwork.CENTRAL_HALF_WIDTH and a.covers(landing)
	# A manual smash return outside reach already has a direction.
	# A diagonal crossing the body must not cancel the requested step.
	var committed:=index==0 and manual_smash_return() and not close_ball
	var min_drive:=lerpf(.10,.072,defense_urgency(index))
	# Once below playable height, the last sample can still orient a
	# manual rescue. Its minimum travel time runs beyond the point.
	var late_start:bool=index==0 and not assist and not inspecting_split() and not a.footwork.hold_brake()
	for sample in defense_samples:
		var p:Vector3=sample[0]
		var eta:float=sample[2]-now
		if eta<=0. and not (late_start and sample[2]==defense_samples[-1][2]): continue
		var delta:=Athlete.Footwork.flat(p-center)
		var gap:=delta.length()
		# A drive through the torso needs no lunge. Later, compact samples
		# off the centre line must not veto an earlier diagonal pickup.
		if committed and (landing.x-center.x)*delta.x<0.: continue
		if not committed and absf(delta.x)<Athlete.Footwork.CENTRAL_HALF_WIDTH:
			if gap<=minf(.98,radius*.72) and p.y>.50: return false
			if central and a.can_intercept(p,landing,eta): return false
		if gap<.10: continue
		var required:=maxf(0.,gap-radius)
		if required>limit and not committed: continue
		var budget:=clampf((eta-opening-Athlete.Footwork.DRIVE_LOSS)*speed,0.,limit)
		var late:bool=eta<opening+min_drive or required>budget or sample[2]<maxf(reaction+.05,earliest_hit)
		# A manual direction commits the rescue even when late. Automatic
		# planners can still choose an ordinary reach or a longer route.
		if late and (index==1 or (assist and not inspecting_split())): continue
		# A rushed block uses a wider arm reach than a planted drive.
		var reach:=minf(1.34,radius*.91) if fast_return else minf(1.04,radius*.78)
		var stride:=minf(limit,maxf(.12,gap-reach))
		if not late: stride=minf(budget,stride)
		var mark:=center+delta*(stride/gap)
		if absf(mark.x)>3.23 or mark.z*a.side<.36 or mark.z*a.side>7.21: continue
		if index==1 and not return_in_front(p,mark): continue
		var target:=F.drive_height(p) if index==0 and slot==3 else 1.26
		var cost:=.46*absf(p.y-target)+.36*stride+.65*eta+.28*maxf(0.,delta.z*a.side)
		if index==1: cost+=return_penalty(p,mark)
		cost+=.9*maxf(0.,gap-stride-1.13)+route_cost(index,mark,p,eta-opening)
		# On a narrow diagonal, take the shuttle ahead of the hip instead
		# of waiting for it to pass alongside or behind the player.
		cost+=.50*maxf(0.,.74+delta.z*a.side)*(1.-smoothstep(1.30,1.95,absf(delta.x)))
		if late:
			# Keep a spatially possible attempt even when no sample is on
			# time. The movement clock must never speed up to hit this point.
			cost+=10.+maxf(0.,required-budget)+maxf(0.,opening+min_drive-eta)*speed
		if cost<best:
			best=cost
			attempt=late
			pick=sample
			goal=mark
	if pick.is_empty(): return false
	# A fast shuttle may also leave enough time for a shorter, planted
	# interception. Compare on-time options before committing the lunge.
	var spare:float=meet-now-approach_time(a,a.position.distance_to(destination),run_speed(index))
	if index==0 and not committed and spare>opening+.12 and meet<=pick[2]+.12 and a.inside_radius(intercept-destination):
		var run_cost:=route_cost(index,destination,intercept,meet-now-opening)
		var lunge_cost:=route_cost(index,goal,pick[0],pick[2]-now-opening)
		if run_cost<lunge_cost and intercept.y>=pick[0].y-.12: return false
	set_contact(pick)
	destination=goal
	round_head=false
	planned_hand=BACKHAND if (intercept.x-center.x)*a.side<0. else FOREHAND
	a.hand=planned_hand
	a.footwork=Athlete.Footwork.new()
	a.footwork.begin_defense(a,intercept,goal,meet-now,opening,speed,min_drive,incoming_smash)
	meet=maxf(meet,now+a.footwork.impact_at)
	a.approaching=true
	a.target=a.to_local(intercept)
	a.time_to=meet-now
	if index==0:
		route_start=center
		route_name="一步接球"
		approach_options.clear()
		foot_phase=FootPhase.SPLIT
	return true

func try_dive(running:=false)->bool:
	if not assist and not dive_requested: return false
	if not low_rescue or close_ball or jump_order or inspecting_split(): return false
	var a=players[0]
	if a.dive!=null or landing_jump(a) or waiting_to_land: return false
	var support:=""
	var split:=defense_opening(0)
	if running:
		if wrong_step!=null or a.jump_active or a.adjustment!=null: return false
		support=Athlete.Dive.support_foot(a,not assist)
		if support.is_empty(): return false
		split=0.
	elif not assist:
		split=a.footwork.split_time-a.footwork.age
		if split<=0.: return false
	var drive:=Athlete.Dive.Drive.new(a,support,run_speed(0))
	var pick:=Athlete.Dive.pick(self,running,split,not assist,drive)
	if pick.is_empty(): return false
	dive_requested=false
	if slot>=0 and slot not in [2,3]: clear_choice(true)
	set_contact(pick)
	a.dive=Athlete.Dive.new(a,intercept,meet-ball.elapsed-delay,split,support,drive)
	plan_timing()
	route_start=a.position
	destination=a.position+a.dive.offset
	route_name="鱼跃 · K / L"
	round_head=false
	planned_hand=BACKHAND if a.dive.axis.x<-.2 else FOREHAND
	a.dive.face_incoming(expected_velocity,planned_hand)
	if locked_hand!=0: locked_hand=planned_hand
	a.hand=planned_hand
	foot_phase=FootPhase.TRAVEL if running else FootPhase.SPLIT
	return true

func player_shot(p:Vector3,v:Vector3)->int:
	if players[0].dive!=null and not players[0].dive.struck:
		return F.DRIVE if slot==3 else F.BLOCK
	if standing_block: return F.BLOCK
	# Keep the drive on a level feed. A low pickup or a tapped midcourt
	# push needs the open block face instead of a flat drive into the tape.
	if slot==3 and not one_step_return(0) and not jump_order:
		var counter:=incoming_drive and p.y>=1.18
		if not counter and (p.y<F.tape(p.x)-.20 or (p.z<=4.2 and power<.20 and p.y<=F.drive_height(p))):
			return F.BLOCK
	return F.choose(maxi(0,slot),p,v)

func begin_route(index:int,landing_target:=false,ground_only:=false):
	if multi and index==1:
		multi.plan_coach(self)
		return
	var a=players[index]
	if index==0 and assist and not landing_target and try_dive(): return
	if not landing_target and try_defense(index): return
	var delta:Vector3=Athlete.Footwork.flat(landing-a.reach_center())*a.side
	var jumping:=delta.x>0.
	var candidate:=[]
	if index==0:
		route_start=a.position
		route_name=""
		approach_options.clear()
	# Start on the ground. The shot selection may convert this same
	# approach to a China jump without a separate jump command.
	var skip_special:=ground_only or (index==0 and (jump_order or jumping))
	if not landing_target and a.position.y<=.001 and a.hand==FOREHAND and delta.z>.30 and not Athlete.Footwork.is_lateral(delta.x,delta.z):
		if not skip_special and (jumping or delta.x>=-ROUND_HEAD_LIMIT):
			candidate=rear_sample(a,jumping)
	if landing_target:
		# A frozen reach drill tests coverage of the landing, not an earlier hit.
		intercept=landing
		destination=reach_mark(a,intercept)
		expected_velocity=Vector3.ZERO
	elif candidate.is_empty() and not (index==0 and jump_order):
		plan_running_contact(index)
	elif not candidate.is_empty():
		round_head=not jumping
		if index==0: route_name="马来步"
		intercept=candidate[0]
		expected_velocity=candidate[1]
		meet=candidate[2]
		destination=candidate[3]
	var eta:float=meet-ball.elapsed-delay
	if index==1 and meet>=9.: return
	if landing_target:
		# The frozen net drill starts the swing only after the plant.
		# Keep the preparation window used by play_drill_shot().
		if drill_number in [1,2] and not candidates.is_empty():
			var last_contact:float=candidates[-1][2]-ball.elapsed-delay
			eta=minf(eta,last_contact-.135-.025)
		eta=maxf(eta,a.position.distance_to(destination)/run_speed(index)+.19)
	var pad:=not candidate.is_empty() and not jumping
	a.plan_footwork(landing,intercept,destination,reaction,eta,run_speed(index),expected_velocity.length(),pad,a.footwork.struck)
	if index==0:
		for choice in approach_options:
			if choice.get("chosen",false):
				choice.run=a.footwork.drive_start+a.footwork.lead_time
				choice.need=choice.run+(Athlete.Footwork.preparation(intercept.y,expected_velocity.length()) if choice.mode!=2 else .018)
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
		# Direction alone plays the teaching clear. Keep the opening gap
		# for a later Space request, even if the player is already moving.
		rear_gap=Athlete.Footwork.flat(landing-a.reach_center())
		rear_straight=false
		slot=F.HIGH_CLEAR_SLOT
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
		if rear: refine_clear_contact()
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
		if hold and key==KEY_7 and not technique: feed=DrillFeed.REAR_OR_FRONT
		split_feed(key-KEY_1,feed)
		return true
	if not showing_drill(): return false
	if foot_phase==FootPhase.WAIT and malay_drill() and wrong_step==null:
		# Keep the original Shift+7, W front defense shortcut. Select
		# the feed before a direction commits the first split.
		if drill_feed==DrillFeed.REAR_OR_FRONT and key in [KEY_W,KEY_UP]:
			split_feed(MALAY_DRILL-1,DrillFeed.DIAGONAL)
	var can_combine:=defense_drill or live_net_drill()
	if foot_phase==FootPhase.WAIT and can_combine and key in SLOTS and key!=KEY_SPACE:
		remember_start(key)
		return true
	if key in STEER_KEYS or ARROW_AIM.has(key):
		var teaching_clear:=malay_drill() and drill_charge_key!=0
		if receiver==0 and (jump_order or (drill_playing and aiming() and not teaching_clear)): return false
		if foot_phase==FootPhase.WAIT:
			steer_keys[key]=0.
			var stroke:=start_key
			var held:=start_age
			var split_only_held:=hold and stroke!=HIGH_CLEAR_KEY
			read_direction(key,split_only_held)
			if on_route() and not split_only_held and can_combine:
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
	# Both rear drills use the same shot selection and charge. Space
	# only requests takeoff and must not take over the held stroke key.
	if overhead_drill() and drill_playing and receiver==0 and key in SLOTS: return false
	# The direction already chose the feet and started the flight.
	# A stroke changes the arm and charge only, even on the same tick.
	if key in SLOTS and receiver==0 and on_route() and not players[0].footwork.split_only:
		if defense_drill or (live_net_drill() and foot_phase!=FootPhase.PLANTED):
			drill_playing=true
			begin_charge(1 if live_net_drill() and key==KEY_SPACE else SLOTS.find(key))
			drill_charge_key=key
			return true
	if not inspecting_split():
		if overhead_drill() and receiver==0 and key in [KEY_SPACE,KEY_J,HIGH_CLEAR_KEY]:
			if key!=KEY_SPACE:
				slot=SLOTS.find(key)
				selected=player_shot(intercept,expected_velocity)
			charge_drill(key)
		return key in SLOTS or key==KEY_BACKSPACE
	var w=players[0].footwork
	if foot_phase!=FootPhase.WAIT and not w.split_only and ((w.rear_forehand and key in [KEY_SPACE,KEY_J,HIGH_CLEAR_KEY]) or (w.net and key in SLOTS)):
		drill_choice=key
		charge_drill(key)
		return true
	if key==KEY_SPACE and foot_phase==FootPhase.PLANTED:
		reset()
		return true
	return key in SLOTS or key==KEY_BACKSPACE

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

# A replay shares its match's panel toggle. Menu controls stay accessible.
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
	if multi.mode==MultiBall.MENU and controller.in_use:
		if key==KEY_ENTER:
			start_multi(multi.menu_pick)
			return true
		if key==KEY_BACKSPACE:
			split_only=false
			reset(true)
			return true
		if key in STEER_KEYS:
			var move:Vector3=MOVE_AXIS[key]
			if move.x!=0.: multi.menu_pick+=1 if multi.menu_pick%2 else -1
			else: multi.menu_pick=1+posmod(multi.menu_pick-1+int(move.z)*2,8)
			hud.queue_redraw()
			return true
	if key>=KEY_1 and key<=KEY_8:
		start_multi(key-KEY_1+1,multi.fixed_side)
		return true
	if key==KEY_R:
		if multi.mode!=MultiBall.MENU: start_multi(multi.mode,multi.fixed_side)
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
		if multi.mode!=MultiBall.MENU: press_direction(key)
		return true
	return key in SLOTS

func _input(event):
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		var events:=controller.translate(event,self)
		if not events.is_empty() or controller.stick.length()>Controller.DEAD_ZONE:
			show_controller(true)
		for press in events: handle_input(press)
		return
	if event is InputEventKey or event is InputEventMouseButton:
		show_controller(false)
	handle_input(event)

func handle_input(event):
	if replay.scrubbing and event is InputEventKey and event.pressed:
		replay.scrubbing=false
	if event is InputEventKey and event.pressed and not event.echo and event.alt_pressed and event.keycode in [KEY_ENTER,KEY_KP_ENTER]:
		var w=get_window()
		w.mode=Window.MODE_WINDOWED if w.mode==Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
		return
	# A timeline drag can cross the camera and settings buttons.
	if replay.active and not settings.opened and not panels_hidden() and event is InputEventMouse:
		if hud.replay_pointer(event): return
	if settings.visible and settings.handle(event): return
	if menu and menu.visible:
		menu.handle(event)
		return
	if multi and multi.mode==MultiBall.MENU and not pause:
		if multi.from_menu and event is InputEventKey and event.pressed and not event.echo:
			if event.keycode in [KEY_ESCAPE,KEY_BACKSPACE]:
				menu.open_home(-1 if menu.page==Menu.HOME else Menu.Drill.MULTI)
				return
			if event.keycode==KEY_G: return
		if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
			if multi.from_menu and hud.TRAINING_BACK.has_point(event.position):
				menu.open_home(-1 if menu.page==Menu.HOME else Menu.Drill.MULTI)
				return
			var pick:int=hud.training_pick(event.position)
			if pick: start_multi(pick)
			return
	if not pause and arena.camera_input(self,event): return
	court_input(event)

func court_input(event):
	if not event is InputEventKey: return
	if replay.active and event.pressed and event.keycode in [KEY_LEFT,KEY_RIGHT]:
		replay.seek_frame(self,replay.cursor+(-1 if event.keycode==KEY_LEFT else 1))
		return
	if event.echo: return
	var key=event.physical_keycode if event.physical_keycode in STEER_KEYS or event.physical_keycode==KEY_E else event.keycode
	if not event.pressed:
		key &= ~KEY_MASK_SHIFT
		if key==KEY_E and not on_route(): dive_requested=false
		if key==(start_key & ~KEY_MASK_SHIFT):
			if manual_smash_return() and key in SLOTS: start_released=start_age
			else: start_key=0
		steer_keys.erase(key)
		if charging and key==charge_key():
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
		elif key in [KEY_ENTER,KEY_KP_ENTER]: replay.toggle(self)
		elif key==KEY_R: replay.begin(self)
		return
	if phase==OVER and key==KEY_R and not event.shift_pressed:
		if not pause: replay.begin(self)
		return
	if pause and key==KEY_H and menu:
		menu.open_home()
		return
	if key in [KEY_ESCAPE,KEY_P]:
		dive_requested=false
		start_key=0
		rear_direction=false
		steer_keys.clear()
		pause=not pause
		return
	if key in [KEY_EQUAL,KEY_PLUS,KEY_MINUS,KEY_0] and not event.alt_pressed:
		change_audio_lead(key)
		return
	if not pause and split_only and controller.in_use and key in [KEY_PAGEUP,KEY_PAGEDOWN]:
		var current:=multi.mode if multi else drill_number
		key=KEY_1+posmod(current-1+(-1 if key==KEY_PAGEUP else 1),8)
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
	if phase==PLAY and key==KEY_J and event.shift_pressed: key=HIGH_CLEAR_KEY
	if split_input(key,event.shift_pressed,event.ctrl_pressed): return
	# A pad dive needs a launched step and a legal low stroke. Request it
	# before selecting that stroke so the new intercept is used for aiming.
	var pad_dive:bool=controller.in_use and event.shift_pressed and key in [KEY_K,KEY_L] and (on_route() or waiting_to_land)
	if key==KEY_E or pad_dive:
		# E can overlap the direction key but cannot start the feet. Once
		# moving, remember a tap until a loaded foot can make the push.
		if not assist and phase==PLAY and receiver==0 and low_rescue and not close_ball \
				and not inspecting_split() and wrong_step==null and players[0].dive==null:
			dive_requested=true
			if foot_phase==FootPhase.SPLIT: try_dive()
		if key==KEY_E: return
	if key in [KEY_1,KEY_2,KEY_3]:
		start_key=0
		choose_timing(key-KEY_1)
		return
	if key in STEER_KEYS or ARROW_AIM.has(key):
		if phase==PLAY or (phase==READY and server==0):
			if phase==PLAY and receiver==0 and slot<0 and wrong_step==null and not inspecting_split() and not rear_direction:
				rear_direction=rear_opening_key(key)
				if rear_direction:
					rear_gap=Athlete.Footwork.flat(landing-players[0].reach_center())
					# Choose the jump from the feed, even when S starts a diagonal.
					rear_straight=absf(rear_gap.x)<=REAR_CENTER_TOLERANCE
			if phase==PLAY and receiver==0 and foot_phase==FootPhase.WAIT and not aiming():
				if (wrong_step!=null or queued_wrong_key!=0 or waiting_stationary) and matches_landing(key):
					start_key=0
					steer_keys.clear()
					read_direction(key)
					return
				if start_key in SLOTS and not jump_order and not rear_opening_key() and (not close_ball or not defense_samples.is_empty()):
					var pending:=start_key
					var released:=start_released>=0.
					var held:=start_released if released else start_age
					start_key=0
					press_direction(key)
					read_direction(key)
					if wrong_step==null and queued_wrong_key==0: steer_keys.erase(key)
					begin_charge(SLOTS.find(pending))
					if slot<0: return
					power=held/CHARGE_SECONDS
					charging=not released
					return
				if wrong_step!=null and not assist:
					press_direction(key)
					read_direction(key)
					return
			press_direction(key)
			if aiming():
				start_key=0
				adjust_angle(key,0.0)
			elif phase==PLAY and receiver==0 and foot_phase==FootPhase.WAIT:
				read_direction(key)
				if on_route() or (assist and close_ball) or (not close_ball and waiting_to_land and queued_wrong_key==0):
					steer_keys.erase(key)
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
	if key==KEY_M and not tour: settings.toggle(2)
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
			if standing_block and key not in [KEY_K,KEY_L]: clear_choice()
			var buffer_block:bool=reading_return and manual_smash_return() and key in [KEY_K,KEY_L]
			if unstarted_ball() and not buffer_block and not select_standing_block(SLOTS.find(key)):
				if rear_opening_key(): return
				# Accept a reversed chord without locking a stationary stroke.
				remember_start(key)
				return
			# Once a stroke is accepted, even a fast follow-up direction aims.
			var close_start:=not assist and receiver==0 and close_ball and slot<0 and not defense_samples.is_empty() \
				and not jump_order and not waiting_to_land and players[0].adjustment==null
			if close_start and not on_route() and wrong_step==null: select_standing_block(SLOTS.find(key))
			start_key=0
			begin_charge(SLOTS.find(key))
		elif receiver==0 and rear_chord and slot>0 and not overhead_drill():
			rear_takeoff=true
			resolve_jump()
		elif receiver==0 and close_ball and wrong_step==null and (slot>0 or not rear_direction):
			close_jump=true
			resolve_jump()
		elif overhead_drill() and receiver==0 and not jump_order:
			if china_drill():
				request_jump()
			elif slot>0 and drill_charge_key==0:
				rear_chord=true
				request_jump(true)
				if not jump_order:
					rear_chord=false
					jump_hint="起跳过晚"

func adjust_angle(key:int,held_delta:float):
	if ARROW_AIM.has(key):
		if steer_keys.has(ARROW_AIM[key]): return
		key=ARROW_AIM[key]
	# The key-down edge also catches taps shorter than one physics tick.
	var step:float=TAP_STEP*players[0].precision_step() if held_delta==0 else held_delta*3.2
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
	# A rear jump fixes the horizontal contact at takeoff. Use the same
	# apex for aim and impact, without adding a running stride in the air
	# or the fraction of a movement tick beyond shuttle contact.
	if manual_jump_attack(index) and (a.footwork.china_jump or a.footwork.malay_jump) and p.is_equal_approx(intercept):
		var apex_mark:=destination
		if a.footwork.malay_jump:
			apex_mark+=a.footwork.malay_velocity*sqrt(2.*jump_height/JUMP_G)
		var shift:=Athlete.Footwork.flat(apex_mark-a.position)
		var offset:Vector3=p-apex_mark-a.plant_offset(p-shift,landing-shift,Vector3.ZERO)
		return Vector2(offset.x,offset.z)
	var eta:float=meet-ball.elapsed-delay if preview else 0.
	if eta<=0.:
		var gap:Vector3=(p-a.reach_center())*a.side
		return Vector2(gap.x,gap.z)
	if a.footwork.defense and a.footwork.active and not a.footwork.struck:
		return Vector2(p.x-destination.x,p.z-destination.z)*a.side
	# Express the future contact and landing in the current stance so the
	# same weight transfer is used for preview and reach planning.
	var travel:=Vector3.ZERO
	if a.jump_active:
		travel=a.jump_velocity*minf(eta,maxf(0.,a.jump_duration-a.launch_time))
	elif index==0 and jump_order and not a.footwork.china_jump:
		var rise:=sqrt(2.*jump_height/JUMP_G)
		if on_route():
			travel=Athlete.Footwork.flat(destination-a.position).limit_length(run_speed(0)*maxf(0.,eta-rise))
		travel+=a.takeoff_velocity(p,a.position+travel,rise,slot==4)*rise
	elif index==1 or on_route():
		travel=Athlete.Footwork.flat(destination-a.position).limit_length(run_speed(index)*eta)
	var local:Vector3=a.contact_offset(p,landing,eta,travel)
	return Vector2(local.x,local.z)

func shot_direction(index:int,p:Vector3,kind:int,steer:float,depth:float,preview:bool,speed:=0.,strength:=.5)->Vector3:
	var a=players[index]
	if multi:
		if index==1: return multi.feed_velocity(p).normalized()
		if not jump_order and multi.guided(kind): return multi.control_velocity(p,steer,strength,kind).normalized()
	var jump:bool=jump_order if index==0 else a.footwork.china_jump
	var offset:=contact_offset(index,p,preview) if kind<F.SERVE else Vector2.ZERO
	var defensive:=one_step_return(index) or (index==0 and kind in [F.BLOCK,F.DRIVE])
	var player_j:=index==0 and (kind==F.LIFT or slot==F.HIGH_CLEAR_SLOT)
	var axis:=F.direction(p,kind,a.side,steer,depth,jump and (preview or a.position.y>.12),offset,speed,defensive,strength,manual_jump_attack(index),player_j)
	if index==1 and incoming_smash and fast_return and kind==F.BLOCK:
		# Under pressure the face opens beyond a deliberate depth input.
		# Rotate along the flight plane without adding rebound energy.
		var room:=maxf(0.,deg_to_rad(65.)-asin(clampf(axis.y,-1.,1.)))
		axis=axis.rotated(axis.cross(Vector3.UP).normalized(),minf(room,.38*depth*depth))
	if kind==F.SERVE:
		# Keep the pre-existing target lane at the rear service line
		# even though the high serve now leaves farther to the right.
		var offset_x:=Stroke.SERVE_CONTACT.x-SHORT_CONTACT.x
		axis=axis.rotated(Vector3.UP,atan2(offset_x,absf(p.z)+5.94))
	return axis

func stroke_flight(index:int,origin:Vector3,kind:int,strength:float,steer:float,depth:float,preview:bool,hand:=0):
	strength=minf(strength,charge_limit(index))
	if multi:
		if index==1: return F.new(origin,multi.feed_velocity(origin))
		if not jump_order and multi.guided(kind): return F.new(origin,multi.control_velocity(origin,steer,strength,kind),multi.control_cut(kind,strength))
	if hand==0: hand=locked_hand if index==0 and locked_hand!=0 else planned_hand
	var speed:=stroke_speed(index,kind,strength,hand,origin,steer)
	var axis:=shot_direction(index,origin,kind,steer,depth,preview,speed,strength)
	return F.new(origin,axis*speed,strength if kind==F.SLICE else 0.)

func player_flight(origin:Vector3,kind:int,strength:float):
	return stroke_flight(0,origin,kind,strength,aim,depth_aim,true)

func update_aim_preview(dt:float):
	# A preselected shot has no contact point until the AI has returned.
	if not aiming() or (phase==PLAY and (reading_return or receiver!=0 or meet<maxf(earliest_hit,ball.elapsed))):
		aim_path.clear()
		return
	var dive=players[0].dive
	if dive!=null and (dive.target.distance_to(intercept)>=dive.CONTACT_RADIUS or dive.impact-dive.age>meet-ball.elapsed-delay+.001):
		aim_path.clear()
		return
	preview_wait-=dt
	if preview_wait>0: return
	preview_wait=1.0/30
	var serving:=phase==READY
	var origin:Vector3=ball.p if serving else intercept
	var kind:=player_shot(intercept,expected_velocity)
	var strength:=power
	if serving:
		kind=F.SHORT if (serve_short if serve_clock>=0 else slot==2) else F.SERVE
		origin=players[server].to_global(SHORT_CONTACT if kind==F.SHORT else Stroke.SERVE_CONTACT)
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
	if not serve_short:
		serve_clock=Stroke.SERVE_SWING+Stroke.SERVE_DRAW*(1.-players[server].serve_draw)
		serve_release=ball.p

func serve(short_serve:bool,force_ratio:=.5):
	var short_ball:=short_serve if server==0 else random.randf()<.43
	fire(server,F.SHORT if short_ball else F.SERVE,1,force_ratio)

func fire(index:int,kind:int,h:int,force_ratio:float,steer:=0.,depth:=0.):
	if index==1: drill_number=0
	var a=players[index]
	var origin:Vector3=ball.p
	var effort_ratio:=force_ratio
	force_ratio=minf(force_ratio,charge_limit(index))
	var outgoing=stroke_flight(index,origin,kind,force_ratio,aim if index==0 else steer,depth_aim if index==0 else depth,false,h)
	# Charge the stroke after launch so a preview never pays for a swing.
	spend(index,Stamina.shot_cost(kind,effort_ratio))
	a.conditioning(Stamina.fatigue(stamina_ratio(index)))
	var vector:Vector3=outgoing.v
	if multi: multi.after_stroke(self,index,kind)
	last_power=force_ratio if index==0 and (slot>0 or drill_charge_key!=0) else -1.0
	if recording: print("DEMO ",timer," ",index," ",F.NAMES[kind]," ",origin," ",vector.length()*3.6)
	last_jump=(jump_order if index==0 else a.footwork.china_jump) and a.position.y>.12
	if index==0: jump_order=false
	a.strike(origin,h,kind,force_ratio,vector)
	if a.dive!=null: a.dive.struck=true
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
	# Release aim at our contact. Recovery requires its own direction press.
	if index==0: clear_choice()
	preview_wait=0
	plan(kind)

func stance_for(a)->int:
	var travel:=Vector3.ZERO
	var center:Vector3=a.reach_center()
	# Judge a right adjustment from the original plant. Crossing under a
	# high shuttle by a few centimetres must not reverse the preparation.
	if a.side>0 and not assist and close_ball and a.adjustment!=null:
		var step=a.adjustment
		if step.right_step and landing.x>step.origin.x:
			if step.overhead_hand!=0: return step.overhead_hand
			if meet<9. and intercept.y>1.80 and defense_samples.is_empty(): return FOREHAND
		if step.right_step and landing.x<step.origin.x+step.offset.x-.08:
			return BACKHAND
		# Choose the turn from the same support as manual_intercept.
		# Otherwise a left step can start a backhand, then cross the
		# overhead boundary while the feet are still turning away.
		if step.malay:
			center=step.origin+step.offset
			travel=center-a.position
	var dx:float=(landing.x-center.x)*a.side
	if dx>=0.: return FOREHAND
	if dx < -ROUND_HEAD_LIMIT: return BACKHAND
	# Test the remaining incoming path, not its apex on the opponent's side.
	# A low left drive still needs the backhand. Once locked, never reclassify.
	var first:=maxf(reaction+.05,ball.elapsed+delay+(FORWARD_SWING if slot>=0 else F.DT))
	var dz:float=(landing.z-center.z)*a.side
	var left_rear:=dz>0. and not Athlete.Footwork.is_lateral(dx,dz)
	if a.side<0 and not left_rear: return BACKHAND
	for sample in candidates:
		var p:Vector3=sample[0]
		if sample[2]<first or p.y<=1.80: continue
		# A left rear overhead needs time to pad, turn and get under the shuttle.
		# The last reachable high sample is the deadline, not the landing time.
		if left_rear:
			var distance:=Athlete.Footwork.flat(p-a.position-travel).length()
			var run_time:=maxf(0.,distance-.62)/run_speed(receiver)
			var available:float=sample[2]-ball.elapsed-delay
			var setup:float=Athlete.Footwork.split_duration(available,run_time)*a.reaction_scale()+.085
			if available<setup+run_time: continue
		# The player can still run until shot selection freezes manual travel.
		if a.side>0 and not on_route() and (not assist or close_ball) and (slot>=0 or not left_rear) and not a.can_intercept(p,landing,sample[2]-ball.elapsed,travel): continue
		return FOREHAND
	return BACKHAND

func wants_round_head(a,h:int)->bool:
	if h==FOREHAND and a.side>0 and not assist and close_ball and a.adjustment!=null:
		var step=a.adjustment
		if (step.right_step or step.malay) and step.overhead_hand==FOREHAND:
			return landing.x<step.origin.x+step.offset.x
	return h==FOREHAND and (landing.x-a.reach_center().x)*a.side<0.

# A diagonal feed accepts either correct component, just like a single press.
func matches_landing(key:int)->bool:
	var delta:Vector3=landing-players[0].reach_center()
	if rear_opening_key(key): return true
	return Athlete.Footwork.start_axes(delta).dot(MOVE_AXIS[ARROW_AIM.get(key,key)])>0.

func rear_opening_key(key:=0)->bool:
	if rear_points.is_empty(): return false
	var gap:=Athlete.Footwork.flat(landing-players[0].reach_center())
	if gap.z<=.001: return false
	if key==0: return true
	var axis:Vector3=MOVE_AXIS[ARROW_AIM.get(key,key)]
	return axis.z>0. or axis.x*gap.x>REAR_CENTER_TOLERANCE

func read_direction(key:int,hold:=false):
	return_requested=false
	var correct:=matches_landing(key)
	if not assist and close_ball and wrong_step==null and not inspecting_split():
		# Inside reach the player chooses which side of the shuttle to take.
		correct=true
		close_direction=movement_keys().normalized() if steer_keys.has(key) else MOVE_AXIS[ARROW_AIM.get(key,key)]
		if players[0].adjustment!=null:
			adjust_close(players[0],false)
			return
	if awaiting_direction and correct and wrong_step==null and not waiting_to_land:
		start_approach()
		return
	if waiting_to_land:
		if waiting_stationary and correct: waiting_stationary=false
		if queued_wrong_key==0 or not correct: return
		queued_wrong_key=0
		waiting_to_land=false
	var a=players[0]
	# During a held return the player may have run past the old centre.
	# Read braking and direction at the new key press, not at opponent contact.
	if not reading_return and not awaiting_direction and wrong_step==null and not assist and not inspecting_split() and a.footwork.struck and a.struck_kind<F.SERVE:
		var target:Vector3=landing if correct else a.reach_center()+MOVE_AXIS[ARROW_AIM.get(key,key)]
		a.footwork.plan_restart(a,target)
	if correct:
		if wrong_step!=null:
			if correction_key==0 or (correction_key>0 and not matches_landing(correction_key)):
				correction_key=key
				correction_hold=hold
		elif inspecting_split():
			steer_keys.clear()
			start_drill(hold,key)
		else:
			start_approach()
		return
	if wrong_step!=null:
		# Two simultaneous wrong axes belong to the same opening step.
		if assist or inspecting_split(): return
		if wrong_step.age<minf(START_CHORD,wrong_step.split_time) and movement_keys().length_squared()>1.:
			begin_misread(key,hold)
		elif correction_key==0 and wrong_step.direction.dot(MOVE_AXIS[ARROW_AIM.get(key,key)])<.999:
			# The new direction may itself be another misread. Finish the
			# current step before reading it from the new support position.
			correction_key=key
		return
	if needs_support(0):
		queued_wrong_key=key
		waiting_to_land=true
		return
	begin_misread(key,hold)

func begin_misread(key:int,hold:bool):
	dive_requested=false
	awaiting_direction=false
	close_ball=false
	close_direction=Vector3.ZERO
	var a=players[0]
	a.adjustment=null
	wrong_step=Athlete.Footwork.new()
	var axis:Vector3=MOVE_AXIS[ARROW_AIM.get(key,key)]
	var room:=-1.
	if not assist and not inspecting_split():
		var held:=movement_keys()
		if held.length_squared()>1. and held.dot(axis)>0.: axis=held.normalized()
		room=movement_room(a.position,axis)
	wrong_step.begin_wrong_step(a,axis,room)
	if a.footwork.hold_brake(): wrong_step.replant_split()
	if not assist and not inspecting_split() and not defense_samples.is_empty():
		wrong_step.split_time=defense_opening(0)
		wrong_step.drive_start=wrong_step.split_time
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
	var held:=correction_key==0 and movement_keys().dot(w.direction)>0.
	var room:float=movement_room(a.position,w.direction) if w.pattern!=Athlete.Footwork.DIRECT else a.position.distance_to(manual_mark(a.position,w.direction))
	var settled:=w.advance_wrong_step(a,dt,held,landing-a.reach_center(),run_speed(0),room)
	if locked_hand==0 and not inspecting_split():
		var hand:=stance_for(a)
		if hand!=planned_hand or wants_round_head(a,hand)!=round_head: plan_stance(hand)
	if not settled: return
	wrong_step=null
	a.approaching=false
	if not inspecting_split():
		var held_turn:=steer_keys.has(correction_key)
		steer_keys.clear()
		close_ball=a.covers(landing)
		if (assist or not close_ball) and w.hold_brake() and correction_key>0 and not matches_landing(correction_key):
			if held_turn: steer_keys[correction_key]=0.
			begin_misread(correction_key,false)
			return
	if correction_key!=0:
		if inspecting_split():
			var down:=steer_keys.has(correction_key)
			steer_keys.clear()
			start_drill(correction_hold,correction_key if down else 0)
		else:
			if close_ball and correction_key>0 and w.hold_brake():
				close_direction=MOVE_AXIS[ARROW_AIM.get(correction_key,correction_key)]
			start_approach()
		if not w.hold_brake() and a.footwork!=w and a.footwork.active:
			a.footwork.replant_split()
	if not inspecting_split() and slot>=0:
		if locked_hand==0: lock_stance()
		if unstarted_ball():
			clear_choice()
			return
		if not on_route():
			manual_intercept()
			plan_timing()
		resolve_jump()

func manual_mark(origin:Vector3,axis:Vector3)->Vector3:
	var mark:=origin+axis
	mark.x=clampf(mark.x,-3.23,3.23)
	mark.z=clampf(mark.z,.36,7.21)
	return mark

func movement_room(origin:Vector3,axis:Vector3)->float:
	# A diagonal stops at the first court boundary it meets.
	var span:=manual_mark(origin,axis*10.)-origin
	var width:=span.x/axis.x if axis.x!=0. else INF
	var depth:=span.z/axis.z if axis.z!=0. else INF
	return maxf(0.,minf(width,depth))

func movement_keys()->Vector3:
	var keys:=Vector3.ZERO
	for arrow in ARROW_AIM:
		if not (steer_keys.has(arrow) or steer_keys.has(ARROW_AIM[arrow])): continue
		keys+=MOVE_AXIS[ARROW_AIM[arrow]]
	return keys

func wait_for_standing_shot():
	waiting_to_land=true
	waiting_stationary=true

func unstarted_ball()->bool:
	return phase==PLAY and receiver==0 and not close_ball and not standing_block and not on_route() and not waiting_to_land and wrong_step==null and (not split_only or multi!=null)

# A long smash can cross the strings well before reaching its floor mark.
# Use the supported stance, without granting a running stride or allowing
# a late swing to intercept a sample already behind the player.
func standing_block_sample()->Array:
	if not manual_smash_return() or needs_support(0): return []
	var a=players[0]
	var now:float=ball.elapsed+delay
	var first:=maxf(now+FORWARD_SWING,reaction+.05)
	var center:Vector3=a.reach_center()
	var best:=INF
	var pick:Array=[]
	for sample in defense_samples:
		if sample[2]<first: continue
		var p:Vector3=sample[0]
		var delta:=p-center
		if delta.z>0. or p.z>a.position.z: break
		# Estimate the racket's reach from a lowered shoulder. Available
		# horizontal reach shrinks for a high or very low interception.
		delta.y-=a.height_m*.62
		if delta.length()>a.reach_radius or not a.can_intercept(p,landing,sample[2]-now): continue
		var cost:=absf(delta.z+.77)+.35*absf(delta.y)
		if cost<best:
			best=cost
			pick=sample
	return pick

func select_standing_block(which:int)->bool:
	if which not in [2,3]: return false
	var pick:=standing_block_sample()
	if pick.is_empty(): return false
	var a=players[0]
	standing_block=true
	earliest_hit=maxf(ball.elapsed+delay+FORWARD_SWING,reaction+.05)
	planned_hand=BACKHAND if pick[0].x<a.reach_center().x else FOREHAND
	locked_hand=planned_hand
	a.hand=planned_hand
	round_head=false
	destination=a.position
	set_contact(pick)
	return true

func on_route()->bool:
	return foot_phase in [FootPhase.SPLIT,FootPhase.TRAVEL,FootPhase.PLANTED]

func close_stride(a,origin:Vector3,direction:Vector3)->Vector3:
	var stride:=Athlete.Footwork.Adjustment.manual_stride(a,absf(direction.z)>.55)
	# Skilled players can place a shorter adjustment without changing gait.
	stride=minf(a.step_limit(),stride*lerpf(1.,a.precision_step(),.28))
	var travel:=direction*stride
	# Fit one step to the contact. A slightly left high shuttle can
	# already be taken around the head without moving the base.
	if meet<9. and defense_samples.is_empty():
		var relative:=intercept-origin
		var target:=contact_stance(intercept,FOREHAND,1)-origin
		if direction.x<=0. and direction.z>=0.:
			if intercept.y>1.80 and relative.z<-.12 and relative.z>-.75 and (
					absf(target.x)<.19 or (relative.x<-.15 and relative.x>-.43)):
				return Vector3.ZERO
			travel.x=minf(0.,target.x)
			travel.z=maxf(0.,target.z)
			if direction.z==0.: travel.z=minf(travel.z,stride*.65)
			if direction.x==0.: travel.x=maxf(travel.x,-stride*.72)
		elif direction.x>0. and direction.z==0.:
			if intercept.y>1.80 and landing.x>origin.x:
				# Keep a half-step under a close overhead. Open the stride
				# only if the shuttle is still wide of the racket shoulder.
				var half_step:=stride*.52
				travel.x=clampf(relative.x-.28,half_step,stride)
			else:
				travel.x=maxf(0.,relative.x+STANCE_GAP)
		elif direction.x==0. and direction.z<0.:
			travel.z=minf(0.,target.z)
		travel=travel.limit_length(stride)
	var step:=manual_mark(origin,travel)-origin
	# Leave a margin for weight transfer. At the rim a diagonal can
	# follow the circle, but a straight outward press must not reverse.
	var gap:=Athlete.Footwork.flat(landing-origin)
	step=gap+(step-gap).limit_length(a.reach_radius-.03)
	step=manual_mark(origin,step)-origin
	return step if step.dot(direction)>=.02 else Vector3.ZERO

func adjust_close(a,from_brake:bool):
	if assist or jump_order: return
	var previous=a.adjustment
	# Combine keys before lift-off. Later changes wait for both shoes to land.
	if previous!=null and previous.age>0. and previous.age<previous.duration: return
	var direction:=close_direction
	close_direction=Vector3.ZERO
	if direction.is_zero_approx():
		if previous!=null and previous.age==0. and previous.duration>0.: a.adjustment=null
		return
	var step:=close_stride(a,a.position,direction)
	var high:=intercept.y>1.80 and meet<9. and defense_samples.is_empty()
	var pivot:=high and direction.x<=0. and direction.z>=0.
	var right:=direction.x>0. and direction.z==0.
	if step.is_zero_approx() and not from_brake and not high: return
	var budget:float=meet-ball.elapsed-delay-.08
	# Keep the planted backhand if there is no time to turn back and
	# release the overhead. Do not start a turn that the swing cuts off.
	if pivot and a.pivot>.5 and budget<Athlete.Footwork.Adjustment.BACKHAND_RETURN: return
	# A short block and the receiving step can happen together. The
	# forward swing already sets a lower bound on time to contact.
	var quick:=not defense_samples.is_empty() and (budget<.15 or meet>=9.)
	if quick: budget=FORWARD_SWING if meet>=9. else maxf(FORWARD_SWING,meet-ball.elapsed-delay)
	# Even without time for a step, keep the planted feet after braking.
	if budget>.06 or from_brake:
		var stride:=Athlete.Footwork.Adjustment.new(a,step,direction,budget,run_speed(0),quick,pivot)
		a.adjustment=stride
		if high and budget>=.16 and not stride.quick:
			stride.right_step=right
			stride.overhead_hand=stance_for(a)
			stride.duration=minf(budget,maxf(stride.duration,.32 if stride.overhead_hand<0 else .255))
			if stride.overhead_hand<0:
				stride.set_backhand()

# Assistance supplies the start signal only. A manual tap or drill uses
# the same split, hand selection and stride plan from the current feet.
func start_approach(hold_split:=false):
	if receiver!=0 or foot_phase!=FootPhase.WAIT: return
	if wrong_step!=null:
		correction_key=-1
		return
	awaiting_direction=false
	if needs_support(0):
		waiting_to_land=true
		return
	var a=players[0]
	if not split_only or multi!=null:
		close_ball=a.covers(landing)
		if close_ball:
			var from_brake:bool=a.footwork.hold_brake()
			if a.footwork.active and not a.footwork.struck:
				a.footwork=Athlete.Footwork.new()
			plan_stance(stance_for(a))
			adjust_close(a,from_brake)
			return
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
	var previous=a.footwork
	begin_route(0,landing_target)
	if previous.hold_brake():
		# A delayed correction must start from the same planted ankles
		# as a key buffered during the braking phase.
		if a.footwork.active: a.footwork.replant_split()
		else: a.footwork=previous
	if not a.footwork.active or a.footwork.hold_brake(): foot_phase=FootPhase.WAIT
	# Resolve E + direction in either order against the same planned step.
	if not assist and dive_requested and foot_phase==FootPhase.SPLIT: try_dive()
	if locked_hand!=0: plan_timing()

func plan(incoming_kind:=-1):
	# A direct feed can enter play without going through the server's strike.
	players[receiver].serving=false
	if incoming_kind<F.SERVE: receive_load=0.
	standing_block=false
	dive_requested=false
	incoming_smash=incoming_kind==F.SMASH
	incoming_drive=incoming_kind==F.DRIVE
	low_rescue=receiver==0 and incoming_kind in [-1,F.SMASH,F.KILL,F.DROP,F.SLICE,F.BLOCK,F.NET,F.CROSS,F.DRIVE]
	rear_direction=false
	rear_chord=false
	rear_takeoff=false
	var pending_return:=return_requested and foot_phase==FootPhase.RECOVER
	return_requested=false
	close_direction=Vector3.ZERO
	close_ball=false
	waiting_stationary=false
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
	awaiting_direction=false
	if receiver==0:
		close_jump=false
		if slot<0: steer_keys.clear()
	earliest_hit=0.0
	var ghost=F.new(ball.p,ball.v,ball.cut)
	# Sample once when reading the opponent. A moving player keeps the
	# cadence and plant deadlines of the step already in progress.
	players[receiver].conditioning(Stamina.fatigue(stamina_ratio(receiver)))
	reading_return=not inspecting_split()
	ai_choice=[]
	candidates.clear()
	clear_samples.clear()
	defense_samples.clear()
	# Direct feeds have no stroke metadata. Match play also rules out
	# drops and high clears that start fast but give time to run.
	var speed:float=ball.v.length()
	var fast:bool=incoming_kind in [F.DRIVE,F.SMASH] or (speed>=100./3.6 and ball.v.y<speed*.18)
	fast=fast and (not split_only or multi!=null or (defense_drill and receiver==0))
	fast=fast and incoming_kind in [-1,F.DRIVE,F.SMASH,F.KILL]
	fast_return=receiver==1 and fast and not multi
	var read:=FAST_READ if fast else RALLY_READ
	reaction=read*players[receiver].reaction_scale()
	if fast_return and incoming_smash:
		# Perception overlaps recovery. A loaded leg or a running return
		# slows the read, but the full plant is still waited for only once.
		var defender=players[1]
		if defender.footwork.struck:
			var loading:=smoothstep(0.,.24,defender.footwork.push_at()-defender.strike_age)
			var running:=smoothstep(1.,5.,defender.approach_velocity.length())
			reaction+=(.055*loading+.030*running)*defender.reaction_scale()
	drive_samples.clear()
	high_points.clear()
	smash_points.clear()
	rear_points.clear()
	descent_at=INF
	var samples=[]
	var step:=0
	var clear_ceiling:=NORMAL_REACH+height_delta(0)
	var jump_floor:=2.68+height_delta(receiver)
	var jump_ceiling:=JUMP_REACH+height_delta(receiver)
	if receiver==0 and china_drill(): jump_ceiling=jump_base(0)+CHINA_DRILL_HEIGHT
	# Keep the same low-ball samples even if M changes during the flight.
	while not (ghost.landed or ghost.hit_net) and ghost.elapsed<5:
		ghost.step()
		step+=1
		if ghost.v.y<=0. and descent_at==INF: descent_at=ghost.elapsed
		# A grounded clear can meet the descending shuttle between two
		# ordinary 60 Hz samples. Keep the actual last few reachable ticks.
		if receiver==0 and ghost.v.y<0. and ghost.p.z>=2.18:
			var gap:float=clear_ceiling-ghost.p.y
			if gap>=0. and gap<.10: clear_samples.append([ghost.p,ghost.v,ghost.elapsed])
		# Preserve the full resolution for short rear jumps.
		if receiver==0 and ghost.v.y<0. and ghost.p.z>=.32 and ghost.p.y>=jump_base(0)+.17 and ghost.p.y<=jump_ceiling:
			rear_points.append([ghost.p,ghost.v,ghost.elapsed])
		# A descending clear can lose several centimetres between 60 Hz
		# samples. Keep every reachable tick for either hand.
		if ghost.v.y<0. and ghost.p.z*players[receiver].side>=.32 and ghost.p.y>=jump_floor and ghost.p.y<=jump_ceiling:
			var high:=[ghost.p,ghost.v,ghost.elapsed]
			if receiver==0: smash_points.append(high)
			if step%4==0: high_points.append(high)
		if fast and ghost.p.z*players[receiver].side>=.32 and ghost.p.y>=.23 and ghost.p.y<=1.95 and (incoming_kind==F.DRIVE or ghost.v.y<0.):
			defense_samples.append([ghost.p,ghost.v,ghost.elapsed])
		# Keep the 240 Hz samples around tape height without changing
		# the established overhead and jump selection grids.
		if ghost.v.y<0. and ghost.p.z*players[receiver].side>=2.18 and ghost.p.y>=.27 and ghost.p.y<=2.62+height_delta(receiver):
			if step%4==0 or absf(ghost.p.y-F.drive_height(ghost.p))<.20:
				drive_samples.append([ghost.p,ghost.v,ghost.elapsed])
		if step%4:
			if ghost.p.z*players[receiver].side>.32 and ghost.p.y>=.20 and ghost.p.y<.65:
				candidates.append([ghost.p,ghost.v,ghost.elapsed])
			continue
		samples.append(ghost.p)
		var p:Vector3=ghost.p
		if p.z*players[receiver].side<.32 or p.y<.20: continue
		if p.y>NORMAL_REACH+height_delta(receiver): continue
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
	close_ball=receiver==0 and (not split_only or multi!=null) and receiving.covers(landing)
	if receiver==0 and receiving.footwork.struck:
		var r=receiving.recovery
		# Releasing a manual return ends the current footfall without
		# needing to know the incoming direction.
		if not assist and r.active and not r.interrupted:
			r.end_current_step(receiving)
		# A fast block may arrive before the first recovery step is possible.
		# Keep only the trip to the original base, never the held input.
		if pending_return and not assist and not r.active and slot<0 \
				and receiving.struck_kind==F.SMASH and receiving.landing_span>0. \
				and receiving.footwork.exchange and receiving.strike_age<=receiving.footwork.push_at():
			return_requested=true
	# Forecast the striker's recovery budget only. The receiver has no
	# directional step, hand selection or committed contact during the read.
	destination=receiving.position
	intercept=landing
	expected_velocity=ghost.v
	meet=ghost.elapsed
	if receiver==0:
		approach_options.clear()
		route_name=""
		if assist: waiting_to_land=true
		elif slot>=0 and close_ball: wait_for_standing_shot()
	# Estimate when the descending shuttle enters running reach.
	for sample in candidates:
		if sample[1].y>=0.: continue
		var gap:float=Athlete.Footwork.flat(sample[0]-receiving.position).length()-receiving.reach_radius
		if gap>0.:
			var run:=approach_time(receiving,gap+.06,run_speed(receiver))
			var front:=absf(sample[0].z)<2.18
			var split:float=Athlete.Footwork.split_duration(sample[2]-reaction,run,front)*receiving.reaction_scale()
			var prep:=Athlete.Footwork.preparation(sample[0].y,sample[1].length())
			if sample[2]<reaction+split+run+Athlete.Footwork.run_margin(receiving,run,front)+prep: continue
		intercept=sample[0]
		expected_velocity=sample[1]
		meet=sample[2]
		break
	# Cache this shot's time budget before a drill queues the next feed.
	var striker=players[1-receiver]
	return_mark=BASE_MARK*striker.side
	var coach:bool=multi!=null and receiver==0
	if coach:
		return_mark=multi.coach_base()
	elif tactical_return:
		var depth:=clampf((absf(intercept.z)-3.5)*.145,-.33,.29)
		var rush:=smoothstep(12.,30.,expected_velocity.length())
		return_mark.x=clampf(lerpf(landing.x,intercept.x,.72)*.22,-.52,.52)
		return_mark.z=striker.side*(BASE_MARK.z+depth-.14*rush)
	var eta:float=meet if meet>0. and meet<9. else ghost.elapsed
	striker.recovery.plan(striker,return_mark,eta,coach or tactical_return)
	return_mark=striker.recovery.target

func contact_stance(p:Vector3,hand:int,team:int)->Vector3:
	var space:=lerpf(.92,.51,smoothstep(1.33,2.12,p.y))
	return Vector3(p.x-STANCE_GAP*hand*team,0.,team*(absf(p.z)+space))

func stance_mark(p:Vector3,hand:int,team:int)->Vector3:
	var side:=hand*team
	var stance:=contact_stance(p,hand,team)
	var body_x:=stance.x
	body_x=minf(body_x,landing.x) if side>0 else maxf(body_x,landing.x)
	if team==1 and round_head and p.y>1.80:
		# Stay just to the right of the shuttle instead of running under it.
		body_x=p.x+clampf(players[0].position.x-landing.x,.0,.43)
	return Vector3(clampf(body_x,-2.76,2.76),0,team*clampf(stance.z*team,.62,6.93))

# The landing can be farther away than the descending interception.
# Test the actual push and landing space separately for each sample.
func manual_rear_start()->bool:
	if not rear_chord or close_ball or not on_route(): return false
	if split_only and not multi and not malay_drill(): return false
	var a=players[0]
	var w=a.footwork
	# After a full retreat past the shuttle, jump from the new stance.
	# Do not add another backward step to a completed run.
	if w.distance>a.step_limit() and landing.z<=a.position.z: return false
	return w.active and not w.struck and rear_gap.z>.001

# At the outer edge, use the racket's lateral reach rather than extending
# the stride past the landing limit. Keep contact ahead of the shoulder.
func rear_jump_spacing(local:Vector3,spacing:Vector3)->Vector3:
	var extend:=smoothstep(1.42,1.88,(local-spacing).length())
	var wide:=.63 if local.x>0. else .54
	var across:=maxf(absf(spacing.x),minf(wide,absf(local.x)-.41))
	spacing.x=lerpf(spacing.x,signf(local.x)*across,extend)
	spacing.z=lerpf(spacing.z,minf(-.045,local.z-.16),extend)
	return spacing

# Use the landing at the key edge to size the jump, but aim at a real
# descending sample relative to the current feet, including any adjustment.
func rear_jump_height(a)->float:
	var fraction:=smoothstep(Athlete.INNER_RADIUS,a.reach_radius,rear_gap.length())
	var high:=smoothstep(4.,7.,apex)
	# A short horizontal push need not wait for a low contact. Prefer
	# the early, high samples while preserving the gradient with distance.
	if slot==4: return jump_base(0)+lerpf(.36+.18*high,.56+.05*high,fraction)
	return jump_base(0)+lerpf(.31,.45,fraction)+.06*high

# Pick the ideal descending point before looking at the input clock.
# A shallow feed can have a lower optimum because takeoff cannot precede
# descent. A late key, plant or turn must never move that optimum down.
# Return a singleton so the route solvers can still scan non-smash feeds.
func smash_target(samples:Array,index:int,target_height:float)->Array:
	var best:=[]
	var error:=INF
	var base:=jump_base(index)
	for sample in samples:
		var height:float=sample[0].y
		if height<=base or sample[1].y>=0.: continue
		var rise:=sqrt(2.*(height-base)/JUMP_G)
		if sample[2]-rise<descent_at-F.DT: continue
		var diff:=absf(height-target_height)
		if diff>=error: break
		best=[sample]
		error=diff
	return best

# All airborne attacks use the same contact deadline. The route supplies
# the horizontal position at the apex, time to plant and final push time.
# Travel, balance transfer and arm preparation can overlap. Loading the
# supporting leg and ascending must happen in sequence.
func smash_margin(index:int,p:Vector3,contact:float,apex_mark:Vector3,plant:float,load:float,rear:=false,malay:=false)->float:
	var a=players[index]
	var height:=p.y-jump_base(index)
	if height<=0. or contact<earliest_hit or needs_support(index): return -INF
	var rise:=sqrt(2.*height/JUMP_G)
	var lift:=contact-rise
	var now:float=ball.elapsed+delay
	var min_rise:=Stroke.REAR_SMASH_DROP if rear else Stroke.SMASH_GUARD
	# In the low scissor the racket is already dropping on the right
	# support. Keep the full arm deadline, with just extension in flight.
	if malay: min_rise=.18
	if rise<min_rise or lift<descent_at-F.DT: return -INF
	# Even a reachable shuttle can be too far behind the hips for a
	# full overhead release. Test the actual apex, including airborne drift.
	var travel:=Athlete.Footwork.flat(apex_mark-a.position)
	var gap:Vector3=Athlete.Footwork.flat(p-apex_mark)*a.side
	if gap.z>Athlete.SMASH_BEHIND or not a.inside_radius(gap): return -INF
	# A turned backhand can use the transferred weight to reach sideways.
	# Measure lateral extension from the predicted support, not the root.
	var offset:Vector3=a.contact_offset(p,landing,contact-now,travel)
	if absf(offset.x)>.5*a.wingspan_m or not a.inside_radius(offset): return -INF
	var support:float=a.smash_support_time(travel*a.side)
	var lead:=Stroke.REAR_SMASH_LEAD if rear else Stroke.GUARD_LEAD
	var arm:=contact-maxf(lead,rise+Stroke.SMASH_DRAW)
	var legs:=lift-maxf(plant,support)-load
	return minf(arm,legs)-now

func close_rear_spacing(local:Vector3,side:int)->Vector3:
	var fraction:=smoothstep(Athlete.INNER_RADIUS,players[0].reach_radius,rear_gap.length())
	var reach:=lerpf(.18,.34 if side<0 else .43,fraction)
	var lateral:=maxf(local.x*side-reach,clampf(local.x*side*.34,0.,.10))
	var space:=lerpf(.22,.27,fraction) if slot==4 else lerpf(.10,.21,fraction)
	var depth:=maxf(.07,local.z+space)
	var path:=Vector3(side*lateral,0.,depth)
	if path.length()<.20: path=path.normalized()*.20
	return local-path

# Take the shuttle over the left shoulder with the forehand. The right
# foot finishes the pivot short of contact and carries the rest in flight.
func malay_jump_sample(a,w)->Array:
	var wait:=maxf(0.,w.drive_start-w.age)
	var rate:=run_speed(0)
	var target:=lerpf(.19,.225,smoothstep(Athlete.INNER_RADIUS,a.reach_radius,rear_gap.length()))
	var best:=[]
	var error:=INF
	var preview:=Athlete.Footwork.new()
	for sample in rear_points:
		var p:Vector3=sample[0]
		var eta:float=sample[2]-ball.elapsed-delay
		var height:=p.y-jump_base(0)
		if height>.25 or sample[2]<earliest_hit or absf(height-target)>=error: continue
		var rise:=sqrt(2.*height/JUMP_G)
		var local:=Athlete.Footwork.flat(a.to_local(p))
		var spacing:Vector3
		if close_ball or local.x>-.32 or local.z<-.54:
			spacing=close_rear_spacing(local,-1)
		else:
			# A crossover can get under a deep clear. Save lateral reach
			# for the final scissor and keep the shuttle ahead of the hip.
			spacing=Vector3(clampf(local.x*.29,-.32,-.22),0.,minf(-.24,local.z-.14))
		var path:=local-spacing
		if not a.inside_radius(spacing): continue
		var flight:=Vector3(path.x*.35,0.,path.z*.12).limit_length(2.15*rise)
		# A few extra centimetres of drift can save a whole crossover.
		var extra:float=(path-flight).length()+w.distance-a.step_limit()
		if extra>0. and extra<.18*a.stride_scale():
			var longer:=flight+(path-flight).normalized()*(extra+.001)
			if longer.length()<=2.15*rise: flight=longer
			elif extra<.11 and not close_ball:
				var reach:=spacing+(path-flight).normalized()*(extra+.001)
				if reach.z<=-.16 and a.inside_radius(reach):
					spacing=reach
					path=local-spacing
		var velocity:=flight/rise
		var mark:Vector3=Athlete.Footwork.flat(p)-spacing-flight
		var end:=mark+velocity*(2.*rise+.5*Athlete.Footwork.landing_brake(velocity.length(),a.braking_strength))
		if absf(end.x)>3.17 or end.z>7.15: continue
		var travel:float=(path-flight).length()
		var limit:=preview.malay_strides(a,w,path-flight,velocity,rate)
		if limit<=0.: continue
		var plant:=wait+Athlete.Footwork.malay_plant_time(travel,limit,a)
		var remaining:=eta-rise-plant
		if slot==4:
			if sample[2]-rise<descent_at-F.DT: continue
			var load:=Athlete.Footwork.MALAY_LOAD
			remaining=smash_margin(0,p,sample[2],mark+flight,plant-load,load,true,true)
		if remaining<0.: continue
		error=absf(height-target)
		best=[p,sample[1],sample[2],mark,remaining,velocity]
	return best

# Select a real earlier point on the incoming shuttle's descending path.
# The launch must leave enough time to reach the apex and the correct side.
# All times are simulation seconds. Only the HUD converts to wall time.
func jump_window()->Dictionary:
	var window:={"sample":[],"remaining":0.,"reason":"来球偏低","china":false}
	var a=players[0]
	var attack:=slot==4
	var points:=smash_points if attack else high_points
	if points.is_empty() and (not rear_chord or rear_points.is_empty()): return window
	if unstarted_ball() or wrong_step!=null or waiting_to_land:
		window.reason="等待启动"
		return window
	var defending:=one_step_return(0)
	if slot<=0 or jump_order or jump_time<.45 or locked_hand==0 or defending or landing_jump(a) or a.recovering_backhand():
		window.reason="本拍已跨步" if defending else "等待准备"
		return window
	window.reason="起跳过晚"
	var w=a.footwork
	if attack:
		points=smash_target(points,0,JUMP_REACH+height_delta(0))
	# The opening direction describes the original feed. Once the feet
	# arrive, try the full vertical stroke from the new support first.
	if attack and rear_chord and not overhead_drill() and locked_hand==FOREHAND and not points.is_empty():
		var step=a.adjustment
		var base:Vector3=a.position
		var plant:=INF
		if on_route() and w.rear_forehand and w.finish>=.8:
			base=destination
			plant=time_to_plant()
		elif close_ball and step!=null and step.age>=.85*step.duration:
			base=step.origin+step.offset
			plant=maxf(0.,step.duration-step.age)
		var high:Array=points.front()
		if plant<INF and high[2]<meet and a.vertical_smash_reach(high[0],base):
			var margin:=smash_margin(0,high[0],high[2],base,plant,-Athlete.LOAD_START)
			if margin>=0.:
				return {"sample":high,"remaining":margin,"reason":"","china":false,"vertical":true}
	var delta:Vector3=landing-a.reach_center()
	var split:Athlete.Footwork
	if close_ball and rear_chord:
		split=Athlete.Footwork.new()
		split.begin_split(a,a.reach_center()+rear_gap)
		split.rear=true
		split.rear_forehand=true
		split.braking=a.braking_strength
		split.stride_scale=a.stride_scale()
		if a.adjustment!=null and a.adjustment.age>0.:
			split.replant_split()
			split.split_time=maxf(.055,split.split_time-a.adjustment.age)
			split.drive_start=split.split_time
	if split!=null or manual_rear_start():
		var left:=not rear_straight and rear_gap.x<0.
		var support=split if split!=null else w
		var pick:=malay_jump_sample(a,support) if left else rear_sample(a,true,true,split)
		if not pick.is_empty():
			window={"sample":pick,"remaining":pick[4],"reason":"","china":not left,"malay":left}
			if split!=null: window.split=split
			return window
	if on_route() and china_drill() and locked_hand==FOREHAND and delta.x>0.:
		var china:=rear_sample(a,true)
		if not china.is_empty():
			return {"sample":china,"remaining":china[4],"reason":"","china":true}
	var fixed:bool=on_route() and w.rear_forehand
	var stationary:=not on_route()
	# Reserve the full countermovement for the best contact. Missing
	# its deadline leaves the existing grounded stroke and feet intact.
	var load_time:float=-Athlete.LOAD_START if attack else .145
	var best:=INF
	for sample in points:
		var p:Vector3=sample[0]
		var eta:float=sample[2]-ball.elapsed-delay
		var rise:=sqrt(2.0*(p.y-jump_base(0))/JUMP_G)
		var remaining:=eta-rise-load_time
		# A backhand jump smash needs the overhead turn even inside
		# the short service line, where the flight is a net kill.
		var turn_margin:=INF
		if locked_hand==BACKHAND and (attack or Stroke.family(p,F.choose(slot,p,sample[1]))==Stroke.OVERHEAD):
			turn_margin=eta-rise-Athlete.BACKHAND_TURN*(1.-a.pivot)-Athlete.BACKHAND_PLANT
			if attack and turn_margin<0.:
				window.reason="来不及转身"
				continue
		if remaining<0. or sample[2]>=meet or sample[2]<earliest_hit: continue
		var mark:Vector3=destination if fixed else stance_mark(p,locked_hand,1)
		var plant:=0.
		if stationary:
			mark=a.position
			if slot==4 and a.adjustment!=null:
				plant=maxf(0.,a.adjustment.duration-a.adjustment.age)
				mark=a.adjustment.origin+a.adjustment.offset
			if not a.covers(landing) or (slot!=4 and not a.inside_radius(p-mark-a.takeoff_velocity(p,mark,rise)*rise)):
				window.reason="站位偏离"
				continue
		else:
			var gap:=Athlete.Footwork.flat(mark-p)
			if absf(gap.x)>.63 or gap.length()>a.reach_radius:
				window.reason="站位偏离"
				continue
			var wait:float=maxf(0.,w.drive_start-w.age)
			plant=wait+Athlete.Footwork.flat(mark-a.position).length()/minf(run_speed(0),w.travel_limit)
			if fixed: plant=maxf(plant,w.drive_start+w.lead_time-w.age)
		if slot==4:
			var at_apex:Vector3=mark+a.takeoff_velocity(p,mark,rise,true)*rise
			remaining=smash_margin(0,p,sample[2],at_apex,plant,load_time)
		if remaining<0. or (slot!=4 and plant>remaining):
			window.reason="来不及站稳"
			continue
		# The turn can overlap the approach, but not the flight.
		if turn_margin<0.:
			window.reason="来不及转身"
			continue
		remaining=minf(remaining,turn_margin)
		# Control shots can still trade height for a better stance.
		var offset:=Athlete.Footwork.flat(p-(a.position if stationary else mark))
		var cost:float=-p.y+.36*maxf(0.,offset.z)+.14*absf(offset.x-.47)
		if window.sample.is_empty() or (not attack and cost<best):
			window.sample=sample
			best=cost
		window.remaining=maxf(window.remaining,remaining)
	if not window.sample.is_empty(): window.reason=""
	return window

func jump_sample()->Array:
	return jump_window().sample

# A reachable landing permits a standing jump. Outside reach the feet must
# already own a route. Prefer a grounded contact for control shots.
func resolve_jump():
	if receiver!=0 or slot<=0 or jump_order or waiting_to_land or wrong_step!=null: return
	if split_only and multi==null: return
	if rear_chord:
		if rear_takeoff: request_jump(close_ball or slot!=4)
	elif close_ball:
		if close_jump: request_jump()
	elif on_route() and not one_step_return(0):
		# Control shots favour a grounded plant. An attack benefits from
		# height; also consider a jump to save a lost overhead contact.
		var low_contact:=intercept.y<1.95 or meet>=9.
		if slot==4 or (slot!=3 and low_contact and absf(intercept.z)>=2.18): request_jump()

func request_jump(rear_only:=false):
	if receiver!=0 or slot<=0 or jump_order or waiting_to_land or wrong_step!=null: return
	if not on_route() and not close_ball: return
	var window:=jump_window()
	if rear_only and not window.china and not window.get("malay",false) and not window.get("vertical",false): return
	var sample:Array=window.sample
	if sample.is_empty():
		jump_hint=window.reason
		return
	jump_order=true
	players[0].footwork.contact_delay=0.
	timing_points.clear()
	timing_default=[]
	timing_choice=-1
	intercept=sample[0]
	expected_velocity=sample[1]
	meet=sample[2]
	jump_height=intercept.y-jump_base(0)
	var a=players[0]
	if window.has("split"):
		# Only replace the adjustment once a real intercept and touchdown
		# have been found. An unsuccessful chord keeps the original step.
		a.adjustment=null
		a.footwork=window.split
		a.approaching=true
		route_start=a.position
		foot_phase=FootPhase.SPLIT
		close_ball=false
	if window.get("malay",false) or window.china:
		planned_hand=FOREHAND
		locked_hand=FOREHAND
		a.hand=FOREHAND
		round_head=not window.china
	a.footwork.rear_smash=(not assist or malay_drill()) and rear_chord and slot==4 and (window.china or window.get("malay",false))
	if window.china:
		destination=sample[3]
		var eta:float=meet-ball.elapsed-delay
		a.footwork.straight_jump=rear_chord and rear_straight
		var gather:float=sample[5] if rear_chord else 0.
		a.footwork.plan_china(eta,sqrt(2.*jump_height/JUMP_G),Athlete.Footwork.flat(a.to_local(destination)),a.approach_velocity,gather)
		route_name="后跳击球" if a.footwork.straight_jump else "中国跳"
		approach_options.clear()
		jump_time=2. # advance_china owns both axes through touchdown.
	else:
		if window.get("malay",false):
			destination=sample[3]
			var lift:float=meet-ball.elapsed-delay-sqrt(2.*jump_height/JUMP_G)
			a.footwork.plan_malay_jump(a,destination,lift,sample[5],run_speed(0))
			route_name="马来步头顶截击"
			approach_options.clear()
		elif on_route() and not a.footwork.rear_forehand:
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
	# A tick may straddle the selected 240 Hz sample. Like the shuttle,
	# place the athlete exactly at contact before starting the descent.
	if jump_order and ball.elapsed+delay<meet and jump_time>0.: jump_time=0.
	var span:float=a.jump_pose(jump_height,jump_time)
	a.advance_jump(intercept,span,jump_order and slot==4)
	if jump_time>span and jump_order:
		jump_order=false
	if jump_time>span+.145 and not a.jump_active:
		a.knee_bend=0
		a.launch_time=-1.
		a.jump_velocity=Vector3.ZERO
		a.jump_brake=0.
		jump_time=2

# The far player's forward axis is court +Z. Leave room to block ahead
# of the hips, even when the shuttle is still inside the reach circle.
func return_in_front(p:Vector3,base:Vector3)->bool:
	return (p.y>1.95 and not incoming_smash) or p.z-base.z>=.06

func front_reachable(p:Vector3,mark:Vector3,travel_time:float)->bool:
	# A mark behind the shuttle is useful only if the feet can get there
	# before it passes. Otherwise even a missed block pulls the arm back.
	if not return_in_front(p,mark): return false
	var start:Vector3=players[1].position
	if return_in_front(p,start): return true
	return return_in_front(p,start.move_toward(mark,run_speed(1)*maxf(0.,travel_time)))

func return_penalty(p:Vector3,base:Vector3)->float:
	if p.y>1.95 and not incoming_smash: return 0.
	return 1.8*maxf(0.,.48-(p.z-base.z))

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
	if a.side<0 and (p.y<=1.95 or incoming_smash): behind=-.38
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
		if receiver==1 or foot_phase==FootPhase.SPLIT:
			var front:=Athlete.Footwork.net_pickup(p,a.to_local(p))
			var moving:bool=a.footwork.struck and a.approach_velocity.length()>.6 and a.approach_velocity.dot(a.to_local(mark))>0.
			var split:float=0. if moving else Athlete.Footwork.remaining_split(a,Athlete.Footwork.split_duration(when-ball.elapsed-delay,run_time,front)*a.reaction_scale())
			depart=ball.elapsed+delay+split
		# Reserve the acceleration interval only for a real run. Prefer
		# earlier, higher contacts unless a small wait saves a stride.
		var margin:=Athlete.Footwork.run_margin(a,run_time,Athlete.Footwork.net_pickup(p,a.to_local(p))) if guided else 0.
		if receiver==1 and p.y<1.95 and not fast_return:
			# Slow down before a tight net reply, especially when changing lanes.
			var across:=absf(p.x-a.position.x)
			margin+=smoothstep(.08,.26,run_time)*(1.-smoothstep(1.6,2.4,absf(p.z)))*(.075+.075*smoothstep(.9,1.65,across))
		if receiver==1 and not front_reachable(p,mark,when-depart-margin): continue
		var cost:=maxf(0,run_time+depart+margin-when)*7.5+absf(p.y-2.39)*.24+when*.34
		if receiver==1: cost+=return_penalty(p,mark)
		if guided:
			cost+=run_time*.28+route_cost(receiver,mark,p,when-depart)
			if run_time<.001: cost-=.06
		if cost<best_cost:
			best_cost=cost
			intercept=p
			expected_velocity=candidate[1]
			destination=mark
			meet=when
	if receiver==0 and not guided:
		manual_intercept()
		if close_ball: destination=a.position

# At the actual hitting instant use the current weight transfer, never
# a forecast of the feet or a hand-dependent horizontal cutoff.
func in_reach(index:int,p:Vector3,rise:float)->bool:
	var a=players[index]
	if a.dive!=null: return a.dive.can_hit(a,p)
	if p.z*a.side<.22 or p.y<.19 or p.y-rise>NORMAL_REACH+height_delta(index): return false
	return a.covers(p)

# Coverage remains a full circle for both players. The CPU can decline
# a low ball behind the body even while it is geometrically in reach.
func can_return(index:int,p:Vector3,rise:float)->bool:
	if not in_reach(index,p,rise): return false
	var player=players[index]
	if player.dive==null and player.approaching and rise<.001 and p.y<1.95:
		var w=player.footwork
		if w.net and w.active and not w.struck and not w.defense and not w.planted:
			if w.age<w.drive_start or (w.closing and w.reach_phase<.32): return false
		# A late step must bring the shoulder within arm and racket
		# range. Do not award contact by moving the torso to the ball.
		if player.pickup_age>0. or (w.net and w.closing and not w.defense):
			if player.to_local(p).distance_to(player.shoulder_position)>Athlete.Stroke.ARM+Athlete.Stroke.LENGTH+.065: return false
	if index==0: return true
	var a=players[1]
	return return_in_front(p,a.reach_center()) and return_in_front(p,a.position)

func manual_intercept():
	if on_route() or receiver!=0 or jump_order or standing_block: return
	var a=players[0]
	var best_cost:=INF
	var first:=maxf(maxf(ball.elapsed+F.DT,earliest_hit),reaction+.05)
	var travel:=Vector3.ZERO
	if a.adjustment!=null and not a.adjustment.quick:
		travel=a.adjustment.origin+a.adjustment.offset-a.position
	for sample in candidates:
		var when:float=sample[2]
		var p:Vector3=sample[0]
		if round_head and p.y<=1.80: continue
		if when<first: continue
		var offset:Vector3=a.contact_offset(p,landing,when-ball.elapsed,travel)
		if not a.inside_radius(offset): continue
		# A wide return is easier lower down. Height ranks real points on
		# the flight, never cuts a sector out of the horizontal circle.
		var gap:=Athlete.Footwork.flat(p-a.position-travel).length()
		var target:=F.drive_height(p) if slot==3 else lerpf(2.35,1.36,smoothstep(.94,1.66,gap))
		if absf(p.z)<2.18 and slot in [2,5]: target=1.30
		var cost:=absf(p.y-target)+.18*absf(offset.z+.40)+.08*absf(offset.x)+.12*when
		if cost<best_cost:
			best_cost=cost
			intercept=p
			expected_velocity=sample[1]
			meet=when

func lock_stance():
	if reading_return or locked_hand!=0 or waiting_to_land or wrong_step!=null or unstarted_ball(): return
	locked_hand=planned_hand if on_route() else stance_for(players[0])
	var old_round:=round_head
	if not on_route(): round_head=wants_round_head(players[0],locked_hand)
	# Late key-down still requires an actual forward swing.
	earliest_hit=ball.elapsed+delay+FORWARD_SWING
	if players[0].dive!=null: return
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
	if receiver==0: selected=player_shot(intercept,expected_velocity)
	preview_wait=0.

# The racket can enter the reach circle before the supporting foot lands.
# Keep the last step and braking interval in the approach clock.
# Optimistic bound for candidate selection. The actual alternating
# footprints can tighten this further once the destination is chosen.
func approach_time(a,gap:float,speed:float)->float:
	if gap>Athlete.Footwork.CROSS_RANGE*a.stride_scale():
		speed=minf(speed,a.crossover_limit()*a.max_step_hz)
	return gap/maxf(.001,speed)

func time_to_plant(index:=0)->float:
	var a=players[index]
	if index==0:
		if not on_route(): return 0.
	var w=a.footwork
	var wait:=maxf(0.,w.drive_start-w.age)
	var run:=Athlete.Footwork.flat(destination-a.position).length()/minf(run_speed(index),w.travel_limit)
	return maxf(wait+run,w.drive_start+w.lead_time-w.age)

func timing_reachable(sample:Array,index:=0,net_touch:=false)->bool:
	var a=players[index]
	var p:Vector3=sample[0]
	var eta:float=sample[2]-ball.elapsed-delay
	if eta<FORWARD_SWING or sample[2]<maxf(earliest_hit,reaction+.05): return false
	if round_head and not net_touch and p.y<=1.80: return false
	var plant:=time_to_plant(index)
	if eta<plant-.000001: return false
	var travel:=Vector3.ZERO
	if index==1 or on_route():
		travel=Athlete.Footwork.flat(destination-a.position)
	elif a.adjustment!=null and a.adjustment.overhead_hand!=0 and eta>=a.adjustment.duration-a.adjustment.age:
		travel=a.adjustment.origin+a.adjustment.offset-a.position
	return a.inside_radius(a.contact_offset(p,landing,eta,travel))

func refine_clear_contact():
	if slot!=F.HIGH_CLEAR_SLOT or jump_order or round_head or locked_hand!=FOREHAND: return
	var a=players[0]
	if not a.footwork.rear_forehand or intercept.y<jump_base(0)-.10: return
	# Only refine within the existing sample interval. Above 2.56 m
	# the standing rig would need to extend the elbow to reach higher.
	for sample in clear_samples:
		if sample[2]>=meet: break
		if sample[0].y>2.56: continue
		if meet-sample[2]>4.*F.DT or not timing_reachable(sample): continue
		if sample[2]-ball.elapsed-delay<maxf(Athlete.SWING_LEAD,time_to_plant()+.14): continue
		set_contact(sample)
		return

func drive_contact(index:int)->Array:
	var best:=[]
	var error:=INF
	for sample in drive_samples:
		var p:Vector3=sample[0]
		if index==1 and not return_in_front(p,destination): continue
		var gap:=absf(p.y-F.drive_height(p))
		if index==1: gap+=return_penalty(p,destination)
		if gap>=error or not timing_reachable(sample,index): continue
		error=gap
		best=sample
	return best

# Prefer a slightly lower standing smash if it buys the whole elbow
# lead. Keep the quick return if the shuttle would fall below the stroke.
func late_smash_contact(first:Array)->Array:
	if slot!=4 or locked_hand!=FOREHAND or F.choose(slot,first[0],first[1])!=F.SMASH: return first
	var last:=first
	for sample in candidates:
		if sample[2]<=first[2]: continue
		if F.choose(slot,sample[0],sample[1])!=F.SMASH: break
		if not timing_reachable(sample): continue
		last=sample
		if sample[2]-ball.elapsed-delay>=Athlete.SWING_LEAD: break
	return last

# Keep the approach and its plant. For a net touch, let a high shuttle
# descend to a bent-arm contact instead of taking the first overhead.
func net_touch_contact()->Array:
	if slot!=2 or F.choose(slot,intercept,expected_velocity)!=F.NET: return []
	if intercept.y<=F.tape(intercept.x)+.18 and expected_velocity.y<=0.: return []
	var best:=[]
	var error:=INF
	for sample in candidates:
		var p:Vector3=sample[0]
		if sample[1].y>=0. or F.choose(slot,p,sample[1])!=F.NET: continue
		var gap:=absf(p.y-1.30)
		if gap>=error or not timing_reachable(sample,0,true): continue
		best=sample
		error=gap
	return best

# Use the first reachable descending overhead once the step is loaded.
# Keep the shot family and the player's explicit height choices intact.
func use_early_overhead():
	var a=players[0]
	var w=a.footwork
	var lateral:bool=on_route() and w.lateral_chasse()
	var adjusted:bool=close_ball and a.adjustment!=null and a.adjustment.overhead_hand!=0
	if not (lateral or adjusted) or intercept.y<=1.80: return
	if slot not in [1,2,4,5,F.HIGH_CLEAR_SLOT]: return
	var plant:float=time_to_plant() if lateral else a.adjustment.duration-a.adjustment.age
	var base:Vector3=destination if lateral else a.adjustment.origin+a.adjustment.offset
	var kind:=player_shot(intercept,expected_velocity)
	for sample in candidates:
		if sample[2]>=meet: break
		var eta:float=sample[2]-ball.elapsed-delay
		var gap:Vector3=sample[0]-base
		if eta<plant or sample[1].y>=0. or gap.y<=1.80 or gap.z>.05: continue
		if Athlete.Footwork.flat(gap).length()>1. or player_shot(sample[0],sample[1])!=kind: continue
		if not timing_reachable(sample): continue
		set_contact(sample)
		break

func plan_timing():
	timing_points.clear()
	timing_choice=-1
	timing_default=[]
	if players[0].dive!=null or standing_block: return
	if slot<0 or jump_order or waiting_to_land or (split_only and not multi) or sound_sent: return
	if on_route() and players[0].footwork.defense: return
	use_early_overhead()
	timing_default=[intercept,expected_velocity,meet]
	refine_clear_contact()
	var touch:=net_touch_contact()
	if not touch.is_empty():
		# A high feed to the left may have reserved a round-the-head
		# forehand. Take the low contact on the side of the planted body.
		if round_head:
			round_head=false
			var support:Vector3=destination if on_route() else players[0].reach_center()
			planned_hand=BACKHAND if touch[0].x<support.x else FOREHAND
			locked_hand=planned_hand
			players[0].hand=planned_hand
		set_contact(touch)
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
		if not touch.is_empty() and sample[2]<touch[2]: continue
		if sample[1].y>=0. or not timing_reachable(sample): continue
		if timing_points.is_empty():
			var eta:float=sample[2]-ball.elapsed-delay
			var prep:=Athlete.Footwork.preparation(sample[0].y,sample[1].length())
			if eta<maxf(Athlete.SWING_LEAD,time_to_plant()+prep):
				if drive_planned or not touch.is_empty(): return
				if eta<Athlete.SWING_LEAD: sample=late_smash_contact(sample)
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

# Time to move the racket from the central guard to the interception.
# The feet can move concurrently, but reach alone cannot skip this sweep.
func smash_ready_at(p:Vector3,now:float)->float:
	var a=players[1]
	var gap:=Athlete.Footwork.flat(p-a.reach_center())
	var across:float=absf(gap.x)/a.reach_radius
	var low:=1.-smoothstep(.35,1.10,p.y)
	var sweep:float=(.068*smoothstep(.32,1.,across)+.025*low)*a.reaction_scale()
	var ready:=now+FORWARD_SWING+sweep
	var travel:float=gap.length()-a.reach_radius
	if travel<=0.: return ready
	var opening:=Athlete.Footwork.remaining_split(a,defense_opening(1))
	return maxf(ready,now+opening+Athlete.Footwork.DRIVE_LOSS+travel/defense_speed(1))

func plan_smash_defense(now:float):
	# Reject samples behind the original stance even if the planner
	# could place a new mark behind the passing shuttle.
	var center:Vector3=players[1].reach_center()
	var ahead:=func(sample): return sample[2]>=earliest_hit and return_in_front(sample[0],center)
	var in_time:=func(sample): return sample[2]>=smash_ready_at(sample[0],now)
	var front:=candidates.filter(ahead)
	candidates=front.filter(in_time)
	defense_samples=defense_samples.filter(ahead).filter(in_time)
	# Still attempt a wide save. The physical deadline stays later than
	# the last sample, so this step cannot turn into a second-chance hit.
	if candidates.is_empty() and defense_samples.is_empty() and not front.is_empty():
		candidates.append(front.back())

func commit_return():
	# Count the swing from the actual end of the read / landing. If the
	# shuttle passes first, do not turn the old sample into a later hit.
	var now:float=ball.elapsed+delay
	earliest_hit=maxf(earliest_hit,now+FORWARD_SWING)
	if fast_return and incoming_smash: plan_smash_defense(now)
	plan_stance(stance_for(players[1]))
	begin_route(1)
	if meet>=9.: return
	if fast_return and incoming_smash:
		earliest_hit=maxf(earliest_hit,smash_ready_at(intercept,now))
	# Keep preparation, impact and sound on the same decision. A drive
	# may refine the height but never re-roll the stroke.
	ai_choice=ai_stroke(intercept,expected_velocity)
	var w=players[1].footwork
	if w.china_jump and ai_choice[0] in [F.SMASH,F.KILL]:
		var ideal:=smash_target(high_points,1,2.74+height_delta(1))
		if ideal.is_empty() or meet>ideal[0][2] or smash_margin(1,intercept,meet,destination,w.split_time,w.push_time)<0.:
			# Keep the same shot decision and RNG. Replan before the first
			# movement tick so the grounded route retains its own contact.
			plan_stance(planned_hand)
			begin_route(1,false,true)
			if meet>=9.:
				ai_choice=[]
				return
			ai_choice[0]=F.choose(4,intercept,expected_velocity)
			w=players[1].footwork
	if not multi and not w.defense and not w.china_jump and ai_choice[0]==F.DRIVE:
		var pick:=drive_contact(1)
		if not pick.is_empty() and pick[2]-now>=Athlete.SWING_LEAD: set_contact(pick)

func finish_read():
	reading_return=false
	var a=players[receiver]
	var w=a.footwork
	if w.struck and (not a.recovery.interrupted or a.strike_age>=w.restart_at):
		var target:=landing
		if queued_wrong_key!=0:
			target=a.reach_center()+MOVE_AXIS[ARROW_AIM.get(queued_wrong_key,queued_wrong_key)]
		w.plan_restart(a,target)
		if receiver==0 and not assist: awaiting_direction=w.coast_time>0. and not waiting_to_land
	if receiver==1:
		waiting_to_land=needs_support(1)
		if not waiting_to_land: commit_return()
		return
	close_ball=(not split_only or multi!=null) and a.covers(landing)
	if return_requested:
		var stop:Vector3=w.strike_origin+a.jump_velocity*(.5*a.jump_brake)
		var baseward:=Athlete.Footwork.flat(a.recovery.target-stop)
		return_requested=not close_ball and baseward.dot(landing-stop)>0.
	if unstarted_ball() and not assist and slot>=0 and not select_standing_block(slot):
		clear_choice()
	if not waiting_to_land and not standing_block: plan_stance(stance_for(a))

func update_start():
	# Perception and the previous landing run concurrently. Only after
	# both deadlines can a queued direction take over the feet.
	if reading_return and ball.elapsed+delay>=reaction: finish_read()
	if waiting_to_land and not needs_support(receiver):
		waiting_to_land=false
		if receiver==0 and queued_wrong_key!=0:
			begin_misread(queued_wrong_key,false)
			queued_wrong_key=0
		elif receiver==0:
			# Landing can move the player out of the original reach circle.
			# A queued standing stroke never grants permission to run.
			if waiting_stationary and not assist and not players[0].covers(landing):
				clear_choice()
				close_ball=false
				plan_stance(stance_for(players[0]))
			else:
				waiting_stationary=false
				start_approach()
				if slot>=0: lock_stance()
				resolve_jump()
		else:
			commit_return()

func movement(dt:float):
	update_start()
	if automation and receiver==0 and not inspecting_split() and slot<0:
		start_aim()
		slot=0
	# The interrupted return can still own the stance after both feet
	# settle. Once this shot has a jump, its own flight also reports
	# needs_support(). Do not resume the old brake and skip prepare().
	var braking:bool=receiver==0 and not jump_order and (awaiting_direction or players[0].recovery.interrupted) and needs_support(0)
	var manual:=Vector3.ZERO if aiming() else movement_keys()
	if receiver==0 and not reading_return:
		if slot>=0:
			lock_stance()
		selected=player_shot(intercept,expected_velocity)
	for i in 2:
		var a=players[i]
		if a.dive!=null: continue
		var mark:Vector3=a.position
		var rate:=run_speed(i)
		# update_jump owns the root through touchdown and braking. Keep
		# preparing the stroke, but never run toward a new mark in flight.
		if a.jump_active and (i!=receiver or waiting_to_land or reading_return or braking):
			a.step_balance(dt,false,intercept,landing,0.)
			continue
		if i==receiver and reading_return and not a.recovery.interrupted:
			# During perception only the old, already committed motion runs.
			if a.footwork.china_jump and a.footwork.active: advance_china(a,dt)
			elif a.footwork.struck and (i==1 or assist or a.recovery.active):
				move_return(i,Vector3.ZERO,dt)
			else: a.move_to(a.position,0.,dt)
			a.step_balance(dt,false,intercept,landing,0.)
			continue
		if i==0 and wrong_step!=null:
			advance_misread(dt)
			continue
		# Finish the previous landing and transfer before replacing its
		# feet. Neither held keys nor an aimed stroke may move the root.
		if i==receiver and (waiting_to_land or braking):
			if a.footwork.china_jump and a.footwork.active:
				advance_china(a,dt)
			elif a.footwork.coast_time>0.:
				a.footwork.brake_return(a,dt)
				if a.recovery.interrupted:
					a.recovery.land_step(a,dt)
				else:
					if a.recovery.active and a.recovery.settle==0.: a.recovery.advance(a,dt)
					if i==0 and not assist: a.position=manual_mark(a.position,Vector3.ZERO)
			else:
				a.move_to(a.position,0.,dt)
			a.step_balance(dt,false,intercept,landing,0.)
			if i==0 and a.recovery.interrupted and a.strike_age+dt>=a.footwork.restart_at:
				close_ball=a.covers(landing)
			continue
		if i==1 and receiver==1 and ai_choice.is_empty():
			a.move_to(a.position,0.,dt)
			a.step_balance(dt,false,intercept,landing,0.)
			continue
		if i==0 and receiver==0 and return_requested:
			if not assist and not on_route() and not aiming() and not close_ball:
				move_return(0,Vector3.ZERO,dt)
				a.step_balance(dt,false,intercept,landing,0.)
				close_ball=a.covers(landing)
				if close_ball or a.position.is_equal_approx(a.recovery.target):
					return_requested=false
					plan_stance(stance_for(a))
				continue
			return_requested=false
		if i!=receiver and not (a.footwork.china_jump and a.footwork.active):
			move_return(i,manual,dt)
			a.step_balance(dt,false,intercept,landing,0.)
			continue
		var guided:=i==receiver and (i==1 or on_route())
		if guided: mark=destination
		# An early reply changes possession, not the return acceleration.
		if i!=receiver or (i==0 and not guided and a.footwork.struck):
			rate*=a.footwork.return_gain(a.strike_age)
		if i==0 and receiver==0: mark=limit_stance(mark,a.position.x)
		if i==1 and multi and multi.fixed(): mark=multi.station()
		# Do not start running back to base while still descending.
		if i==0 and a.position.y>0 and not jump_order: mark=a.position
		var moved:bool=not mark.is_equal_approx(a.position)
		var defending:bool=guided and a.footwork.defense and not a.footwork.struck
		if a.jump_active:
			moved=false
		elif i==0 and receiver==0 and not guided and a.adjustment!=null:
			var before:Vector3=a.position
			# Only a fresh key-down queues another adjustment.
			if close_ball and not assist and not aiming() and not close_direction.is_zero_approx() and a.adjustment.age>=a.adjustment.duration:
				adjust_close(a,false)
			a.adjustment.advance(a,dt)
			moved=not before.is_equal_approx(a.position)
		elif defending:
			a.footwork.advance_defense(a,dt)
		elif a.footwork.china_jump and a.footwork.active:
			advance_china(a,dt)
			if landing_jump(a):
				a.step_balance(dt,false,intercept,landing,0.)
				continue
		else:
			if guided:
				if not jump_order and (i==1 or slot>0) and intercept.y>1.80:
					a.footwork.sync_overhead(meet-ball.elapsed-delay)
				move_approach(a,mark,rate,dt)
			else:
				a.move_to(mark,rate,dt)
		if i==receiver: a.recovery.finish(dt)
		if i==0 and receiver==0 and locked_hand==0 and not guided and not inspecting_split():
			var side:=stance_for(a)
			if side!=planned_hand or wants_round_head(a,side)!=round_head: plan_stance(side)
		if i==receiver:
			if i==0 and not guided and (slot<0 or unstarted_ball()):
				a.step_balance(dt,false,intercept,landing,0.)
				continue
			if i==0 and not guided and not assist and moved and timing_choice<0:
				if a.adjustment==null or a.adjustment.overhead_hand==0 or timing_default.is_empty():
					manual_intercept()
					selected=player_shot(intercept,expected_velocity)
			var until:float=maxf(meet,earliest_hit)-ball.elapsed-delay-dt
			if not defending: a.step_balance(dt,i==1 or locked_hand!=0,intercept,landing,until)
			if i==0:
				var speed:=stroke_speed(0,selected,power,planned_hand,intercept,aim)
				var outgoing:=shot_direction(0,intercept,selected,aim,depth_aim,true,speed,power)
				a.prepare(intercept,planned_hand,until,selected,power,locked_hand!=0,outgoing,jump_order and slot==4)
			else:
				# Prepare the same face and stroke that the AI will use on contact.
				var choice:=ai_choice
				var speed:=stroke_speed(1,choice[0],choice[1],planned_hand,intercept)
				var outgoing:=shot_direction(1,intercept,choice[0],choice[2],choice[3],true,speed,choice[1])
				var ready_point:=intercept
				if not return_in_front(intercept,a.position): ready_point.z=a.position.z+.06
				a.prepare(ready_point,planned_hand,until,choice[0],choice[1],true,outgoing)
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
	if receiver==1 and (ai_choice.is_empty() or ball.elapsed<earliest_hit-.000001): return
	if fast_return and (meet<earliest_hit or ball.elapsed>meet+F.DT): return
	if standing_block and (ball.elapsed>meet+.000001 or p.z>a.position.z): return
	# Even a reachable smash can pass a player who has not reacted yet.
	if waiting_to_land or a.recovering_backhand() or wrong_step!=null or unstarted_ball() or ball.elapsed<reaction+.05: return
	if tour and rally==1 and receiver==1 and Court.service_out(landing,1,scores[0]): return
	var h:=locked_hand if receiver==0 else planned_hand
	if not can_return(receiver,p,a.position.y): return
	if receiver==0:
		if a.dive!=null and slot not in [2,3]: return
		fire(0,player_shot(p,ball.v),h,power)
		return
	var choice:=ai_choice
	fire(1,choice[0],h,choice[1],choice[2],choice[3])

func ai_stroke(p:Vector3,v:Vector3)->Array:
	if multi: return [multi.kind,.6,0.,0.]
	if fast_return and incoming_smash:
		var a=players[1]
		var spare:float=meet-earliest_hit
		var rush:=1.-smoothstep(.0,.12,spare)
		var pace:=smoothstep(8.,15.,v.length())
		var line:=v.normalized()
		var steep:=smoothstep(.18,.42,-line.y)
		var low:=1.-smoothstep(.45,1.25,p.y)
		var lateral:float=p.x-a.reach_center().x
		var wide:=smoothstep(.35,1.,absf(lateral)/a.reach_radius)
		var escaping:=smoothstep(.06,.30,line.x*signf(lateral))
		var step:=one_step_return(1)
		var pressure:=.30*rush+.20*pace+.14*steep+.10*low+.22*wide+.09*escaping
		if step: pressure+=.18
		# A hurried racket opens and takes pace off the shuttle. Leave the
		# tactical choice (including a cross-court reply) to settled players.
		if step or spare<.075 or pressure>.35:
			pressure=clampf(pressure,0.,1.)
			return [F.BLOCK,lerpf(.48,.20,pressure),0.,pressure]
	# With only a short forward swing left there is no backswing for a
	# full clear or drive. Use the existing compact defensive block.
	if fast_return and (one_step_return(1) or meet-ball.elapsed-delay<Athlete.SWING_LEAD):
		return [F.BLOCK,.42,0.,0.]
	var roll:=random.randf()
	var choice:=ai_slot(p,roll)
	# The AI selects a tactical lift or clear independently of the J binding.
	var kind:=F.choose(choice,p,v)
	if choice==1: kind=F.LIFT if absf(p.z)<2.18 else F.CLEAR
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
	if not profiles.is_empty():
		var skill:=clampf((players[1].technique*(1.-.25*players[1].fatigue)-54.)/45.,0.,1.)
		steer*=.78+.34*skill
		if kind==F.SMASH: strength=.38+.5*skill
		if kind==F.CLEAR: strength=clampf(strength+(84.-profiles[1].power)*.0035+random.randf_range(-.12,.12)*(1.-skill),.2,.84)
	# Keep the high defensive arc when rushed or reaching back. On a
	# balanced high ball use part of the clear selection for pressure.
	if kind==F.CLEAR and roll<.275 and p.y>=2.12 and absf(p.z)>3.25 and not fast_return:
		var offset:=contact_offset(1,p,true)
		if offset.y<.08 and absf(offset.x)<.85:
			var flat_depth:=clampf(.91+depth,.75,1.)
			var flat_power:=attacking_clear_power(p,steer,flat_depth,5.92+depth*2.)
			if flat_power>=0.: return [F.FLAT_CLEAR,flat_power,steer,flat_depth]
	return [kind,minf(strength,charge_limit(1)),steer,depth]

# Aim through the existing launch model so flatter clears still land
# inside the baseline for different contact depths, hands and fatigue.
func attacking_clear_power(p:Vector3,steer:float,depth:float,target_z:float)->float:
	var low:=0.
	var high:=charge_limit(1)
	var power:=-1.
	for i in 6:
		var q:=(low+high)*.5
		var probe=stroke_flight(1,p,F.FLAT_CLEAR,q,steer,depth,true)
		while not probe.landed and not probe.hit_net and probe.elapsed<3.: probe.step()
		if probe.landed and absf(probe.p.z-target_z)<.30 and absf(probe.p.x)<2.5:
			power=q
			if absf(probe.p.z-target_z)<.09: break
		if probe.p.z>target_z: high=q
		else: low=q
	return power

func finish(fault:bool,reason:String):
	reading_return=false
	dive_requested=false
	# Scoring ends immediately. A late defensive push still needs to land.
	var player=players[0]
	if receiver==0 and player.approaching and player.dive==null and not player.footwork.china_jump:
		var w=player.footwork
		# A distant miss can still be mid-stride even when the arm
		# never reached its release window.
		player.missed_reach=player.target.y<1.95 and (player.pickup_age>0. or (w.active and (w.net or player.time_to<.30)))
	if receiver==0 and not assist and (not split_only or multi!=null):
		var w=players[0].footwork
		var step=players[0].adjustment
		if wrong_step!=null or (on_route() and w.defense and w.age<w.land_at) or (step!=null and (step.quick or step.age<step.duration)):
			w.finishing_step=true
			foot_phase=FootPhase.WAIT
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

func finish_missed_step(dt:float):
	var a=players[0]
	var w=a.footwork
	if a.adjustment!=null:
		var step=a.adjustment
		step.advance(a,dt)
		if step.age>=step.duration:
			step.age+=dt
			if step.age>=step.duration+.12:
				a.adjustment=null
				w.finishing_step=false
	elif w.defense:
		w.advance_defense(a,dt)
		w.update(a,dt,intercept,destination,0.,run_speed(0))
		w.finishing_step=w.age<w.land_at+.055
	else:
		var room:=movement_room(a.position,w.direction)
		if w.advance_wrong_step(a,dt,false,landing-a.reach_center(),run_speed(0),room):
			w.finishing_step=false

func playback_rate()->float:
	return .25 if review_swing else speed

func seconds_to_contact()->float:
	return maxf(0.,maxf(earliest_hit,meet)-ball.elapsed-delay)/playback_rate()

func tick(dt:float,wall_dt:float=-1):
	var before_player:Vector3=players[0].position
	var before_opponent:Vector3=players[1].position
	# Use the previous frame's actual support and velocity before either
	# the shuttle or the runner advances. Never restart a manual approach.
	if phase==PLAY and receiver==0 and foot_phase==FootPhase.TRAVEL and low_rescue:
		try_dive(true)
	var dive=players[0].dive
	if dive!=null:
		dive.advance(players[0],dt)
		if receiver==0 and phase==PLAY and not dive.struck and dive.age>=dive.opening:
			foot_phase=FootPhase.TRAVEL
	if multi and phase==READY:
		multi.prepare_feed(self,dt)
		if multi.mode!=MultiBall.MENU:
			spend(0,effort[0].measure(players[0].position-before_player,dt,0.,players[0].weight_kg))
			spend(1,effort[1].measure(players[1].position-before_opponent,dt,0.,players[1].weight_kg))
		return
	if drill_done(): return
	# Count real key time even during slow motion and queued drill footwork.
	var held:=wall_dt if wall_dt>=0 else dt/playback_rate()
	if start_key!=0:
		start_age+=held
		if start_age>=(SMASH_CHORD if manual_smash_return() else START_CHORD): start_key=0
	if charging:
		var cap:=charge_limit(0)
		power=minf(cap,power+held/CHARGE_SECONDS)
		if power>cap-.00001: power=cap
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
	# Either player's landing can outlast the point, including a fault.
	if phase==OVER and not multi:
		if dive!=null or players[0].missed_reach: capture=true
		for a in players:
			if (a.landing_span>0. or a.footwork.defense) and a.strike_age<maxf(.51,a.footwork.landing_ready):
				capture=true
	var before:=rally
	timer+=dt
	update_jump(dt)
	if phase==OVER:
		if players[0].footwork.finishing_step: finish_missed_step(dt)
		for a in players:
			if a.footwork.china_jump and a.footwork.active: advance_china(a,dt)
			elif a.landing_span>0.: a.step_balance(dt,false,intercept,landing,0.)
	if aiming() and wrong_step==null and queued_wrong_key==0:
		# The short takeoff-to-contact interval needs immediate steering.
		# This changes the racket's target only, never the jump trajectory.
		var airborne:bool=jump_order and receiver==0 and players[0].position.y>0.
		for key in steer_keys:
			steer_keys[key]+=held
			if airborne or steer_keys[key]>HOLD_DELAY: adjust_angle(key,held)
	if phase==READY:
		var a=players[server]
		var drawing:=not serve_short if serve_clock>=0. else (server==0 and slot==1)
		var short_service:=serve_short if serve_clock>=0. else (server==0 and slot==2)
		a.short_step=move_toward(a.short_step,1. if short_service else 0.,dt/.216)
		var draw_time:=.235 if serve_clock<0. and drawing else Stroke.SERVE_DRAW
		a.serve_draw=move_toward(a.serve_draw,1. if drawing else 0.,dt/draw_time)
		if serve_clock>=0:
			serve_clock-=dt
			var service:=F.SHORT if serve_short else F.SERVE
			var contact:Vector3=a.to_global(SHORT_CONTACT if serve_short else Stroke.SERVE_CONTACT)
			if serve_short:
				ball.p=contact
			elif serve_clock<Stroke.SERVE_SWING:
				var drop:=clampf(1.-serve_clock/Stroke.SERVE_SWING,0.,1.)
				ball.p=serve_release.lerp(contact,drop)
				ball.p.y=lerpf(serve_release.y,contact.y,drop*drop)
			var outgoing:=shot_direction(server,contact,service,aim if server==0 else 0.,depth_aim if server==0 else 0.,true)
			a.prepare(contact,1,serve_clock,service,serve_strength,true,outgoing)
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
			spend(i,effort[i].measure(delta,dt,cadence,players[i].weight_kg))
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
	# Keep both supports during perception or while waiting for manual input.
	# The split already starts from the two ankles captured by begin_split.
	if receive_load>0. and phase!=READY:
		var receiving=players[1-server]
		if phase!=PLAY or rally!=1 or players[server].struck_kind<F.SERVE:
			receive_load=0.
		elif receiving.footwork.active:
			receive_load=minf(receive_load,1.-receiving.footwork.opening_mix)
		elif receiving.approaching or receiving.adjustment!=null or receive_load<1.:
			receive_load=move_toward(receive_load,0.,dt/.12)
	for i in 2:
		players[i].pose(dt,i==0 and jump_order,receive_load if i!=server else 0.)
	if phase==READY and (serve_clock<0. or serve_clock>=Stroke.SERVE_SWING):
		# Track the fitted display hand, including differences in wingspan.
		var a=players[server]
		var palm:Vector3=a.shape.get_bone_global_pose(a.bones.HandL).origin
		var elbow:Vector3=a.shape.get_bone_global_pose(a.bones.WristL).origin
		var fingers:=palm+(palm-elbow).normalized()*.096
		ball.p=a.to_global(SHORT_CONTACT.lerp(fingers,smoothstep(0.,1.,a.serve_draw)))
		serve_release=ball.p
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
	if not pause:
		var motion:=controller.camera_motion(dt)
		if motion!=Vector2.ZERO: arena.rotate_view(self,motion)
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
	if phase!=PLAY or (receiver==0 and (slot<0 or locked_hand==0)) or (receiver==1 and ai_choice.is_empty()): return
	# Intercepts are actual trajectory samples. An uncertain or late return
	# falls back to playing in fire() once contact is confirmed.
	var remaining:float=meet-ball.elapsed
	if remaining<=0 or meet<earliest_hit or meet<reaction+.05: return
	var eta:=maxf(0.,remaining-delay)/rate
	if eta>lead: return
	var receiving=players[receiver]
	var rise:float=jump_height if receiver==0 and jump_order else receiving.position.y
	if waiting_to_land or receiving.recovering_backhand() or wrong_step!=null or not can_return(receiver,intercept,rise): return
	var kind:int=receiving.kind if receiver==1 else player_shot(intercept,expected_velocity)
	var strength:float=receiving.effort if receiver==1 else power
	if receiver==0 and charging: strength=minf(charge_limit(0),power+eta/CHARGE_SECONDS)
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
		F.LIFT,F.HIGH_LIFT,F.PUSH,F.SERVE,F.CLEAR,F.FLAT_CLEAR:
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
		# Long exchanges can exceed two minutes. Check each flight separately.
		var last_hit_tick:=0
		for j in 360*120:
			if phase==OVER: break
			if j-last_hit_tick>6*120: break
			if receiver==0 and slot<0:
				slot=(i+rally)%SLOTS.size()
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
				last_hit_tick=j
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
			print("timeout at point ",i+1,", strokes ",rally)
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
	# Every stroke before SERVE in the enum must occur on both hands.
	get_tree().quit(0 if total>120 and jumps>0 and dist_count==0 and counts.size()==2*F.SERVE and scores[0]>0 and scores[1]>0 else 2)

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


