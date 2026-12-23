extends RefCounted

const F=preload("res://flight.gd")
const Feed=preload("res://multiball.gd")
enum {MOVE,ADJUST,SHOTS,AIM,DEFEND,RETURN,JUMP,REAR,DIVE}
enum {SERVING,INCOMING,OUTGOING,RESULT,DONE}
const NAMES:=["四角移动","圈内调整","指定击球","跑位与瞄准","快速接杀","击球后回中","近身跳杀","后场一步跳","鱼跃救球"]
const COUNTS:=[4,1,5,1,1,1,1,3,1]
const TIPS:=[
	["大圆外，朝橙色落点启动。","W 向前，S 后退，A 左 D 右。","斜向按对一个方向即可。","本课只移动，不用击球。"],
	["小圆和大圆内可以直接选招。","想给持拍臂留出更多空间，","可以先轻按方向调整一步。","这次向左让位，再打平高球。"],
	["J 平高球，Shift + J 高远球。","K 吊球，I 杀球，L 平抽，O 劈吊。","网前 J 挑球，K 搓球，O 勾球。","松开保留力度，触球时自动挥拍。"],
	["先用方向启动，再选击球。","选招后 A / D 调左右方向，","W / S 调深浅，松开保留。","启动键要松开再按才会瞄准。"],
	["看到杀球再按方向和击球。","可以同时按下，也可以连按。","接杀时如果 K 先按下，","140 毫秒内要补上方向。"],
	["球离拍后，朝回位点按一次。","长按会在到位后沿按键方向续步。","对手再出球时，即便方向相同，","也要重新按方向键启动。"],
	["大圆内的高球可以申请起跳。","按空格和 I，系统选择起跳点。","默认直线，触球前可再按方向。","腾空后改线不会改变落地位置。"],
	["后场高球在身后、小圆外，","最远到大圆外约一步。","方向和 I 同按，或先按方向，","140 毫秒内按 I，不用空格。"],
	["朝前方或侧方低球启动，","按 E 请求扑救，来不及才扑。","伸拍完成前按 K 挡网或 L 抽球。","只有拍面够到才算回球。"]]
const SHOTS_ORDER:=[F.FLAT_CLEAR,F.DROP,F.SMASH,F.DRIVE,F.SLICE]
const SHOT_KEYS:="JKILO"
const CORNERS:=["左前","右前","左后","右后"]
const AXES:=["A / W","D / W","A / S","D / S"]
const JUMPS:=["右后中国跳","正后起跳","左后马来步"]
const RETRY:=-1
const HOME:=-2
const PRACTICE:=-3
const NEXT:=-4

var home_focus:=0
var saved:Dictionary
var chapter:=0
var part:=0
var state:=SERVING
var clock:=0.
var pause_at:=0.
var origin:Vector3
var feed
var kind:int
var success:=false
var message:=""
var seen:={}
var stepped:=false
var adjusted:=false
var expected_key:=0
var expected_kind:=-1
var hint:=""
var frozen:=false
var action_time:=0.
var choice_time:=0.

func open(g,index:int):
	home_focus=index
	seen.clear()
	saved={"assist":g.assist,"guide":g.guide,"player":g.player_guide,"camera":g.arena.match_view}
	g.assist=false
	g.guide=true
	g.player_guide=true
	g.arena.match_view=g.Arena.View.new(g.Arena.BASELINE)
	g.arena.set_venue(0)
	g.arena.bird.show()
	g.practice_profiles()
	for a in g.players: a.show()
	start(g,MOVE)

func leave(m,practice:bool):
	var g=m.game
	g.assist=saved.assist
	g.guide=saved.guide
	g.player_guide=saved.player
	g.arena.match_view=saved.camera
	g.settings.show()
	g.settings.queue_redraw()
	m.open_home()
	m.select_option(home_focus)
	if practice: m.start_practice()

func start(g,index:int,number:=0):
	chapter=index
	part=number
	state=SERVING
	clock=0.
	action_time=0.
	choice_time=0.
	success=false
	message=""
	stepped=false
	adjusted=false
	frozen=false
	hint=""
	g.server=0
	g.scores=[0,0]
	g.best=0
	g.reset()
	g.delay=0.
	g.receiver=1
	g.arena.focus_y=1.1
	for a in g.players: a.serving=false
	configure(g)
	g.players[0].position=origin
	g.players[1].position=feed.p+Vector3(.4,-feed.p.y,-.48)
	g.ball=F.new(g.players[1].position+Vector3(-.30,1.18,.4),Vector3.ZERO)
	for a in g.players: a.pose(0.)
	g.arena.update_view(g,0.)

