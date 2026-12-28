extends "res://hud.gd"
const Tour=preload("res://tour.gd")
enum {HOME,PLAYER,VENUE,DRAW,REPLACE,TUTORIAL,PRACTICE}
enum Drill {GUIDE,MULTI,FOOTWORK,DUEL}
const DRILLS:=["操作教学","多球练习","步伐练习","对战练习"]
const DRILL_NOTES:=["跟随提示学习移动、击球和回中","连续接球，练习不同球路","选择来球落点，分解练习步伐","与电脑对手自由对打"]
var practice_focus:=Drill.GUIDE
const Guide=preload("res://tutorial.gd")
var guide:=Guide.new()
const Book=preload("res://player_profiles.gd")
var book:=Book.new()
var draft:Dictionary={}
var stat_index:=0
var profile_saved:=true
const PAPER=Color("eaf4ff")
const DIM=Color("8baacc")
const BASE=Color("091930")
const RULE=Color("2a4361")
func _process(dt):
	if not visible or game.settings.opened: return
	if page==TUTORIAL:
		guide.update_view(game,dt)
		queue_redraw()
		return
	if page not in [HOME,PRACTICE,PLAYER,VENUE]: return
	for athlete in game.players:
		if athlete.visible: athlete.pose(dt)

func _physics_process(dt):
	if visible and page==TUTORIAL: guide.advance(game,dt)

var page:=HOME
var mode:=0
var hero_id:=0
var venue:=0
var focus:=0
var panel_id:=0
var event
var saved
var areas:=[]
var fade:=GradientTexture2D.new()

func _ready():
	super()
	book.load_players()
	var blend:=Gradient.new()
	blend.offsets=PackedFloat32Array([0.,.31,.60,1.])
	blend.colors=PackedColorArray([Color("040e21"),Color("06152af9"),Color("08183068"),Color("04163105")])
	fade.gradient=blend
	fade.width=1024
	fade.height=2

func open_home(practice_index:=-1):
	if saved==null:
		var old=Tour.new()
		if old.load_progress(): saved=old
	game.pause=false
	game.split_only=false
	game.tour=null
	game.profiles=[]
	game.server=0
	game.scores=[0,0]
	game.best=0
	game.reset()
	game.hud.hide()
	show()
	if practice_index>=0: transition(PRACTICE,practice_index)
	else: transition(HOME,3 if saved and not saved.d.done else 0)

func transition(next:int,index:=0):
	draft={}
	page=next
	if page==PRACTICE: mode=Tour.PRACTICE
	focus=index
	areas.clear()
	preview()
	queue_redraw()

func preview():
	var a=game.arena
	var cam:Camera3D=a.cam
	var p=game.players[0]
	var q=game.players[1]
	var overview:=page in [HOME,PRACTICE]
	p.visible=overview or page in [PLAYER,VENUE]
	q.visible=overview or page==VENUE
	a.bird.hide()
	a.ring.hide()
	a.footprint.hide()
	a.spot.hide()
	a.reach_ring.hide()
	for item in a.traces+a.path: item.hide()
	for athlete in game.players:
		athlete.reset_motion()
		athlete.serving=false
		athlete.pose(0.)
	var h:=book.player(focus if page==PLAYER else hero_id)
	if overview: h=book.player(book.practice_id) if book.practice_id>=0 else Tour.hero(0)
	if page==DRAW or page==REPLACE: h=Tour.hero(hero_id)
	show_body(h)
	q.shape.configure(1.80,72.,1.84,.95)
	q.shape.follow()
	p.uniform(h.kit,h.trim)
	q.uniform("ff483d","ffcc56")
	a.set_venue(focus if page==VENUE else (0 if overview else venue))
	cam.set_perspective(39.,.05,4000.)
	a.end_stand.visible=false
	for label in a.side_labels: label.visible=true
	p.position=Vector3(.64,0,3.75)
	q.position=Vector3(-.55,0,-3.6)
	if page==PLAYER:
		p.position=Vector3(0,0,4.25)
		cam.position=Vector3(-1.84,1.54,.09)
		cam.look_at(Vector3(.02,1.,4.25))
	elif page==VENUE:
		cam.position=Vector3(6.9,7.6,10.2)
		cam.look_at(Vector3(-2.88,.05,1.3))
	else:
		cam.position=Vector3(-4.5,4.15,10.2)
		cam.look_at(Vector3(-2.42,1.21,.5))

