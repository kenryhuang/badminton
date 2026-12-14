extends Node3D
const F=preload("res://flight.gd")
const Athlete=preload("res://athlete.gd")
const Arena=preload("res://arena.gd")
const Hud=preload("res://hud.gd")
const SLOTS=[KEY_SPACE,KEY_J,KEY_K,KEY_L,KEY_I,KEY_O]
const CHARGE_SECONDS:=.60
const STANCE_GAP:=.47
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
# One input belongs to one shot. Horizontal steering blends the default
# line toward a sideline. Positive depth is toward the far baseline.
const STEER_KEYS=[KEY_A,KEY_D,KEY_W,KEY_S]
var aim:=0.0
var depth_aim:=0.0
const NORMAL_REACH=2.44
const JUMP_REACH=2.98
const JUMP_G=9.81
var high_points:Array=[]
var jump_order:=false
var jump_queued:=false
var jump_time:=2.0
var jump_height:=0.0
var jump_hint:=""
var last_jump:=false
var steer_keys:Dictionary={}
var aim_path:=PackedVector3Array()
var aim_velocity:=Vector3.ZERO
var aim_result:=""
var preview_wait:=0.0
var speed:=.82
var review_swing:=false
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
	get_window().title="AERO v%s · 羽球练习赛 · 音画同步版"%ProjectSettings.get_setting("application/config/version")
	random.randomize()
	arena=Arena.new()
	add_child(arena)
	for team in [1,-1]:
		var player=Athlete.new(team)
		add_child(player)
		players.append(player)
	hud=Hud.new()
	var layer=CanvasLayer.new()
	add_child(layer)
	layer.add_child(hud)
	hud.game=self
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

func reset():
	sound_sent=false
	jump_order=false
	jump_queued=false
	last_jump=false
	jump_time=2.0
	jump_height=0
	high_points.clear()
	pose_view=0
	phase=READY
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
	arena.update_view(self,0)

func aiming()->bool:
	return (phase==READY and server==0 and (slot>=0 or serve_clock>=0)) or (phase==PLAY and slot>=0)

func clear_choice():
	jump_queued=false
	jump_hint=""
	if jump_order:
		jump_order=false
		if jump_time<0 and players[0].position.y<=0:
			jump_time=2
			players[0].knee_bend=0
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
		lock_stance()
		selected=F.choose(slot,intercept,expected_velocity)

func _notification(what):
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		steer_keys.clear()
		if charging: clear_choice()

func _input(event):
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
		pause=false
		scores=[0,0]
		best=0
		server=0
		reset()
	if pause: return
	if key in STEER_KEYS:
		if phase==PLAY or (phase==READY and server==0):
			steer_keys[key]=0.0
			if aiming(): adjust_angle(key,0.0)
		return
	if serve_clock>=0: return
	if key==KEY_F2 and phase==READY:
		pose_view=(pose_view+1)%3
		return
	if key==KEY_TAB: guide=not guide
	if key==KEY_M: assist=not assist
	if key==KEY_V: review_swing=not review_swing
	if key==KEY_T: speed=1.0 if speed<1 else .82
	if key==KEY_BACKSPACE:
		if phase==PLAY and receiver==0: sound_sent=false
		clear_choice()
	if phase==OVER and timer>.28 and key==KEY_SPACE:
		reset()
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
			else: jump_queued=true
		else:
			start_aim()
			charging=false
			power=.5
			slot=0
			preview_wait=0
			if receiver==0: lock_stance()

func adjust_angle(key:int,held_delta:float):
	# The key-down edge also catches taps shorter than one physics tick.
	if key==KEY_A or key==KEY_D:
		var step:=.36 if held_delta==0 else held_delta*3.2
		aim=clampf(aim+(-step if key==KEY_A else step),-1,1)
		if steer_keys.has(KEY_A) and steer_keys.has(KEY_D): aim=0
	else:
		var step:=.32 if held_delta==0 else held_delta*3.4
		depth_aim=clampf(depth_aim+(-step if key==KEY_S else step),-1,1)
		if steer_keys.has(KEY_W) and steer_keys.has(KEY_S): depth_aim=0
	if held_delta==0: preview_wait=0

