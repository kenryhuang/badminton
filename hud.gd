extends Node2D
const Court=preload("res://court.gd")
const F=preload("res://flight.gd")
const WHITE=Color("f5faff")
const PALE=Color("acc7e1")
const NAVY=Color("08182fea")
const INK=Color("061329")
const CYAN=Color("53dbff")
const LIME=Color("c4ff4e")
const RED=Color("ff735c")
const MID=["平高球","吊球","平抽","杀球","劈吊"]
const FRONT=["挑球","搓球","抽挡","扑球","勾球"]
var game
var cn:=SystemFont.new()
var num:=SystemFont.new()

const PAD_LABELS:={
	"W":"↑","A":"←","S":"↓","D":"→","WASD":"左摇杆",
	"J":"B","K":"X","L":"RT","I":"Y","O":"A","Shift+J":"LB+B",
	"SPACE":"RB","E":"LB","Enter":"A"
}

# Only translate court instructions. A and B mean different things in menus.
func court_hint(hint:String)->String:
	if not game.controller.in_use: return hint
	hint=hint.replace("按住 Shift 再按 J","按住 LB 再按 B").replace("D 或 →","→").replace("A 或 ←","←")
	var words:=hint.split(" ")
	for i in words.size():
		words[i]=PAD_LABELS.get(words[i],words[i])
	return " ".join(words).replace("空格","RB").replace("左 Shift","LB").replace("方向键","左摇杆").replace("数字键换球","十字键右换球")

func input_label(keyboard:String,pad:String)->String:
	return pad if game.controller.in_use else keyboard

func _ready():
	cn.font_names=["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC","PingFang SC","SimHei"]
	cn.font_weight=650
	# Some macOS font collections resolve PingFang SC to the HK face.
	if not cn.has_char("杀".unicode_at(0)):
		var fallback:=SystemFont.new()
		fallback.font_names=["Heiti SC","Arial Unicode MS"]
		cn.fallbacks=[fallback]
	num.font_names=["Bahnschrift","Arial","DejaVu Sans"]
	num.font_weight=700

func panel(x:float,y:float,w:float,h:float,c:Color=NAVY,r:int=10):
	var style:=StyleBoxFlat.new()
	style.bg_color=c
	style.set_corner_radius_all(r)
	draw_style_box(style,Rect2(x,y,w,h))

func txt(x:float,y:float,s:String,sz:int,c:Color=WHITE,latin:=false,center:=false):
	var f:Font=num if latin else cn
	if center: x-=f.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x*.5
	draw_string(f,Vector2(x,y),s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,c)

func key(x:float,y:float,s:String,active:=false,w:=31.0):
	panel(x,y,w,28,LIME if active else Color("264365"),5)
	txt(x+w*.5,y+20,s,17,INK if active else WHITE,true,true)

func small_key(x:float,y:float,s:String,active:=false,w:=24.):
	panel(x,y,w,21,LIME if active else Color("264365"),4)
	txt(x+w*.5,y+16,s,14,INK if active else WHITE,true,true)

func stripe(x:float,y:float,c:Color):
	for j in 3:
		var p=Vector2(x+j*7,y)
		draw_colored_polygon([p,p+Vector2(5,0),p+Vector2(12,-18),p+Vector2(7,-18)],c)

func view_button():
	var rect:Rect2=game.arena.view_button_rect(game)
	var p:=rect.position
	panel(p.x,p.y,rect.size.x,rect.size.y,Color("133250"),8)
	small_key(p.x+12,p.y+12,input_label("C","RS"),true)
	txt(p.x+48,p.y+29,game.arena.view_label(game),17)

func draw_trails(live:bool):
	var g=game
	if g.player_guide:
		for athlete in g.players:
			var arc:Array=athlete.path
			for i in range(1,arc.size()):
				if g.arena.cam.is_position_behind(arc[i-1]) or g.arena.cam.is_position_behind(arc[i]): continue
				var p0:Vector2=g.arena.cam.unproject_position(arc[i-1])
				var p1:Vector2=g.arena.cam.unproject_position(arc[i])
				var strength:=1.0-i/10.0
				draw_line(p0,p1,Color(.75,1,.43,strength*.48),4.2*strength,true)
	# Tracking ring and motion trail stay legible at the far baseline.
	if live and g.guide and not g.arena.cam.is_position_behind(g.ball.p):
		var lens:Camera3D=g.arena.cam
		var q:=lens.unproject_position(g.ball.p)
		var prev:=q
		for i in g.arena.tail.size():
			if lens.is_position_behind(g.arena.tail[i]): break
			var z:=lens.unproject_position(g.arena.tail[i])
			draw_line(prev,z,Color(.86,1,.38,.82-i*.067),maxf(1,5-i*.36),true)
			prev=z

func draw_diagnostics(live:bool):
	var g=game
	var waiting:bool=not live and g.last.is_empty()
	# Top right, current velocity / initial velocity
	panel(1172,26,238,147)
	txt(1192,57,"实时球速",18,PALE)
	txt(1333,57,"km/h",18,CYAN,true)
	var value:float=g.ball.v.length()*3.6 if live else 0.0
	txt(1191,117,"%03d"%roundi(value),59,WHITE,true)
	txt(1327,93,"出拍",15,PALE)
	txt(1327,118,"%d"%roundi(g.launch),25,LIME,true)
	for i in 25:
		panel(1193+i*8,133,6,6,LIME if i<25*value/maxf(g.launch,1) else Color("304866"),1)
	txt(1193,161,"回合  %02d"%g.rally,15)
	txt(1300,161,"最长  %02d"%maxi(g.best,g.rally) if not g.multi else "第 %d 球"%g.multi.feeds,15,PALE)
	panel(1172,181,238,60)
	txt(1192,205,"上一拍" if waiting else ("玩家" if g.receiver==1 else "对手"),16,PALE if waiting else (CYAN if g.receiver==1 else RED))
	txt(1259,205,"等待发球" if waiting else g.last,17)
	txt(1192,229,"出拍蓄力",15,PALE)
	txt(1327,230,"%d%%"%roundi(g.last_power*100) if g.last_power>=0 else "—",18,LIME,true)
	side_view(waiting)
	stroke_readout(g.players[0])
	var rival=g.players[1]
	var w=rival.footwork
	var remaining:float=maxf(0.,w.push_at()-rival.strike_age) if w.balance_extra>.01 and not waiting else 0.
	panel(1172,499,238,38)
	txt(1190,524,"对手后仰回稳" if remaining>0. and w.balance_shift.z>.04 else "对手重心回稳",16,CYAN)
	txt(1330,524,"%d ms"%ceili(remaining*1000.),16,LIME,true)
	panel(1172,545,238,52)
	txt(1190,566,"击球声提前  %d ms"%g.audio_lead_ms,16,CYAN)
	txt(1190,587,"+ 更早    − 更晚    0 自动",14,PALE)

const TRAINING_BACK:=Rect2(302,665,168,48)

func training_rect(i:int)->Rect2:
	return Rect2(302+(i%2)*426,188+floori(i/2.)*118,410,104)

func training_pick(pos:Vector2)->int:
	for i in 8:
		if training_rect(i).has_point(pos): return i+1
	return 0

func training_menu():
	var m=game.multi
	draw_rect(Rect2(0,0,1440,810),Color("020d20a8"))
	panel(268,74,904,660,Color("071529fc"),20)
	txt(304,132,"多球练习",35)
	txt(304,164,"选择项目后连续喂球，失误自动补球",17,PALE)
	txt(854,133,input_label("按 1 – 8 或点击选择","左摇杆选择    A 确认    B 返回"),19,CYAN)
	var lines:=["左右后场随机来球，回平高或高远","两侧后场起球，吊球或劈吊选边","控回固定网前点，跑动接四角","四角加左右腰部，控回同一点","左右后场连续喂高球，跑动下压","左右两侧直线、斜线随机来球","两侧快速对抽，可变换抽挡","后场杀球，跟进处理网前挡球"]
	var focus:int=m.menu_pick if game.controller.in_use else training_pick(get_local_mouse_position())
	for i in 8:
		var cell:=training_rect(i)
		var p:=cell.position
		var active:=focus==i+1
		panel(p.x,p.y,cell.size.x,cell.size.y,Color("1c4460") if active else Color("112b43"),10)
		key(p.x+19,p.y+21,str(i+1),active,35)
		txt(p.x+69,p.y+44,m.TITLES[i+1],23,LIME if active else WHITE)
		txt(p.x+69,p.y+78,lines[i],16,PALE)
	if m.from_menu:
		var back:=TRAINING_BACK
		panel(back.position.x,back.position.y,back.size.x,back.size.y,Color("1b3552"),7)
		txt(back.get_center().x,697,input_label("返回   Esc","返回   B"),19,WHITE,false,true)
	txt(997,697,input_label("M","↑")+"   "+("自动跑位" if game.assist else "手动跑位"),17,CYAN)

func training_marker(target:Vector3):
	var cam:Camera3D=game.arena.cam
	var pts:=PackedVector2Array()
	for i in 41:
		var p:=target+Vector3(.58*cos(TAU*i/40.),.025,.58*sin(TAU*i/40.))
		if cam.is_position_behind(p): return
		pts.append(cam.unproject_position(p))
	draw_polyline(pts,LIME,2.6,true)