func show_draw(t):
	event=t
	saved=t
	mode=t.d.mode
	venue=t.d.venue
	hero_id=t.d.id
	game.tour=null
	game.hud.hide()
	show()
	panel_id=0
	transition(DRAW)

func start_game():
	hide()
	game.hud.show()
	for athlete in game.players: athlete.show()
	var a=game.arena
	a.bird.show()
	a.footprint.show()
	a.focus_y=1.18
	if mode==Tour.PRACTICE:
		game.tour=null
		game.panels_visible=true
		game.assist=true
		game.split_only=false
		game.practice_profiles(book.player(book.practice_id) if book.practice_id>=0 else {})
		game.arena.set_venue(0)
		game.reset()
	else: game.play_event(event)

func create_event():
	var t:=Tour.new()
	t.new_event(mode,hero_id,venue)
	t.d.roster[0]=book.player(hero_id)
	game.save_ok=t.save_progress()
	show_draw(t)

func accept():
	match page:
		HOME:
			if focus==3:
				show_draw(saved)
				return
			mode=focus
			if mode==Tour.PRACTICE: transition(PRACTICE)
			else: transition(PLAYER,hero_id)
		PRACTICE:
			if focus==Drill.GUIDE:
				transition(TUTORIAL)
				guide.open(game)
				game.settings.hide()
				return
			start_game()
			match focus:
				Drill.MULTI:
					game.start_multi()
					game.multi.from_menu=true
				Drill.FOOTWORK: game.split_feed(0,game.DrillFeed.LIVE)
		PLAYER:
			hero_id=focus
			if mode==Tour.PRACTICE:
				book.practice_id=focus
				profile_saved=book.save_players()
				transition(PRACTICE,practice_focus)
			else: transition(VENUE,venue)
		VENUE:
			venue=focus
			if saved and not saved.d.done: transition(REPLACE)
			else: create_event()
		REPLACE: create_event()
		DRAW:
			if event.d.done: open_home()
			else: start_game()

func back():
	match page:
		PRACTICE: transition(HOME,Tour.PRACTICE)
		PLAYER:
			if mode==Tour.PRACTICE: transition(PRACTICE,practice_focus)
			else: transition(HOME,mode)
		VENUE: transition(PLAYER,hero_id)
		REPLACE: transition(VENUE,venue)
		DRAW: open_home()

func select_option(i:int):
	if focus==i: return
	focus=i
	if page in [PLAYER,VENUE]: preview()
	queue_redraw()

func choose_practice():
	practice_focus=focus
	transition(PLAYER,maxi(0,book.practice_id))

func show_body(p:Dictionary):
	var shape=game.players[0].shape
	shape.configure(p.height*.01,p.weight,p.wingspan*.01,p.leg_length*.01)
	shape.follow()

func begin_edit():
	draft=book.player(focus)
	stat_index=0
	queue_redraw()

func end_edit(save:bool):
	if save:
		if draft==Tour.hero(focus): book.custom.erase(focus)
		else: book.custom[focus]=draft.duplicate()
		if mode==Tour.PRACTICE: book.practice_id=focus
		profile_saved=book.save_players()
	draft={}
	show_body(book.player(focus))
	queue_redraw()

func change_stat(direction:int,fast:=false):
	var key:String=Tour.ATTRIBUTES[stat_index]
	var step:=.01 if key=="speed" else 1.
	Book.set_stat(draft,stat_index,draft[key]+direction*step*(5 if fast else 1))
	show_body(draft)
	queue_redraw()