func horizontal_target(origin:Vector3,kind:int,incoming:Vector3)->float:
	var usual:=clampf(origin.x*.51+incoming.x*1.54,-1.86,1.86)
	if kind==F.CROSS: usual=-signf(origin.x if absf(origin.x)>.05 else 1.0)*2.27
	if kind>=F.SERVE: usual=-signf(origin.x)*1.43
	return lerpf(usual,signf(aim)*2.38,absf(aim))

func player_flight(origin:Vector3,kind:int,incoming:Vector3,quality:float,strength:float):
	var target:=horizontal_target(origin,kind,incoming)
	var goal:=F.player_depth(origin,kind,depth_aim,strength,jump_order)
	return F.shot(origin,kind,1,target,0,quality,strength,goal)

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
	var ghost=player_flight(origin,kind,expected_velocity.normalized(),1.0,strength)
	aim_velocity=ghost.v
	aim_path.clear()
	aim_path.append(origin)
	for i in 1200:
		ghost.step()
		if ghost.landed or ghost.hit_net: break
		if i%10==9: aim_path.append(ghost.p)
	aim_path.append(ghost.p)
	aim_result="可能下网" if ghost.hit_net else ("可能出界" if absf(ghost.p.x)>2.59 or ghost.p.z< -6.7 or ghost.p.z>=0 else "预计落点")

func wind_up(short_serve:bool,strength:=.5):
	pose_view=0
	preview_wait=0
	serve_clock=.235
	serve_strength=strength
	serve_short=short_serve

func serve(short_serve:bool,force_ratio:=.5):
	var short_ball:=short_serve if server==0 else random.randf()<.43
	fire(server,F.SHORT if short_ball else F.SERVE,-signf(ball.p.x)*1.43,0,1,1,force_ratio)

func fire(index:int,kind:int,x:float,d:float,quality:float,h:int,force_ratio:=.5):
	var a=players[index]
	var origin:Vector3=ball.p
	var outgoing=player_flight(origin,kind,ball.v.normalized(),quality,force_ratio) if index==0 else F.shot(origin,kind,a.side,x,d,quality,force_ratio)
	var vector:Vector3=outgoing.v
	last_power=force_ratio if index==0 and slot>0 else -1.0
	if recording: print("DEMO ",timer," ",index," ",F.NAMES[kind]," ",origin," ",vector.length()*3.6)
	if kind<F.SERVE:
		# Late contact / fast incoming shuttles reduce control of the outgoing angle.
		vector=vector.rotated(Vector3.UP,random.randf_range(-.077,.077)*(1-quality))
		vector.y+=random.randf_range(-1.14,.69)*(1-quality)
	last_jump=index==0 and jump_order and a.position.y>.12
	if index==0: jump_order=false
	a.strike(origin,h,kind,force_ratio)
	if not sound_sent: play_sound(impact_sound(kind,last_power,last_jump))
	sound_sent=false
	phase=PLAY
	ball=outgoing
	ball.v=vector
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
	# A selected angle and locked power survive the opponent's contact.
	if index==0: clear_choice()
	preview_wait=0
	plan()

func stance_for(a)->int:
	# Equality belongs to the forehand, without a tolerance on the left.
	return FOREHAND if (landing.x-a.position.x)*a.side>=0.0 else BACKHAND

func plan():
	earliest_hit=0.0
	var ghost=F.new(ball.p,ball.v,ball.drag)
	reaction=.095 if receiver==0 else random.randf_range(.14,.27)
	candidates.clear()
	high_points.clear()
	var samples=[]
	var step:=0
	while not (ghost.landed or ghost.hit_net) and ghost.elapsed<5:
		ghost.step()
		step+=1
		if step%4: continue
		samples.append(ghost.p)
		var p:Vector3=ghost.p
		if p.z*players[receiver].side<.32 or p.y<.27: continue
		if receiver==0 and p.y>=2.68 and p.y<=JUMP_REACH and ghost.v.y<0:
			high_points.append([p,ghost.v,ghost.elapsed])
		if p.y>(NORMAL_REACH if receiver==0 else 2.62): continue
		candidates.append([p,ghost.v,ghost.elapsed])
	landing=ghost.p
	apex=ghost.peak
	prediction.clear()
	for i in 31:
		if samples.size()>1: prediction.append(samples[floori((i+1)*samples.size()/32.0)])
	# Wait for the incoming flight before committing a pre-held shot.
	plan_stance(stance_for(players[receiver]))
	if receiver==0:
		if slot<0 and Input.is_key_pressed(KEY_SPACE):
			start_aim()
			slot=0
		if slot>=0: lock_stance()
		if jump_queued: request_jump()
	selected=F.choose(maxi(0,slot),intercept,expected_velocity)