# All feeds use the match flight solver. Start relative to the predicted
# landing for a reproducible close ball or one-step overhead.
func configure(g):
	var source:=Vector3(.15,2.42,-4.5)
	origin=g.BASE_MARK
	kind=F.CLEAR
	feed=F.shot(source,kind,-1,.11,0.,.5)
	pause_at=.15
	expected_kind=-1
	expected_key=0
	match chapter:
		MOVE:
			var side:=1 if part%2 else -1
			source=Vector3(.15,2.48,-4.95)
			if part<2:
				source=Vector3(.15,1.34,-1.4)
				kind=F.NET
			var goal:=Vector3(2.12*side,0,1.08 if part<2 else 6.16)
			feed=F.new(source,Feed.arc(source,goal,.21,part>=2))
		ADJUST,SHOTS,JUMP:
			expected_kind=SHOTS_ORDER[part] if chapter==SHOTS else (F.SMASH if chapter==JUMP else F.FLAT_CLEAR)
			expected_key=SHOT_KEYS.unicode_at(part) if chapter==SHOTS else (KEY_I if chapter==JUMP else KEY_J)
			if expected_kind==F.DRIVE:
				kind=F.DRIVE
				origin=Vector3(-.52,0,5.05)
				feed=F.shot(Vector3(0,1.68,-4.5),kind,-1,0.,0.,.60)
				pause_at=.05
			else:
				origin=landing_point()-Vector3(.02 if chapter==ADJUST else .47,0,-.24)
		AIM,RETURN:
			kind=F.SLICE
			feed=F.shot(Vector3(0.,2.42,-4.5),kind,-1,0.,0.,.6)
			origin=Vector3(1.65,0.,3.70)
			expected_kind=F.NET if chapter==AIM else F.LIFT
			expected_key=KEY_K if chapter==AIM else KEY_J
			pause_at=.08
		DEFEND:
			kind=F.SMASH
			origin=Vector3(-2.30,0,3.5)
			feed=F.shot(Vector3(0.,2.42,-4.5),kind,-1,0.,0.,.60)
			pause_at=.04
			expected_key=KEY_K
			expected_kind=F.BLOCK
		REAR:
			var side:=1-part
			feed=F.shot(Vector3(1.14*side,2.42,-4.85),kind,-1,.11*side,1.,.20)
			origin=landing_point()-Vector3(1.22*side,0,1.06).normalized()*1.62
			expected_key=KEY_I
			expected_kind=F.SMASH
		DIVE:
			var coach:=Feed.new()
			coach.mode=Feed.FOUR
			coach.bag.assign([1])
			coach.choose_feed()
			kind=coach.kind
			feed=F.new(coach.source,coach.feed_velocity(coach.source))
			origin=Vector3(0,0,5.)
			pause_at=.400

func landing_point()->Vector3:
	var ghost=F.new(feed.p,feed.v,feed.cut)
	while not ghost.landed and not ghost.hit_net and ghost.elapsed<5.: ghost.step()
	return ghost.p.slide(Vector3.UP)

func serve(g,dt:float):
	var coach=g.players[1]
	var left:=.85-clock
	if left<.46:
		coach.prepare(feed.p,1,left,kind,.6,true,feed.v)
		g.ball.p=(coach.position+Vector3(-.30,1.18,.4)).lerp(feed.p,1.-smoothstep(.10,.46,left))
	if left<=0.:
		g.ball=feed
		g.start=feed.p
		g.phase=g.PLAY
		g.receiver=0
		g.rally=1
		coach.strike(feed.p,1,kind,.6,feed.v)
		g.play_impact(kind,.6,false)
		g.plan(kind)
		state=INCOMING
		clock=0.
	for a in g.players: a.pose(dt)

func task()->String:
	match chapter:
		MOVE: return "移动到"+CORNERS[part]+"接球位"
		ADJUST: return "向左调整后打平高球"
		SHOTS: return "打出"+F.NAMES[expected_kind]
		AIM: return "左前搓球，向右改线"
		DEFEND: return "向右接杀挡网"
		RETURN: return "上网挑球，再回中"
		JUMP: return "近身高球起跳杀球"
		REAR: return JUMPS[part]+"杀球"
		DIVE: return "鱼跃救起右前低球"
	return ""

