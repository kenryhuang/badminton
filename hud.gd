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

func small_key(x:float,y:float,s:String,active:=false,w:=24.):
	panel(x,y,w,21,LIME if active else Color("264365"),4)
	txt(x+w*.5,y+16,s,14,INK if active else WHITE,true,true)

func stripe(x:float,y:float,c:Color):
	for j in 3:
		var p=Vector2(x+j*7,y)
		draw_colored_polygon([p,p+Vector2(5,0),p+Vector2(12,-18),p+Vector2(7,-18)],c)

func view_button():
	var rect:Rect2=game.arena.VIEW_BUTTON
	var p:=rect.position
	panel(p.x,p.y,rect.size.x,rect.size.y,Color("133250"),8)
	small_key(p.x+12,p.y+12,"C",true)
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

func draw_speed(live:bool,ready:bool):
	var g=game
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

func _draw():
	if game==null or game.ball==null: return
	var g=game
	if g.show_rig:
		for athlete in g.players: draw_rig(athlete,g.arena.cam)
	if g.replay.active:
		draw_replay()
		if not g.panels_hidden(): view_button()
		return
	var ready:bool=g.phase==0
	var live:bool=g.phase==1
	var incoming:bool=live and g.receiver==0
	var debug:bool=not g.split_only or g.drill_debug
	draw_trails(live)
	if g.showing_drill():
		if g.drill_debug:
			draw_split()
			draw_speed(live,ready)
			stroke_readout(g.players[0])
			if incoming and not g.approach_options.is_empty(): draw_options(true)
		else:
			panel(1247,737,163,44)
			small_key(1260,749,"T")
			txt(1298,766,"显示调试",17,PALE)
		view_button()
		if g.pause: help_screen()
		return
	if debug and g.aiming():
		var valid:bool=g.aim_path.size()>1
		var tint:=LIME if not valid or g.aim_result=="预计落点" else RED
		if not g.panels_hidden(): aim_overlay(valid,tint)
		if valid and g.pose_view==0 and g.guide: draw_aim_path(tint)
	draw_score()
	if not g.panels_hidden():
		draw_match_panels(ready,live,incoming,debug)
	# High clears can cross the top strip. Keep the live marker in front.
	if debug and live and not g.arena.cam.is_position_behind(g.ball.p):
		var q:Vector2=g.arena.cam.unproject_position(g.ball.p)
		draw_arc(q,11,0,TAU,32,Color(.02,.09,.15,.68),3,true)
		draw_arc(q,10,0,TAU,32,LIME,1.8,true)
		draw_circle(q,3,Color.WHITE)
	if g.pause: help_screen()

# Keep the score in place between points, including breaks and replays.
func compact_heading()->bool:
	var g=game
	if not g.panels_hidden() or g.phase!=g.OVER: return false
	var label:="玩家得分" if g.winner==0 else "对手得分"
	var hint:="空格继续"
	if g.replay.active:
		label="得分回放"
		hint="空格返回"
	elif g.tour and g.tour.d.pause_kind=="match":
		label="赢得比赛" if g.winner==0 else "比赛失利"
		hint="空格看赛程"
	elif g.tour and g.tour.d.pause_kind!="":
		label="休息 %d 秒"%ceili(g.rest_clock)
	txt(82,57,label,17)
	txt(187,57,hint,15,CYAN)
	return true

# Keep both stamina readouts inside the existing score box. Compact mode
# retains the bars only, so toggling U never adds another panel.
func stamina_bar(i:int,y:int,width:int):
	var fraction:float=game.stamina_ratio(i)
	var color:=LIME if fraction>.50 else (Color("ffc45d") if fraction>.25 else RED)
	if not game.panels_hidden():
		var capacity:int=game.stamina_capacity(i)
		var value:="%d/%d"%[roundi(capacity*fraction),capacity]
		txt(65+width-29,y+7,value,14,color,true,true)
		width-=63
	panel(65,y,width,4,Color("284464"),2)
	if fraction>0.: panel(65,y,maxf(1.,width*fraction),4,color,2)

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
			txt(66,y,"玩家" if i==0 else "对手",21)
			txt(125,y,"YOU" if i==0 else "CPU",15,PALE,true)
			if g.server==i: draw_circle(Vector2(184,y-8),4.5,LIME)
			txt(228,y+3,str(g.scores[i]),34,WHITE,true,true)
			stamina_bar(i,y+10,186)

