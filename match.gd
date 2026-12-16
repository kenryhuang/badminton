extends Node3D
const Court=preload("res://court.gd")
const F=preload("res://flight.gd")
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
var energy:=[1.,1.]
var save_ok:=true
var rest_clock:=0.
var replay:=Replay.new()
const Hud=preload("res://hud.gd")
const SLOTS=[KEY_SPACE,KEY_J,KEY_K,KEY_L,KEY_I,KEY_O]
const CHARGE_SECONDS:=.60
const STANCE_GAP:=.47
const ROUND_HEAD_LIMIT:=1.0
var round_head:=false
const FOREHAND:=1
const BACKHAND:=-1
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
var guide:=true
var player_guide:=true
var pause:=false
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
const STEER_KEYS=[KEY_A,KEY_D,KEY_W,KEY_S]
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
enum FootPhase { RECOVER, WAIT, SPLIT, TRAVEL, PLANTED }
var foot_phase:=FootPhase.WAIT
var split_only:=false
var drill_choice:=0
var drill_playing:=false
var split_camera:=0
const BASE_MARK:=Vector3(0,0,3.19)
var aim_path:=PackedVector3Array()
var aim_velocity:=Vector3.ZERO
var aim_kind:=F.CLEAR
var aim_result:=""
var preview_wait:=0.0
var speed:=1.0
var review_swing:=false
var show_rig:=false
var sounds=[]
const SYNC_FILE:="user://audio_sync.cfg"
const MAX_LEAD_MS:=200
var auto_lead_ms:=0
var audio_lead_ms:=0
var audio_hint:=0.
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

func apply_profile(i:int,p:Dictionary):
	var a=players[i]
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

func continue_point():
	if tour:
		if tour.d.pause_kind=="match":
			tour.advance()
			save_ok=tour.save_progress() if menu else true
			if menu: menu.show_draw(tour)
			return
		var rest:float={"game":.42,"interval":.20,"":.025}[tour.d.pause_kind]
		for i in 2: energy[i]=minf(1.,energy[i]+rest)
		tour.resume_play()
		scores=tour.d.score.duplicate()
		if rest>.03: arena.set_venue(tour.d.venue,tour.d.end==1)
		save_event()
	reset()

func run_speed(i:int)->float:
	if not tour: return 5.58 if i==0 else 3.7
	return profiles[i].speed*(.78+.22*energy[i])

func height_delta(i:int)->float:
	return (profiles[i].height-180)*.01 if tour else 0.

func apply_power(outgoing,i:int,kind:int):
	if tour and kind in [F.SMASH,F.KILL,F.CLEAR,F.DRIVE,F.LIFT]:
		var base:float=outgoing.v.length()
		var bonus:=clampf((profiles[i].power-84)*.0035,-.12,.07)
		# Taper positive bonuses near the ceiling so the last bit of charge still counts.
		var gain:=minf(base*bonus,(F.MAX_KMH/3.6-base)*.5)
		outgoing.v=outgoing.v.normalized()*(base+gain)*(.90+.1*energy[i])
	return outgoing

func spend(i:int,amount:float):
	if tour: energy[i]=maxf(.05,energy[i]-amount*84./profiles[i].stamina)

func reset():
	drill_choice=0
	drill_playing=false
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

func clear_choice():
	if phase==PLAY and receiver==0 and on_route():
		foot_phase=FootPhase.WAIT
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
		jump_order=false
		if jump_time<0 and players[0].position.y<=0:
			jump_time=2
			players[0].knee_bend=0
			players[0].launch_time=-1.
		if phase==PLAY and receiver==0:
			plan_stance(stance_for(players[0]))
	steer_keys.clear()
	aim=0
	depth_aim=0
	aim_path.clear()
	preview_wait=0
	locked_hand=0
	slot=-1
	power=.5
	charging=false

# Switch held movement keys to steering once, even when the contact is
# selected by holding Space. Switching shot types keeps the same aim.
func start_aim():
	if aiming(): return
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
		else: manual_intercept()
		selected=F.choose(slot,intercept,expected_velocity)

func _notification(what):
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		steer_keys.clear()
		if charging: clear_choice()

func inspecting_split()->bool:
	return split_only and not drill_playing and phase==PLAY and receiver==0 and not tour

