extends RefCounted

const F=preload("res://flight.gd")
const Feed=preload("res://multiball.gd")
enum {MOVE,SHOTS,RETURN,AIM,DEFEND,ADJUST,JUMP,REAR,DIVE}
enum {SERVING,INCOMING,OUTGOING,RESULT,DONE}
enum Combo {START,MOVE,SHOT,AIM}
const NAMES:=["启动步","击球","回中","改线","接杀","微调","跳杀","后场跳","鱼跃"]
const COUNTS:=[4,5,1,3,1,1,1,3,1]
const AIM_CORNERS:=["左前","右后","左后"]
const AIM_STEPS:=["启动","移动","选球","改线"]
const SHOTS_ORDER:=[F.FLAT_CLEAR,F.DROP,F.SMASH,F.DRIVE,F.SLICE]
const SHOT_KEYS:="JKILO"
const CORNERS:=["左前","右前","左后","右后"]
const REAR_KEYS:=[KEY_D,KEY_S,KEY_A]
const JUMPS:=["右后中国跳","正后起跳","左后马来步"]
const RETRY:=-1
const BACK:=-2
const NEXT:=-4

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
var aim_side:=1
var hint:=""
var frozen:=false
var action_time:=0.
var key_font:=SystemFont.new()
var arrow_fill:PackedVector2Array
var arrow_border:PackedVector2Array

func _init():
	key_font.font_names=["Comic Sans MS","Arial Rounded MT Bold","Arial Black","DejaVu Sans"]
	key_font.font_weight=900
	var arrow:=PackedVector2Array([Vector2.ZERO,Vector2(-21,-15),Vector2(-20,-6),
		Vector2(-38,-6),Vector2(-38,6),Vector2(-20,6),Vector2(-21,15)])
	arrow_fill=Geometry2D.offset_polygon(arrow,3.2,Geometry2D.JOIN_ROUND)[0]
	arrow_border=arrow_fill.duplicate()
	arrow_border.append(arrow_fill[0])

func open(g):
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

func leave(m):
	var g=m.game
	g.assist=saved.assist
	g.guide=saved.guide
	g.player_guide=saved.player
	g.arena.match_view=saved.camera
	g.settings.show()
	g.settings.queue_redraw()
	m.open_home(m.Drill.GUIDE)

func start(g,index:int,number:=0):
	chapter=index
	part=number
	state=SERVING
	clock=0.
	action_time=0.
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
				feed=F.shot(Vector3(0,1.68,-4.5),kind,-1,0.,0.,.82)
				pause_at=.05
			else:
				origin=landing_point()-Vector3(.02 if chapter==ADJUST else .47,0,-.24)
		AIM,RETURN:
			aim_side=-1 if part==1 else 1
			if part==0:
				kind=F.SLICE
				feed=F.shot(Vector3(0.,2.42,-4.5),kind,-1,0.,0.,.6)
				origin=Vector3(1.65,0.,3.70)
				expected_kind=F.NET if chapter==AIM else F.LIFT
				expected_key=KEY_K if chapter==AIM else KEY_J
				pause_at=.08
			else:
				var goal:=Vector3(-1.65*aim_side,0,5.72)
				feed=F.new(source,Feed.arc(source,goal,.21,true))
				expected_kind=F.CLEAR if part==1 else F.SMASH
				expected_key=g.HIGH_CLEAR_KEY if part==1 else KEY_I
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
		AIM: return AIM_CORNERS[part]+F.NAMES[expected_kind]+("，向右改线" if aim_side>0 else "，向左改线")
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
		message="请用 %s 打%s"%[shot_key(),F.NAMES[expected_kind]]
		return
	if chapter==ADJUST and not adjusted:
		message="先向左移动，再按 J"
		return
	if chapter==AIM and (not stepped or aim*aim_side<=0. or g.ball.v.x*aim_side<=0.):
		message="选球后，触球前再按 "+("D" if aim_side>0 else "A")
		return
	if chapter==DEFEND and not stepped:
		message="向右启动后再挡网"
		return
	if chapter in [JUMP,REAR] and not g.last_jump:
		message="没有腾空击球，请提前起跳"
		return
	if chapter==REAR and not [w.china_jump and not w.straight_jump,w.straight_jump,w.malay_jump][part]:
		message="先方向，再击球，最后空格"
		return
	success=true
	message=task()+"成功" if chapter!=RETURN else "已挑球，按方向回中"