func draw_match_panels(ready:bool,live:bool,incoming:bool,debug:bool):
	var g=game
	if not g.tour:
		if debug and ready and g.serve_clock<0:
			# Display the live angles from the solved joints, not the target values.
			var a=g.players[0]
			var forearm:Vector3=a.grip_position-a.elbow_position
			var elbow:=rad_to_deg(forearm.angle_to(a.shoulder_position-a.elbow_position))
			var wrist:=rad_to_deg((-forearm).angle_to(a.sweet_spot-a.grip_position))
			panel(30,181,242,108)
			txt(48,209,"屈肘内收",18,WHITE)
			txt(190,209,"v"+str(ProjectSettings.get_setting("application/config/version")),18,LIME,true)
			txt(48,240,"肘角 %d°    握拍角 %d°"%[roundi(elbow),roundi(wrist)],17,CYAN)
			key(47,250,"Z",g.pose_view!=0,38)
			txt(97,271,["查看持拍近景","切到侧面","返回比赛视角"][g.pose_view],16,WHITE)
	if live and debug:
		draw_footwork(incoming)
		if g.review_swing:
			var rival=g.players[1]
			var w=rival.footwork
			var remaining:float=w.push_at()-rival.strike_age
			if w.balance_extra>.01 and remaining>0.:
				panel(1172,545,238,44)
				txt(1190,574,"对手后仰回稳" if w.balance_shift.z>.04 else "对手重心回稳",16,CYAN)
				txt(1340,574,"%d ms"%ceili(remaining*1000.),16,LIME,true)
		if incoming and (g.split_only or g.review_swing) and not g.approach_options.is_empty(): draw_options()
	if g.split_only and ready and g.serve_clock<0:
		panel(491,94,458,43)
		txt(720,122,"步伐练习    1–8 选落点    G 自由对打",18,LIME,false,true)
	if debug: draw_speed(live,ready)
	if live and debug and (g.split_only or g.review_swing) and g.players[0].stroke_time>=-.51 and g.players[0].stroke_time<.49:
		stroke_readout(g.players[0])
	corner_controls(incoming)
	view_button()
	if ready and g.serve_clock<0:
		if g.charging:
			charge_meter("高发球" if g.slot==1 else "短发球","松开发球")
		else:
			panel(514,26,412,60)
			key(530,42,"SPACE",true,70)
			txt(614,63,"发高远球" if g.server==0 else "对手发球",20)
			txt(710,62,"J 高球 / K 短球 · 松开发球" if g.server==0 else "长按空格自动回击",16,PALE)
	elif live and g.slot>0:
		var shot:String=F.NAMES[g.selected] if incoming else ["","J","K","L","I","O"][g.slot]+"  预备"
		charge_meter(shot,"距触球 %.2f s"%g.seconds_to_contact() if incoming else "等待对手回球")
	elif incoming:
		panel(514,26,412,60)
		txt(532,58,"智能" if g.slot==0 else "建议",17,CYAN)
		txt(586,59,F.NAMES[g.selected],21,LIME)
		txt(682,57,"瞄准" if g.aiming() else "选招",16,WHITE)
		txt(779,57,"距触球 %.2f s"%g.seconds_to_contact(),16,PALE)
		var progress:=clampf(g.ball.elapsed/minf(g.meet,3.0),0.,1.)
		panel(532,70,376,5,Color("304866"),2)
		if progress>0: panel(532,70,376*progress,5,LIME,2)
	elif g.phase==g.OVER and g.tour and g.tour.d.pause_kind!="":
		event_break()
	elif g.phase==g.OVER:
		var can_watch:bool=g.winner==0 and g.replay.frames.size()>1
		panel(520,250,400,177 if can_watch else 129,INK,16)
		txt(720,303,("玩家得分" if g.winner==0 else "对手得分")+"  ·  "+g.result,29,LIME if g.winner==0 else RED,false,true)
		if can_watch:
			key(605,327,"R",true,38)
			txt(660,349,"多视角慢放",21,WHITE)
		txt(720,399 if can_watch else 351,"按空格准备下一球",19,PALE,false,true)
	if debug and not g.pause and not g.aiming() and (g.audio_hint>0 or (not g.tour and ready and g.serve_clock<0 and not g.pause)):
		panel(30,299,242,65)
		txt(47,325,"击球声提前  %d ms"%g.audio_lead_ms,17,CYAN)
		txt(47,350,"+ 更早    − 更晚    0 自动",15,PALE)