# Six reproducible opponent feeds. Use the actual flight solver and plan()
# for every feed, including a lateral ball intercepted well before landing.
func split_feed(index:int):
	if tour or index<0 or index>=6: return
	var view:=split_camera
	split_only=true
	server=0
	reset()
	split_camera=view
	var side:=1 if index%2 else -1
	var front:=index<2
	var source:=Vector3(side*1.42,1.13,-1.26) if front else Vector3(side*1.14,2.42,-4.85)
	var power_ratio:float=[.34,.66,.006][index>>1]
	ball=F.shot(source,F.NET if front else F.CLEAR,-1,side*(.18 if front else .32),0.,power_ratio)
	phase=PLAY
	receiver=0
	last="网前球" if front else "高远球"
	launch=ball.v.length()*3.6
	var a=players[0]
	a.serving=false
	a.position=BASE_MARK
	players[1].position=Vector3(source.x+.44,0.,source.z-.52)
	players[1].strike(source,F.NET if front else F.CLEAR,1,power_ratio,ball.v)
	plan()
	a.pose(0.)
	players[1].pose(0.)
	arena.update_view(self,0.)

# A rear forehand needs room behind the overhead contact. Other drills
# stop at the edge of the reach circle around the ground target.
func start_drill(hold:bool):
	var a=players[0]
	if hold or a.covers(landing):
		# No extra stride when the outer circle already contains the ball.
		destination=a.position
		a.footwork=Athlete.Footwork.new()
		a.footwork.split_only=true
		a.footwork.planted=not hold
		a.footwork.begin_split(a,landing)
	else:
		a.hand=stance_for(a)
		destination=reach_mark(a,landing)
		intercept=landing
		if landing.z>a.position.z:
			for sample in candidates:
				if sample[1].y<0. and sample[0].y>1.8:
					var high:Vector3=sample[0]
					intercept.y=high.y
					destination=rear_mark(a,high,destination,sample[2]-ball.elapsed-delay)
					break
		var run:float=a.position.distance_to(destination)/run_speed(0)
		var available:=maxf(meet-ball.elapsed-delay,run+.19)
		a.plan_footwork(landing,intercept,destination,reaction,available,run_speed(0))
	a.approaching=true
	a.time_to=1.
	a.prep=0.
	a.strike_age=10.
	a.run=0.
	a.stride=Vector3.ZERO
	a.split_stance=0.
	foot_phase=FootPhase.SPLIT

# Keep the same footwork object, support position and live flight when
# the player elects to play out a drill. No second hop or teleport.
func play_drill_shot():
	var a=players[0]
	var rear:bool=a.footwork.right_rear
	for sample in candidates:
		var p:Vector3=sample[0]
		var eta:float=sample[2]-ball.elapsed-delay
		if eta<.135 or not a.can_intercept(p,landing,eta): continue
		if rear and (sample[1].y>=0. or p.y<=1.8): continue
		intercept=p
		expected_velocity=sample[1]
		meet=sample[2]
		planned_hand=a.hand
		locked_hand=a.hand
		slot=4 if rear and drill_choice==KEY_SPACE else 1
		power=.65
		drill_playing=true
		if slot==4: request_jump()
		return
	drill_choice=0

func split_input(key:int,hold:bool)->bool:
	if not split_only or tour or pause: return false
	if key>=KEY_1 and key<=KEY_6:
		split_feed(key-KEY_1)
		return true
	if not inspecting_split(): return false
	if key in STEER_KEYS or ARROW_AIM.has(key):
		if foot_phase==FootPhase.WAIT:
			start_drill(hold)
		return true
	if key==KEY_F2:
		split_camera=(split_camera+1)%3
		arena.update_view(self,0.)
		return true
	var w=players[0].footwork
	if key in [KEY_SPACE,KEY_J] and foot_phase!=FootPhase.WAIT and not w.split_only and (w.right_rear or w.net):
		drill_choice=key
		return true
	if key==KEY_SPACE and foot_phase==FootPhase.PLANTED:
		reset()
		return true
	return key in SLOTS or key in [KEY_F,KEY_BACKSPACE]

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
	# Use the same clock for the hop, ground push and last plant.
	# travel_at includes the part of the tick crossing the split boundary.
	var elapsed:float=w.age+dt-w.drive_start
	var advance:float=w.planned_advance(dt)
	a.move_to(destination,advance/dt,dt)
	a.step_balance(dt,false,intercept,landing,1.)
	# Set the racket while travelling, without triggering a swing or
	# locking the legs before the player has finished the last stride.
	var progress:=smoothstep(0.,w.lead_time,elapsed)
	var shot:=F.NET if w.net else (F.CLEAR if w.rear else F.DRIVE)
	var target:=intercept
	if not w.rear: target.y=.72 if w.net else 1.15
	a.prepare(target,a.hand,lerpf(.62,.44 if w.right_rear else .20,progress),shot,.5,false)
	w.update(a,dt,intercept,destination,maxf(.75,meet-ball.elapsed-delay),run_speed(0))
	a.pose(dt)
	players[1].pose(dt)
	if w.age>=w.split_time: foot_phase=FootPhase.TRAVEL
	var done:bool=elapsed>=w.lead_time and (not w.closing or w.elapsed_close>=w.duration)
	if done: foot_phase=FootPhase.PLANTED