func shot_key()->String:
	return "Shift+J" if expected_kind==F.CLEAR else String.chr(expected_key)

func combo_stage(g)->int:
	if state==SERVING: return Combo.START
	if state!=INCOMING: return Combo.AIM
	if g.slot>0:
		# A tap won't clear the net from the rear. Allow another hold of I.
		if expected_kind==F.SMASH and g.power<.25: return Combo.SHOT
		return Combo.AIM
	if not g.on_route() and not g.waiting_to_land: return Combo.START
	# Let the actual first stride play out before offering the stroke.
	if g.players[0].position.distance_to(origin)<.65: return Combo.MOVE
	return Combo.SHOT

func needs_aim(g)->bool:
	return chapter==AIM and state==INCOMING and combo_stage(g)==Combo.AIM and g.aim*aim_side<=0.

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
	# Keep the real shot paused at each new input in a combination.
	var moving:bool=g.on_route() or a.adjustment!=null or g.wrong_step!=null
	if moving: stepped=true
	if chapter==ADJUST and a.position.x<origin.x-.18: adjusted=true
	if stepped: action_time+=dt
	var incoming:float=g.ball.elapsed+g.delay
	frozen=incoming>=pause_at and not stepped and g.slot<0 and g.start_key==0
	if chapter==AIM and incoming>=pause_at and g.wrong_step==null:
		var stage:=combo_stage(g)
		frozen=stage==Combo.START or (stage==Combo.SHOT and not g.charging)
		if needs_aim(g) and (not g.charging or g.power>=.5):
			frozen=g.movement_keys().x*aim_side<=0.
	if g.wrong_step==null and stepped and g.slot<0:
		if chapter==ADJUST and adjusted and action_time>.85: frozen=true
		if chapter in [RETURN,DIVE] and action_time>.26 and g.on_route(): frozen=true
	if chapter==REAR and g.rear_direction: frozen=true
	if chapter in [REAR,JUMP] and g.slot==4 and not g.jump_order:
		frozen=not g.charging or g.power>=.5
	if chapter==DEFEND and (g.waiting_to_land or stepped) and g.slot<0: frozen=true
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
			KEY_ESCAPE: navigate(m,BACK); return
			KEY_R: navigate(m,RETRY); return
			KEY_ENTER,KEY_KP_ENTER: navigate(m,NEXT); return
			KEY_BACKSPACE: navigate(m,maxi(0,chapter-1)); return
	var direction:bool=key in g.STEER_KEYS or key in g.ARROW_AIM
	if not direction and key not in g.SLOTS and key not in [KEY_E,KEY_SHIFT]: return
	if e.pressed:
		if state==SERVING or (state==INCOMING and g.ball.elapsed+g.delay<pause_at-.00001): return
		if state!=INCOMING and not (state==OUTGOING and chapter==RETURN and direction): return
		if chapter==MOVE and not direction: return
		if chapter==AIM:
			match combo_stage(g):
				Combo.START:
					if not direction: return
				Combo.MOVE: return
				Combo.SHOT:
					var stroke:int=g.HIGH_CLEAR_KEY if key==KEY_J and e.shift_pressed else key
					if stroke!=expected_key: return
				Combo.AIM:
					if not direction: return
		if chapter in [REAR,JUMP] and not g.jump_order:
			var next:=KEY_SPACE if g.slot==4 else KEY_I
			if chapter==REAR and not g.rear_direction and g.slot<0: next=REAR_KEYS[part]
			if g.ARROW_AIM.get(key,key)!=next: return
		if state==INCOMING and g.unstarted_ball() and key in g.SLOTS and chapter not in [DEFEND,REAR]:
			hint="大圆外，先按方向启动"
			return
		if chapter==DIVE and key in g.SLOTS and key not in [KEY_K,KEY_L]:
			hint="鱼跃只能按 K 或 L"
			return
		hint=""
	g.court_input(e)