func draw_training(live:bool,incoming:bool):
	var g=game
	var m=g.multi
	if m.mode==m.MENU:
		training_menu()
		return
	panel(30,26,274,155)
	txt(47,56,"多球练习   /   %02d"%m.mode,16,CYAN)
	txt(47,90,m.TITLES[m.mode],24)
	txt(47,120,"成功  %d / %d"%[m.hits,m.feeds],17,LIME)
	txt(47,143,"连续  %d      最长  %d"%[m.streak,m.longest],16,PALE)
	txt(47,168,"体力",14,PALE)
	stamina_bar(0,162,226,88)
	if g.panels_hidden(): return
	if m.fixed(): training_marker(m.control_target(Vector3.ZERO,0.))
	elif m.mode==m.DROPS:
		for side in [-1,1]: training_marker(m.control_target(Vector3.ZERO,side,g.selected if incoming else -1,g.power))
	if live:
		draw_footwork(incoming,192)
		if g.aiming() and incoming and g.aim_path.size()>1 and g.guide:
			draw_aim_path(LIME if g.aim_result=="预计落点" else RED)
		draw_diagnostics(live)
	if incoming and g.reading_return:
		draw_reading()
	elif live and g.slot>0:
		charge_meter(F.NAMES[g.selected] if incoming else "预备","距触球 %.2f s"%g.seconds_to_contact() if incoming else "等回球")
	else:
		panel(494,26,452,62)
		var top:String=m.label+"    "+("自动跑位" if g.assist else "方向键启动") if incoming else "回动准备"
		if g.players[0].dive!=null: top="鱼跃救球" if incoming else g.last
		elif not live: top=(m.feedback+"    " if m.feedback!="" else "")+"下球  %.1f s"%m.delay
		elif not incoming: top=g.last+"    "+(m.feedback if not m.valid else "回动准备")
		txt(720,65,court_hint(top),22,LIME if live or m.feedback in ["","回球成功"] else RED,false,true)
	panel(494,96,452,40)
	txt(720,123,court_hint(dive_hint() if g.players[0].dive!=null else m.hint()),18,CYAN,false,true)
	panel(30,680,294,100)
	if g.controller.in_use:
		txt(47,708,"→ 下一项    LB + → 上一项",16)
		txt(47,735,"↑ "+("自动跑位" if g.assist else "手动跑位")+"    ↓ 骨骼    ← 面板",16,PALE)
		txt(47,762,"View 自由对打    Menu 暂停",16,PALE)
		view_button()
		return
	txt(47,708,"1–8 切换项目     R 重新开始",16)
	txt(47,735,("N 左右换点     " if m.fixed() else "V 慢放     ")+"M "+("自动跑位" if g.assist else "手动跑位"),16,PALE)
	txt(47,762,"G 自由对打     P 暂停",16,PALE)
	view_button()

func _draw():
	if game==null or game.ball==null: return
	var g=game
	if g.show_rig:
		for athlete in g.players: draw_rig(athlete,g.arena.cam)
	if g.replay.active:
		draw_replay()
		if not g.panels_hidden(): view_button()
		return
	var ready:bool=g.phase==g.READY
	var live:bool=g.phase==g.PLAY
	var incoming:bool=live and g.receiver==0
	var visible_panels:bool=not g.panels_hidden()
	draw_trails(live)
	if g.multi:
		draw_training(live,incoming)
		if live: draw_live_marker()
		if g.pause: help_screen()
		return
	if g.split_only and live:
		if visible_panels:
			draw_split()
			draw_diagnostics(live)
			draw_options(393,incoming)
			view_button()
		if g.pause: help_screen()
		return
	var valid:bool=g.aiming() and g.aim_path.size()>1
	var tint:=LIME if not valid or g.aim_result=="预计落点" else RED
	if valid and g.pose_view==0 and g.guide: draw_aim_path(tint)
	draw_score()
	if visible_panels:
		var y:=211 if g.tour else 181
		draw_footwork(incoming,y)
		aim_overlay(y+100,valid,tint)
		draw_options(y+332,incoming)
		draw_diagnostics(live)
		draw_match_panels(ready,live,incoming)
	if live: draw_live_marker()
	if g.pause: help_screen()

# High clears can cross the top strip in both matches and drills.
func draw_live_marker():
	var g=game
	if not g.arena.cam.is_position_behind(g.ball.p):
		var q:Vector2=g.arena.cam.unproject_position(g.ball.p)
		draw_arc(q,11,0,TAU,32,Color(.02,.09,.15,.68),3,true)
		draw_arc(q,10,0,TAU,32,LIME,1.8,true)
		draw_circle(q,3,Color.WHITE)

# Keep the score in place between points, including breaks and replays.
func compact_heading()->bool:
	var g=game
	if not g.panels_hidden() or g.phase!=g.OVER: return false
	var label:="玩家得分" if g.winner==0 else "对手得分"
	var hint:="空格继续"
	if g.replay.active:
		label="回放暂停" if g.replay.paused else "本分回放"
		hint="回车继续" if g.replay.paused else "回车暂停"
	elif g.tour and g.tour.d.pause_kind=="match":
		label="赢得比赛" if g.winner==0 else "比赛失利"
		hint="空格看赛程"
	elif g.tour and g.tour.d.pause_kind!="":
		label="休息 %d 秒"%ceili(g.rest_clock)
	if not g.replay.active and g.replay.available(): hint="R回放  "+hint
	if g.controller.in_use: hint=hint.replace("R回放","X回放").replace("空格","A ").replace("回车","A ")
	txt(82,57,label,15 if label.length()>4 else 17)
	txt(170 if g.tour else 158,57,hint,14,CYAN)
	return true

# Keep both stamina readouts inside the existing score box. Compact mode
# retains the bars only, so toggling U never adds another panel.
func stamina_bar(i:int,y:int,width:int,x:=65):
	var fraction:float=game.stamina_ratio(i)
	var color:=LIME if fraction>.50 else (Color("ffc45d") if fraction>.25 else RED)
	if not game.panels_hidden():
		var capacity:int=game.stamina_capacity(i)
		var value:="%d/%d"%[roundi(capacity*fraction),capacity]
		txt(x+width-29,y+7,value,14,color,true,true)
		width-=63
	panel(x,y,width,4,Color("284464"),2)
	if fraction>0.: panel(x,y,maxf(1.,width*fraction),4,color,2)

func draw_score():
	var g=game
	if g.tour:
		event_score()
	else:
		panel(30,26,242,147)
		stripe(48,58,LIME)
		if not compact_heading():
			txt(85,58,"单打练习",19)
			txt(200,57,"01",19,CYAN,true)
			txt(228,56,"场",15,PALE)
		draw_line(Vector2(46,70),Vector2(254,70),Color("29435f"),1)
		for i in 2:
			var y:=103+i*46
			panel(47,y-20,6,24,CYAN if i==0 else RED,3)
			txt(66,y,g.profiles[i].name if not g.profiles.is_empty() else ("玩家" if i==0 else "对手"),21)
			txt(125,y,"YOU" if i==0 else "CPU",15,PALE,true)
			if g.server==i: draw_circle(Vector2(184,y-8),4.5,LIME)
			txt(228,y+3,str(g.scores[i]),34,WHITE,true,true)
			stamina_bar(i,y+10,186)

func dive_hint()->String:
	var d=game.players[0].dive
	if d.age<d.impact: return "鱼跃救球    K 挡网    L 平抽"
	return "落地起身    %.1f 秒"%maxf(0.,d.impact+d.RECOVERY-d.age)

func draw_reading():
	if game.slot>0:
		charge_meter("预备","读球中")
	else:
		panel(514,26,412,60)
		txt(720,64,"读球中    ·    可提前按方向",18,PALE,false,true)