func _input(event):
	if settings.handle(event): return
	if menu and menu.visible:
		menu.handle(event)
		return
	if not event is InputEventKey or event.echo: return
	var key=event.physical_keycode if event.physical_keycode in STEER_KEYS else event.keycode
	if not event.pressed:
		steer_keys.erase(key)
		if charging and key==SLOTS[slot]:
			charging=false
			if phase==READY:
				if pause: clear_choice()
				else: wind_up(slot==2,power)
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
	if key in [KEY_ESCAPE,KEY_F1]:
		steer_keys.clear()
		pause=not pause
		return
	if key==KEY_F11:
		var w=get_window()
		w.mode=Window.MODE_WINDOWED if w.mode==Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
	if key in [KEY_F3,KEY_F4,KEY_F5] and not event.alt_pressed:
		change_audio_lead(key)
		return
	if key==KEY_R:
		if tour: return
		pause=false
		scores=[0,0]
		best=0
		server=0
		reset()
	if pause: return
	if key==KEY_G and not tour:
		split_only=not split_only
		if phase==PLAY: reset()
		return
	if split_input(key,event.shift_pressed): return
	if key==KEY_F and phase==PLAY and slot>=0:
		if receiver==0: request_step()
		elif not jump_queued: step_queued=true
		return
	if key in STEER_KEYS or ARROW_AIM.has(key):
		if phase==PLAY or (phase==READY and server==0):
			steer_keys[key]=0.0
			if aiming(): adjust_angle(key,0.0)
			elif phase==PLAY and receiver==0 and foot_phase==FootPhase.WAIT:
				var delta:Vector3=landing-players[0].reach_center()
				if Athlete.Footwork.toward(movement_keys(),delta): start_approach()
		return
	if serve_clock>=0: return
	if key==KEY_F2 and phase==READY:
		pose_view=(pose_view+1)%3
		return
	if key==KEY_TAB:
		var enabled:=not (guide or player_guide)
		settings.apply_options(enabled,enabled,assist)
	if key==KEY_M: settings.apply_options(guide,player_guide,not assist)
	if key==KEY_V: review_swing=not review_swing
	if key==KEY_T: speed=1.0 if speed<1 else .82
	if key==KEY_BACKSPACE:
		var pressed:=steer_keys.duplicate()
		if phase==PLAY and receiver==0: sound_sent=false
		clear_choice()
		steer_keys=pressed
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
			begin_charge(SLOTS.find(key))
		elif slot>=0:
			if receiver==0: request_jump()
			elif not step_queued: jump_queued=true
		else:
			start_aim()
			charging=false
			power=.5
			slot=0
			preview_wait=0
			if receiver==0:
				lock_stance()
				if on_route() and players[0].footwork.right_rear: request_jump()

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

func behind_body(p:Vector3)->float:
	if phase!=PLAY or receiver!=0: return 0.
	if step_chosen and step_distance>0.: return maxf(0.,p.z-players[0].step_to.z)
	if assist and not step_chosen: return 0.
	var offset:Vector3=players[0].contact_offset(p,landing,meet-ball.elapsed)
	return maxf(0.,offset.z)

func player_flight(origin:Vector3,kind:int,strength:float):
	return apply_power(F.shot(origin,kind,1,aim,depth_aim,strength,jump_order,behind_body(origin)),0,kind)

func update_aim_preview(dt:float):
	# A preselected shot has no contact point until the AI has returned.
	if not aiming() or (phase==PLAY and receiver!=0):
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
	var a=players[index]
	var origin:Vector3=ball.p
	var outgoing=player_flight(origin,kind,force_ratio) if index==0 else F.shot(origin,kind,a.side,steer,depth,force_ratio)
	if index==1: apply_power(outgoing,1,kind)
	spend(index,.009+.009*force_ratio+(.015 if kind in [F.SMASH,F.KILL] else 0.)+(.02 if index==0 and jump_order else 0.))
	var vector:Vector3=outgoing.v
	last_power=force_ratio if index==0 and slot>0 else -1.0
	if recording: print("DEMO ",timer," ",index," ",F.NAMES[kind]," ",origin," ",vector.length()*3.6)
	last_jump=index==0 and jump_order and a.position.y>.12
	if index==0: jump_order=false
	a.strike(origin,h,kind,force_ratio,vector)
	if not sound_sent: play_sound(impact_sound(kind,last_power,last_jump))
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
	if index==0: clear_choice()
	preview_wait=0
	plan()

