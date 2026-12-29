extends RefCounted
## A session owns the feeds and training counters. The court, input,
## movement, collision and stroke clocks stay with the live match.
const F=preload("res://flight.gd")
const Court=preload("res://court.gd")
enum { MENU, CLEARS, DROPS, FOUR, SIX, ATTACK, DEFEND, DRIVES, COMBO }
const TITLES:=["多球练习","两点高远对拉","两点吊球","一点控四点","一点控六点","跑动杀球","四线接杀","左右平抽挡","杀上网"]
const HINTS:=["","J 平高 / Shift+J 高远","K 吊 / O 劈吊 · A / D 选边","K / O 控回固定点","K / O 控回固定点","I 杀球 · 远球自动判断起跳","K 挡网 / J 挑或推 / L 抽","L 平抽 / K 挡球","I 杀球 → 上网 K / O"]
const CHOICES:=["左前","右前","左后","右后","左腰","右腰"]
const SMASH_LINES:=["左路直线","左路斜线","右路直线","右路斜线"]
var mode:=MENU
var from_menu:=false
var menu_pick:=1
var energy:=1. # Separate from the suspended practice match.
var coach_energy:=1.
var fixed_side:=-1
var target:=Vector3.ZERO
var source:=Vector3.ZERO
var kind:=F.CLEAR
var label:=""
var delay:=0.
var feeds:=0
var hits:=0
var streak:=0
var longest:=0
var feedback:=""
var valid:=false
var net_follow:=false
var bag:Array[int]=[]
var net_bag:Array[int]=[]
var rng:=RandomNumberGenerator.new()
var cached_from:=Vector3.INF
var cached_velocity:=Vector3.ZERO
var control_from:=Vector3.INF
var control_to:=Vector3.ZERO
var control_power:=-1.
var control_kind:=-1
var controlled:=Vector3.ZERO

func fixed()->bool: return mode in [FOUR,SIX]
func single()->bool: return mode in [ATTACK,DEFEND]
func station()->Vector3: return Vector3(fixed_side*1.62,0.,-1.78)
func hint()->String:
	if mode==COMBO and net_follow: return "上网 · K 搓球 / O 勾球"
	if fixed(): return HINTS[mode]+(" · 左" if fixed_side<0 else " · 右")+"网前"
	return HINTS[mode]

# Shuffle without replacement so each block covers every direction.
func draw_lane(n:int)->int:
	var pool:=net_bag if net_follow else bag
	if pool.is_empty():
		for i in n: pool.append(i)
	var index:=rng.randi_range(0,pool.size()-1)
	var lane:=pool[index]
	pool.remove_at(index)
	return lane

func choose_feed():
	cached_from=Vector3.INF
	var lane:=draw_lane(6 if mode==SIX else (4 if mode in [FOUR,DEFEND] else 2))
	var side:=1 if lane%2 else -1
	label="左后" if side<0 else "右后"
	kind=F.LIFT if mode==DROPS or (mode==COMBO and feeds>0) else F.CLEAR
	source=Vector3(.15,1.20,-1.35) if kind==F.LIFT else Vector3(.15,2.48,-4.95)
	# Leave time for the coach to block before the jump landing.
	target=Vector3(side*2.08,0.,5.70 if mode==COMBO else 5.96)
	if fixed():
		label=CHOICES[lane]
		source=station()+Vector3(-.26,1.34,.55)
		kind=F.NET if lane<2 else (F.LIFT if lane<4 else F.BLOCK)
		target=Vector3(side*(2.22 if lane>=4 else 2.03),0.,[1.37,5.96,3.46][lane>>1])
	elif mode==DEFEND:
		var origin_side:=-1 if lane<2 else 1
		source=Vector3(origin_side*2.,2.80,-4.96)
		target=Vector3(origin_side*(1.88 if lane%2==0 else -1.88),0.,3.15)
		kind=F.SMASH
		label=SMASH_LINES[lane]
	elif mode==DRIVES:
		source=Vector3(.12,1.71,-3.65)
		target=Vector3(side*1.86,0.,3.18)
		kind=F.DRIVE
		label="左平抽" if side<0 else "右平抽"
	elif mode==COMBO and net_follow:
		target=Vector3(side*1.45,0.,1.52)
		source=Vector3(-side*1.16,1.05,-3.15)
		label="挡左网" if side<0 else "挡右网"
		kind=F.BLOCK