func navigate(m,id:int):
	if id==BACK or (id==NEXT and state==DONE): leave(m)
	elif id==RETRY: start(m.game,chapter,part)
	elif id==NEXT:
		if state==RESULT: clock=3.
	else: start(m.game,id)

# Key, immediate effect, one short instruction.
func prompt(g)->Array:
	if state==DONE: return ["Enter","教学完成","返回练习菜单"]
	if state==RESULT: return ["通过" if success else "重试",message,""]
	if state==SERVING or (state==INCOMING and g.ball.elapsed+g.delay<pause_at-.00001):
		return ["准备","看对手出球",""]
	if state==OUTGOING:
		if chapter==RETURN and success:
			if not g.return_requested: return ["S","向后回中","球离拍后，朝回位点轻按一次"]
			return ["回中","回到接球位","下一拍要重新按方向"]
		return ["出拍",F.NAMES[g.players[0].struck_kind],""]
	if g.wrong_step!=null: return ["纠正","朝落点重新启动",""]
	var started:bool=g.on_route() or g.waiting_to_land
	if chapter==MOVE and started: return ["移动","自动跑到接球位","轻按即可，无需一直按住"]
	if chapter in [MOVE,AIM,RETURN] and not started and g.slot<0:
		var keys:=PackedStringArray()
		for key in g.STEER_KEYS:
			if g.matches_landing(key): keys.append(String.chr(key))
		var corner:String=CORNERS[part] if chapter==MOVE else AIM_CORNERS[part]
		return [" 或 ".join(keys),"向"+corner+"启动","大圈外，任选一个方向轻按一次"]
	if chapter==ADJUST and not adjusted and g.slot<0: return ["A","向左让一步","圈内轻按微调，也可直接击球"]
	if chapter==AIM:
		match combo_stage(g):
			Combo.MOVE: return ["移动","跑向接球位","松开方向键，等击球提示"]
			Combo.SHOT:
				if expected_kind==F.CLEAR: return [shot_key(),"选择高远球","按住 Shift 再按 J，蓄力约 0.3 秒"]
				if expected_kind==F.SMASH:
					if g.slot>0: return ["I","杀球蓄力   %d%%"%roundi(g.power*100),"按住 I 蓄力至 25%，再向右改线"]
					return ["I","选择杀球","按住 I 约 0.3 秒，再向右改线"]
				return ["K","选择搓球","先按击球键，再用方向键改线"]
		if needs_aim(g):
			return ["D 或 →" if aim_side>0 else "A 或 ←","向右改线" if aim_side>0 else "向左改线","已选"+F.NAMES[expected_kind]+"，方向键只瞄准"]
	if chapter==DEFEND and g.slot<0:
		return ["K","挡回网前","启动后立即击球"] if started else ["D","向右启动","看准杀球方向，轻按一次"]
	if chapter in [REAR,JUMP] and g.charging and g.slot==4 and g.power<.5 and not g.jump_order:
		return ["I","蓄力   %d%%"%roundi(g.power*100),"按住至 50%"]
	if chapter==JUMP and not g.jump_order:
		return ["空格","起跳杀球","I  →  空格"] if g.slot==4 else ["I","按住蓄力","I  →  空格"]
	if chapter==REAR and not g.jump_order:
		var first:=String.chr(REAR_KEYS[part])
		var order:=first+"  →  I  →  空格"
		if g.slot==4: return ["空格",JUMPS[part],order]
		if g.rear_direction: return ["I","按住蓄力",order]
		return [first,"向"+["右后","正后","左后"][part]+"启动",order]
	if chapter==DIVE:
		if not started and g.players[0].dive==null: return ["W","向右前启动","朝低球轻按一次"]
		if g.controller.in_use and g.slot<0 and g.players[0].dive==null:
			return ["LB+X","鱼跃挡网","按住 LB 再按 X，也可用 LB+RT 平抽"]
		if not g.dive_requested and g.players[0].dive==null: return ["E","鱼跃扑救","跑动中按下"]
		if g.slot<0: return ["K","伸拍挡网","也可按 L 平抽"]
	if g.slot>0:
		if expected_key!=0 and g.SLOTS[g.slot]!=expected_key: return [shot_key(),"切换击球","触球前可以换招"]
		return ["蓄力" if g.charging else "待击",F.NAMES[g.selected]+"   %d%%"%roundi(g.power*100),"左右调方向，上下调深浅"]
	if expected_kind==F.DRIVE: return ["L","平抽","轻按一次"]
	return [shot_key(),F.NAMES[expected_kind],"按住约 0.3 秒，松开保留力度"]