func stance_for(a)->int:
	var dx:float=(landing.x-a.reach_center().x)*a.side
	if dx>=0.: return FOREHAND
	if a.side<0 or dx < -ROUND_HEAD_LIMIT: return BACKHAND
	# Test the remaining incoming path, not its apex on the opponent's side.
	# A low left drive still needs the backhand. Once locked, never reclassify.
	var first:=maxf(reaction+.05,ball.elapsed+(.108 if slot>=0 else F.DT))
	var dz:float=landing.z-a.reach_center().z
	var left_rear:=dz>0. and not Athlete.Footwork.is_lateral(dx,dz)
	for sample in candidates:
		var p:Vector3=sample[0]
		if sample[2]<first or p.y<=1.80: continue
		# A left rear overhead needs time to pad, turn and get under the shuttle.
		# The last reachable high sample is the deadline, not the landing time.
		if left_rear:
			var travel:=Vector2(p.x-a.position.x,p.z-a.position.z).length()
			var run_time:=maxf(0.,travel-.62)/run_speed(0)
			var available:float=sample[2]-ball.elapsed-delay
			var setup:=Athlete.Footwork.split_duration(available,run_time)+.085
			if available<setup+run_time: continue
		# The player can still run until shot selection freezes manual travel.
		if not assist and not on_route() and (slot>=0 or not left_rear) and not a.can_intercept(p,landing,sample[2]-ball.elapsed): continue
		return FOREHAND
	return BACKHAND

func wants_round_head(a,h:int)->bool:
	return a.side==1 and h==FOREHAND and landing.x<a.reach_center().x

func movement_keys()->Vector3:
	var keys:=Vector3.ZERO
	for arrow in ARROW_AIM:
		if not (steer_keys.has(arrow) or steer_keys.has(ARROW_AIM[arrow])): continue
		match arrow:
			KEY_LEFT: keys.x-=1.
			KEY_RIGHT: keys.x+=1.
			KEY_UP: keys.z-=1.
			KEY_DOWN: keys.z+=1.
	return keys

func on_route()->bool:
	return foot_phase in [FootPhase.SPLIT,FootPhase.TRAVEL,FootPhase.PLANTED]

# Snapshot the route at the first valid press. The run changes the distance
# to the corner, but must not undo the hand choice made at the split.
func start_approach():
	if receiver!=0 or foot_phase!=FootPhase.WAIT or step_chosen: return
	var a=players[0]
	foot_phase=FootPhase.SPLIT
	if locked_hand==0:
		plan_stance(stance_for(a))
	elif not jump_order:
		plan_stance(locked_hand)
	a.plan_footwork(landing,intercept,destination,reaction,meet-ball.elapsed-delay,run_speed(0))
	if not a.footwork.active: foot_phase=FootPhase.WAIT

func plan():
	drill_choice=0
	drill_playing=false
	foot_phase=FootPhase.WAIT if receiver==0 else FootPhase.RECOVER
	if inspecting_split():
		# Preselected shots and held recovery keys cannot start the split.
		clear_choice()
	# A return-to-base key still held at opponent contact is not a new
	# movement command. Keep preselected shot steering separate.
	if receiver==0 and slot<0: steer_keys.clear()
	step_used=false
	earliest_hit=0.0
	var ghost=F.new(ball.p,ball.v)
	reaction=.095 if receiver==0 else random.randf_range(.14,.27)
	if tour and receiver==1: reaction=lerpf(.33,.12,(profiles[1].level-58)/39.)+random.randf_range(-.026,.026)
	candidates.clear()
	high_points.clear()
	var samples=[]
	var step:=0
	var low_contact:=receiver==0 and (not assist or inspecting_split())
	while not (ghost.landed or ghost.hit_net) and ghost.elapsed<5:
		ghost.step()
		step+=1
		if step%4:
			if low_contact and ghost.p.z>.32 and ghost.p.y>=.20 and ghost.p.y<.65:
				candidates.append([ghost.p,ghost.v,ghost.elapsed])
			continue
		samples.append(ghost.p)
		var p:Vector3=ghost.p
		if p.z*players[receiver].side<.32 or p.y<(.20 if low_contact else .27): continue
		if receiver==0 and p.y>=2.68 and p.y<=JUMP_REACH+height_delta(0) and ghost.v.y<0:
			high_points.append([p,ghost.v,ghost.elapsed])
		if p.y>(NORMAL_REACH if receiver==0 else 2.62)+height_delta(receiver): continue
		candidates.append([p,ghost.v,ghost.elapsed])
	landing=ghost.p
	apex=ghost.peak
	prediction.clear()
	for i in 31:
		if samples.size()>1: prediction.append(samples[floori((i+1)*samples.size()/32.0)])
	# Wait for the incoming flight before committing a pre-held shot.
	if inspecting_split():
		destination=players[0].position
		meet=ghost.elapsed
		return
	plan_stance(stance_for(players[receiver]))
	if receiver==0:
		if slot<0 and Input.is_key_pressed(KEY_SPACE):
			start_aim()
			slot=0
		if slot>=0: lock_stance()
		if jump_queued: request_jump()
		if step_queued: request_step()
	selected=F.choose(maxi(0,slot),intercept,expected_velocity)
	if receiver==1:
		players[1].plan_footwork(landing,intercept,destination,reaction,meet,run_speed(1))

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
	step_queued=false
	if step_chosen or step_used or receiver!=0 or locked_hand==0: return
	var a=players[0]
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
		var budget:float=a.step_budget(when-ball.elapsed)
		if budget<shortest or when<earliest_hit:
			too_late=true
			continue
		var stride:=clampf(preferred,shortest,minf(budget,farthest))
		var end:=center+direction*stride
		if absf(end.x)>3.23 or end.z<.36 or end.z>7.21: continue
		var d:=p-end
		var gap:=Vector2(d.x,d.z).length()
		var height:=lerpf(2.29,1.28,smoothstep(.70,1.40,gap))
		if slot==3: height=1.55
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
	a.start_step(goal)
	step_hint="跨步 %.2f 米"%length