func stance_mark(p:Vector3,hand:int,team:int)->Vector3:
	var side:=hand*team
	var body_x:=p.x-STANCE_GAP*side
	body_x=minf(body_x,landing.x) if side>0 else maxf(body_x,landing.x)
	var space:=lerpf(.92,.51,smoothstep(1.33,2.12,p.y))
	return Vector3(clampf(body_x,-2.76,2.76),0,team*clampf(absf(p.z)+space,.62,6.93))

# Select a real earlier point on the incoming shuttle's descending path.
# The launch must leave enough time to reach the apex and the correct side.
func jump_sample()->Array:
	if jump_order or jump_time<.45 or locked_hand==0: return []
	for sample in high_points:
		var p:Vector3=sample[0]
		var eta:float=sample[2]-ball.elapsed
		var rise:=sqrt(2.0*(p.y-2.37)/JUMP_G)
		if eta<rise or sample[2]>=meet or sample[2]<earliest_hit: continue
		var mark:=stance_mark(p,locked_hand,1)
		var run_time:float=players[0].position.distance_to(mark)/4.69
		if run_time+maxf(0,reaction-ball.elapsed)>eta+.01: continue
		if absf(mark.x-p.x)>.63: continue
		return sample
	return []

func request_jump():
	jump_queued=false
	if jump_order: return
	var sample:=jump_sample()
	if sample.is_empty():
		jump_hint="来球偏低" if high_points.is_empty() else "起跳时机不足"
		return
	jump_order=true
	intercept=sample[0]
	expected_velocity=sample[1]
	meet=sample[2]
	destination=stance_mark(intercept,locked_hand,1)
	jump_height=intercept.y-2.37
	jump_time=ball.elapsed-meet
	selected=F.choose(slot,intercept,expected_velocity)
	preview_wait=0.0

func update_jump(dt:float):
	if jump_time>=.6: return
	var a=players[0]
	var span:=sqrt(2.0*jump_height/JUMP_G)
	jump_time=ball.elapsed+dt-meet if jump_order else jump_time+dt
	a.position.y=maxf(0,jump_height-.5*JUMP_G*jump_time*jump_time)
	var bend_time:float=absf(jump_time)-span
	a.knee_bend=.105*sin(PI*clampf(bend_time/.145,0,1))
	if jump_time>span and jump_order:
		jump_order=false
	if jump_time>span+.145:
		a.knee_bend=0
		jump_time=2

func plan_stance(hand:int):
	var a=players[receiver]
	planned_hand=hand
	a.hand=hand
	var best_cost:=INF
	intercept=Vector3(0,1,a.side*3)
	expected_velocity=Vector3.ZERO
	destination=a.position
	meet=10
	for candidate in candidates:
		var p:Vector3=candidate[0]
		var when:float=candidate[2]
		if when<ball.elapsed-F.DT: continue
		# The landing point chooses the hand. A diagonal return can be
		# intercepted well before landing, so align the racket at contact.
		var mark:=stance_mark(p,hand,a.side)
		var run_time:float=a.position.distance_to(mark)/(4.69 if receiver==0 else 3.7)
		var cost:=maxf(0,run_time+maxf(reaction,ball.elapsed)-when)*7.5+absf(p.y-2.39)*.24+when*.34
		if cost<best_cost:
			best_cost=cost
			intercept=p
			expected_velocity=candidate[1]
			destination=mark
			meet=when