func draw_match_panels(ready:bool,live:bool,incoming:bool):
	var g=game
	if g.split_only and ready and g.serve_clock<0:
		panel(491,102,458,43)
		txt(720,130,"步伐练习    1–8 选落点    G 自由对打",18,LIME,false,true)
	corner_controls(incoming and not g.reading_return)
	view_button()
	if ready and g.serve_clock<0:
		if g.charging:
			charge_meter("高发球" if g.slot==1 else "短发球","松开发球")
		else:
			panel(514,26,412,60)
			key(530,42,input_label("SPACE","RB"),true,70)
			txt(614,63,"发高远球" if g.server==0 else "对手发球",20)
			txt(710,62,court_hint("J 高球 / K 短球 · 松开发球") if g.server==0 else "接球时先跑位，再选招",16,PALE)
	elif ready:
		panel(514,26,412,60)
		txt(720,64,"我方发球中" if g.server==0 else "对手发球中",20,CYAN,false,true)
	elif live and g.players[0].dive!=null:
		panel(514,26,412,60)
		txt(720,64,court_hint(dive_hint()),20,LIME,false,true)
	elif incoming and g.reading_return:
		draw_reading()
	elif live and g.slot>0:
		var shot:String=F.NAMES[g.selected] if incoming else ["","J","K","L","I","O","Shift+J"][g.slot]+"  预备"
		charge_meter(court_hint(shot),"距触球 %.2f s"%g.seconds_to_contact() if incoming else "等待对手回球")
		if incoming: draw_timing()
	elif incoming:
		panel(514,26,412,60)
		txt(532,58,"建议",17,CYAN)
		txt(586,59,F.NAMES[g.selected],21,LIME)
		txt(682,57,"瞄准" if g.aiming() else "选招",16,WHITE)
		txt(779,57,"距触球 %.2f s"%g.seconds_to_contact(),16,PALE)
		var progress:=clampf(g.ball.elapsed/minf(g.meet,3.0),0.,1.)
		panel(532,70,376,5,Color("304866"),2)
		if progress>0: panel(532,70,376*progress,5,LIME,2)
	elif live:
		panel(514,26,412,60)
		txt(720,64,"等待对手回球    ·    可提前选招",18,PALE,false,true)
	elif g.phase==g.OVER and g.tour and g.tour.d.pause_kind!="":
		event_break()
	elif g.phase==g.OVER:
		var can_watch:bool=g.replay.available()
		panel(520,250,400,177 if can_watch else 129,INK,16)
		txt(720,303,("玩家得分" if g.winner==0 else "对手得分")+"  ·  "+g.result,29,LIME if g.winner==0 else RED,false,true)
		if can_watch:
			key(597,327,input_label("R","X"),true,38)
			txt(649,349,"完整回放  ·  %d 拍"%g.replay.markers.size(),21,WHITE)
		txt(720,399 if can_watch else 351,input_label("按空格准备下一球","按 A 准备下一球"),19,PALE,false,true)

func cadence_text(w)->String:
	if w.cadence>=1.08: return "高步频"
	return "低步频" if w.cadence<=.95 else "中步频"

func overhead_step(w)->String:
	if w.left_cross and w.distance<w.pivot_release: return "蹬地转髋"
	if w.distance<w.pad_end: return "左脚小垫"
	if w.distance<w.pivot_end: return "左脚支撑转髋"
	if not w.left_cross: return "右脚确认" if w.fixed_left or w.distance>w.length*.8 else "侧身后撤"
	if w.distance>w.length-.43*w.stride_scale: return "右脚确认"
	return "并步调整" if w.gather_finish and w.distance>w.cross_mark else "大步交叉"

const START_HINT={Vector3.LEFT:"← / A",Vector3.RIGHT:"→ / D",Vector3.FORWARD:"↑ / W",Vector3.BACK:"↓ / S"}

func start_keys(cue:Vector3)->String:
	var keys:=PackedStringArray()
	for axis in START_HINT:
		if cue.dot(axis)>0.: keys.append(START_HINT[axis].left(1) if game.controller.in_use else START_HINT[axis])
	return " 或 ".join(keys)

func draw_footwork(incoming:bool,y:int):
	var g=game
	var a=g.players[0]
	var w=a.footwork
	var stage:="自动回中" if g.assist else "手动回位"
	var label:="击球后回动"
	var detail:="方向键移动" if not g.assist else "回到准备位置"
	if g.phase==g.READY:
		label=("我方" if g.server==0 else "对手")+("右区发球" if g.scores[g.server]%2==0 else "左区发球")
		stage="准备发球" if g.serve_clock<0 else "发球中"
		detail="Z   "+["查看持拍近景","切到侧面","返回比赛视角"][g.pose_view]
		if g.controller.in_use: detail="右摇杆旋转 · 按下换视角"
		if g.tour:
			var d=g.tour.d
			label+="  ·  场地 "+("A" if d.end==0 else "B")
			if g.scores.max()>=20:
				var leader:int=0 if g.scores[0]>g.scores[1] else 1
				stage="平分 · 领先两分胜" if g.scores[0]==g.scores[1] else (g.profiles[leader].name+" · "+("赛点" if d.games[leader] else "局点"))
				if g.scores.min()==29: stage="29 平 · 一分决胜"
	elif g.phase==g.OVER:
		label="本分结束"
		stage="玩家得分" if g.winner==0 else "对手得分"
		detail=g.result
	elif a.dive!=null:
		var d=a.dive
		label="鱼跃救球"
		stage="开合蹬地" if d.age<d.opening else "伸拍前扑"
		detail="伸拍目标高度   %.2f m"%d.target.y
		if d.age>=d.impact:
			stage="落地缓冲" if d.age-d.impact<.28 else "撑地起身"
			detail="距站稳   %.2f s"%(d.impact+d.RECOVERY-d.age)
	elif incoming and g.reading_return:
		label="来球"
		stage="读球反应"
		detail="剩余   %.0f ms"%(maxf(0.,g.reaction-g.ball.elapsed-g.delay)*1000.)
	elif incoming:
		var waiting:bool=g.foot_phase in [g.FootPhase.WAIT,g.FootPhase.FREE]
		var delta:Vector3=g.landing-(a.reach_center() if waiting else g.route_start)
		if not waiting and w.defense: delta=g.intercept-g.route_start
		var side:="左" if delta.x<0 else "右"
		if w.is_lateral(delta.z,delta.x): side=""
		label=side+("侧" if w.is_lateral(delta.x,delta.z) else ("前场" if delta.z<0 else "后场"))
		if waiting:
			stage="原地准备" if g.aiming() else "等待启动"
			detail="WASD 瞄准 · 左 Shift 取消" if g.aiming() else "朝落点轻按任一正确方向"
			if g.waiting_to_land:
				stage="等待落地" if a.position.y>.01 else ("重心制动" if a.strike_age<w.push_at() else "换向调整")
				detail="距启动   %.0f ms"%(maxf(0.,w.restart_at-a.strike_age)*1000.)
				if g.landing_jump(a) and a.strike_age>=w.restart_at: detail="落地缓冲"
			if not g.assist and not g.aiming() and not g.waiting_to_land:
				var cue:Vector3=w.start_axes(delta)
				if cue.x!=0.:
					var corner:="左" if cue.x<0. else "右"
					label=corner+("侧" if w.is_lateral(delta.x,delta.z) else ("前场" if delta.z<0. else "后场"))
				else:
					label="近身" if cue.z==0. else ("近身前方" if cue.z<0. else "近身后方")
				if g.guide:
					var keys:=start_keys(cue)
					detail="轻按 "+keys+" 启动" if not keys.is_empty() else "原地接球"
			if g.wrong_step!=null:
				stage=w.wrong_stage()
				if g.correction_key!=0: detail="已改向 · 等待重心回稳"
		else:
			var pattern:String=["直接一步","并步","交叉步","并步接交叉"][w.pattern]
			if w.planted: pattern="原地接球"
			if w.turn_step: pattern="并步转身"
			if w.left_cross: pattern="交叉接并步" if w.gather_finish else "大步交叉"
			detail=pattern+"   %.2f m"%w.length
			if w.cadence>0. and not w.china_jump: detail=pattern+" · "+cadence_text(w)+"  %.2f m"%w.length
			if g.route_name!="": label+=" · "+court_hint(g.route_name)
			stage="开合 · "+("右脚蹬地" if w.push>0 else "左脚蹬地")
			if g.foot_phase==g.FootPhase.TRAVEL: stage="右脚跨步" if w.closing else "移动"
			if w.left_pivot and g.foot_phase==g.FootPhase.TRAVEL: stage=overhead_step(w)
			if g.foot_phase==g.FootPhase.PLANTED: stage="右脚承重" if w.net or w.rear_forehand else "到位"
			if w.china_jump:
				detail="一步蹬跳   %.2f m"%w.length
				stage="启动开合" if w.age<w.split_time else "侧身架拍"
				if w.age>=w.lift_at-w.push_time: stage="右脚蹬跳"
			elif w.malay_jump:
				detail="转身蹬跳 · 头顶正手"
				if w.age<w.split_time: stage="启动开合"
				elif a.launch_time>-.10: stage="右脚蹬跳"
			if a.knee_bend>.05: stage="屈膝蓄力"
			if a.position.y>.005: stage="腾空击球"
			if w.defense:
				stage="开合 · 架拍" if w.age<w.drive_start else "蹬地 · 伸拍"
				detail="一步接球   %.2f m"%w.length
			if not g.assist and g.low_rescue and not g.close_ball and not g.jump_order and g.foot_phase!=g.FootPhase.PLANTED:
				label+=input_label(" · 已按 E" if g.dive_requested else " · E 鱼跃"," · 已请求鱼跃" if g.dive_requested else " · LB + X/RT 鱼跃")
		if waiting and g.standing_block:
			label="接杀"
			stage="原地伸拍"
			detail="身前拦截 · 方向键瞄准"
		if waiting and g.close_ball and not g.waiting_to_land and g.wrong_step==null:
			stage="近身接球" if not g.jump_order else "起跳击球"
			detail="直接选招 · 空格请求起跳"
			if not g.assist and not g.aiming() and not g.jump_order:
				detail="直接选招 · 方向键调整站位"
				if g.rear_opening_key(): detail="方向 → 击球 → 空格起跳"
				if a.adjustment!=null and a.adjustment.age<a.adjustment.duration:
					stage=["收短步幅","并步","交叉步"][a.adjustment.pattern]
					if a.adjustment.overhead_hand<0: stage="反手转身"
					elif a.adjustment.offset.is_zero_approx(): stage="原地侧身"
					elif a.adjustment.path.left_pivot: stage="侧身让位"
					elif a.adjustment.forward!=null: stage="向前回动"
					elif a.adjustment.right_step: stage="向右让位"
					detail="一次调整 · 可同时选招"
	elif w.defense and w.struck and a.strike_age<w.DEFENSE_PLANT:
		stage="右脚落地"
		detail="随挥 · 屈膝缓冲"
	elif w.brake_extra>.005 and a.strike_age<.065+w.brake_extra and a.position.y<.01:
		stage="屈膝制动"
		detail="重心缓冲   %.0f ms"%((.065+w.brake_extra-a.strike_age)*1000.)
	elif w.struck and a.struck_kind<g.F.SERVE and a.position.y<.01 and a.strike_age<w.push_at() and (not w.exchange or a.strike_age>=w.support_at):
		stage="落地缓冲" if w.landing_ready>0. else "重心回稳"
		detail="距蹬地   %.0f ms"%((w.push_at()-a.strike_age)*1000.)
	elif w.struck and a.strike_age>=w.push_at() and a.strike_age<a.recovery.return_at:
		stage="转胯回中"
		detail="距蹬地   %.0f ms"%((a.recovery.return_at-a.strike_age)*1000.)
	elif w.exchange and a.strike_age<w.push_at()+.115:
		if a.strike_age<w.support_at:
			stage="空中换脚" if a.landing_span>0. else ("右脚蹬转" if a.strike_age<.046 else "转髋换脚")
		else: stage="左脚蹬地"
	elif w.china_jump and w.active: stage="右脚落地" if a.position.y<.01 else "随挥下落"
	elif w.lunge>.9 and a.strike_age<.22+w.brake_extra: stage="右脚蹬回"
	if g.phase==g.PLAY and a.recovering_backhand():
		label="反手跳击"
		if a.strike_age<a.landing_span: stage="背网腾空"
		elif a.strike_age<w.back_turn_at: stage="背网落地缓冲"
		else: stage="转身回位"
		detail="距回动   %.0f ms"%((w.landing_ready-a.strike_age)*1000.)
	elif g.phase==g.PLAY and g.foot_phase==g.FootPhase.FREE:
		stage="自由移动"
		detail="WASD 或方向键调整站位"
	panel(30,y,242,92)
	txt(48,y+24,label,17,CYAN)
	if g.phase==g.READY and not g.tour:
		txt(182,y+24,"v"+str(ProjectSettings.get_setting("application/config/version")),16,LIME,true)
	txt(48,y+53,stage,20,LIME)
	txt(48,y+79,court_hint(detail),16,WHITE)