func edit_input(e):
	if e is InputEventKey and e.pressed:
		if e.echo and e.keycode not in [KEY_LEFT,KEY_RIGHT,KEY_A,KEY_D]: return
		match e.keycode:
			KEY_ESCAPE,KEY_BACKSPACE: end_edit(false)
			KEY_ENTER,KEY_KP_ENTER,KEY_SPACE: end_edit(true)
			KEY_R:
				draft=Tour.hero(focus)
				show_body(draft)
			KEY_UP,KEY_W: stat_index=posmod(stat_index-1,Tour.ATTRIBUTES.size())
			KEY_DOWN,KEY_S,KEY_TAB: stat_index=(stat_index+1)%Tour.ATTRIBUTES.size()
			KEY_LEFT,KEY_A: change_stat(-1,e.shift_pressed)
			KEY_RIGHT,KEY_D: change_stat(1,e.shift_pressed)
		queue_redraw()
	elif e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT:
		for area in areas:
			if not area[0].has_point(e.position): continue
			match area[1]:
				-2: end_edit(false)
				-6:
					draft=Tour.hero(focus)
					show_body(draft)
				-1: end_edit(true)
				_:
					if area[1]<10: return
					stat_index=area[1]-10
					if e.position.x>=1036 and e.position.x<1086: change_stat(-1,e.shift_pressed)
					elif e.position.x>1294: change_stat(1,e.shift_pressed)
			queue_redraw()
			return

func handle(e):
	if page==TUTORIAL:
		guide.handle(self,e)
		return
	if not draft.is_empty():
		edit_input(e)
		return
	if e is InputEventMouseMotion or e is InputEventMouseButton:
		for area in areas:
			if not area[0].has_point(e.position): continue
			var id:int=area[1]
			if id>=0: select_option(id)
			if e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT:
				if id==-2: back()
				elif id==-3: cycle_draw()
				elif id==-5: choose_practice()
				elif id==-6: begin_edit()
				else: accept()
			return
		return
	if not e is InputEventKey or e.echo or not e.pressed: return
	match e.keycode:
		KEY_G:
			if page==HOME and game.controller.in_use:
				mode=Tour.PRACTICE
				start_game()
				game.start_multi()
				game.multi.from_menu=true
		KEY_E:
			if page==PLAYER: begin_edit()
		KEY_ESCAPE,KEY_BACKSPACE: back()
		KEY_ENTER,KEY_KP_ENTER,KEY_SPACE: accept()
		KEY_TAB,KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT,KEY_W,KEY_S,KEY_A,KEY_D:
			if page==DRAW: cycle_draw()
			elif page==PRACTICE and e.keycode==KEY_TAB: choose_practice()
			elif page!=REPLACE:
				var n:int=DRILLS.size()
				match page:
					HOME: n=Tour.MODES.size()+(1 if saved else 0)
					PLAYER: n=Tour.HEROES.size()
					VENUE: n=Tour.VENUES.size()
				var delta:=-1 if e.keycode in [KEY_UP,KEY_LEFT,KEY_A,KEY_W] else 1
				select_option(posmod(focus+delta,n))

func cycle_draw():
	panel_id=(panel_id+1)%(3 if event.groups() else (4 if mode==Tour.CHAMP else 2))
	queue_redraw()

func line(x:float,y:float,x2:float,y2:float,c:=RULE,w:=1.):
	draw_line(Vector2(x,y),Vector2(x2,y2),c,w,true)

func action(x:int,y:int,w:int,s:String,id:int,active:=false):
	areas.append([Rect2(x,y,w,54),id])
	panel(x,y,w,54,LIME if active else Color("1b3552"),7)
	txt(x+w*.5,y+35,s,19,INK if active else WHITE,false,true)