func lock_stance():
	if locked_hand!=0: return
	locked_hand=stance_for(players[0])
	# Late key-down still requires an actual forward swing.
	earliest_hit=ball.elapsed+.108
	if earliest_hit>meet:
		for sample in candidates:
			if sample[2]>=earliest_hit:
				intercept=sample[0]
				expected_velocity=sample[1]
				meet=sample[2]
				break
	if locked_hand!=planned_hand: plan_stance(locked_hand)
	players[0].hand=locked_hand

func limit_stance(mark:Vector3,current_x:float)->Vector3:
	# Stop at the prepared position. If already inside the racket gap,
	# allow retreat without snapping the player sideways.
	if locked_hand==FOREHAND:
		mark.x=minf(mark.x,maxf(current_x,destination.x))
	elif locked_hand==BACKHAND:
		mark.x=maxf(mark.x,minf(current_x,destination.x))
	return mark

func movement(dt:float):
	# Arrow keys always move. WASD stops contributing movement as soon as
	# a shot is selected, including the interval after releasing the key.
	var manual:=Vector3(int(Input.is_key_pressed(KEY_RIGHT))-int(Input.is_key_pressed(KEY_LEFT)),0,int(Input.is_key_pressed(KEY_DOWN))-int(Input.is_key_pressed(KEY_UP)))
	if receiver==0 and slot<0 and (Input.is_key_pressed(KEY_SPACE) or automation):
		start_aim()
		slot=0
	if not aiming():
		manual.x+=int(steer_keys.has(KEY_D))-int(steer_keys.has(KEY_A))
		manual.z+=int(steer_keys.has(KEY_S))-int(steer_keys.has(KEY_W))
	if receiver==0:
		if slot>=0: lock_stance()
		selected=F.choose(maxi(0,slot),intercept,expected_velocity)
	for i in 2:
		var a=players[i]
		var mark:Vector3=a.position
		var rate:=4.69 if i==0 else 3.7
		if i==0 and (manual!=Vector3.ZERO or not assist):
			mark+=manual
			mark.x=clampf(mark.x,-3.23,3.23)
			mark.z=clampf(mark.z,.36,7.21)
		elif i==receiver and ball.elapsed>reaction:
			mark=destination
		elif i!=receiver and ball.elapsed>.22:
			mark=Vector3(0,0,a.side*3.19)
			rate=3.27
		if i==0 and receiver==0: mark=limit_stance(mark,a.position.x)
		# Do not start running back to base while still descending.
		if i==0 and a.position.y>0 and not jump_order: mark=a.position
		a.move_to(mark,rate,dt)
		if i==0 and receiver==0 and locked_hand==0:
			var side:=stance_for(a)
			if side!=planned_hand: plan_stance(side)
		if i==receiver:
			var shot:int=selected if i==0 else F.choose(0,intercept,expected_velocity)
			a.prepare(intercept,planned_hand,maxf(meet,earliest_hit)-ball.elapsed-dt,shot,power if i==0 else .5,i==1 or locked_hand!=0)

func ai_slot(p:Vector3,roll:float)->int:
	if absf(p.z)<2.18:
		return 4 if p.y>1.97 else (1 if roll<.54 else (5 if roll<.73 else 2))
	if p.y>1.98:
		return 1 if roll<.44 or rally<2 else (2 if roll<.71 else (3 if roll<.83 else 4))
	return 3 if roll<.63 else 1