# Work in the vertical plane of the shot. Moving the test path up and
# away from the net allows measuring undershoots with the live integrator.
static func heights(y:float,vx:float,vy:float,near:float,far:float)->Vector2:
	var f=F.new(Vector3(0.,y+32.,1.),Vector3(vx,vy,0.))
	var cross:=0.
	for i in 960:
		var prev:Vector3=f.p
		f.step()
		if prev.x<near and f.p.x>=near:
			cross=lerpf(prev.y,f.p.y,inverse_lerp(prev.x,f.p.x,near))-32.
		if f.p.x>=far:
			return Vector2(cross,lerpf(prev.y,f.p.y,inverse_lerp(prev.x,f.p.x,far))-32.)
	return Vector2(cross,-25.)

# Fit a real drag trajectory to the net clearance and the far target.
# The low shots use a shallow arc. A high feed uses a fixed launch angle.
static func arc(origin:Vector3,goal:Vector3,clearance:float,high:=false)->Vector3:
	var line:=Vector3(goal.x-origin.x,0.,goal.z-origin.z)
	var far:=line.length()
	var near:=far*absf(origin.z/line.z)
	var dir:=line.normalized()
	var dy:=goal.y-origin.y
	if high:
		var slope:=tan(deg_to_rad(53. if absf(origin.z)<3. else 43.5))
		slope=maxf(slope,(1.85-origin.y)/near+.45)
		var lo:=2.
		var hi:=62.
		for i in 13:
			var mid:=(lo+hi)*.5
			if heights(origin.y,mid,mid*slope,near,far).y<goal.y: lo=mid
			else: hi=mid
		return (dir+Vector3.UP*slope)*hi
	var rise:=F.tape(origin.x+dir.x*near)+clearance-origin.y
	var bend:=maxf(.065,rise*far/near-dy)
	var d1:=F.drop_factor(near)
	var d2:=F.drop_factor(far)
	var vx:=sqrt(maxf(1.,(d2-d1*far/near)/bend))
	var slope:=(rise+d1/(vx*vx))/near
	for i in 6:
		var h:=heights(origin.y,vx,vx*slope,near,far)-Vector2.ONE*origin.y
		var actual:=maxf(.01,h.x*far/near-h.y)
		var factor:=clampf(actual/bend,.35,3.)
		slope=(rise+(slope*near-h.x)/factor)/near
		vx=clampf(vx*sqrt(factor),1.,87.)
	return (dir+Vector3.UP*slope)*vx

func feed_velocity(p:Vector3)->Vector3:
	if cached_from==p: return cached_velocity
	cached_from=p
	if kind==F.DRIVE:
		# Aim through the receiving lane while keeping the projected
		# landing inside the singles line, even on a low diagonal reply.
		var line:=Vector3(target.x-p.x,0.,target.z-p.z)
		var reach:=minf(1.34,(5.35-p.z)/line.z)
		if absf(line.x)>.01:
			reach=minf(reach,(2.42*signf(line.x)-p.x)/line.x)
		var end:=p+line*maxf(1.,reach)
		end.y=.02
		cached_velocity=arc(p,end,.115)
	elif kind==F.SMASH:
		var line:=Vector3(target.x-p.x,0.,target.z-p.z)
		var d:=line.normalized()
		var speed:=79.
		var yaw:=atan2(d.x,d.z)
		var angle:=F.defense_pitch(p,F.DRIVE,yaw,speed,0.)
		angle+=.36
		cached_velocity=(d*cos(deg_to_rad(angle))+Vector3.UP*sin(deg_to_rad(angle)))*speed
	else:
		var gap:=.14 if absf(target.z)>2. else (.58 if kind==F.BLOCK else .21)
		cached_velocity=arc(p,target,gap,kind in [F.CLEAR,F.LIFT])
	return cached_velocity

func guided(kind_id:int)->bool:
	return (fixed() or mode==DROPS) and kind_id in [F.DROP,F.SLICE,F.BLOCK,F.NET,F.CROSS]

func control_target(p:Vector3,aim:float,shot:=-1,strength:=0.)->Vector3:
	if fixed(): return Vector3(1.62*fixed_side,.02,-1.36)
	var side:=signf(aim) if absf(aim)>.025 else (1. if p.x>=0. else -1.)
	var depth:=1.78/(1.+.90*strength) if shot==F.SLICE else 1.42
	return Vector3(side*1.97,.02,-depth)