func _draw():
	areas.clear()
	if page==TUTORIAL:
		guide.paint(self)
		return
	if page in [DRAW,REPLACE]: draw_rect(Rect2(0,0,1440,810),Color("051123ea"))
	elif page==PLAYER: draw_texture_rect(fade,Rect2(0,0,890,810),false)
	else: draw_texture_rect(fade,Rect2(0,0,1440,810),false)
	draw_rect(Rect2(0,0,1440,88),Color("061327ce"))
	stripe(66,56,LIME)
	txt(107,60,"AERO",36,WHITE,true)
	line(220,29,220,60,Color("47617d"))
	txt(246,54,"羽球巡回赛",21)
	txt(1338,53,"v"+str(ProjectSettings.get_setting("application/config/version")),18,LIME,true)
	if page in [HOME,PRACTICE]:
		txt(1076,54,"S I N G L E S    /    2 0 2 6",16,WHITE,true)
	elif mode==Tour.PRACTICE:
		txt(1080,54,"练习    /    球员设置",18,PAPER)
	else:
		txt(1042,54,Tour.MODES[mode]+"    /    单打    /    三局两胜",18,PAPER)
	match page:
		HOME: home()
		PRACTICE: practice()
		PLAYER: selection()
		VENUE: selection()
		REPLACE:
			txt(720,335,"已有未结束的赛事",40,WHITE,false,true)
			txt(720,397,"开始新赛事会替换「%s · %s」的进度。"%[Tour.MODES[saved.d.mode],saved.stage()],22,PALE,false,true)
			action(482,450,220,input_label("返回选场   Esc","返回选场   B"),-2)
			action(729,450,230,input_label("替换并抽签   Enter","替换并抽签   A"),-1,true)
		DRAW: draw_event()
	if page not in [DRAW,REPLACE]:
		draw_rect(Rect2(0,710,1440,100),Color("061327ee"))
		if not draft.is_empty():
			action(68,733,168,input_label("取消   Esc","取消   B"),-2)
			txt(265,767,"↑ ↓ 选属性    ← → 调整    "+input_label("Shift","LB")+" 加速",18,PALE)
			action(794,733,252,"恢复预设   R",-6)
			action(1086,733,286,input_label("保存   Enter","保存   A"),-1,true)
			return
		if page==PLAYER: action(774,733,264,input_label("调整属性    E","调整属性    Y"),-6)
		if page!=HOME: action(68,733,168,input_label("返回   Esc","返回   B"),-2)
		var hint:=input_label("方向键选择    /    回车确认    /    支持鼠标点击","左摇杆选择    /    A 确认    /    B 返回")
		if page==HOME and game.controller.in_use: hint="手柄已连接    /    "+hint+"    /    View 多球练习"
		txt(270 if page!=HOME else 68,768,hint if profile_saved else "属性未能保存到磁盘，仅本次有效",17,PALE)
		action(1086,733,286,confirm_label()+"     →",-1,true)

func confirm_label()->String:
	match page:
		HOME:
			if focus==3: return "赛事回顾" if saved.d.done else "继续赛事"
			return "选择练习项目" if focus==Tour.PRACTICE else "选择球员"
		PRACTICE: return ["开始教学","选择多球项目","开始步伐练习","开始对战"][focus]
		PLAYER: return "设为练习球员" if mode==Tour.PRACTICE else "选择赛场"
		_: return "生成签表"

func icon(x:float,y:float,id:int,c:Color):
	if id==0:
		draw_polyline(PackedVector2Array([Vector2(x-12,y-13),Vector2(x+12,y-13),Vector2(x+10,y),Vector2(x,y+7),Vector2(x-10,y),Vector2(x-12,y-13)]),c,2.6,true)
		for i in [-1,1]:
			line(x+12*i,y-9,x+19*i,y-9,c,2.5)
			line(x+19*i,y-9,x+17*i,y-2,c,2.5)
			line(x+17*i,y-2,x+9*i,y+2,c,2.5)
		line(x,y+6,x,y+14,c,3.)
		line(x-10,y+14,x+10,y+14,c,3.)
	elif id==1:
		for i in [-1,1]:
			for j in [-1,1]: line(x-18,y+i*10+j*5,x-6,y+i*10+j*5,c,2.6)
			line(x-6,y+i*5,x-6,y+i*15,c,2.6)
			line(x-6,y+i*10,x+6,y+i*10,c,2.6)
		line(x+6,y-10,x+6,y+10,c,2.6)
		line(x+6,y,x+18,y,c,2.6)
	else:
		draw_arc(Vector2(x,y),16,0,TAU,48,c,2.6,true)
		if id==2: draw_arc(Vector2(x,y),8,0,TAU,32,c,2.3,true)
		draw_circle(Vector2(x,y),3,c)
		if id==3:
			line(x,y,x,y-10,c,2.4)
			line(x,y,x+8,y+4,c,2.4)