# Keep the key above the free shoulder, clear of both projected flights.
func key_position(g,head:Vector2)->Vector2:
	var cam:Camera3D=g.arena.cam
	var ball:=cam.unproject_position(g.ball.p)
	var best:=Vector2.ZERO
	var clearance:=-1.
	var points:=PackedVector2Array([ball,cam.unproject_position(g.landing)])
	for p in g.prediction: points.append(cam.unproject_position(p))
	if state==INCOMING and g.aiming():
		for p in g.aim_path: points.append(cam.unproject_position(p))
	for offset in [Vector2(114,-72),Vector2(-114,-72),Vector2(133,-30),Vector2(-133,-30)]:
		var center:Vector2=head+offset
		var distance:=INF
		var stem:=head.lerp(center,.25)
		for p in points:
			distance=minf(distance,p.distance_to(Geometry2D.get_closest_point_to_segment(p,stem,center)))
		if distance>clearance:
			best=center
			clearance=distance
		if clearance>=62.: break
	return best

func draw_pointer(m,center:Vector2,head:Vector2,pulse:float):
	var dir:=center.direction_to(head)
	var tip:=head-dir*(45.-10.*pulse)
	m.draw_set_transform(tip,dir.angle())
	var fill:=Color("ffab26").lerp(Color("fff56b"),pulse)
	m.draw_colored_polygon(arrow_fill,fill)
	m.draw_polyline(arrow_border,m.INK,3.4,true)
	m.draw_line(Vector2(-34,-3),Vector2(-18,-3),m.WHITE,2.5,true)
	m.draw_line(Vector2(-17,-9),Vector2(-6,-2),m.WHITE,2.5,true)
	m.draw_set_transform(Vector2.ZERO)

func draw_key_label(m,center:Vector2,label:String,size:int):
	var font:Font=m.cn if label=="空格" or label.contains("→") or label.contains("←") or label.contains("↑") or label.contains("↓") else key_font
	var width:=font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
	var pos:=Vector2(-width*.5,size*.34)
	m.draw_set_transform(center,-.075,Vector2(minf(1.,64./width),1.))
	m.draw_string_outline(font,pos+Vector2.DOWN*3.,label,HORIZONTAL_ALIGNMENT_LEFT,-1,size,7,m.INK)
	m.draw_string_outline(font,pos,label,HORIZONTAL_ALIGNMENT_LEFT,-1,size,6,m.INK)
	m.draw_string(font,pos+Vector2.DOWN*3.,label,HORIZONTAL_ALIGNMENT_LEFT,-1,size,m.CYAN)
	m.draw_string(font,pos,label,HORIZONTAL_ALIGNMENT_LEFT,-1,size,Color.WHITE)
	m.draw_set_transform(Vector2.ZERO)

func draw_key(m,label:String):
	var g=m.game
	var a=g.players[0]
	var head:Vector2=g.arena.cam.unproject_position(a.shape.to_global(a.shape.get_bone_global_pose(a.bones.Head).origin))
	var center:=key_position(g,head)
	var pulse:=.5+.5*sin(Time.get_ticks_msec()*.008)
	m.draw_circle(center,39,Color(m.INK,.48),true,-1,true)
	m.draw_arc(center+Vector2.DOWN*2.,39,0,TAU,64,m.INK,9.,true)
	m.draw_arc(center,39,0,TAU,64,m.LIME.lerp(m.WHITE,.36*pulse),5.,true)
	m.draw_arc(center,33,3.83,4.48,16,Color(m.WHITE,.8),3.,true)
	m.draw_circle(center+Vector2(-28,-15),2.,m.WHITE,true,-1,true)
	if label=="Shift+J":
		draw_key_label(m,center+Vector2(0,-13),"Shift",19)
		draw_key_label(m,center+Vector2(0,11),"+J",27)
	else:
		draw_key_label(m,center,label,48 if label.length()==1 else 30)
	draw_pointer(m,center,head,pulse)

