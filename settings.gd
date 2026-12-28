extends "res://hud.gd"

const MENU_BUTTON:=Rect2(878,22,136,44)
const COURT_BUTTON:=Rect2(1274,605,136,44)
const DONE:=Rect2(848,574,146,46)
const LABELS:=["羽毛球运动轨迹","人物运动轨迹","自动步伐"]
const NOTES:=["场上飞行尾迹、预测球路和落点","脚下重心圈、臂展圈和挥拍轨迹","开启自动启动与回中，关闭后用方向键启动和回位"]

var opened:=false
var selected:=0
var hovered:=false
var saved:=true
var file_path:="" if DisplayServer.get_name()=="headless" else "user://aero-settings.cfg"

func load_preferences():
	if file_path.is_empty(): return
	var cfg:=ConfigFile.new()
	for path in game.Tour.storage_paths(file_path):
		if not FileAccess.file_exists(path) or cfg.load(path)!=OK: continue
		game.guide=cfg.get_value("display","shuttle",true)==true
		game.player_guide=cfg.get_value("display","player",true)==true
		return

func in_menu()->bool:
	return game.menu!=null and game.menu.visible

func apply_options(shuttle:bool,player:bool,assist:bool):
	game.guide=shuttle
	game.player_guide=player
	if not game.tour and game.assist!=assist:
		game.assist=assist
		if game.phase==game.PLAY and game.receiver==0 and not game.inspecting_split() and not game.jump_order:
			if assist and game.foot_phase==game.FootPhase.WAIT: game.start_approach()
			elif not assist and game.reading_return: game.waiting_to_land=false
			game.preview_wait=0.
	if not in_menu() and not game.replay.active:
		game.arena.update_view(game,0.)
	game.hud.queue_redraw()
	if not file_path.is_empty():
		var cfg:=ConfigFile.new()
		cfg.set_value("display","shuttle",game.match_guides.shuttle)
		cfg.set_value("display","player",game.match_guides.player)
		saved=false
		for path in game.Tour.storage_paths(file_path):
			if cfg.save(path)==OK:
				saved=true
				break
	queue_redraw()

func toggle(i:int):
	match i:
		0: apply_options(not game.guide,game.player_guide,game.assist)
		1: apply_options(game.guide,not game.player_guide,game.assist)
		2:
			if not game.tour and not in_menu(): apply_options(game.guide,game.player_guide,not game.assist)

func set_open(value:bool):
	opened=value
	selected=0
	hovered=false
	game.steer_keys.clear()
	queue_redraw()

func button_rect()->Rect2:
	return MENU_BUTTON if in_menu() else COURT_BUTTON

func row_rect(i:int)->Rect2:
	return Rect2(446,278+i*94,548,82)

# Consume the entire modal interaction before dispatching menu or match input.
func handle(e:InputEvent)->bool:
	var click:bool=e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT
	var motion:=e is InputEventMouseMotion
	var press:bool=e is InputEventKey and e.pressed and not e.echo
	if press and e.keycode==KEY_Q:
		set_open(not opened)
		return true
	if not opened:
		if not click and not motion: return false
		var over:bool=not game.panels_hidden() and button_rect().has_point(e.position)
		if hovered!=over:
			hovered=over
			queue_redraw()
		if click and over: set_open(true)
		return over
	var options:=2 if game.tour or in_menu() else 3
	if click or motion:
		for i in options:
			if row_rect(i).has_point(e.position):
				selected=i
				if click: toggle(i)
				queue_redraw()
				return true
		if click and DONE.has_point(e.position): set_open(false)
	elif press:
		match e.keycode:
			KEY_ESCAPE,KEY_BACKSPACE: set_open(false)
			KEY_UP,KEY_W: selected=posmod(selected-1,options)
			KEY_DOWN,KEY_S,KEY_TAB: selected=(selected+1)%options
			KEY_ENTER,KEY_KP_ENTER,KEY_SPACE: toggle(selected)
			KEY_M: toggle(2)
		queue_redraw()
	elif e is InputEventKey and not e.pressed and game.charging and e.keycode==game.charge_key():
		# Releasing a held shot inside the dialog must not start a serve.
		game.charging=false
		if game.phase==game.READY: game.clear_choice()
	return true

func _draw():
	if not opened:
		if game.panels_hidden(): return
		var p:=button_rect().position
		panel(p.x,p.y,136,44,Color("245478") if hovered else Color("133250"),8)
		for i in 3:
			var y:=p.y+15+i*7
			draw_line(Vector2(p.x+15,y),Vector2(p.x+35,y),CYAN,2,true)
			draw_circle(Vector2(p.x+[21,29,23][i],y),3,CYAN)
		txt(p.x+45,p.y+29,"设置",18)
		small_key(p.x+89,p.y+12,input_label("Q","LT"),false,36)
		return
	draw_rect(Rect2(0,0,1440,810),Color("020a19b8"))
	panel(412,178,616,476,INK,18)
	stripe(449,241,LIME)
	txt(490,242,"游戏设置",30)
	if game.split_only: txt(641,240,"轨迹仅本次练习生效",16,CYAN)
	txt(974,238,input_label("Esc  返回","B  返回"),17,PALE,false,true)
	var states:=[game.guide,game.player_guide,game.assist]
	for i in 3:
		var y:=row_rect(i).position.y
		var on:bool=states[i]
		panel(446,y,548,82,Color("1b3c5d") if selected==i else Color("102640"),9)
		if i==2 and (game.tour or in_menu()):
			txt(472,y+34,"步伐模式",21)
			txt(472,y+61,"正式比赛仅限手动步伐" if game.tour else "练习默认自动，可在场内切换。正式比赛仅限手动。",16,PALE)
			if game.tour: txt(880,y+48,"手动锁定",18,CYAN)
			continue
		if selected==i: panel(446,y+16,4,50,CYAN,2)
		txt(472,y+34,LABELS[i],21)
		txt(472,y+61,NOTES[i],16,PALE)
		txt(862,y+48,("开启" if on else "关闭") if i==2 else ("显示" if on else "隐藏"),17,LIME if on else PALE)
		panel(912,y+26,57,30,LIME if on else Color("405773"),15)
		draw_circle(Vector2(954 if on else 927,y+41),11,INK if on else WHITE,true,-1,true)
	txt(448,604,input_label("上下选择    回车切换","左摇杆选择    A 切换") if saved else "无法保存，仅本次生效",17,PALE if saved else RED)
	panel(DONE.position.x,DONE.position.y,DONE.size.x,DONE.size.y,LIME,8)
	txt(DONE.get_center().x,604,"完成",19,INK,false,true)