func draw_options(y:int,incoming:bool):
	var rows:Array=game.approach_options
	var cam:Camera3D=game.arena.cam
	var x:=30
	var columns:=[10,90,132,183]
	var size:=14
	panel(x,y,274,110)
	for j in 4:
		txt(x+columns[j],y+22,["启动时选位","到位 s","余量 s","判断"][j],size,PALE)
	if rows.is_empty():
		txt(x+10,y+65,"等待后场选位数据",16,PALE)
	for i in rows.size():
		var row:Dictionary=rows[i]
		var chosen:bool=row.get("chosen",false)
		var c:=LIME if chosen else (CYAN if row.ok else PALE)
		var line:=y+48+i*25
		txt(x+columns[0],line,"%d  %s"%[i+1,row.label],size,c)
		txt(x+columns[1],line,"%.2f"%row.run,size,c,true)
		txt(x+columns[2],line,"%+.2f"%(row.eta-row.need),size,c,true)
		txt(x+columns[3],line,"采用" if chosen else row.reason,size,c)
		if not incoming or cam.is_position_behind(row.mark): continue
		var q:=cam.unproject_position(row.mark)
		draw_circle(q,12,INK)
		draw_arc(q,12,0,TAU,32,c,2,true)
		txt(q.x,q.y+5,str(i+1),14,c,true,true)

func draw_split():
	var g=game
	var a=g.players[0]
	var waiting:bool=g.foot_phase==g.FootPhase.WAIT
	var held:bool=g.foot_phase==g.FootPhase.PLANTED
	var returning:bool=g.receiver==1 and g.rally>0
	var quick:bool=g.defense_drill and a.footwork.defense
	var target_point:Vector3=g.intercept if quick else g.landing
	var delta:Vector3=(g.start if returning else target_point)-a.reach_center()
	var original:Vector3=a.footwork.direction if not waiting else delta
	var lateral:bool=a.Footwork.is_lateral(original.x,original.z)
	var label:="左" if original.x<0. else "右"
	if absf(original.x)<.001: label="正"
	label+=("侧" if lateral else ("前" if original.z<0. else "后"))
	panel(30,26,285,354)
	stripe(49,60,LIME)
	txt(85,60,"步伐练习",23)
	txt(244,60,label,21,CYAN)
	draw_line(Vector2(50,78),Vector2(294,78),Color("35516b"),1.)
	txt(172,106,"球网方向 ↑",15,PALE,false,true)
	var center:=Vector2(172,209)
	draw_arc(center,82,0,TAU,64,Color("35516b"),2.,true)
	var target:=Vector2(delta.x,delta.z).normalized()
	draw_line(center,center+target*82,LIME,2.,true)
	draw_circle(center+target*82,5,LIME)
	var shoes:=[]
	for i in 2:
		var key_name:="ShoeL" if i==0 else "ShoeR"
		var foot:Vector3=a.shape.get_bone_global_pose(a.bones[key_name]).origin
		shoes.append(foot)
		var pos:=center+Vector2(foot.x,foot.z)*154.
		draw_circle(pos,18,CYAN if i==0 else WHITE,true,-1,true)
		txt(pos.x,pos.y+6,"左" if i==0 else "右",16,INK,false,true)
	var hip:Vector3=a.shape.get_bone_global_pose(a.bones["Hip"]).origin
	var hips:=PackedVector2Array()
	for bone in ["ThighL","ThighR"]:
		var joint:Vector3=a.shape.get_bone_global_pose(a.bones[bone]).origin
		hips.append(center+Vector2(joint.x,joint.z)*154.)
	draw_line(hips[0],hips[1],LIME,4.,true)
	draw_circle(center+Vector2(hip.x,hip.z)*154.,6,LIME,true,-1,true)
	var w=a.footwork
	var fixed:bool=w.split_only and not w.planted
	var moving:bool=g.foot_phase==g.FootPhase.TRAVEL
	var action:="等待启动"
	var keys:=start_keys(w.start_axes(delta)) if waiting else ""
	var prompt:="轻按 "+keys+" 启动" if not keys.is_empty() else "原地接球"
	if not waiting:
		action="开合启动"
		prompt="开合启动"
		if fixed:
			action="右脚发力" if w.push>0 else "左脚发力"
		elif w.planted:
			action="原地接球"
		elif moving or held:
			action=["一步到位","并步","交叉步","并步接交叉步"][w.pattern]
			if w.left_pivot: action=overhead_step(w)
			if w.closing and w.lunge>.1: action="右脚跨步"
			prompt="向落点移动" if not w.closing else "右脚跨步制动"
		if held:
			prompt="启动步定格" if fixed else ("已到位" if a.covers(g.landing) else "落点超出范围")
			prompt+="    数字键换球  ·  空格重新发球"
		if not w.split_only and (w.net or w.rear_forehand):
			if held:
				action="右脚承重" if w.net else "右脚站定"
				prompt="右脚承重    空格击球回动" if w.net else "右脚站定    J 平高  ·  Shift+J 高远  ·  空格跳杀"
			elif w.rear_forehand:
				prompt="退至球后    J 平高  ·  Shift+J 高远  ·  空格跳杀"
			elif w.heel_roll>.5:
				action="右脚跟着地"
			if g.drill_choice!=0: prompt="右脚站稳后起跳" if w.rear_forehand and g.drill_choice==KEY_SPACE else "右脚站稳后击球"
	if not g.single_shot_drill() and (g.drill_playing or returning):
		action="回动" if returning else ("起跳" if g.jump_order else "准备击球")
		prompt=action+"    ·    数字键换球"
	if g.overhead_drill() and not fixed:
		var china:bool=w.china_jump
		var title:="8  右后场" if g.china_drill() else "7  马来步"
		if g.drill_done():
			action="右脚落地" if china else ("正手击球" if g.china_drill() else ("左脚先落" if w.malay_jump else "头顶正手"))
			prompt=title+"    空格重试  ·  数字键换球"
		else:
			if g.rally>0:
				action="击球" if a.strike_age<.07 else ("落地缓冲" if china or w.malay_jump else "随挥")
			elif w.malay_jump:
				if a.position.y>.002: action="换腿突击"
				elif w.distance>w.length-.04: action="右脚蹬地"
				else: action="交叉后退" if w.left_cross else "垫步转髋"
			elif g.china_drill():
				if china: action="中国跳 · 腾空" if a.position.y>.002 else "中国跳 · 蹬地"
				elif g.jump_order: action="普通起跳"
				else: action="后退 · 按 I 选杀球" if g.slot<0 else "地面击球 · 空格起跳"
			elif g.slot==g.SLOTS.find(KEY_I):
				action="地面杀球 · 空格起跳" if g.jump_hint.is_empty() else g.jump_hint
			elif w.age>w.split_time:
				action="左脚垫步" if w.distance<.20 else ("蹬转侧身" if w.distance<w.length-.04 else "头顶引拍")
			prompt=title+"    "+action
	if waiting and g.defense_drill:
		var feed:="接平抽" if g.drill_number<7 else "接杀"
		if g.drill_feed==g.DrillFeed.DIAGONAL: feed="斜前"+feed
		prompt=feed+"    "+keys+" 启动，可同时按 J / K / L"
	elif waiting and g.drill_number>=5:
		var original_move:String=["左侧跨步","右侧跨步","马来步","中国跳"][g.drill_number-5]
		prompt=keys+"  "+original_move
		if g.overhead_drill():
			prompt=("D 或 S" if g.china_drill() else "A 或 S")+" → I 选杀球 → 空格起跳"
			if g.drill_feed==g.DrillFeed.REAR_OR_FRONT: prompt+="    ·    W 斜前接杀"
	elif waiting and g.live_net_drill():
		prompt=keys+" 启动，可同时按 J / K / L"
	elif quick:
		var title:="接平抽" if g.drill_number<7 else "边线接杀"
		if w.diagonal_front: title="斜前接抽" if g.drill_number<7 else "斜前接杀"
		if returning:
			action="触球 · 随挥" if a.strike_age<w.DEFENSE_PLANT else ("脚跟落地" if a.strike_age<.09 else "弓步制动")
		else:
			action="开合 · 架拍" if w.age<w.drive_start else "蹬地 · 伸拍"
		prompt=title+"    "+("空格重试  ·  数字键换球" if g.drill_done() else action)
	if waiting and g.wrong_step!=null:
		action=w.wrong_stage()
		if g.wrong_hold and w.age>=w.split_time: action="启动步定格"
		prompt="已改向 · 等待重心回稳" if g.correction_key!=0 else "按 "+keys+" 调整方向"
	if (g.drill_charge_key!=0 or (g.overhead_drill() and g.slot==g.SLOTS.find(KEY_I))) and not returning:
		prompt+="    蓄力 %d%%"%roundi(g.power*100.)
	if moving and w.cadence>0. and not w.china_jump: action+=" · "+cadence_text(w)
	txt(172,330,court_hint(action)+"    %.2f 米"%w.distance,18,WHITE,false,true)
	var range_label:="距击球点" if returning or quick else "距落点"
	txt(172,361,range_label+" %.2f 米   半径 %.2f 米"%[a.Footwork.flat(delta).length(),a.reach_radius],15,PALE,false,true)
	panel(412,26,616,60)
	txt(720,64,court_hint(prompt),23,LIME,false,true)
	panel(30,638,285,143)
	for i in 8:
		var name:String=["左前","右前","左后","右后","左侧","右侧","马来步","中国跳"][i]
		if i>=4 and g.drill_feed in [g.DrillFeed.LIVE,g.DrillFeed.DIAGONAL]:
			name=["左接抽","右接抽","左接杀","右接杀"][i-4]
		txt(48+(i/2)*63,668+(i%2)*30,"%d %s"%[i+1,name],15,LIME if g.drill_number==i+1 else WHITE)
	if g.controller.in_use:
		txt(48,731,"→ 下一球    LB + → 上一球    RB 重试",15,PALE)
		txt(48,753,"按住 LB 推左摇杆    仅看启动",15,PALE)
		txt(48,774,"View 自由对打    Menu 暂停",15,PALE)
		return
	txt(48,731,"Shift + 方向键  仅看启动",15,PALE)
	txt(48,753,"Shift + 5–8  斜前接球（7 按 W）",15,PALE)
	txt(48,774,"Ctrl + 5–8  原步伐 · Shift+7 马来步",15,PALE)
	panel(1141,665,269,116)
	txt(1161,696,"U   隐藏调试面板",18,LIME)
	txt(1161,728,"B   骨骼      Tab   轨迹",17,WHITE)
	txt(1161,760,"Z  近景",16,WHITE)
	txt(1244,760,"V  0.25×" if g.review_swing else "V  慢放",16,LIME if g.review_swing else WHITE)
	txt(1332,760,"G  退出",16,WHITE)

