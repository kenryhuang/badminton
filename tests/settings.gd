extends SceneTree

var g
var errors:=0

func _initialize(): call_deferred("run")

func check(ok:bool,label:String):
	if ok: return
	errors+=1
	push_error(label)

func click(rect:Rect2):
	var e:=InputEventMouseButton.new()
	e.position=rect.get_center()
	e.button_index=MOUSE_BUTTON_LEFT
	e.pressed=true
	g._input(e)
	e.pressed=false
	g._input(e)

func tap(code:int):
	var e:=InputEventKey.new()
	e.keycode=code
	e.pressed=true
	g._input(e)
	e.pressed=false
	g._input(e)

func run():
	g=load("res://tour.tscn").instantiate()
	var s=g.settings
	s.file_path=OS.get_environment("TEMP").path_join("aero-settings-%d.cfg"%OS.get_process_id())
	root.add_child(g)
	g.random.seed=234
	var a=g.arena
	var m=g.menu
	m.transition(m.HOME,2)
	click(s.MENU_BUTTON)
	check(s.opened and g.guide and g.player_guide and g.assist,"defaults")
	tap(KEY_DOWN)
	tap(KEY_ENTER)
	check(g.guide and not g.player_guide and g.assist and m.visible and m.focus==2,"menu input isolation")
	click(s.DONE)
	tap(KEY_ENTER)
	check(not s.opened and not m.visible and not a.ring.visible and not a.reach_ring.visible,"practice respects hidden rings")
	tap(KEY_TAB)
	check(not a.ring.visible and not a.reach_ring.visible,"Tab clears mixed visibility")
	tap(KEY_TAB)
	check(g.assist and a.ring.visible and a.reach_ring.visible,"Tab shows both rings before serve")
	check(a.ring.position==a.reach_ring.position and is_equal_approx(a.reach_ring.scale.x,g.players[0].reach_radius),"reach center and radius")
	tap(KEY_U)
	check(g.panels_hidden() and a.ring.visible and a.reach_ring.visible,"score only preserves guides")
	click(s.COURT_BUTTON)
	click(a.VIEW_BUTTON)
	check(not s.opened and a.match_view.mode==a.BASELINE,"invisible buttons intercepted play")
	tap(KEY_Q)
	check(s.opened,"settings shortcut without HUD")
	tap(KEY_ESCAPE)
	tap(KEY_SPACE)
	for i in 600:
		g._physics_process(1./120.)
		if g.rally==1 and i%30==0:
			g._process(.016)
			check(a.ring.visible and a.reach_ring.visible,"both rings during outgoing shot")
		if g.receiver==0 and g.ball.elapsed>.15: break
	g._process(.016)
	check(g.phase==g.PLAY and g.receiver==0 and a.spot.visible and a.traces[0].visible and a.path[0].visible,"incoming shot")
	check(g.panels_hidden(),"serve restored panels")
	tap(KEY_U)
	check(not g.panels_hidden(),"restore HUD in play")
	click(s.COURT_BUTTON)
	var p:Vector3=g.ball.p
	tap(KEY_J)
	g._physics_process(.1)
	check(s.opened and g.ball.p==p and g.slot==-1,"settings freeze play")
	check(a.ring.visible and a.reach_ring.visible,"assisted reach on incoming shot")
	click(s.row_rect(2))
	check(not g.assist and a.ring.visible and a.reach_ring.visible and a.spot.visible,"manual reach")
	click(s.row_rect(0))
	check(not a.spot.visible and not a.traces[0].visible and not a.path[0].visible and a.bird.visible,"shuttle hidden")
	check(a.ring.visible and a.reach_ring.visible and not g.assist,"independent rings")
	click(s.row_rect(1))
	check(not a.ring.visible and not a.reach_ring.visible,"both circles hidden")
	tap(KEY_ESCAPE)
	check(not s.opened and not g.pause,"resume")
	tap(KEY_TAB)
	check(g.guide and g.player_guide and not g.assist,"Tab shortcut")
	tap(KEY_M)
	check(g.assist and a.ring.visible and a.reach_ring.visible,"M keeps both rings")
	tap(KEY_TAB)
	check(not a.ring.visible and not a.reach_ring.visible,"Tab hides both rings")
	tap(KEY_TAB)
	check(a.ring.visible and a.reach_ring.visible,"Tab restores both rings")
	tap(KEY_P)
	tap(KEY_Q)
	tap(KEY_SPACE)
	tap(KEY_Q)
	check(g.pause and not g.guide and g.player_guide and g.assist,"retain pause")
	tap(KEY_P)
	tap(KEY_U)
	m.open_home()
	check(not g.panels_hidden(),"match HUD setting hid main menu controls")
	tap(KEY_G)
	check(not g.panels_hidden(),"score only affected practice debug")
	tap(KEY_U)
	check(g.score_only and not g.panels_hidden(),"U changed drill controls")
	check(g.inspecting_split() and g.drill_debug and g.show_rig and g.guide and g.player_guide,"G enables all diagnostics")
	check(a.spot.visible and a.path[0].visible and a.ring.visible and a.reach_ring.visible,"drill overlays on entry")
	tap(KEY_V)
	tap(KEY_3)
	tap(KEY_LEFT)
	for i in 25: g._physics_process(1./120.)
	var w=g.players[0].footwork
	var before:float=w.age
	tap(KEY_T)
	check(not g.drill_debug and not g.show_rig and not g.guide and not g.player_guide,"T hides debug layers")
	check(not a.spot.visible and not a.path[0].visible and not a.ring.visible and not a.reach_ring.visible and not a.footprint.visible and a.bird.visible,"clean court")
	check(g.review_swing and g.speed==1. and g.players[0].footwork==w and w.age==before,"T preserves drill and speed")
	tap(KEY_8)
	check(not g.drill_debug and not a.spot.visible and not g.show_rig,"switch feeds keeps clean court")
	tap(KEY_T)
	check(g.drill_debug and g.show_rig and a.spot.visible and a.reach_ring.visible and a.footprint.visible,"T restores layers")
	tap(KEY_Z)
	check(g.split_camera==1,"Z drill close-up")
	tap(KEY_B)
	tap(KEY_TAB)
	check(g.drill_debug and not g.show_rig and not a.ring.visible,"individual layer shortcuts")
	tap(KEY_T)
	tap(KEY_G)
	check(g.panels_hidden(),"return from drill lost match HUD setting")
	check(not g.split_only and not g.guide and g.player_guide and not g.show_rig and a.ring.visible,"restore match preferences")
	tap(KEY_G)
	check(g.drill_debug and g.show_rig and g.guide and g.player_guide,"fresh drill defaults")
	tap(KEY_P)
	tap(KEY_H)
	check(m.visible and not g.split_only and not g.guide and g.player_guide and not g.show_rig,"home restores display")
	var other=load("res://main.tscn").instantiate()
	other.settings.file_path=s.file_path
	root.add_child(other)
	check(s.saved and not other.guide and other.player_guide and other.assist,"restore preferences")
	DirAccess.remove_absolute(s.file_path)
	print("Settings tests failed: ",errors)
	quit(errors)