func finish(ok:bool,text:String):
	state=RESULT
	clock=0.
	success=ok
	message=text
	frozen=false
	if ok and part+1==COUNTS[chapter]: seen[chapter]=true

func evaluate(g,slot:int,aim:float):
	var a=g.players[0]
	var shot:int=a.struck_kind
	var name:String=F.NAMES[shot]
	var w=a.footwork
	# Let the player watch the actual outgoing flight and finish landing
	# without a second AI rally taking over the current exercise.
	g.reading_return=false
	state=OUTGOING
	clock=0.
	if chapter==DIVE:
		success=a.dive!=null and a.dive.struck and slot in [2,3] and shot in [F.BLOCK,F.DRIVE]
		message="鱼跃救球成功 · "+name if success else "要扑出去并用 K 或 L 触球"
		return
	if shot!=expected_kind or slot!=g.SLOTS.find(expected_key):
		message="这球是%s，请用 %s 打%s"%[name,String.chr(expected_key),F.NAMES[expected_kind]]
		return
	if chapter==ADJUST and not adjusted:
		message="先向左移动，再按 J"
		return
	if chapter==AIM and (not stepped or aim<=0. or g.ball.v.x<=0.):
		message="选 K 后，触球前再按 D"
		return
	if chapter==DEFEND and not stepped:
		message="向右启动后再挡网"
		return
	if chapter in [JUMP,REAR] and not g.last_jump:
		message="没有腾空击球，请提前起跳"
		return
	if chapter==REAR and not [w.china_jump and not w.straight_jump,w.straight_jump,w.malay_jump][part]:
		message="方向和 I 要在 140 毫秒内按下"
		return
	success=true
	message=task()+"成功" if chapter!=RETURN else "已挑球，按方向回中"

func advance(g,dt:float):
	if state==DONE: return
	clock+=dt
	if state==SERVING:
		serve(g,dt)
		return
	var a=g.players[0]
	if state==RESULT:
		if g.phase==g.OVER or g.receiver==1: g.tick(dt,dt)
		if clock<(1.30 if success else 2.) or a.dive!=null: return
		if not success: start(g,chapter,part)
		elif part+1<COUNTS[chapter]: start(g,chapter,part+1)
		elif chapter<DIVE: start(g,chapter+1)
		else: state=DONE
		return
	if state==OUTGOING:
		# Validate the live trajectory, including net collisions, before
		# showing success. These are stroke exercises, not scoring rallies.
		if success and (g.ball.hit_net or (g.phase==g.OVER and g.ball.p.z>=0.)):
			finish(false,"未过网，按住击球键再久一点")
			return
		if chapter==RETURN and success:
			if not g.return_requested and clock>.22:
				frozen=true
				return
			frozen=false
			if g.return_requested and a.position.distance_to(a.recovery.target)<.09 and g.ball.p.z<0.:
				finish(true,"已回到合适的接球位置")
				return
			if g.phase==g.OVER:
				g.move_return(0,Vector3.ZERO,dt)
				a.step_balance(dt,false,g.intercept,g.landing,0.)
				a.pose(dt)
				return
		elif clock>.42 and (not success or g.ball.p.z<0.):
			finish(success,message)
			return
		g.tick(dt,dt)
		return
	# Freeze at the decision, not at a timer on the UI. Once a direction
	# starts a timed combination its wall clock continues at normal speed.
	var moving:bool=g.on_route() or a.adjustment!=null or g.wrong_step!=null
	if moving: stepped=true
	if chapter==ADJUST and a.position.x<origin.x-.18: adjusted=true
	if stepped: action_time+=dt
	if g.slot>0: choice_time+=dt
	var incoming:float=g.ball.elapsed+g.delay
	frozen=incoming>=pause_at and not stepped and g.slot<0 and g.start_key==0
	if chapter==AIM and g.slot==2 and g.aim<=0. and g.wrong_step==null and choice_time>.24:
		frozen=g.movement_keys().x<=0.
	if g.wrong_step==null and stepped and g.slot<0:
		if chapter==ADJUST and adjusted and action_time>.85: frozen=true
		if chapter in [AIM,RETURN,DIVE] and action_time>.26 and g.on_route(): frozen=true
		if chapter==REAR and action_time>.18:
			finish(false,"按慢了，方向和 I 一起按")
			return
	if frozen: return
	var slot:int=g.slot
	var aim:float=g.aim
	g.tick(dt*(.48 if stepped or slot>0 else 1.),dt)
	if g.receiver==1:
		evaluate(g,slot,aim)
	elif chapter==MOVE and g.foot_phase==g.FootPhase.PLANTED and a.position.distance_to(g.destination)<.10 and a.position.distance_to(origin)>.30:
		finish(true,CORNERS[part]+"到位")
	elif g.phase==g.OVER:
		finish(false,"没有接到球，请看落点再试")