func corner_controls(incoming:bool):
	var g=game
	var front:bool=incoming and absf(g.intercept.z)<2.18
	var names=["平高 / 挑球","吊球 / 搓球","平抽 / 抽挡","杀球 / 扑球","劈吊 / 勾球"]
	var label:="击球"
	var hand_label:="按住蓄力"
	var locked:bool=incoming and g.locked_hand!=0
	if incoming:
		label="前场" if front else "中后场"
		hand_label="头顶正手" if g.round_head else ("正手" if g.planned_hand==1 else "反手")
		if locked: hand_label+="锁定" if g.round_head else "已锁定"
		names=(FRONT if front else MID).duplicate()
		for i in names.size(): names[i]=F.NAMES[F.choose(i+1,g.intercept,g.expected_velocity)]
		if g.slot>0 and g.slot<=names.size(): names[g.slot-1]=F.NAMES[g.selected]
	var diving:bool=g.players[0].dive!=null
	if diving:
		label="鱼跃"
		hand_label="仅限下手球"
		names=["","挡网","平抽","",""]
	panel(30,661,242,120)
	txt(42,683,label,15,CYAN)
	txt(96,683,hand_label,14,LIME if locked else PALE)
	if g.phase==g.PLAY and g.slot>0 and not diving:
		txt(200,683,"原地接杀" if g.standing_block else court_hint("近球 空格跳"),14,LIME if g.jump_order or g.close_jump else PALE)
	for j in names.size():
		if names[j]=="": continue
		var cell:=j-1 if diving else j
		var x:=42+113*(cell%2)
		var y:=693+26*floori(cell/2.0)
		var active:bool=(incoming or g.charging) and g.slot==j+1
		small_key(x,y,court_hint(["J","K","L","I","O"][j]),active)
		txt(x+30,y+16,names[j],14,LIME if active else WHITE)
	if diving:
		txt(42,761,court_hint("WASD 瞄准") if g.aiming() else "伸拍救球" if g.players[0].dive.age<g.players[0].dive.impact else "起身后可再次移动",14,PALE)
	elif g.phase==g.PLAY and (g.slot<0 or g.slot==F.HIGH_CLEAR_SLOT):
		var high:bool=g.slot==F.HIGH_CLEAR_SLOT
		small_key(155,745,court_hint("Shift+J"),high,59)
		txt(220,761,F.NAMES[F.choose(F.HIGH_CLEAR_SLOT,g.intercept,g.expected_velocity)] if incoming else "高球",14,LIME if high else WHITE)
	elif g.slot>=0 and g.serve_clock<0.:
		txt(155,761,court_hint("左 Shift 取消"),14,LIME)
	else:
		txt(155,761,court_hint("WASD 瞄准" if g.aiming() else "选招后瞄准" if g.phase==g.READY else "WASD 跑位"),14,PALE)
	panel(1172,661,238,120)
	if g.controller.in_use:
		txt(1186,688,"方向 + LB + X / RT 鱼跃",16)
		txt(1186,726,("手动锁定" if g.tour else "↑ "+("自动步伐" if g.assist else "手动步伐"))+"    ↓ 骨骼    ← 面板",15,CYAN)
		txt(1186,760,"RB 发球 / 起跳    Menu 帮助",15,LIME)
		return
	small_key(1186,672,"V",g.review_swing)
	txt(1219,688,"0.25× 慢放" if g.review_swing else "全程慢放",15,LIME if g.review_swing else WHITE)
	small_key(1313,672,"U",true,32)
	txt(1354,688,"面板",15)
	draw_line(Vector2(1186,701),Vector2(1396,701),Color("29435f"),1)
	if g.tour:
		txt(1186,727,"手动步伐 · 锁定",15,CYAN)
	else:
		small_key(1186,711,"M")
		txt(1219,727,"自动步伐" if g.assist else "手动步伐",15,LIME if g.assist else WHITE)
	small_key(1313,711,"P",false,32)
	txt(1354,727,"帮助",15)
	small_key(1186,744,"TAB",false,40)
	txt(1235,760,"轨迹",15,CYAN if g.guide or g.player_guide else PALE)
	small_key(1313,744,"B" if g.split_only else "T",false,32)
	txt(1354,760,"骨骼" if g.split_only else ("常速" if g.speed==1 else "慢速"),15)