func return_ball():
	var a=players[receiver]
	var p:Vector3=ball.p
	var relative:Vector3=a.to_local(p)
	var reach:float=2.67 if receiver==1 else NORMAL_REACH+a.position.y
	if p.z*a.side<.22 or p.y>reach or p.y<.19: return
	var gap:=Vector2(relative.x,relative.z).length()
	# Even a reachable smash can pass a player who has not reacted yet.
	if ball.elapsed<reaction+.05: return
	if gap>1.09 or relative.z>.51: return
	var h:=locked_hand if receiver==0 else planned_hand
	# Wait for the ball to reach the prepared side on sharply angled shots.
	if relative.x*h<0: return
	var slot_used:=ai_slot(p,random.randf()) if receiver==1 else slot
	var kind:=F.choose(slot_used,p,ball.v)
	var incoming:Vector3=ball.v.normalized()
	var lateral:=0.0
	var length_shift:=0.0
	if receiver==1:
		lateral=random.randf_range(.95,2.39)*(-1 if random.randf()<.5 else 1)
		length_shift=random.randf_range(-.21,.21)
		if kind==F.CROSS: lateral=-signf(p.x if absf(p.x)>.05 else 1.0)*2.27
	var difficulty:=maxf(0,ball.v.length()-7)*.016+absf(incoming.x)*.22+maxf(0,gap-.77)*.63
	difficulty+=a.run*.27
	difficulty+=maxf(0,ball.elapsed-meet)*1.38+(.12 if h<0 else 0.0)
	fire(receiver,kind,lateral,length_shift,clampf(1-difficulty,.13,1),h,power if receiver==0 else .5)

func finish(fault:bool,reason:String):
	winner=receiver if fault else 1-receiver
	scores[winner]+=1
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
	if not review_swing: return speed
	var time:float=players[0].strike_age
	if phase==READY and server==0 and serve_clock>=0: time=-serve_clock
	elif phase==PLAY and receiver==0 and locked_hand!=0:
		time=ball.elapsed-maxf(meet,earliest_hit)
	return lerpf(.25,speed,smoothstep(.17,.32,absf(time)))

func seconds_to_contact()->float:
	var remaining:=maxf(0,maxf(earliest_hit,meet)-ball.elapsed)
	if not review_swing or locked_hand==0: return remaining/speed
	# Integrate the short slow-motion ramp in wall-clock time.
	var total:=minf(remaining,.17)/.25+maxf(0,remaining-.32)/speed
	var step:=clampf(remaining-.17,0,.15)/10.0
	for i in 10:
		total+=step/lerpf(.25,speed,smoothstep(.17,.32,.17+(i+.5)*step))
	return total

func tick(dt:float,wall_dt:float=-1):
	timer+=dt
	update_jump(dt)
	# Use real key duration even during swing slow motion.
	var held:=wall_dt if wall_dt>=0 else dt/speed
	if aiming():
		for key in steer_keys:
			steer_keys[key]+=held
			if steer_keys[key]>.09: adjust_angle(key,held)
	if charging:
		power=minf(1.0,power+held/CHARGE_SECONDS)
		if power>.99999: power=1.0
	if phase==READY:
		var a=players[server]
		if serve_clock>=0:
			serve_clock-=dt
			a.prepare(ball.p,1,serve_clock,F.SHORT if serve_short else F.SERVE,serve_strength,true)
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
				var out:bool=absf(ball.p.x)>2.59 or absf(ball.p.z)>6.7 or ball.p.z*players[receiver].side<=0
				finish(out,"出界" if out else "落地")
			elif ball.elapsed>=maxf(meet,earliest_hit)-.004 and (receiver==1 or slot>=0):
				return_ball()
		arena.tail.push_front(ball.p)
		if arena.tail.size()>12: arena.tail.pop_back()
	cue_impact(dt,held)
	for a in players: a.pose(dt)

func _physics_process(delta):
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
	audio_hint=maxf(0.,audio_hint-dt)
	if not pause:
		arena.update_view(self,dt)
		update_aim_preview(dt)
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
	var a=players[receiver]
	var local:Vector3=a.to_local(intercept)
	var reach:float=2.67 if receiver==1 else NORMAL_REACH+(jump_height if jump_order else 0.)
	if intercept.z*a.side<.22 or intercept.y>reach or intercept.y<.19 or local.z>.51: return
	if local.x*planned_hand<.02 or Vector2(local.x,local.z).length()>1.06: return
	var which:=slot
	if receiver==1:
		# Peek at the pending choice without advancing gameplay randomness.
		var state:int=random.state
		which=ai_slot(intercept,random.randf())
		random.state=state
	var strength:=power if receiver==0 and slot>0 else -1.
	if receiver==0 and charging: strength=minf(1.,power+eta/CHARGE_SECONDS)
	sound_sent=true
	play_sound(impact_sound(F.choose(which,intercept,expected_velocity),strength,jump_order))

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