func update_view(g,dt:float):
	g.arena.update_view(g,dt)
	if state==INCOMING and g.aiming(): g.update_aim_preview(dt)

func handle(m,e):
	var g=m.game
	if e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT:
		for area in m.areas:
			if area[0].has_point(e.position):
				navigate(m,area[1])
				return
		return
	if not e is InputEventKey or e.echo: return
	var key:int=e.physical_keycode if e.physical_keycode in g.STEER_KEYS or e.physical_keycode==KEY_E else e.keycode
	if e.pressed:
		match key:
			KEY_ESCAPE: navigate(m,HOME); return
			KEY_R: navigate(m,RETRY); return
			KEY_G: navigate(m,PRACTICE); return
			KEY_ENTER,KEY_KP_ENTER: navigate(m,NEXT); return
			KEY_BACKSPACE: navigate(m,maxi(0,chapter-1)); return
	var direction:bool=key in g.STEER_KEYS or key in g.ARROW_AIM
	if not direction and key not in g.SLOTS and key not in [KEY_E,KEY_SHIFT]: return
	if e.pressed:
		if state==SERVING or (state==INCOMING and g.ball.elapsed+g.delay<pause_at-.00001): return
		if state!=INCOMING and not (state==OUTGOING and chapter==RETURN and direction): return
		if chapter==MOVE and not direction: return
		if state==INCOMING and g.unstarted_ball() and key in g.SLOTS and chapter not in [DEFEND,REAR]:
			hint="大圆外，先按方向启动"
			return
		if chapter==DIVE and key in g.SLOTS and key not in [KEY_K,KEY_L]:
			hint="鱼跃只能按 K 或 L"
			return
		hint=""
	g.court_input(e)

func navigate(m,id:int):
	if id==HOME or id==PRACTICE or (id==NEXT and state==DONE): leave(m,id==PRACTICE)
	elif id==RETRY: start(m.game,chapter,part)
	elif id==NEXT:
		if state==RESULT: clock=3.
	else: start(m.game,id)

func prompt(g)->Array:
	var a=g.players[0]
	if state==DONE: return ["Enter","完成教学，返回主菜单"]
	if state==RESULT: return ["通过" if success else "重试",message]
	if state==SERVING or (state==INCOMING and g.ball.elapsed+g.delay<pause_at-.00001): return ["准备","看对手出球，等提示亮起"]
	if state==OUTGOING:
		if chapter==RETURN and success:
			return ["S","触球后轻按一次，向后回中"] if not g.return_requested else ["回中","观察制动和回位"]
		return ["触球",g.last]
	if g.wrong_step!=null: return ["纠正","方向错了，朝落点重新启动"]
	if hint!="": return ["提示",hint]
	if chapter==MOVE:
		return ["移动中","到达绿色圈后自动换点"] if g.on_route() else [AXES[part],"任选一个方向启动"]
	if chapter==ADJUST and not adjusted and g.slot<0: return ["A","轻按一次，向左调整"]
	if chapter in [AIM,RETURN] and not g.on_route(): return ["A / W","左前启动，再选招"]
	if chapter==AIM and g.slot==2 and g.aim<=0: return ["D","现在按右，调整出球方向"]
	if chapter==DEFEND and not g.on_route(): return ["D + K","向右启动，接杀挡网"]
	if chapter==DEFEND and g.slot<0: return ["K","立即挡网"]
	if chapter==JUMP and not g.jump_order:
		if g.close_jump: return ["I","按住 I 约 0.3 秒再松开"]
		return ["空格","先请求起跳，再按住 I"]
	if chapter==REAR and not g.on_route(): return [["D + I","S + I","A + I"][part],"方向和杀球一起按"]
	if chapter==REAR and g.slot<0: return ["I","立刻按 I 杀球"]
	if chapter==DIVE:
		if not g.on_route(): return ["W / D","向右前方启动"]
		if not g.dive_requested and a.dive==null: return ["E","跑动中请求鱼跃"]
		if g.slot<0: return ["K / L","伸拍前选挡网或平抽"]
	if g.slot>0:
		if expected_key!=0 and g.SLOTS[g.slot]!=expected_key: return [String.chr(expected_key),"选招不对，触球前可以换招"]
		return [F.NAMES[g.selected],"正在准备击球，松开保留力度"]
	if chapter==SHOTS and expected_kind==F.DRIVE: return ["L","轻按一次，打平抽"]
	if chapter==AIM: return ["K","按住约 0.2 秒，再按 D"]
	if expected_key!=0: return [String.chr(expected_key),"按住约 0.3 秒，让球过网"]
	return ["方向","朝落点启动"]