# Keep both control panels inside the same side margins as the score
# and speed displays. Leave the baseline clear even before serving.
# Read actual ankle and pelvis transforms so a reversed rig or a sliding
# foot cannot be hidden behind an otherwise correct direction label.
func overhead_step(w)->String:
	if w.left_cross and w.distance<w.pivot_release: return "蹬地转髋"
	if w.distance<w.pad_end: return "左脚小垫"
	if w.distance<w.pivot_end: return "左脚支撑转髋"
	if not w.left_cross: return "右脚确认" if w.fixed_left or w.distance>w.length*.8 else "侧身后撤"
	if w.distance>w.length-.43*w.stride_scale: return "右脚确认"
	return "并步调整" if w.gather_finish and w.distance>w.cross_mark else "大步交叉"

const START_HINT={Vector3.LEFT:"← / A",Vector3.RIGHT:"→ / D",Vector3.FORWARD:"↑ / W",Vector3.BACK:"↓ / S"}

func draw_footwork(incoming:bool):
	var g=game
	var a=g.players[0]
	var w=a.footwork
	var y:=214 if g.tour else 181
	var stage:="自动回中" if g.assist else "手动回位"
	var label:="击球后回动"
	var detail:="方向键移动" if not g.assist else "回到准备位置"
	if incoming:
		var waiting:bool=g.foot_phase==g.FootPhase.WAIT
		var delta:Vector3=g.landing-(a.reach_center() if waiting else g.route_start)
		var side:="左" if delta.x<0 else "右"
		if w.is_lateral(delta.z,delta.x): side=""
		label=side+("侧" if w.is_lateral(delta.x,delta.z) else ("前场" if delta.z<0 else "后场"))
		if waiting:
			stage="等待落地" if g.waiting_to_land else "原地准备" if g.aiming() else "等待启动"
			detail="选招后方向键瞄准" if g.aiming() else "左右优先，近身按前后"
			if not g.assist and not g.aiming() and not g.waiting_to_land:
				var cue:Vector3=w.start_direction(delta)
				if cue.x!=0.:
					var corner:="左" if cue.x<0. else "右"
					label=corner+("侧" if w.is_lateral(delta.x,delta.z) else ("前场" if delta.z<0. else "后场"))
				else:
					label="近身" if cue.z==0. else ("近身前方" if cue.z<0. else "近身后方")
				if g.guide: detail="轻按  "+START_HINT[cue]+"  启动" if START_HINT.has(cue) else "原地接球"
		else:
			var pattern:String=["直接一步","并步","交叉步","并步接交叉"][w.pattern]
			if w.planted: pattern="原地接球"
			if w.turn_step: pattern="并步转身"
			if w.left_cross: pattern="交叉接并步" if w.gather_finish else "大步交叉"
			detail=pattern+"   %.2f m"%w.length
			if g.route_name!="": label+=" · "+g.route_name
			stage="开合 · "+("右脚蹬地" if w.push>0 else "左脚蹬地")
			if g.foot_phase==g.FootPhase.TRAVEL: stage="右脚跨步" if w.closing else "移动"
			if w.left_pivot and g.foot_phase==g.FootPhase.TRAVEL: stage=overhead_step(w)
			if g.foot_phase==g.FootPhase.PLANTED: stage="右脚承重" if w.net or w.rear_forehand else "到位"
			if a.knee_bend>.05: stage="屈膝蓄力"
			if a.position.y>.005: stage="腾空击球"
		if g.step_chosen: stage="单次跨步"
	elif w.brake_extra>.005 and a.strike_age<.065+w.brake_extra and a.position.y<.01:
		stage="屈膝制动"
		detail="重心缓冲   %.0f ms"%((.065+w.brake_extra-a.strike_age)*1000.)
	elif w.exchange and a.strike_age<w.push_at()+.115:
		if a.strike_age<w.support_at:
			stage="空中换脚" if a.landing_span>0. else ("右脚蹬转" if a.strike_age<.046 else "转髋换脚")
		else: stage="左脚蹬地"
	elif w.china_jump and w.active: stage="右脚落地" if a.position.y<.01 else "随挥下落"
	elif w.lunge>.9 and a.strike_age<.22+w.brake_extra: stage="右脚蹬回"
	panel(30,y,242,102)
	txt(48,y+27,label,17,CYAN)
	txt(48,y+57,stage,21,LIME)
	txt(48,y+85,detail,16,WHITE)