# Project actual bone poses, including poses restored from replay snapshots.
const LINKS:=[
	["Hip","Lumbar","Chest","Thorax","CollarL","Neck","Head","Crown"],
	["Hip","ThighL","CalfL","ShoeL","ToeL","ToeLTip"],
	["Hip","ThighR","CalfR","ShoeR","ToeR","ToeRTip"],
	["ArmL","ScapulaL","CollarL","ScapulaR","ArmR"],
	["ArmL","WristL","HandL","PalmL"],
	["ArmR","WristR","HandR","Grip","Strings"]]

func draw_rig(a,cam:Camera3D,width:=2.4):
	var xy:={}
	var sk:Skeleton3D=a.shape
	for name in a.bones:
		var pose:=sk.global_transform*sk.get_bone_global_pose(a.bones[name])
		if cam.is_position_behind(pose.origin): return
		xy[name]=cam.unproject_position(pose.origin)
		match name:
			"Grip": xy["Strings"]=cam.unproject_position(pose*(Vector3.UP*a.Stroke.LENGTH))
			"HandL": xy["PalmL"]=cam.unproject_position(pose*(Vector3.UP*.085))
			"Head": xy["Crown"]=cam.unproject_position(pose*(Vector3.UP*.25))
			"ToeL","ToeR": xy[name+"Tip"]=cam.unproject_position(pose*(Vector3.UP*.099))
	for link in LINKS:
		var color:=LIME if link.back()=="Strings" else CYAN
		for i in range(1,link.size()):
			var p:Vector2=xy[link[i-1]]
			var q:Vector2=xy[link[i]]
			draw_line(p,q,INK,width+2.6,true)
			draw_line(p,q,color,width,true)
	for name in ["Hip","Lumbar","Chest","Thorax","Neck","ArmL","ArmR","WristL","WristR","HandL","Grip","ThighL","ThighR","CalfL","CalfR","ShoeL","ShoeR","Strings"]:
		draw_circle(xy[name],width*1.85,INK,true,-1,true)
		draw_circle(xy[name],width*1.22,LIME if name in ["ArmR","WristR","Grip","Strings"] else WHITE,true,-1,true)

func stroke_readout(a):
	var t:float=a.stroke_time
	var stage:="架拍" if a.approaching else "准备"
	if a.pivot>.01 and t<-.19: stage="转身跨步" if a.pivot<.98 else "背网架拍"
	if t>-.19: stage="倒拍" if a.current_style==a.Stroke.OVERHEAD else "引拍"
	if t>=-.105: stage="提肘"
	if t>=-.052: stage="挥拍"
	if t>=0.: stage="触球"
	if t>.008: stage="随挥"
	if t>.18: stage="收拍"
	if t>.07 and a.pivot>.01: stage="转身回位"
	if t>.375: stage="回位"
	var s:Vector3=a.shoulder_position
	var e:Vector3=a.elbow_position
	var w:Vector3=a.grip_position
	var r:Vector3=a.sweet_spot
	panel(1172,391,238,100)
	var side_label:="头顶正手" if a.around_head else ("正手" if a.stroke_hand==1 else "反手")
	txt(1192,418,side_label+"  ·  "+stage,19,LIME)
	txt(1192,448,"大臂与小臂",17,PALE)
	txt(1192,478,"小臂与拍杆",17,PALE)
	txt(1330,448,"%.0f°"%rad_to_deg((s-e).angle_to(w-e)),19,WHITE)
	txt(1330,478,"%.0f°"%rad_to_deg((e-w).angle_to(r-w)),19,WHITE)

func aim_overlay(y:int,valid:bool,tint:Color):
	var g=game
	var aiming:bool=g.aiming()
	panel(30,y,242,124)
	txt(48,y+24,F.NAMES[g.aim_kind] if valid else "出拍方向",19,WHITE)
	txt(155,y+24,g.aim_result if valid else ("预选中" if aiming else "待选招"),16,tint if aiming else PALE)
	if valid:
		var turn:=rad_to_deg(atan2(g.aim_velocity.x,-g.aim_velocity.z))
		var angle:=rad_to_deg(asin(g.aim_velocity.normalized().y))
		var side:="左" if turn<-.05 else ("右" if turn>.05 else "直线")
		txt(48,y+50,side+" %.1f°"%absf(turn),18,CYAN)
		txt(147,y+50,"仰角 %+.1f°"%angle,16,CYAN)
		txt(48,y+75,"初速 %.0f km/h"%(g.aim_velocity.length()*3.6),16,WHITE)
		var depth:float=-g.aim_path[-1].z
		txt(166,y+75,"距网 %.2f m"%depth if depth>.01 else "未过网",15,tint)
	else:
		txt(48,y+50,"横向 %+.0f%%    纵向 %+.0f%%"%[g.aim*100,g.depth_aim*100],16,CYAN)
		txt(48,y+75,"等待对手回球" if aiming else "选招后显示预计落点",15,PALE)
	draw_line(Vector2(49,y+89),Vector2(253,y+89),Color("476583"),3)
	draw_line(Vector2(151,y+84),Vector2(151,y+94),PALE,2)
	draw_circle(Vector2(151+g.aim*100,y+89),5,LIME)
	txt(48,y+114,court_hint("A 左   D 右   W 深   S 浅"),16,WHITE)
	draw_jump(y+132)

func draw_jump(y:int):
	var g=game
	if g.players[0].dive!=null: return
	if g.receiver==0 and g.reading_return:
		panel(30,y,242,92)
		key(47,y+7,input_label("WASD","LS"),false,74)
		txt(132,y+28,"等待判断",16,PALE)
		txt(48,y+55,"击球高度  —",16,PALE)
		txt(42,y+79,court_hint("方向键可提前输入"),15,WHITE)
		return
	var incoming:bool=g.phase==g.PLAY and g.receiver==0
	var block:bool=incoming and (g.standing_block or (g.unstarted_ball() and not g.standing_block_sample().is_empty()))
	var title:="等待来球"
	var available:=false
	if g.phase==g.PLAY:
		if g.jump_order:
			title="腾空击球" if g.players[0].position.y>0 else "已安排起跳"
			if g.players[0].footwork.straight_jump: title="后跳击球"
			elif g.players[0].footwork.china_jump: title="中国跳"
			elif g.players[0].footwork.malay_jump: title="马来步头顶截击"
		elif block:
			title="原地挡网" if g.standing_block else "可直接接杀"
		elif incoming and g.rear_direction:
			title="先按击球键"
		elif incoming and (g.close_ball or g.rear_chord):
			title="空格起跳" if not g.close_jump else "已请求起跳"
			if g.slot>0:
				var window:Dictionary=g.jump_window()
				available=not window.sample.is_empty()
				if not available: title=window.reason
		elif incoming: title="选招后瞄准" if g.on_route() else "先按方向启动"
	panel(30,y,242,92)
	var active:bool=block or available or g.jump_order or g.close_jump
	var button:="SPACE" if g.close_ball or g.rear_chord else "WASD"
	if g.rear_direction: button="I / J / K"
	key(47,y+7,court_hint("K / L" if block else button).replace("左摇杆","LS"),active,74)
	txt(132,y+28,court_hint(title),16,LIME if active else PALE)
	if incoming and g.meet<9. and g.meet>=g.ball.elapsed:
		var depth:float=g.contact_offset(0,g.intercept,true).y
		var location:="前后齐平" if absf(depth)<.005 else ("身后" if depth>0. else "身前")+" %.2f m"%absf(depth)
		txt(42,y+55,"击球高度 %.2f m"%g.intercept.y,14,PALE)
		txt(160,y+55,location,14,CYAN if depth>.005 else PALE)
	else:
		txt(48,y+55,"击球高度  —",16,PALE)
	if incoming and g.on_route() and g.players[0].footwork.defense:
		txt(48,y+79,"快球蹬跨   %.2f m"%g.players[0].footwork.length,15,LIME)
		return
	var tip:="近球可直接选招" if g.close_ball else "方向启动 · 自动选步"
	if g.rear_direction or g.rear_chord: tip="方向 → 击球 → 空格起跳"
	if block: tip="方向键调整球路" if g.standing_block else "身前可及 · 轻点挡网"
	if incoming and g.jump_order: tip="默认直线 · 方向键调整球路"
	if not incoming: tip="自动回中" if g.assist else "朝回位点轻按一次 · 长按续步"
	txt(42,y+79,court_hint(tip),15,WHITE)

func draw_aim_path(tint:Color):
	var g=game
	var cam:Camera3D=g.arena.cam
	if cam.is_position_behind(g.aim_path[-1]) or cam.is_position_behind(g.aim_path[0]): return
	var target:=cam.unproject_position(g.aim_path[-1])
	# When a high clear leaves the frame, show its line along the court.
	var leaves_view:=false
	for point in g.aim_path:
		if cam.is_position_behind(point) or cam.unproject_position(point).y<0:
			leaves_view=true
			break
	if leaves_view:
		var p:Vector3=g.aim_path[0]
		var start:=cam.unproject_position(Vector3(p.x,.02,p.z))
		draw_dashed_line(start,target,Color(tint,.8),2,8)
	else:
		for i in range(1,g.aim_path.size()):
			var a:=cam.unproject_position(g.aim_path[i-1])
			var b:=cam.unproject_position(g.aim_path[i])
			draw_line(a,a.lerp(b,.57),Color(tint,.86),2.4,true)
	draw_arc(target,12,0,TAU,32,INK,5,true)
	draw_arc(target,12,0,TAU,32,tint,2.5,true)
	draw_circle(target,3.5,tint)