# Select a real earlier point on the incoming shuttle's descending path.
# The launch must leave enough time to reach the apex and the correct side.
func jump_sample()->Array:
	if jump_order or jump_time<.45 or locked_hand==0 or step_used: return []
	for sample in high_points:
		var p:Vector3=sample[0]
		var eta:float=sample[2]-ball.elapsed
		var rise:=sqrt(2.0*(p.y-2.37)/JUMP_G)
		if eta<rise or sample[2]>=meet or sample[2]<earliest_hit: continue
		var w=players[0].footwork
		var mark:Vector3=destination if on_route() and w.right_rear else stance_mark(p,locked_hand,1)
		var run_time:float=players[0].position.distance_to(mark)/run_speed(0)
		if (not assist and not on_route()) or step_chosen:
			if not players[0].can_intercept(p,landing,eta): continue
			return sample
		var wait:float=maxf(0.,players[0].footwork.split_time-players[0].footwork.age) if on_route() else maxf(0.,reaction-ball.elapsed)
		if on_route() and w.right_rear:
			# Both soles must have settled before the two-foot preload.
			var plant_in:float=maxf(0.,w.drive_start+w.lead_time-w.age)
			if eta-delay<plant_in+rise+.145: continue
		if run_time+wait>eta+.01: continue
		if absf(mark.x-p.x)>.63: continue
		return sample
	return []

func request_jump():
	jump_queued=false
	if jump_order: return
	if step_used:
		jump_hint="本拍已跨步"
		return
	var sample:=jump_sample()
	if sample.is_empty():
		jump_hint="来球偏低" if high_points.is_empty() else "起跳时机不足"
		return
	jump_order=true
	intercept=sample[0]
	expected_velocity=sample[1]
	meet=sample[2]
	if not (on_route() and players[0].footwork.right_rear):
		destination=stance_mark(intercept,locked_hand,1)
	jump_height=intercept.y-2.37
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
	if jump_time>span and jump_order:
		jump_order=false
	if jump_time>span+.145:
		a.knee_bend=0
		a.launch_time=-1.
		jump_time=2

# Choose the closest base of support for the actual point of contact.
# Keep a little room for braking. High balls need more room overhead and
# cannot be taken a full arm's length behind the shoulder.
func reach_mark(a,p:Vector3)->Vector3:
	var delta:=Athlete.Footwork.flat(p-a.position)
	var high:=smoothstep(1.68,2.32,p.y)
	var radius:float=a.reach_radius
	var budget:=lerpf(radius,minf(radius,.94),high)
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

