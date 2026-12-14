extends Node2D
const F=preload("res://flight.gd")
const WHITE=Color("f5faff")
const PALE=Color("acc7e1")
const NAVY=Color("08182fea")
const INK=Color("061329")
const CYAN=Color("53dbff")
const LIME=Color("c4ff4e")
const RED=Color("ff735c")
const MID=["高远","吊球","平抽","杀球"]
const FRONT=["挑球","搓球","抽挡","扑球","勾球"]
var game
var cn:=SystemFont.new()
var num:=SystemFont.new()

func _ready():
	cn.font_names=["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC","PingFang SC","SimHei"]
	cn.font_weight=650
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

func stripe(x:float,y:float,c:Color):
	for j in 3:
		var p=Vector2(x+j*7,y)
		draw_colored_polygon([p,p+Vector2(5,0),p+Vector2(12,-18),p+Vector2(7,-18)],c)

func _draw():
	if game==null or game.ball==null: return
	var g=game
	var ready:bool=g.phase==0
	var live:bool=g.phase==1
	var incoming:bool=live and g.receiver==0
	if g.guide:
		for athlete in g.players:
			var arc:Array=athlete.path
			for i in range(1,arc.size()):
				var p0:Vector2=g.arena.cam.unproject_position(arc[i-1])
				var p1:Vector2=g.arena.cam.unproject_position(arc[i])
				var strength:=1.0-i/10.0
				draw_line(p0,p1,Color(.75,1,.43,strength*.48),4.2*strength,true)
	# Tracking ring and motion trail stay legible at the far baseline.
	if live:
		var lens:Camera3D=g.arena.cam
		var q:=lens.unproject_position(g.ball.p)
		var prev:=q
		for i in g.arena.tail.size():
			var z:=lens.unproject_position(g.arena.tail[i])
			draw_line(prev,z,Color(.86,1,.38,.82-i*.067),maxf(1,5-i*.36),true)
			prev=z
		draw_arc(q,11,0,TAU,32,Color(.02,.09,.15,.68),3,true)
		draw_arc(q,10,0,TAU,32,LIME,1.8,true)
		draw_circle(q,3,Color.WHITE)
	if g.aiming(): aim_overlay()
	# Score bug
	panel(30,26,242,147)
	stripe(48,58,LIME)
	txt(85,58,"单打练习",19)
	txt(200,57,"01",19,CYAN,true)
	txt(228,56,"场",15,PALE)
	draw_line(Vector2(46,70),Vector2(254,70),Color("29435f"),1)
	for i in 2:
		var y:=103+i*46
		panel(47,y-20,6,24,CYAN if i==0 else RED,3)
		txt(66,y,"玩家" if i==0 else "对手",21)
		txt(125,y,"YOU" if i==0 else "CPU",15,PALE,true)
		if g.server==i: draw_circle(Vector2(184,y-8),4.5,LIME)
		txt(228,y+3,str(g.scores[i]),34,WHITE,true,true)
	if ready and g.serve_clock<0:
		# Display the live angles from the solved joints, not the target values.
		var a=g.players[0]
		var forearm:Vector3=a.grip_position-a.elbow_position
		var elbow:=rad_to_deg(forearm.angle_to(a.shoulder_position-a.elbow_position))
		var wrist:=rad_to_deg((-forearm).angle_to(a.sweet_spot-a.grip_position))
		panel(30,181,242,108)
		txt(48,209,"屈肘内收",18,WHITE)
		txt(190,209,"v"+str(ProjectSettings.get_setting("application/config/version")),18,LIME,true)
		txt(48,240,"肘角 %d°    握拍角 %d°"%[roundi(elbow),roundi(wrist)],17,CYAN)
		key(47,250,"F2",g.pose_view!=0,38)
		txt(97,271,["查看持拍近景","切到侧面","返回全场"][g.pose_view],16,WHITE)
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
	txt(1300,161,"最长  %02d"%maxi(g.best,g.rally),15,PALE)
	if not ready:
		panel(1172,181,238,42)
		txt(1193,209,"玩家" if g.receiver==1 else "对手",17,CYAN if g.receiver==1 else RED)
		txt(1259,209,g.last,18)
		if g.guide: side_view()
		if g.last_power>=0:
			var row_y:=373 if g.guide else 231
			panel(1172,row_y,238,38)
			txt(1192,row_y+26,"出拍蓄力",16,PALE)
			txt(1330,row_y+27,"%d%%"%roundi(g.last_power*100),22,LIME,true)
	var front:bool=incoming and absf(g.intercept.z)<2.18
	var names=FRONT if front else MID
	var label:="前场" if front else "中后场"
	if ready or not live:
		label="击球"
		names=["高远 / 挑球","吊球 / 搓球","平抽 / 抽挡","杀球 / 扑球","勾球"]
	if not incoming and live:
		label="击球"
		names=["高远 / 挑球","吊球 / 搓球","平抽 / 抽挡","杀球 / 扑球","勾球"]
	panel(30,625,349,156)
	txt(49,656,label,19,CYAN)
	var hand_label:="正手" if g.planned_hand==1 else "反手"
	var locked:bool=incoming and g.locked_hand!=0
	if locked: hand_label+="已锁定"
	txt(129,655,hand_label if incoming else "按住蓄力",16,LIME if locked else PALE)
	txt(249,655,"空格  起跳" if incoming and g.aiming() else "空格  智能",17,LIME if g.slot<=0 or g.jump_order else PALE)
	for j in names.size():
		var x:=49+161*(j%2)
		var y:=670+35*floori(j/2.0)
		var active:bool=(incoming or g.charging) and g.slot==j+1
		key(x,y,["J","K","L","I","O"][j],active)
		txt(x+40,y+21,names[j],17,LIME if active else WHITE)
	if not incoming or front:
		txt(214,761,"WASD 瞄准" if g.aiming() else "选招后瞄准" if ready else "WASD 跑位",16,PALE)
	else:
		txt(49,761,"A / D 左右    W / S 深浅" if g.aiming() else "按击球键后，用 WASD 瞄准度",16,PALE)
	panel(1151,625,259,42)
	key(1166,632,"V",g.review_swing)
	txt(1207,654,"挥拍慢放",17,LIME if g.review_swing else WHITE)
	txt(1327,654,"0.25×" if g.review_swing else "关闭",17,PALE)
	panel(1151,674,259,107)
	key(1166,688,"M")
	txt(1207,709,"辅助跑位" if g.assist else "手动跑位",17,LIME if g.assist else WHITE)
	key(1295,688,"F1",false,40)
	txt(1345,709,"帮助",17)
	key(1166,733,"TAB",false,50)
	txt(1227,754,"轨迹",17,CYAN if g.guide else PALE)
	key(1295,733,"T",false,40)
	txt(1345,754,"常速" if g.speed==1 else "慢速",17)
	if ready and g.serve_clock>=0:
		pass
	elif ready and g.charging:
		charge_meter("高发球" if g.slot==1 else "短发球","松开发球")
	elif ready:
		panel(561,684,318,62,LIME,12)
		panel(579,697,82,36,INK,6)
		txt(620,722,"SPACE",18,WHITE,true,true)
		txt(759,724,"发高远球" if g.server==0 else "对手发球",24,INK,false,true)
		panel(525,754,390,32,NAVY,8)
		txt(720,776,"按住 J 发高球 / K 发短球  ·  松开发球" if g.server==0 else "长按空格自动回击",16,WHITE,false,true)
	elif live and g.slot>0:
		var shot:String=F.NAMES[g.selected] if incoming else ["","J","K","L","I","O"][g.slot]+"  预备"
		var hint:String="距触球 %.2f s"%g.seconds_to_contact() if incoming else "等待对手回球"
		charge_meter(shot,hint)
	elif incoming:
		panel(535,723,370,55)
		txt(558,758,"预选" if g.slot>0 else ("智能" if g.slot==0 else "建议"),18,CYAN)
		txt(620,760,F.NAMES[g.selected],24,LIME)
		var dir:="瞄准" if g.aiming() else "选招"
		txt(732,758,dir,18)
		txt(804,757,"%.2f s"%g.seconds_to_contact(),19,PALE,true)
		panel(535,711,370,5,INK,2)
		panel(535,711,370*clampf(g.ball.elapsed/minf(g.meet,3.0),0,1),5,LIME,2)
	elif not live:
		panel(537,250,366,129,INK,16)
		txt(720,303,("玩家得分" if g.winner==0 else "对手得分")+"  ·  "+g.result,29,LIME if g.winner==0 else RED,false,true)
		txt(720,351,"按空格准备下一球",20,WHITE,false,true)
	if g.pause: help_screen()
	if g.audio_hint>0 or (ready and g.serve_clock<0 and not g.pause):
		panel(30,299,242,65)
		txt(47,325,"击球声提前  %d ms"%g.audio_lead_ms,17,CYAN)
		txt(47,350,"F3 更早   F4 更晚   F5 自动",15,PALE)