func draw_prompt(m):
	var cue:=prompt(m.game)
	if m.game.controller.in_use:
		for i in cue.size(): cue[i]=m.court_hint(cue[i])
	var warning:=hint!="" and state==INCOMING
	var note:String=m.court_hint(hint) if warning else cue[2]
	var show_key:=frozen or needs_aim(m.game)
	var tint:Color=m.LIME if show_key or state==DONE or state==RESULT and success else m.CYAN
	if state==RESULT and not success or m.game.wrong_step!=null: tint=m.RED
	if show_key: draw_key(m,cue[0].replace(" 或 ","/"))
	m.panel(1076,24,340,106,Color(m.INK,.76))
	var key_size:=28 if show_key else 23
	m.txt(1096,66,cue[0],key_size,tint)
	if note=="":
		m.txt(1096,104,cue[1],17,m.WHITE)
		return
	var divider:float=1096+m.cn.get_string_size(cue[0],HORIZONTAL_ALIGNMENT_LEFT,-1,key_size).x+16.
	m.line(divider,47,divider,68,Color(m.PALE,.5))
	m.txt(divider+16,66,cue[1],22,m.WHITE)
	m.txt(1096,104,note,17,m.RED if warning else m.PAPER)

func paint(m):
	var g=m.game
	var live:bool=g.phase==g.PLAY
	m.draw_trails(live)
	draw_prompt(m)
	if state==INCOMING and g.aiming() and g.aim_path.size()>1:
		m.draw_aim_path(m.LIME if g.aim_result=="预计落点" else m.RED)
	if chapter==MOVE and state==INCOMING and g.on_route(): m.training_marker(g.destination)
	if chapter==RETURN and state==OUTGOING and success: m.training_marker(g.players[0].recovery.target)
	if live: m.draw_live_marker()
	m.panel(24,24,302,106)
	m.stripe(44,60,m.LIME)
	m.txt(82,60,"手动教学",18,m.CYAN)
	m.txt(234,60,"%02d / 09"%(chapter+1),17,m.PALE,true)
	m.txt(44,99,task(),23)
	for i in COUNTS[chapter]:
		var w:float=266./COUNTS[chapter]
		var passed:bool=i<part or (i==part and success and state>=RESULT)
		m.panel(44+i*w,114,w-5,4,m.LIME if passed else (m.CYAN if i==part else m.RULE),2)
	if chapter==AIM:
		var stage:=combo_stage(g)
		m.panel(24,138,302,46,Color(m.INK,.76))
		for i in AIM_STEPS.size():
			var x:=33+i*73
			if i==stage: m.panel(x,145,64,32,m.LIME,7)
			m.txt(x+32,167,AIM_STEPS[i],17,m.INK if i==stage else m.WHITE,false,true)
	m.action(1076,142,164,m.input_label("重试   R","重试   View"),RETRY)
	m.action(1252,142,164,m.input_label("退出   Esc","退出   Menu"),BACK)
	m.panel(149,732,1142,60)
	for i in NAMES.size():
		var x:=157+i*125
		m.areas.append([Rect2(x,740,125,44),i])
		if i==chapter: m.panel(x,740,122,44,m.LIME,7)
		m.txt(x+15,769,"%02d"%(i+1),16,m.INK if i==chapter else (m.LIME if seen.has(i) else m.DIM),true)
		m.txt(x+46,769,NAMES[i],18,m.INK if i==chapter else m.WHITE)
	if state==DONE: m.action(574,24,292,m.input_label("完成教学    Enter","完成教学    A"),NEXT,true)