func draw_options(drill:=false):
	var rows:Array=game.approach_options
	var cam:Camera3D=game.arena.cam
	var y:=393 if drill else 96
	var x:=30 if drill else 491
	var columns:=[10,92,143,200] if drill else [17,141,219,313]
	var size:=14 if drill else 16
	panel(x,y,298 if drill else 458,38+rows.size()*29)
	for j in 4:
		txt(x+columns[j],y+24,["启动时选位","到位","准备余量","判断"][j],size,PALE)
	for i in rows.size():
		var row:Dictionary=rows[i]
		var chosen:bool=row.get("chosen",false)
		var c:=LIME if chosen else (CYAN if row.ok else PALE)
		var line:=y+51+i*29
		txt(x+columns[0],line,"%d  %s"%[i+1,row.label],size,c)
		txt(x+columns[1],line,"%.2f s"%row.run,size,c,true)
		txt(x+columns[2],line,"%+.2f s"%(row.eta-row.need),size,c,true)
		txt(x+columns[3],line,"采用" if chosen else row.reason,size,c)
		if cam.is_position_behind(row.mark): continue
		var q:=cam.unproject_position(row.mark)
		draw_circle(q,12,INK)
		draw_arc(q,12,0,TAU,32,c,2,true)
		txt(q.x,q.y+5,str(i+1),14,c,true,true)