func aim_overlay():
	var g=game
	var y:=298 if g.phase==0 and g.serve_clock<0 else 181
	var valid:bool=g.aim_path.size()>1
	var tint:=LIME if not valid or g.aim_result=="预计落点" else RED
	panel(30,y,242,132)
	txt(48,y+29,"落点控制",18,WHITE)
	txt(155,y+29,g.aim_result if valid else "预选中",16,tint)
	var turn:float=rad_to_deg(atan2(g.aim_velocity.x,-g.aim_velocity.z)) if valid else g.aim*100
	var depth:float=absf(g.aim_path[-1].z) if valid else g.depth_aim*100
	var direction:="左" if turn<-.05 else ("右" if turn>.05 else "中")
	txt(48,y+63,direction+(" %.1f°" if valid else " %.0f%%")%absf(turn),20,CYAN)
	txt(146,y+63,"距网 %.2f m"%depth if valid else "纵深 %+.0f%%"%depth,16,WHITE)
	draw_line(Vector2(49,y+81),Vector2(253,y+81),Color("476583"),3)
	draw_line(Vector2(151,y+76),Vector2(151,y+86),PALE,2)
	draw_circle(Vector2(151+g.aim*100,y+81),5,LIME)
	txt(48,y+114,"A 左   D 右   W 深   S 浅",16,WHITE)
	if g.phase==1:
		var available:bool=g.receiver==0 and not g.jump_sample().is_empty()
		var title:="来球偏低" if g.high_points.is_empty() else "站立击球"
		if g.receiver!=0: title="已预选起跳" if g.jump_queued else "预选起跳"
		elif g.jump_order: title="腾空击球" if g.players[0].position.y>0 else "已安排起跳"
		elif available: title="可起跳"
		elif g.jump_hint!="": title=g.jump_hint
		var active:bool=g.jump_order or g.jump_queued
		panel(30,y+140,242,115 if g.receiver==0 else 84)
		key(47,y+151,"SPACE",available or active,74)
		txt(132,y+172,title,16,LIME if available or active else PALE)
		if g.receiver==0:
			var pitch:=rad_to_deg(asin(g.aim_velocity.normalized().y)) if valid else 0.0
			txt(48,y+208,"击球 %.2f m   仰角 %+.1f°"%[g.intercept.y,pitch],16,CYAN)
			var kind:=F.choose(g.slot,g.intercept,g.expected_velocity)
			var near:=F.player_depth(g.intercept,kind,-1,g.power,g.jump_order)
			var far:=F.player_depth(g.intercept,kind,1,g.power,g.jump_order)
			txt(48,y+238,"目标范围  %.2f – %.2f m"%[near,far],16,PALE)
		else:
			txt(48,y+208,"根据来球高度判断",16,PALE)
	if not valid or g.pose_view!=0: return
	var cam:Camera3D=g.arena.cam
	var target:=cam.unproject_position(g.aim_path[-1])
	if g.guide:
		# When a high clear leaves the frame, show its line along the court.
		var leaves_view:=false
		for point in g.aim_path:
			if cam.unproject_position(point).y<0:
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
	var state:="力度锁定" if not game.charging else ("已蓄满" if ratio>=1.0 else "蓄力中")
	panel(493,693,454,92)
	txt(513,723,shot,22,WHITE)
	txt(608,722,state,18,color)
	txt(822,722,hint,16,PALE,false,true)
	panel(514,744,330,13,Color("2a4866"),5)
	if ratio>.001: panel(514,744,330*ratio,13,color,5)
	draw_line(Vector2(679,739),Vector2(679,762),WHITE,2)
	txt(895,760,"%d%%"%roundi(ratio*100),26,color,true,true)