# Allow for braking and a short, loaded right-foot plant. Spend spare
# flight time getting behind the shuttle, never at the expense of contact.
func rear_mark(a,point:Vector3,nearest:Vector3,eta:float)->Vector3:
	var delta:=Athlete.Footwork.flat(landing-a.reach_center())
	if a.side!=1 or a.hand!=FOREHAND or point.y<=1.80 or delta.x<=.12 or delta.z<=0.:
		return nearest
	if Athlete.Footwork.is_lateral(delta.x,delta.z): return nearest
	var lateral:float=minf(.47,a.reach_radius*.64)
	var depth:float=minf(.52,a.reach_radius*.72)
	var behind:=Vector3(clampf(point.x-lateral,-2.76,2.76),0.,minf(6.93,point.z+depth))
	var budget:=run_speed(0)*maxf(0.,eta-.106-.077-.08)
	var from:=Athlete.Footwork.flat(a.position)
	if from.distance_to(behind)<=budget: return behind
	if from.distance_to(nearest)>=budget: return nearest
	# Interpolate only within the reachable corridor.
	var low:=0.
	var high:=1.
	for i in 10:
		var part:=(low+high)*.5
		if from.distance_to(nearest.lerp(behind,part))<=budget: low=part
		else: high=part
	return nearest.lerp(behind,low)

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
		var run_time:float=a.position.distance_to(mark)/run_speed(receiver)
		var depart:=maxf(reaction,ball.elapsed)
		if receiver==0 and foot_phase==FootPhase.SPLIT:
			depart=ball.elapsed+delay+Athlete.Footwork.split_duration(when-ball.elapsed-delay,run_time)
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
	if guided and receiver==0 and meet<9.:
		destination=rear_mark(a,intercept,destination,meet-ball.elapsed-delay)
	if receiver==0 and not assist: manual_intercept()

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
		var target:=1.60 if slot==3 else lerpf(2.35,1.36,smoothstep(.94,1.66,gap))
		if absf(p.z)<2.18 and slot in [2,5]: target=1.30
		var cost:=absf(p.y-target)+.18*absf(offset.z+.40)+.08*absf(offset.x)+.12*when
		if cost<best_cost:
			best_cost=cost
			intercept=p
			expected_velocity=sample[1]
			meet=when

func lock_stance():
	if locked_hand!=0: return
	locked_hand=planned_hand if on_route() else stance_for(players[0])
	var old_round:=round_head
	if not on_route(): round_head=wants_round_head(players[0],locked_hand)
	# Late key-down still requires an actual forward swing.
	earliest_hit=ball.elapsed+.108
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
	if assist: start_approach()

func limit_stance(mark:Vector3,current_x:float)->Vector3:
	# Stop at the prepared position. If already inside the racket gap,
	# allow retreat without snapping the player sideways.
	if locked_hand==FOREHAND:
		mark.x=minf(mark.x,maxf(current_x,destination.x))
	elif locked_hand==BACKHAND:
		mark.x=maxf(mark.x,minf(current_x,destination.x))
	return mark

func movement(dt:float):
	if receiver==0 and not inspecting_split() and slot<0 and (Input.is_key_pressed(KEY_SPACE) or automation):
		start_aim()
		slot=0
	var manual:=Vector3.ZERO if aiming() else movement_keys()
	if receiver==0:
		if slot>=0:
			lock_stance()
			# Assistance can also be enabled after the player has selected a shot.
			if assist and foot_phase==FootPhase.WAIT: start_approach()
		selected=F.choose(maxi(0,slot),intercept,expected_velocity)
	for i in 2:
		var a=players[i]
		var mark:Vector3=a.position
		var rate:=run_speed(i)
		var stepping:=i==0 and i==receiver and step_chosen and step_distance>0.
		var guided:=i==receiver and (i==1 or (on_route() and not step_chosen))
		if guided:
			if i==0 or ball.elapsed>reaction: mark=destination
		elif i!=receiver and (i==1 or assist):
			# Follow through and land before the ordinary trip back to base.
			var returning:bool=a.footwork.lunge>.9
			if ball.elapsed>(.145 if returning else .22):
				mark=BASE_MARK*a.side
				rate=run_speed(i)*.86 if tour else (3.94 if i==0 else 3.27)
				if returning: rate*=smoothstep(.145,.24,ball.elapsed)
		elif i==0 and not step_chosen and manual!=Vector3.ZERO:
			mark+=manual
			mark.x=clampf(mark.x,-3.23,3.23)
			mark.z=clampf(mark.z,.36,7.21)
		if i==0 and receiver==0: mark=limit_stance(mark,a.position.x)
		# Do not start running back to base while still descending.
		if i==0 and a.position.y>0 and not jump_order: mark=a.position
		var moved:bool=not mark.is_equal_approx(a.position)
		var before_move:Vector3=a.position
		if stepping:
			if meet-ball.elapsed<=a.step_duration+a.SWING_LEAD+.01:
				a.advance_step(dt)
				if a.step_time>=a.step_duration: step_hint="右脚已落地"
		else:
			a.release_step(dt)
			var travel_rate:=rate
			if guided and a.footwork.active:
				var remaining:float=Athlete.Footwork.flat(mark-a.position).length()
				travel_rate*=a.footwork.travel_dt(dt,meet-ball.elapsed-delay,remaining,rate)/dt
			a.move_to(mark,travel_rate,dt)
			if i==0 and guided and a.footwork.age+dt>=a.footwork.split_time:
				foot_phase=FootPhase.PLANTED if Athlete.Footwork.flat(mark-a.position).length()<.001 else FootPhase.TRAVEL
		spend(i,a.position.distance_to(before_move)*.006)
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
			if not stepping: a.step_balance(dt,i==1 or locked_hand!=0,intercept,landing,until)
			if i==0:
				var outgoing:=F.direction(intercept,selected,1,aim,depth_aim,jump_order,behind_body(intercept))
				a.prepare(intercept,planned_hand,until,selected,power,locked_hand!=0,outgoing)
			else:
				# Prepare the same face and stroke that the AI will use on contact.
				var state:int=random.state
				var choice:=ai_stroke(intercept,expected_velocity)
				random.state=state
				var outgoing:=F.direction(intercept,choice[0],-1,choice[2],choice[3])
				a.prepare(intercept,planned_hand,until,choice[0],choice[1],true,outgoing)
			if guided: a.footwork.update(a,dt,intercept,destination,until,rate)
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
	if ball.elapsed<reaction+.05: return
	if tour and rally==1 and receiver==1 and Court.service_out(landing,1,scores[0]): return
	var h:=locked_hand if receiver==0 else planned_hand
	if not in_reach(receiver,p,a.position.y): return
	if receiver==0:
		fire(0,F.choose(slot,p,ball.v),h,power)
		return
	var choice:=ai_stroke(p,ball.v)
	fire(1,choice[0],h,choice[1],choice[2],choice[3])