func draw_split():
	var g=game
	var a=g.players[0]
	var waiting:bool=g.foot_phase==g.FootPhase.WAIT
	var held:bool=g.foot_phase==g.FootPhase.PLANTED
	var delta:Vector3=(g.start if g.overhead_drill() and g.rally>0 else g.landing)-a.reach_center()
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
		var foot:Vector3=a.rig.get_bone_global_pose(a.bones[key_name]).origin
		shoes.append(foot)
		var pos:=center+Vector2(foot.x,foot.z)*154.
		draw_circle(pos,18,CYAN if i==0 else WHITE,true,-1,true)
		txt(pos.x,pos.y+6,"左" if i==0 else "右",16,INK,false,true)
	var hip:Vector3=a.rig.get_bone_global_pose(a.bones["Hip"]).origin
	var hips:=PackedVector2Array()
	for bone in ["ThighL","ThighR"]:
		var joint:Vector3=a.rig.get_bone_global_pose(a.bones[bone]).origin
		hips.append(center+Vector2(joint.x,joint.z)*154.)
	draw_line(hips[0],hips[1],LIME,4.,true)
	draw_circle(center+Vector2(hip.x,hip.z)*154.,6,LIME,true,-1,true)
	var w=a.footwork
	var fixed:bool=w.split_only and not w.planted
	var moving:bool=g.foot_phase==g.FootPhase.TRAVEL
	var action:="等待启动"
	var prompt:="按方向键或 WASD 启动"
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
				prompt="右脚承重    空格击球回动" if w.net else "右脚站定    J 高远球  ·  空格起跳杀球"
			elif w.rear_forehand:
				prompt="退至球后    J 高远球  ·  空格起跳杀球"
			elif w.heel_roll>.5:
				action="右脚跟着地"
			if g.drill_choice!=0: prompt="右脚站稳后起跳" if w.rear_forehand and g.drill_choice==KEY_SPACE else "右脚站稳后击球"
	if g.overhead_drill() and not fixed:
		var china:bool=g.drill_number==g.CHINA_DRILL
		var title:="8  中国跳" if china else "7  马来步"
		if waiting:
			prompt=title+("    按右或下键，向右后方腾空击球" if china else "    按左或下键，侧身头顶击球")
		elif g.drill_done():
			action="右脚落地" if china else "头顶正手"
			prompt=title+"    空格重试  ·  数字键换球"
		else:
			if g.rally>0:
				action="击球" if a.strike_age<.07 else ("落地缓冲" if china else "随挥")
			elif w.age>w.split_time:
				if china: action="向右后腾空" if a.position.y>.002 else "蹬地起跳"
				else: action="左脚垫步" if w.distance<.20 else ("蹬转侧身" if w.distance<w.length-.04 else "头顶引拍")
			prompt=title+"    "+action
	txt(172,330,action+"    %.2f 米"%w.distance,19,WHITE,false,true)
	var range_label:="距击球点" if g.overhead_drill() and g.rally>0 else "距落点"
	txt(172,361,range_label+" %.2f 米   半径 %.2f 米"%[a.Footwork.flat(delta).length(),a.reach_radius],15,PALE,false,true)
	panel(412,26,616,60)
	txt(720,64,prompt,23,LIME,false,true)
	panel(30,638,285,143)
	for i in 8:
		var name:String=["左前","右前","左后","右后","左侧","右侧","马来步","中国跳"][i]
		txt(48+(i/2)*63,668+(i%2)*30,"%d %s"%[i+1,name],15,LIME if g.drill_number==i+1 else WHITE)
	txt(48,732,"Shift + 方向键   仅看启动",16,PALE)
	txt(48,761,"G   返回自由对打",16,PALE)
	panel(1141,665,269,116)
	txt(1161,696,"T   隐藏全部调试",18,LIME)
	txt(1161,728,"B   骨骼      Tab   轨迹",17,WHITE)
	txt(1161,760,"Z   近景",17,WHITE)
	txt(1270,760,"V   0.25×" if g.review_swing else "V   慢放",17,LIME if g.review_swing else WHITE)