func charge_meter(shot:String,hint:String):
	var ratio:float=game.power
	var color:=LIME if ratio>=.5 else CYAN
	var state:="力度锁定" if not game.charging else ("已蓄满" if ratio>=game.charge_limit(0)-.00001 else "蓄力中")
	panel(514,26,412,66)
	txt(532,59,shot,20)
	txt(618,58,state,16,color)
	txt(758,58,hint,16,PALE,false,true)
	txt(874,60,"%d%%"%roundi(ratio*100),23,color,true,true)
	panel(532,72,376,8,Color("2a4866"),4)
	if ratio>.001: panel(532,72,376*ratio,8,color,4)
	draw_line(Vector2(720,69),Vector2(720,83),WHITE,2)
	var cap:float=532.+376.*game.charge_limit(0)
	draw_line(Vector2(cap,69),Vector2(cap,83),LIME,2)

func draw_timing():
	var g=game
	panel(514,96,412,39)
	if g.timing_open():
		txt(532,121,"选击球点",16,CYAN)
		for i in g.timing_points.size():
			var x:int=617+i*100
			var active:bool=g.timing_choice==i
			small_key(x,105,str(i+1),active)
			txt(x+30,121,"%.2f m"%g.timing_points[i][0].y,16,LIME if active else WHITE)
		return
	var state:="自动选点"
	if g.jump_order: state="起跳击球"
	elif g.timing_points.size()==1 and g.timing_choice==0: state="抢最高点"
	elif g.timing_choice>=0: state="击球点已锁定"
	var label:="%s    %.2f m"%[state,g.intercept.y]
	if g.meet<g.earliest_hit or g.meet>=9. or g.meet<g.ball.elapsed: label="已错过预计击球点"
	txt(720,121,label,16,CYAN,false,true)

func help_screen():
	draw_rect(Rect2(0,0,1440,810),Color(.01,.04,.1,.68))
	panel(304,68,832,675,INK,22)
	stripe(358,135,LIME)
	txt(406,137,"单打  /  操作指南",32)
	txt(840,133,input_label("P / Esc   继续     H   返回主菜单","B   继续     View   返回主菜单"),19,LIME)
	txt(356,166,"手动步伐    对手出球后，朝落点轻按方向启动。自己击球后，朝回位点轻按一次回中。",17,PALE)
	txt(356,193,input_label("按下击球键后，方向键只瞄准，不再移动。A / D 调左右，W / S 调深浅。","选招后左摇杆只瞄准，左右调方向，上下调深浅。按住击球键蓄力，松开锁定。"),18,WHITE)
	panel(353,214,732,53,Color("183452"),6)
	for j in 4: txt([372,491,647,816][j],248,["选招","中后场","前场","击球特点"][j],19,CYAN)
	for i in 5:
		var y:=297+i*36
		key(373,y-21,court_hint(["J","K","L","I","O"][i]))
		txt(491,y,"平高 / 推球" if i==0 else MID[i],19)
		txt(647,y,FRONT[i],19)
		txt(816,y,["低球挑起，中前场轻按快推","轻放网前","等球降至网带上方再平抽","高点下压，低点改抽挡","劈吊越用力，越贴网、下坠越快"][i],18,PALE)
	key(373,456,court_hint("Shift+J"),false,88)
	txt(491,477,"高球",19)
	txt(647,477,"高球",19)
	txt(816,477,"高点上手高远，低点挑高远",18,PALE)
	draw_line(Vector2(353,501),Vector2(1085,501),Color("284662"),1)
	if game.controller.in_use:
		var labels:=["B  /  X","LB  /  RB","鱼跃救球","十字键 ↑ ↓ ←","LT  /  RS"]
		var notes:=[
			"发高球 / 发短球。按住蓄力，松开发球。",
			"取消选招 / 起跳。按住 LB 再按 B 打高远球。",
			"手动步伐朝低球启动，按住 LB，再按 X 挡网或 RT 平抽。",
			"正式比赛锁定手动步伐。↓ 骨骼，← 面板。" if game.tour else "↑ 切换自动步伐，↓ 显示或隐藏骨骼，← 显示或隐藏面板。",
			"LT 打开设置。右摇杆转动镜头，按下切换机位。"
		]
		for j in labels.size():
			txt(356,534+j*32,labels[j],18,CYAN)
			txt(528,534+j*32,notes[j],18)
		txt(356,695,"左摇杆向左后、正后或右后启动    →    击球键    →    RB 起跳",19,LIME)
		txt(356,723,"→ 下一项，LB + → 上一项，View 返回对战练习" if game.split_only else "得分后按 A 继续，X 回放。回放中 A 暂停，→ 下一帧，LB + → 上一帧，B 返回。",16,PALE)
		return
	for j in 5:
		txt(356,534+j*32,["1  /  2  /  3","左 Shift  /  E","TAB  /  T" if game.tour else "M  /  TAB  /  T","R  /  Shift + R","C  /  Home"][j],18,CYAN)
		txt(528,534+j*32,["选招后从高到低选击球点。按住击球键蓄力，松开锁定。","取消选招 / 手动跑位赶不上低球时按 E 鱼跃，K 或 L 出拍。","轨迹、对打速度。正式比赛仅限手动步伐。" if game.tour else "切换自动步伐、轨迹、对打速度。","回放 / 清零。回车暂停，左右逐帧，拖动进度条定位。","换机位 / 复位。Z 近景，右键拖动旋转，滚轮缩放。"][j],18)
	txt(356,695,"马来步 A  /  正后起跳 S  /  中国跳 D    →    击球键    →    空格",19,LIME)
	txt(356,723,"多球练习    1–8 换项目    R 重练    N 换固定点    G 返回对打" if game.multi else "U 面板    B 骨骼    V 慢放    空格发高球    Q 设置    Alt + Enter 全屏",16,PALE)

func profile(p:Vector3)->Vector2:
	return Vector2(1291-p.z*14.7,335-p.y*minf(11,75/maxf(1,game.apex)))

func side_view(waiting:bool):
	panel(1172,249,238,134)
	draw_line(profile(Vector3(0,0,-Court.HALF_LENGTH)),profile(Vector3(0,0,Court.HALF_LENGTH)),PALE,1.5)
	draw_line(profile(Vector3(0,0,0)),profile(Vector3(0,Court.CENTER,0)),WHITE,3)
	if waiting:
		txt(1291,294,"球路侧视图",17,PALE,false,true)
		txt(1291,366,"等待发球",16,PALE,false,true)
		return
	if game.receiver==0 and game.reading_return:
		draw_circle(profile(game.ball.p),4.8,LIME)
		txt(1291,366,"读球中",16,PALE,false,true)
		return
	var last:=profile(game.start)
	for p in game.prediction+[game.landing]:
		draw_line(last,profile(p),CYAN,2,true)
		last=profile(p)
	draw_circle(profile(game.ball.p),4.8,LIME)
	txt(1192,366,"仰角 %+.0f°"%game.pitch,16,WHITE)
	txt(1295,366,"顶点 %.1f m"%game.apex,16,WHITE)

const REPLAY_TRACK:=Rect2(60,744,1320,32)
enum { PREVIOUS, PLAY_PAUSE, NEXT, RESTART, EXIT_REPLAY }
const REPLAY_BUTTONS:=[
	Rect2(495,689,136,46),Rect2(643,689,154,46),Rect2(809,689,136,46),
	Rect2(1062,689,116,46),Rect2(1190,689,190,46)]

func replay_marker_x(index:int)->float:
	var r=game.replay
	return REPLAY_TRACK.position.x+REPLAY_TRACK.size.x*(r.frames[index].time-r.frames[0].time)/r.duration

func replay_seek(x:float,snap:bool):
	var r=game.replay
	if snap and x>REPLAY_TRACK.position.x and x<REPLAY_TRACK.end.x:
		var nearest:=-1
		var distance:=INF
		for index in r.markers:
			var gap:=absf(x-replay_marker_x(index))
			if gap<distance:
				distance=gap
				nearest=index
		if distance<=7.:
			r.seek_frame(game,nearest)
			return
	r.seek_fraction(game,(x-REPLAY_TRACK.position.x)/REPLAY_TRACK.size.x)

func replay_pointer(event:InputEvent)->bool:
	var r=game.replay
	if event is InputEventMouseMotion:
		if r.scrubbing:
			replay_seek(event.position.x,false)
			return true
		queue_redraw()
		return false
	if not event is InputEventMouseButton or event.button_index!=MOUSE_BUTTON_LEFT: return false
	if not event.pressed:
		var captured:bool=r.scrubbing
		r.scrubbing=false
		queue_redraw()
		return captured
	if REPLAY_TRACK.grow(8).has_point(event.position):
		r.scrubbing=true
		replay_seek(event.position.x,true)
		return true
	for i in REPLAY_BUTTONS.size():
		if not REPLAY_BUTTONS[i].has_point(event.position): continue
		match i:
			PREVIOUS: r.seek_frame(game,r.cursor-1)
			PLAY_PAUSE: r.toggle(game)
			NEXT: r.seek_frame(game,r.cursor+1)
			RESTART: r.begin(game)
			EXIT_REPLAY: r.stop(game)
		return true
	return false