func ai_stroke(p:Vector3,v:Vector3)->Array:
	var kind:=F.choose(ai_slot(p,random.randf()),p,v)
	# The opponent chooses the same three controls as the player.
	var direction:float=-signf(p.x) if absf(p.x)>.9 else (-1. if random.randf()<.5 else 1.)
	var steer:=direction*random.randf_range(.32,.77)
	var depth:=random.randf_range(-.17,.17)
	var strength:=random.randf_range(.41,.60)
	match kind:
		F.CLEAR: strength=clampf(.5+.09*(absf(p.z)-4.5),.22,.66)
		F.DRIVE: depth=clampf((1.92-p.y)*1.5,0.,1.)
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
	winner=receiver if fault else 1-receiver
	if tour:
		tour.point(winner)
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

# Include the crossover step and recovery in V review. Sound timing
# integrates exactly the same ramp as the simulation.
func review_span()->float:
	if phase==PLAY and receiver==0 and locked_hand!=0:
		if jump_order and selected==F.SMASH: return .48
		if step_used and step_chosen: return players[0].step_duration+.21
		return .52 if locked_hand<0 and intercept.y>1.80 else .17
	if players[0].landing_span>0. and players[0].strike_age<.64: return .49
	return .42 if players[0].struck_hand<0 and players[0].hit.y>1.80 and phase==PLAY else .17

func playback_rate()->float:
	if not review_swing: return speed
	if inspecting_split() and foot_phase in [FootPhase.SPLIT,FootPhase.TRAVEL]: return .25
	var time:float=players[0].strike_age
	if phase==READY and server==0 and serve_clock>=0: time=-serve_clock
	elif phase==PLAY and receiver==0 and locked_hand!=0:
		time=ball.elapsed-maxf(meet,earliest_hit)
	var span:=review_span()
	return lerpf(.25,speed,smoothstep(span,span+.15,absf(time)))

func seconds_to_contact()->float:
	var remaining:=maxf(0,maxf(earliest_hit,meet)-ball.elapsed)
	if not review_swing or locked_hand==0: return remaining/speed
	# Integrate the short slow-motion ramp in wall-clock time.
	var span:=review_span()
	var total:=minf(remaining,span)/.25+maxf(0,remaining-span-.15)/speed
	var step:=clampf(remaining-span,0,.15)/10.0
	for i in 10:
		total+=step/lerpf(.25,speed,smoothstep(span,span+.15,span+(i+.5)*step))
	return total