func paint(m):
	var g=m.game
	var a=g.players[0]
	var live:bool=g.phase==g.PLAY
	m.draw_trails(live)
	if live: m.draw_live_marker()
	if state==INCOMING and g.aiming() and g.aim_path.size()>1:
		m.draw_aim_path(m.LIME if g.aim_result=="预计落点" else m.RED)
	if chapter==MOVE and state==INCOMING and g.wrong_step==null: m.training_marker(g.destination)
	if chapter==RETURN and state==OUTGOING and success: m.training_marker(a.recovery.target)
	# Keep the court clear between the two side panels, including the
	# baseline and the shuttle at the top of a defensive clear.
	m.panel(24,24,285,267)
	m.stripe(45,66,m.LIME)
	m.txt(82,66,"操作教学    /    手动模式",18,m.CYAN)
	m.txt(45,113,task(),23)
	for i in COUNTS[chapter]:
		var w:float=244./COUNTS[chapter]
		m.panel(45+i*w,134,w-5,5,m.LIME if i<part or (i==part and success and state>=RESULT) else (m.CYAN if i==part else m.RULE),2)
	for i in 4: m.txt(44,174+30*i,TIPS[chapter][i],16,m.PAPER)
	m.panel(24,307,285,161)
	var cue:=prompt(g)
	var tint:Color=m.LIME if frozen or state==DONE or state==RESULT and success else m.CYAN
	if state==RESULT and not success or hint!="" or g.wrong_step!=null: tint=m.RED
	m.txt(45,342,"第 %d / %d 球"%[part+1,COUNTS[chapter]],16,m.PALE)
	var phase:="等你操作" if frozen else "对方喂球" if state==SERVING else "自动继续" if state==RESULT else "已完成" if state==DONE else "实战演练"
	if state==RESULT and not success: phase="自动重试"
	m.txt(222,342,phase,16,tint,false,true)
	m.panel(45,358,119,46,tint,8)
	m.txt(104,390,cue[0],21,m.INK,false,true)
	if g.slot>0 and state==INCOMING:
		m.txt(184,378,"力度  %d%%"%roundi(g.power*100),15)
		m.panel(184,390,98,6,m.RULE,2)
		if g.power>0: m.panel(184,390,98*g.power,6,m.LIME,2)
	m.txt(44,442,cue[1],16 if cue[1].length()<=15 else 14,m.WHITE)
	if chapter==MOVE:
		m.panel(24,484,285,74)
		m.txt(44,514,"教学已切换为手动模式",16,m.CYAN)
		m.txt(44,541,"实战按 M 关闭辅助跑位。",16,m.PALE)
	m.panel(1180,24,236,474)
	m.txt(1201,64,"课程目录",20)
	m.txt(1350,63,"%02d / 09"%(chapter+1),16,m.CYAN,true,true)
	for i in NAMES.size():
		var y:=82+i*45
		m.areas.append([Rect2(1190,y,216,42),i])
		if i==chapter: m.panel(1191,y,214,41,Color("214460"),7)
		m.txt(1204,y+27,"%02d"%(i+1),17,m.LIME if i==chapter else m.DIM,true)
		m.txt(1243,y+27,NAMES[i],17,m.WHITE if i==chapter else m.PALE)
		if seen.has(i): m.draw_circle(Vector2(1386,y+21),4,m.LIME)
	m.action(24,720,188,"主菜单   Esc",HOME)
	m.action(1228,720,188,"多球练习   G",PRACTICE)
	m.action(1228,651,188,"重试本球   R",RETRY)
	if state==DONE: m.action(514,81,412,"完成教学     /     返回主菜单   Enter",NEXT,true)