func help_screen():
	draw_rect(Rect2(0,0,1440,810),Color(.01,.04,.1,.68))
	panel(304,68,832,675,INK,22)
	stripe(358,135,LIME)
	txt(406,137,"单打练习  /  操作指南",32)
	txt(922,133,"F1   继续练习",19,LIME)
	txt(356,185,"按住击球键蓄力，0.6 秒蓄满。松开锁定力度，触球前仍可用 WASD 瞄准。",19,PALE)
	panel(353,214,732,53,Color("183452"),6)
	for j in 4: txt([372,491,647,816][j],248,["选招","中后场","前场","击球特点"][j],19,CYAN)
	for i in 5:
		var y:=301+i*43
		key(373,y-21,["J","K","L","I","O"][i])
		txt(491,y,["高远球","吊球","平抽","杀球","吊球"][i],19)
		txt(647,y,FRONT[i],19)
		txt(816,y,["高弧线压后场","轻放网前","低弧度快速回球","高点下压，低点改抽挡","网前斜线变向"][i],18,PALE)
	draw_line(Vector2(353,501),Vector2(1085,501),Color("284662"),1)
	for j in 4:
		txt(356,543+j*42,["W A S D","方向键","M  /  TAB  /  T","R  /  F11"][j],18,CYAN)
		txt(528,543+j*42,["选招前跑位，选招后 A 左 D 右，W 打深 S 收短。","始终控制跑位。退格取消选招并解除手位锁定。","切换跑位、轨迹和练习速度。V 开关己方挥拍慢放。","重置比分和回合，切换全屏。Esc 或 F1 暂停和继续。"][j],18)
	txt(356,714,"选招后遇高球，按空格起跳。未选招时空格智能回击，发球时空格发高球。",17,LIME)

func profile(p:Vector3)->Vector2:
	return Vector2(1291-p.z*14.7,317-p.y*minf(11,75/maxf(1,game.apex)))

func side_view():
	panel(1172,231,238,134)
	draw_line(profile(Vector3(0,0,-6.7)),profile(Vector3(0,0,6.7)),PALE,1.5)
	draw_line(profile(Vector3(0,0,0)),profile(Vector3(0,1.524,0)),WHITE,3)
	var last:=profile(game.start)
	for p in game.prediction+[game.landing]:
		draw_line(last,profile(p),CYAN,2,true)
		last=profile(p)
	draw_circle(profile(game.ball.p),4.8,LIME)
	txt(1192,348,"仰角 %+.0f°"%game.pitch,16,WHITE)
	txt(1295,348,"顶点 %.1f m"%game.apex,16,WHITE)