# In fixed-point drills the player must carry the shot to the coach.
# Use a milder cut there so a diagonal never needs smash speed.
func control_cut(shot:int,strength:float)->float:
	if shot!=F.SLICE: return 0.
	return strength*(.70 if fixed() else 1.)

# Fit the launch speed along the chosen lane with the live flight model.
# A steep diagonal can run out of carry. Give it a little more height
# instead of driving the launch speed up to the smash limit.
func guided_slice(p:Vector3,goal:Vector3,strength:float)->Vector3:
	var yaw:=atan2(goal.x-p.x,p.z-goal.z)
	var line:=Vector3(sin(yaw),0.,-cos(yaw))
	var speed:=minf(F.MAX_KMH/3.6,F.launch_speed(F.SLICE,strength,p.z/cos(yaw)))
	var velocity:=Vector3.ZERO
	var gap:=lerpf(.185,.09,strength)
	for i in 7:
		var pitch:=deg_to_rad(F.net_pitch(p,yaw,speed,gap,strength))
		velocity=(line*cos(pitch)+Vector3.UP*sin(pitch))*speed
		var probe=F.new(p,velocity,strength)
		while not probe.landed and not probe.hit_net and probe.elapsed<3.: probe.step()
		if absf(probe.p.z-goal.z)<.006: break
		gap+=.6*maxf(0.,probe.p.z-goal.z-.04)
		speed=clampf(speed*pow(-goal.z/maxf(.1,-probe.p.z),.72),1.,F.MAX_KMH/3.6)
	# Keep the two-point drill's lane, but do not let the target solver
	# rescue an overhit cut. Fixed feeds still have to reach the coach.
	if mode==DROPS:
		var adjusted:=F.slice_clearance(p,strength,gap)
		if adjusted<gap:
			var pitch:=deg_to_rad(F.net_pitch(p,yaw,velocity.length(),adjusted,strength))
			velocity=(line*cos(pitch)+Vector3.UP*sin(pitch))*velocity.length()
	return velocity

func control_velocity(p:Vector3,aim:float,strength:float,shot:int)->Vector3:
	var goal:=control_target(p,aim,shot,strength)
	if control_from!=p or control_to!=goal or control_power!=strength or control_kind!=shot:
		control_kind=shot
		control_from=p
		control_to=goal
		control_power=strength
		if shot==F.SLICE:
			controlled=guided_slice(p,goal,control_cut(shot,strength))
		else:
			controlled=arc(p,goal,lerpf(.43,.095,strength))
	return controlled

func expected(shot:int)->bool:
	match mode:
		CLEARS: return shot in [F.CLEAR,F.FLAT_CLEAR]
		DROPS: return shot in [F.DROP,F.SLICE]
		FOUR,SIX: return guided(shot)
		ATTACK: return shot==F.SMASH
		DEFEND: return true
		DRIVES: return shot in [F.DRIVE,F.BLOCK]
		COMBO: return shot in [F.NET,F.CROSS,F.KILL,F.BLOCK] if net_follow else shot==F.SMASH
	return false

func record(success:bool,reason:String):
	if success:
		hits+=1
		streak+=1
		longest=maxi(longest,streak)
	else: streak=0
	feedback=reason

func coach_base()->Vector3:
	if fixed(): return station()
	if mode==DROPS: return Vector3(0.,0.,-1.85)
	if mode==CLEARS: return Vector3(0.,0.,-4.80)
	return Vector3(0.,0.,-3.45)

func queue_feed(g,first:=false):
	if not g.players[0].footwork.finishing_step:
		g.players[0].adjustment=null
	var returning:bool=not first and g.receiver==1 and not g.aiming()
	choose_feed()
	g.phase=g.READY
	g.receiver=1
	g.foot_phase=g.FootPhase.RECOVER
	g.wrong_step=null
	g.waiting_to_land=false
	g.reading_return=false
	g.fast_return=false
	g.ai_choice=[]
	g.clear_choice(false,returning)
	g.jump_order=false
	g.sound_sent=false
	g.delay=0.
	g.rally=0
	g.serve_clock=-1.
	g.arena.tail.clear()
	g.prediction.clear()
	g.players[0].approaching=false
	var coach=g.players[1]
	coach.approaching=false
	var mark:=feed_mark()
	for a in g.players: a.serving=false
	if first:
		g.players[0].position=g.BASE_MARK
		coach.position=mark
		for a in g.players: a.pose(0.)
	delay=maxf(1.12 if first else 1.00,coach.position.distance_to(mark)/g.run_speed(1)+.48)
	if not first: delay=maxf(delay,g.players[0].position.distance_to(g.BASE_MARK)/3.6+.66)
	g.ball=F.new(coach.position+Vector3(-.3,1.18,.4),Vector3.ZERO)
	g.arena.update_view(g,0.)