func tick(dt:float,wall_dt:float=-1):
	if inspecting_split():
		# Leave the received ball visible until the player presses a key.
		if foot_phase!=FootPhase.WAIT:
			tick_split(dt)
			# Keep the real shuttle in flight until it enters the reach circle.
			var w=players[0].footwork
			var can_play:bool=not w.split_only and (w.right_rear or w.net)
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
		if ball.elapsed>=.18: return
	var capture:=phase==PLAY or (phase==READY and serve_clock>=0)
	# A winning smash can reach the floor before the player's second
	# foot lands. Save the remaining live poses with the shuttle at rest.
	if phase==OVER and winner==0 and players[0].landing_span>0. and players[0].strike_age<.51:
		capture=true
	var before:=rally
	timer+=dt
	update_jump(dt)
	# Use real key duration even during swing slow motion.
	var held:=wall_dt if wall_dt>=0 else dt/speed
	if aiming():
		for key in steer_keys:
			steer_keys[key]+=held
			if steer_keys[key]>HOLD_DELAY: adjust_angle(key,held)
	if charging:
		power=minf(1.0,power+held/CHARGE_SECONDS)
		if power>.99999: power=1.0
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
	elif phase==PLAY:
		movement(dt)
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
			elif ball.elapsed>=maxf(meet,earliest_hit)-.004 and (receiver==1 or slot>=0):
				return_ball()
				# Leave the shuttle at the strings for the impact frame even
				# when a low scoop fell on an odd 240 Hz trajectory sample.
				if rally!=before: break
		update_trail(held)
	cue_impact(dt,held)
	for a in players: a.pose(dt)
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
		if phase==OVER and timer>1.25: reset()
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
	audio_hint=maxf(0.,audio_hint-dt)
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
	audio_lead_ms=auto_lead_ms if key==KEY_F5 else clampi(audio_lead_ms+(10 if key==KEY_F3 else -10),0,MAX_LEAD_MS)
	audio_hint=3.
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
		play_sound(impact_sound(F.SERVE,serve_strength if server==0 and slot>0 else -1.,false))
		return
	if phase!=PLAY or (receiver==0 and (slot<0 or locked_hand==0)): return
	# Intercepts are actual trajectory samples. An uncertain or late return
	# falls back to playing in fire() once contact is confirmed.
	var remaining:float=meet-ball.elapsed
	if remaining<=0 or meet<earliest_hit or meet<reaction+.05: return
	var eta:=maxf(0.,remaining-delay)/rate
	if eta>lead: return
	if not in_reach(receiver,intercept,jump_height if jump_order else 0.): return
	var kind:int=players[1].kind if receiver==1 else F.choose(slot,intercept,expected_velocity)
	var strength:=power if receiver==0 and slot>0 else -1.
	if receiver==0 and charging: strength=minf(1.,power+eta/CHARGE_SECONDS)
	sound_sent=true
	play_sound(impact_sound(kind,strength,jump_order))

# The default power on automatic returns is not a held key.
func impact_sound(kind:int,manual_power:float,airborne:bool)->int:
	var smash:=kind==F.SMASH or (kind==F.KILL and airborne)
	return 1 if smash or manual_power>=.5-.00001 else 0

# Dry cork slap. A broadband crack and a short low-mid punch share one onset.
func hard_hit_sound()->AudioStreamWAV:
	var wav:=AudioStreamWAV.new()
	wav.format=AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate=48000
	var rng:=RandomNumberGenerator.new()
	rng.seed=1327
	var pcm:=PackedByteArray()
	var count:=roundi(.042*wav.mix_rate)
	pcm.resize(2*count)
	var fast:=0.
	var slow:=0.
	for i in count:
		var t:=float(i)/wav.mix_rate
		var noise:=rng.randf_range(-1,1)
		fast+=.61*(noise-fast)
		slow+=.16*(noise-slow)
		var snap:=1.65*(fast-slow)*exp(-202*t)+.38*(noise-fast)*exp(-530*t)
		var thump:=.64*sin(TAU*(585.-13100.*t)*t)*exp(-290*t)
		var crack:=.40*sin(TAU*(2175.-25500.*t)*t)*exp(-405*t)
		var y:=tanh(2.6*(snap+thump+crack))*minf(1.,t*24000.)*exp(-42*t)
		pcm.encode_s16(i*2,roundi(y*31000))
	wav.data=pcm
	return wav

func ordinary_hit_sound()->AudioStreamWAV:
	var rng:=RandomNumberGenerator.new()
	rng.seed=331
	var wav:=AudioStreamWAV.new()
	wav.format=AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate=24000
	var data:=PackedByteArray()
	data.resize(14400)
	for i in 7200:
		var t:=i/24000.0
		var y:float=(.36*sin(TAU*(860-2600*t)*t)+.57*rng.randf_range(-1,1))*exp(-t*80)
		data.encode_s16(i*2,roundi(y*26500))
	wav.data=data
	return wav

func create_audio():
	for clip in [ordinary_hit_sound(),hard_hit_sound()]:
		var voice:=AudioStreamPlayer.new()
		voice.stream=clip
		add_child(voice)
		sounds.append(voice)

func play_sound(idx:int):
	if DisplayServer.get_name()!="headless" and (not automation or recording): sounds[idx].play()

func trial():
	automation=true
	random.seed=343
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
		reasons[result]=reasons.get(result,0)+1
		total+=rally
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