func corner_controls(incoming:bool):
	var g=game
	var front:bool=incoming and absf(g.intercept.z)<2.18
	var names=["高远 / 挑球","吊球 / 搓球","平抽 / 抽挡","杀球 / 扑球","勾球"]
	var label:="击球"
	var hand_label:="按住蓄力"
	var locked:bool=incoming and g.locked_hand!=0
	if incoming:
		label="前场" if front else "中后场"
		hand_label="头顶正手" if g.round_head else ("正手" if g.planned_hand==1 else "反手")
		if locked: hand_label+="锁定" if g.round_head else "已锁定"
		names=(FRONT if front else MID).duplicate()
		for i in names.size(): names[i]=F.NAMES[F.choose(i+1,g.intercept,g.expected_velocity)]
	panel(30,661,242,120)
	txt(42,683,label,15,CYAN)
	txt(96,683,hand_label,14,LIME if locked else PALE)
	txt(200,683,"空格 起跳" if incoming and g.aiming() else "空格 智能",14,LIME if g.slot<=0 or g.jump_order else PALE)
	for j in names.size():
		var x:=42+113*(j%2)
		var y:=693+26*floori(j/2.0)
		var active:bool=(incoming or g.charging) and g.slot==j+1
		small_key(x,y,["J","K","L","I","O"][j],active)
		txt(x+30,y+16,names[j],14,LIME if active else WHITE)
	if not incoming or front:
		txt(155,761,"WASD 瞄准" if g.aiming() else "选招后瞄准" if g.phase==g.READY else "WASD 跑位",14,PALE)
	else:
		txt(42,761,"A / D 左右    W / S 深浅" if g.aiming() else "选招后用 WASD 调角度",14,PALE)
	panel(1172,661,238,120)
	small_key(1186,672,"V",g.review_swing)
	txt(1219,688,"0.25× 慢放" if g.review_swing else "全程慢放",15,LIME if g.review_swing else WHITE)
	if not g.split_only:
		small_key(1313,672,"U",false,32)
		txt(1354,688,"面板",15)
	draw_line(Vector2(1186,701),Vector2(1396,701),Color("29435f"),1)
	small_key(1186,711,"M")
	txt(1219,727,"辅助跑位" if g.assist else "手动跑位",15,LIME if g.assist else WHITE)
	small_key(1313,711,"P",false,32)
	txt(1354,727,"帮助",15)
	small_key(1186,744,"TAB",false,40)
	txt(1235,760,"轨迹",15,CYAN if g.guide or g.player_guide else PALE)
	small_key(1313,744,"T",false,32)
	txt(1354,760,"调试" if g.split_only else ("常速" if g.speed==1 else "慢速"),15,LIME if g.split_only and g.drill_debug else WHITE)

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
	var sk:Skeleton3D=a.rig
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
	var stage:="架拍"
	if a.step_blend>0. and t<-.19:
		stage="右脚跨步" if a.step_time<a.step_duration else "落脚架拍"
	if a.step_blend==0. and a.pivot>.01 and t<-.19: stage="转身跨步" if a.pivot<.98 else "背网架拍"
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
	panel(1172,421,238,114)
	var side_label:="头顶正手" if a.around_head else ("正手" if a.stroke_hand==1 else "反手")
	txt(1192,451,side_label+"  ·  "+stage,19,LIME)
	txt(1192,484,"大臂与小臂",17,PALE)
	txt(1192,516,"小臂与拍杆",17,PALE)
	txt(1330,484,"%.0f°"%rad_to_deg((s-e).angle_to(w-e)),19,WHITE)
	txt(1330,516,"%.0f°"%rad_to_deg((e-w).angle_to(r-w)),19,WHITE)