func home():
	txt(68,151,"01    /    GAME MODE",17,CYAN,true)
	txt(64,219,"选择模式",52)
	var desc:=["8 人 · 小组循环赛 + 淘汰赛","16 人 · 单败淘汰赛","操作教学 · 多球 · 步伐 · 对战"]
	var labels=Tour.MODES.duplicate()
	if saved:
		labels.append("赛事回顾" if saved.d.done else "继续赛事")
		desc.append(Tour.MODES[saved.d.mode]+" · "+(saved.d.outcome if saved.d.done else saved.stage()))
	mode_list(labels,desc)
	if not saved: txt(70,620,"每局 21 分    /    三局两胜",19,PALE)

func practice():
	txt(68,151,"02    /    PRACTICE",17,CYAN,true)
	txt(64,219,"练习",52)
	var label:String=book.player(book.practice_id).name if book.practice_id>=0 else "默认"
	areas.append([Rect2(317,174,224,50),-5])
	panel(317,174,224,50,Color("173654"),8)
	draw_arc(Vector2(344,193),5,0,TAU,24,CYAN,2,true)
	draw_arc(Vector2(344,210),9,PI,TAU,24,CYAN,2,true)
	txt(367,206,"球员",17,PALE)
	txt(414,206,label,18)
	key(479,185,input_label("Tab","X"),false,48)
	mode_list(DRILLS,DRILL_NOTES)

func drill_icon(x:float,y:float,id:int,c:Color):
	match id:
		Drill.GUIDE:
			for side in [-1,1]:
				var edge:float=x+side*17
				line(x,y-10,edge,y-14,c,2.5)
				line(edge,y-14,edge,y+10,c,2.5)
				line(edge,y+10,x,y+14,c,2.5)
			line(x,y-10,x,y+14,c,2.5)
		Drill.MULTI:
			for offset in [-10,0,10]:
				var tip:float=x+offset*.6
				line(tip,y+5,x+offset*1.6,y-14,c,2.5)
				if offset!=0: line(x+offset*1.6,y-14,x,y-14,c,2.5)
			line(x-9,y-1,x+9,y-1,c,2.5)
			line(x-6,y+5,x+6,y+5,c,2.5)
			draw_arc(Vector2(x,y+8),6,0,PI,24,c,2.5,true)
		Drill.FOOTWORK:
			for side in [-1,1]:
				var foot:=Vector2(x+side*8,y-side*6)
				draw_line(foot+Vector2(side*2,-8),foot,c,9,true)
				draw_circle(foot+Vector2(side*2,-8),4.5,c)
				draw_circle(foot+Vector2(0,8),4,c)
		Drill.DUEL:
			txt(x,y+9,"VS",26,c,true,true)

func mode_list(labels:Array,desc:Array):
	for j in labels.size():
		var y:int=260+j*101
		var on:=j==focus
		var c:=INK if on else WHITE
		areas.append([Rect2(68,y,473,89),j])
		panel(68,y,473,89,LIME if on else Color("132b47ee"),9)
		if page==PRACTICE: drill_icon(115,y+45,j,c if on else CYAN)
		else: icon(115,y+45,j,c if on else CYAN)
		txt(159,y+38,labels[j],25,c)
		txt(159,y+67,desc[j],17,Color("27431c") if on else PALE)
		txt(491,y+55,"›",37,c,true)

func stats(x:int,y:int,p:Dictionary,w:int):
	for i in Tour.ATTRIBUTES.size():
		var dx:=x+(w/2 if i>=4 else 0)
		var yy:=y+(i-4 if i>=4 else i)*40
		txt(dx,yy,Tour.LABELS[i],18,CYAN if i<4 else LIME)
		txt(dx+88,yy,Book.value(p,i),18,WHITE,true)