func draw_replay_controls():
	var r=game.replay
	var mouse:=get_local_mouse_position()
	var labels:=[input_label("←  上一帧","LB+→ 上一帧"),"播放" if r.paused else "暂停","下一帧  →","重播","返回比分"]
	for i in REPLAY_BUTTONS.size():
		var rect:Rect2=REPLAY_BUTTONS[i]
		var x:=rect.position.x
		var hover:=rect.has_point(mouse)
		var bg:=Color("305574") if hover else Color("183654")
		if i==PLAY_PAUSE: bg=Color("daff92") if hover else LIME
		panel(x,rect.position.y,rect.size.x,rect.size.y,bg,9)
		match i:
			PLAY_PAUSE:
				if r.paused:
					draw_colored_polygon([Vector2(x+17,703),Vector2(x+31,712),Vector2(x+17,721)],INK)
				else:
					for dx in [16,24]: draw_rect(Rect2(x+dx,704,5,16),INK)
				txt(x+39,719,labels[i],19,INK)
				small_key(x+87,702,input_label("ENTER","A"),false,56)
			RESTART,EXIT_REPLAY:
				var w:=28. if i==RESTART else 60.
				small_key(x+14,702,input_label("R","X") if i==RESTART else input_label("SPACE","B"),false,w)
				txt(x+26+w,719,labels[i],18)
			_: txt(rect.get_center().x,719,labels[i],18,WHITE,false,true)
	var a:=Vector2(REPLAY_TRACK.position.x,REPLAY_TRACK.get_center().y)
	var b:=Vector2(REPLAY_TRACK.end.x,a.y)
	var here:=a.lerp(b,minf(1.,r.time/r.duration))
	draw_line(a,b,Color("456482"),6)
	draw_line(a,here,LIME,6)
	if REPLAY_TRACK.has_point(mouse) and not r.scrubbing:
		draw_circle(Vector2(mouse.x,a.y),6,PALE)
	for index in r.markers:
		var p:=Vector2(replay_marker_x(index),a.y)
		var hot:=absf(mouse.x-p.x)<=7. and absf(mouse.y-p.y)<=16.
		draw_circle(p,10 if hot else 8,INK)
		draw_circle(p,8 if hot else 6,CYAN if r.frames[index].player else RED)
	draw_circle(here,11,INK)
	draw_circle(here,9,LIME if r.scrubbing else WHITE)

func replay_timing(x:int,y:int,label:String,clock,stamp:float,color:Color,complete:String):
	txt(x,y,label,17,PALE)
	panel(x,y+10,310,4,Color("314968"),2)
	if clock==null:
		txt(x+155,y,"—",19,PALE,true,true)
		return
	var left:float=clock.remaining(stamp)
	var progress:float=1.-left/clock.total
	if progress>0.: panel(x,y+10,310*progress,4,color,2)
	txt(x+155,y,"%d ms"%roundi(clock.total*1000.),20,WHITE,true,true)
	var status:=complete if left<.000001 else "剩 %d ms"%maxi(1,roundi(left*1000.))
	txt(x+267,y,status,16,color if left>=.000001 else PALE,false,true)

func replay_player(side:int,x:int):
	var r=game.replay
	var color:=CYAN if side==0 else RED
	var stamp:float=minf(r.time,r.duration)
	panel(x,26,350,148,NAVY,12)
	stripe(x+20,61,color)
	txt(x+57,61,"我方" if side==0 else "对方",22,color)
	var role:="击球" if r.player==(side==0) else "接球"
	if r.hit_count==0: role="准备"
	elif stamp>=r.point_end: role="得分" if game.winner==side else "失分"
	txt(x+287,60,role,17,WHITE,false,true)
	replay_timing(x+20,99,"重心回稳",r.balance[side],stamp,color,"已回稳")
	replay_timing(x+20,143,"读球反应",r.reaction[side],minf(stamp,r.point_end),color,"已读球")

func draw_replay():
	var r=game.replay
	var cam:Camera3D=game.arena.cam
	# Draw only the path the shuttle has travelled, never a prediction.
	var ball_pos:=cam.unproject_position(r.point)
	if game.guide and not cam.is_position_behind(r.point):
		var prev:=ball_pos
		for i in range(r.cursor,maxi(-1,r.cursor-42),-1):
			var f=r.frames[i]
			var weight:float=1.-(r.time+float(r.frames[0].time)-f.time)/.21
			if weight<=0 or cam.is_position_behind(f.point): break
			var q:=cam.unproject_position(f.point)
			draw_line(prev,q,Color(LIME,weight*.85),1.+3.*weight,true)
			prev=q
			if f.clip>=0: break
	if not cam.is_position_behind(r.point):
		draw_arc(ball_pos,12,0,TAU,40,INK,4,true)
		draw_arc(ball_pos,12,0,TAU,40,LIME,2,true)
	if game.panels_hidden():
		draw_score()
		return
	replay_player(0,36)
	replay_player(1,1054)
	panel(506,26,428,92,NAVY,12)
	txt(530,62,"完整回放",20,WHITE)
	txt(720,64,"%d    :    %d"%game.scores,29,WHITE,true,true)
	txt(867,62,"已暂停" if r.paused else "%.2f×"%r.RATE,20,LIME,false,true)
	txt(530,98,"第 %d / %d 拍"%[r.hit_count,r.markers.size()] if r.hit_count else "发球准备",17,PALE)
	txt(805,98,"球速" if r.time<r.duration else "末速",16,PALE,false,true)
	txt(874,98,"%d km/h"%roundi(r.velocity.length()*3.6),18,WHITE,true,true)
	panel(36,674,1368,113,NAVY,12)
	txt(60,706,"%.3f / %.3f s"%[minf(r.time,r.duration),r.duration],20,WHITE,true)
	txt(60,732,"第 %d / %d 帧"%[r.cursor+1,r.frames.size()],16,PALE)
	var done:bool=r.time>=r.duration
	if done:
		txt(265,706,"我方得分" if game.winner==0 else "对方得分",19,LIME if game.winner==0 else RED)
		txt(265,732,game.result,16,PALE)
	elif r.shot!="":
		txt(265,706,"我方" if r.player else "对方",19,CYAN if r.player else RED)
		txt(315,706,r.shot,19)
		txt(265,732,"初速  %.0f km/h"%r.initial_speed,16,PALE)
	else:
		txt(265,706,"击球准备",19)
		txt(265,732,"拖动进度条定位",16,PALE)
	draw_replay_controls()


func event_score():
	var g=game
	var d=game.tour.d
	panel(30,26,258,177)
	stripe(46,57,LIME)
	if not compact_heading():
		txt(82,57,game.tour.stage(),17)
		txt(218,57,"第%d局"%mini(3,d.sets.size()+(0 if d.pause_kind in ["game","match"] else 1)),16,CYAN)
	line_score(71)
	for i in 2:
		var y:=115+i*62
		panel(47,y-23,5,24,CYAN if i==0 else RED,3)
		txt(65,y,g.profiles[i].name,21)
		txt(125,y-1,"%d 局"%d.games[i],16,PALE)
		if g.server==i: draw_circle(Vector2(193,y-9),4.5,LIME)
		txt(240,y+2,str(g.scores[i]),34,WHITE,true,true)
		stamina_bar(i,y+10,196)

func line_score(y:int):
	draw_line(Vector2(46,y),Vector2(266,y),Color("29435f"),1)

func event_break():
	var g=game
	var d=g.tour.d
	var rest:bool=d.pause_kind=="interval"
	var done:bool=d.pause_kind=="match"
	var title:String="局间休息"
	if done: title="赢得比赛" if g.winner==0 else "比赛失利"
	elif rest: title="局中休息"
	else: title=g.profiles[g.winner].name+" 拿下第 %d 局"%d.sets.size()
	panel(439,217,562,326,Color("061329f9"),15)
	txt(720,271,title,31,LIME if not done or g.winner==0 else RED,false,true)
	txt(720,330,"%s     %d  –  %d     %s"%[g.profiles[0].name,g.scores[0],g.scores[1],g.profiles[1].name],31,WHITE,false,true)
	var details:="局数  %d – %d     "%d.games
	for s in d.sets: details+="   %d-%d"%s
	txt(720,376,details,20,CYAN,false,true)
	var hint:="空格   查看赛程"
	if not done:
		var change:bool=not rest or d.sets.size()==2
		hint=("交换场地   ·   " if change else "")+"休息 %d 秒   ·   空格继续"%ceili(g.rest_clock)
	txt(720,437,input_label(hint,hint.replace("空格","A ")),21,WHITE,false,true)
	if g.replay.available(): txt(720,495,input_label("R","X")+"   完整回放  ·  %d 拍"%g.replay.markers.size(),18,PALE,false,true)
	else: txt(720,495,g.result,18,PALE,false,true)