func aim_overlay(valid:bool,tint:Color):
	var g=game
	var y:=298 if g.phase==0 else (326 if g.tour else 293)
	panel(30,y,242,151)
	txt(48,y+28,F.NAMES[g.aim_kind] if valid else "出拍方向",19,WHITE)
	txt(155,y+28,g.aim_result if valid else "预选中",16,tint)
	if valid:
		var turn:=rad_to_deg(atan2(g.aim_velocity.x,-g.aim_velocity.z))
		var angle:=rad_to_deg(asin(g.aim_velocity.normalized().y))
		var side:="左" if turn<-.05 else ("右" if turn>.05 else "中")
		txt(48,y+60,side+" %.1f°"%absf(turn),18,CYAN)
		txt(147,y+60,"仰角 %+.1f°"%angle,16,CYAN)
		txt(48,y+91,"初速 %.0f km/h"%(g.aim_velocity.length()*3.6),16,WHITE)
		var depth:float=-g.aim_path[-1].z
		txt(166,y+91,"距网 %.2f m"%depth if depth>.01 else "未过网",15,tint)
	else:
		txt(48,y+60,"横向 %+.0f%%    纵向 %+.0f%%"%[g.aim*100,g.depth_aim*100],16,CYAN)
		txt(48,y+91,"等待对手回球",16,PALE)
	draw_line(Vector2(49,y+107),Vector2(253,y+107),Color("476583"),3)
	draw_line(Vector2(151,y+102),Vector2(151,y+112),PALE,2)
	draw_circle(Vector2(151+g.aim*100,y+107),5,LIME)
	txt(48,y+137,"A 左   D 右   W 深   S 浅",16,WHITE)
	if g.phase==1:
		var window:Dictionary=g.jump_window()
		var available:bool=g.receiver==0 and not window.sample.is_empty()
		var title:="来球偏低" if g.high_points.is_empty() else "站立击球"
		if g.receiver!=0: title="已预选起跳" if g.jump_queued else "预选起跳"
		elif g.jump_order: title="腾空击球" if g.players[0].position.y>0 else "已安排起跳"
		elif available: title="可起跳 %.2f s"%(window.remaining/g.playback_rate())
		elif g.step_used: title="本拍已跨步"
		elif window.reason!="": title=window.reason
		var active:bool=g.jump_order or g.jump_queued
		panel(30,y+159,242,118)
		key(47,y+170,"SPACE",available or active,74)
		txt(132,y+191,title,16,LIME if available or active else PALE)
		txt(48,y+226,"击球高度  %.2f m"%g.intercept.y if g.receiver==0 else "根据来球高度判断",16,PALE)
		small_key(47,y+239,"F",g.step_used or g.step_queued)
		var step_text:String=g.step_hint
		if step_text=="": step_text="已预选跨步" if g.step_queued else "向来球跨一步"
		txt(83,y+255,step_text,15,LIME if g.step_chosen or g.step_queued else WHITE)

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
	var state:="力度锁定" if not game.charging else ("已蓄满" if ratio>=1.0 else "蓄力中")
	panel(514,26,412,66)
	txt(532,59,shot,20)
	txt(618,58,state,16,color)
	txt(758,58,hint,16,PALE,false,true)
	txt(874,60,"%d%%"%roundi(ratio*100),23,color,true,true)
	panel(532,72,376,8,Color("2a4866"),4)
	if ratio>.001: panel(532,72,376*ratio,8,color,4)
	draw_line(Vector2(720,69),Vector2(720,83),WHITE,2)

func help_screen():
	draw_rect(Rect2(0,0,1440,810),Color(.01,.04,.1,.68))
	panel(304,68,832,675,INK,22)
	stripe(358,135,LIME)
	txt(406,137,"单打  /  操作指南",32)
	txt(840,133,"P / Esc   继续     H   返回主菜单",19,LIME)
	txt(356,185,"球种确定基本方向，WASD 调角度，蓄力定初速。0.6 秒蓄满，松开锁定力度。",19,PALE)
	panel(353,214,732,53,Color("183452"),6)
	for j in 4: txt([372,491,647,816][j],248,["选招","中后场","前场","击球特点"][j],19,CYAN)
	for i in 5:
		var y:=301+i*43
		key(373,y-21,["J","K","L","I","O"][i])
		txt(491,y,["高远球","吊球","平抽","杀球","吊球"][i],19)
		txt(647,y,FRONT[i],19)
		txt(816,y,["高弧线压后场","轻放网前","低弧度快速回球","高点下压，低点改抽挡","网前斜线变向"][i],18,PALE)
	draw_line(Vector2(353,501),Vector2(1085,501),Color("284662"),1)
	for j in 5:
		txt(356,534+j*32,["W A S D","方向键","M  /  TAB  /  T","R  /  Shift + R","C  /  Home"][j],18,CYAN)
		txt(528,534+j*32,["M 开自动启动和回中，关闭后朝落点轻按启动。","选招后只瞄准，按 F 向来球跨一步，退格取消。","跑位、轨迹、速度（G 模式下 T 开关调试）。V 慢放。","得分回放 / 练习清零。Alt + Enter 全屏，Q 设置。","换机位 / 复位。Z 近景，右键拖动旋转，滚轮缩放。"][j],18)
	txt(356,695,"U 只看比分    B 骨骼    空格发高球或智能回击，选招后按空格起跳。",17,LIME)
	txt(356,723,"比分下方显示当前体力 / 上限。冲刺和跳杀更耗体力，疲劳会降低跑速和球速。",16,PALE)