func player_stats():
	var editing:=not draft.is_empty()
	var p:=draft if editing else book.player(focus)
	panel(942,117,452,566,Color("071a31f7"),14)
	txt(970,163,"调整属性" if editing else p.name,27)
	txt(1228,160,"自定义" if book.custom.has(focus) or editing else "预设",17,PALE)
	txt(969,203,"身体参数",16,CYAN)
	txt(1173,203,"覆盖半径   %.2f m"%Tour.coverage(p),16,CYAN)
	for i in Tour.ATTRIBUTES.size():
		var y:=233+i*40+(35 if i>=4 else 0)
		if i==4: txt(969,y-32,"竞技能力",16,LIME)
		var c:=CYAN if i<4 else LIME
		var v:float=p[Tour.ATTRIBUTES[i]]
		if editing:
			areas.append([Rect2(958,y-25,420,38),10+i])
			if i==stat_index: panel(958,y-25,420,38,Color("204468"),7)
			txt(1060,y,"−",22,c,true,true)
			txt(1347,y,"+",22,c,true,true)
			txt(1198,y,Book.value(p,i),19,WHITE,true,true)
		else:
			var fraction:=inverse_lerp(Book.MINIMUM[i],Book.MAXIMUM[i],v)
			panel(1070,y-10,168,6,RULE,3)
			if fraction>0.: panel(1070,y-10,168*fraction,6,c,3)
			txt(1264,y,Book.value(p,i),19,WHITE,true)
		txt(971,y,Tour.LABELS[i],18,WHITE)
	line(970,615,1366,615)
	txt(970,651,Book.HINTS[stat_index] if editing else "体力下降会影响力量、速度、敏捷和技术",16,PALE)

func selection():
	var choose:=page==PLAYER
	txt(68,151,("03    /    PLAYER" if mode==Tour.PRACTICE else "02    /    PLAYER") if choose else "03    /    VENUE",17,CYAN,true)
	txt(64,219,("练习球员" if mode==Tour.PRACTICE else "选择球员") if choose else "选择赛场",52)
	for j in (4 if choose else 3):
		var y:int=262+j*95
		var on:=j==focus
		areas.append([Rect2(68,y,413,80),j])
		panel(68,y,413,80,LIME if on else Color("132b47f5"),8)
		txt(95,y+49,"0%d"%(j+1),21,INK if on else DIM,true)
		txt(155,y+50,Tour.HEROES[j][0] if choose else Tour.VENUES[j],26,INK if on else WHITE)
		if choose: txt(364,y+48,Tour.HEROES[j][1],19,INK if on else PALE)
		else: draw_circle(Vector2(438,y+40),13,Color(game.arena.SURFACES[j][0]))
	if choose:
		player_stats()
	else:
		txt(70,615,"参赛球员    "+Tour.HEROES[hero_id][0]+"    /    "+Tour.HEROES[hero_id][1],21)
		txt(70,654,"标准单打场地    13.40 m × 5.18 m",17,PALE)