func feed_mark()->Vector3:
	if fixed(): return station()
	return Vector3(source.x+.40,0.,source.z-.48)

func prepare_feed(g,dt:float):
	if mode==MENU: return
	if g.players[0].dive!=null:
		g.players[0].pose(dt)
		return
	delay=maxf(0.,delay-dt)
	g.update_jump(dt)
	var coach=g.players[1]
	for b in g.players:
		if b.footwork.china_jump and b.footwork.active: g.advance_china(b,dt)
		elif b==coach: b.move_to(feed_mark(),g.run_speed(1),dt)
		elif b.footwork.finishing_step: g.finish_missed_step(dt)
		else: g.move_return(0,g.movement_keys(),dt)
		b.step_balance(dt,false,source,source,0.)
	g.ball.p=coach.position+Vector3(-.30,1.18,.4)
	if delay<.46:
		coach.prepare(source,1,delay,kind,.6,true,feed_velocity(source))
		g.ball.p=g.ball.p.lerp(source,1.-smoothstep(.10,.46,delay))
	if delay<=0. and coach.position.distance_to(feed_mark())<.02:
		g.ball.p=source
		g.fire(1,kind,1,.6)
	for b in g.players: b.pose(dt)

func restart(g,reason:String):
	if g.receiver==0:
		record(false,reason)
	elif valid:
		record(true,reason)
	else:
		record(false,feedback)
	if mode==COMBO and (g.receiver==0 or not valid):
		net_follow=false
	queue_feed(g)

func after_stroke(g,index:int,shot:int):
	if index==1:
		if g.phase==g.PLAY:
			record(true,"回球成功")
		feeds+=1
		valid=false
		return
	valid=expected(shot)
	feedback="" if valid else "请按本项球路回球"
	if mode==COMBO and valid: net_follow=not net_follow

# The coach must meet a real point on the return trajectory. In the
# control drills both feet remain at the chosen station for every ball.
func plan_coach(g)->bool:
	var a=g.players[1]
	g.destination=a.position
	g.meet=10.
	if not valid or single(): return false
	choose_feed()
	var best:=INF
	var pick:=[]
	var mark:Vector3=a.position
	for sample in g.candidates:
		var p:Vector3=sample[0]
		var eta:float=sample[2]-g.ball.elapsed-g.delay
		if sample[2]<g.earliest_hit or p.y<.35: continue
		var gap:=Vector2(p.x-a.position.x,p.z-a.position.z).length()
		if fixed() and not a.covers(p): continue
		var base:Vector3=a.position if fixed() else g.reach_mark(a,p)
		var height:float=g.jump_base(1) if mode==CLEARS else (1.62 if mode==DRIVES else 1.12)
		# Let the slice travel a little farther from the tape before
		# the coach lifts it, leaving room for the next overhead shot.
		if mode==DROPS and g.ball.cut>0.: height=.95
		if fixed() and kind==F.BLOCK: height=1.52
		var run:float=g.approach_time(a,a.position.distance_to(base),g.run_speed(1))
		var split:float=g.Athlete.Footwork.split_duration(eta,run,g.Athlete.Footwork.net_pickup(p,a.to_local(p)))*a.reaction_scale()
		if not g.front_reachable(p,base,eta-split): continue
		var need:float=run+split
		var cost:float=absf(p.y-height)+maxf(0.,need-eta)*10.+gap*.06+eta*.025+g.return_penalty(p,base)
		if mode==CLEARS and sample[1].y>0.: continue
		if mode==DRIVES: cost+=.4*absf(p.z+3.35)
		if cost<best:
			best=cost
			pick=sample
			mark=base
	if pick.is_empty(): return false
	g.set_contact(pick)
	g.planned_hand=g.FOREHAND if g.intercept.x<=a.position.x else g.BACKHAND
	g.round_head=false
	a.hand=g.planned_hand
	g.destination=mark
	a.plan_footwork(g.landing,g.intercept,mark,g.reaction,g.meet-g.ball.elapsed-g.delay,g.run_speed(1),g.expected_velocity.length(),false,a.footwork.struck)
	return true