func profile(p:Vector3)->Vector2:
	return Vector2(1291-p.z*14.7,317-p.y*minf(11,75/maxf(1,game.apex)))

func side_view():
	panel(1172,231,238,134)
	draw_line(profile(Vector3(0,0,-Court.HALF_LENGTH)),profile(Vector3(0,0,Court.HALF_LENGTH)),PALE,1.5)
	draw_line(profile(Vector3(0,0,0)),profile(Vector3(0,Court.CENTER,0)),WHITE,3)
	var last:=profile(game.start)
	for p in game.prediction+[game.landing]:
		draw_line(last,profile(p),CYAN,2,true)
		last=profile(p)
	draw_circle(profile(game.ball.p),4.8,LIME)
	txt(1192,348,"仰角 %+.0f°"%game.pitch,16,WHITE)
	txt(1295,348,"顶点 %.1f m"%game.apex,16,WHITE)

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
	panel(36,30,289,64,NAVY,10)
	stripe(56,71,LIME)
	txt(101,71,"得分回放",25,WHITE)
	txt(228,71,"%.2f×"%r.RATE,25,LIME,true)
	panel(562,30,316,64,NAVY,10)
	txt(591,70,"玩家",21,CYAN)
	txt(720,72,"%d    :    %d"%game.scores,29,WHITE,true,true)
	txt(804,70,"对手",21,RED)
	panel(1111,30,293,64,NAVY,10)
	txt(1133,69,"实时球速" if r.time<r.duration else "末速",18,PALE)
	txt(1280,72,"%03d"%roundi(r.velocity.length()*3.6),32,WHITE,true,true)
	txt(1330,69,"km/h",18,CYAN,true)
	panel(36,700,1368,83,NAVY,12)
	var done:bool=r.time>=r.duration
	if done:
		txt(60,737,"玩家得分  ·  "+game.result,21,LIME)
	elif r.shot!="":
		txt(60,737,"玩家" if r.player else "对手",20,CYAN if r.player else RED)
		txt(120,737,r.shot,21)
		txt(280,737,"初速  %.0f km/h"%r.initial_speed,18,PALE)
	else:
		txt(60,737,"击球准备",20,PALE)
	txt(720,737,"%.2f  /  %.2f s"%[minf(r.time,r.duration),r.duration],20,WHITE,true,true)
	key(1058,714,"R")
	txt(1100,736,"重播",18)
	key(1171,714,"SPACE",false,76)
	txt(1262,736,"返回比分",18)
	var a:=Vector2(60,762)
	var b:=Vector2(1380,762)
	draw_line(a,b,Color("385574"),4)
	var here:=a.lerp(b,minf(1.,r.time/r.duration))
	draw_line(a,here,LIME,4)
	for index in r.markers:
		var f=r.frames[index]
		draw_circle(a.lerp(b,(f.time-r.frames[0].time)/r.duration),5,CYAN if f.player else RED)
	draw_circle(here,6,WHITE)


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
	if g.phase==g.READY and not g.panels_hidden():
		panel(30,211,258,46)
		txt(47,242,("我方" if g.server==0 else "对手")+("右区发球" if g.scores[g.server]%2==0 else "左区发球"),18,CYAN)
		txt(203,242,"场地 "+("A" if d.end==0 else "B"),16,WHITE)
		var leader:int=0 if g.scores[0]>g.scores[1] else 1
		if g.scores.max()>=20:
			var desc:String="平分 · 领先两分胜" if g.scores[0]==g.scores[1] else (g.profiles[leader].name+" · "+("赛点" if d.games[leader] else "局点"))
			if g.scores.min()==29: desc="29 平 · 一分决胜"
			panel(30,266,258,44)
			txt(48,295,desc,18,LIME)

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
	txt(720,437,hint,21,WHITE,false,true)
	if g.winner==0 and g.replay.frames.size()>1: txt(720,495,"R   回放得分",18,PALE,false,true)
	else: txt(720,495,g.result,18,PALE,false,true)