func draw_event():
	var d:Dictionary=event.d
	var done:bool=d.done
	var group:bool=event.groups()
	txt(68,144,Tour.VENUES[venue]+"    /    "+Tour.MODES[mode],19,CYAN)
	txt(65,210,d.outcome if done else event.stage(),45,LIME if done else WHITE)
	txt(1296,192,"赛程   %02d / %02d"%[d.round+1,5 if mode==0 else 4],19,PALE,false,true)
	panel(68,246,735,432,BASE)
	panel(826,246,546,432,Color("112843"))
	var history:bool=panel_id==(2 if group else 1)
	var show_groups:bool=group or panel_id>=2
	var group_index:int=panel_id if group else panel_id-2
	txt(98,292,"我的战绩" if history else (["A 组排名","B 组排名"][group_index] if show_groups else "本轮对阵"),24)
	action(598,256,177,input_label("切换视图   Tab","切换视图   X"),-3)
	line(98,322,773,322)
	if history:
		if d.history.is_empty(): txt(100,396,"首场比赛尚未结束",20,PALE)
		for j in d.history.size():
			var r=d.history[j]
			var y:int=373+j*63
			txt(98,y,r.stage,18,PALE)
			txt(283,y,r.name,20)
			txt(388,y,score_line(r.sets),20,WHITE,true)
			txt(730,y,"胜" if r.won else "负",20,LIME if r.won else RED)
	elif show_groups:
		var rows=event.standings(group_index*4)
		for j in 5: txt([100,161,382,514,653][j],361,["位","球员","胜 / 负","净胜局","净胜分"][j],17,DIM)
		for j in rows.size():
			var row=rows[j]
			var y:int=414+j*55
			if row.id==0: panel(88,y-32,693,46,Color("1a3a53"),5)
			txt(105,y,str(j+1),22,LIME if j<2 else DIM,true)
			txt(161,y,d.roster[row.id].name+("   ·   我" if row.id==0 else ""),21,CYAN if row.id==0 else WHITE)
			txt(392,y,"%d / %d"%[row.won,row.lost],21,WHITE,true)
			txt(531,y,"%+d"%row.gd,21,WHITE,true)
			txt(677,y,"%+d"%row.pd,21,WHITE,true)
		txt(98,650,"每组前两名出线，半决赛由小组第一对阵另一组第二。",17,PALE)
	else:
		var pairs=event.pairs()
		for j in pairs.size():
			var pair=pairs[j]
			var y:int=356+j*40
			if 0 in pair: panel(90,y-26,688,36,Color("1a3a53"),4)
			txt(105,y,"%02d"%(j+1),17,PALE,true)
			txt(179,y,d.roster[pair[0]].name,19,CYAN if pair[0]==0 else WHITE)
			txt(375,y,"VS",16,DIM,true)
			txt(519,y,d.roster[pair[1]].name,19,CYAN if pair[1]==0 else WHITE)
			if 0 in pair: txt(681,y,"本场",17,LIME)
		if pairs.size()<8: txt(98,643,"胜者晋级下一轮" if pairs.size()>1 else "决赛胜者获得冠军",17,PALE)
	if done:
		txt(864,299,"赛事战绩",25)
		if d.outcome=="冠军": icon(1315,291,0,LIME)
		var wins:=0
		for r in d.history:
			if r.won: wins+=1
		txt(865,396,"%d 胜    %d 负"%[wins,d.history.size()-wins],41,LIME)
		txt(865,462,"最后一场    "+d.roster[0].name+"  vs  "+d.history.back().name,20)
		txt(865,515,score_line(d.sets),27,WHITE,true)
		txt(865,627,"按 "+input_label("Tab","X")+" 查看每场比分",19,PALE)
	else:
		var p=event.profile(event.rival())
		txt(860,296,"本场对手",20,PALE)
		txt(860,352,p.name,36)
		txt(998,349,p.style,19,CYAN)
		txt(1254,349,"LV. %d"%p.level,23,LIME,true)
		line(860,374,1336,374)
		stats(861,417,p,474)
		txt(861,654,"我方    "+d.roster[0].name+"    /    "+d.roster[0].style,18,PALE)
	action(68,721,180,input_label("主菜单   Esc","主菜单   B"),-2)
	var bottom:="已保存赛事进度" if game.save_ok else "进度仅在本次运行中保留"
	if d.active and not done: bottom+="     ·     局数 %d – %d      比分 %d – %d"%(d.games+d.score)
	elif not d.history.is_empty(): bottom+="     ·     上场 "+score_line(d.history.back().sets)
	txt(280,756,bottom,18,PALE)
	action(1074,721,298,"返回主菜单     →" if done else ("继续比赛     →" if d.active else "开始比赛     →"),-1,true)

func score_line(sets:Array)->String:
	var parts=[]
	for s in sets: parts.append("%d-%d"%s)
	return "    ".join(parts)
