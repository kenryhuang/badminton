extends SceneTree
# Use --resolution 1440x810 -s art/split.gd to render all six actual split poses.
const Hud=preload("res://hud.gd")
var game
var hud
var idx:=0
var l:Vector3
var r:Vector3
var hip:Vector3

func _initialize(): call_deferred("run")

func bone(key:String)->Vector3:
	var a=game.players[0]
	return a.rig.get_bone_global_pose(a.bones[key]).origin

func run():
	game=load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.hud.hide()
	game.settings.hide()
	game.guide=false
	game.player_guide=false
	var cam:Camera3D=game.arena.cam
	var sheet:=Image.create(1452,1504,false,Image.FORMAT_RGB8)
	sheet.fill(Hud.INK)
	hud=Hud.new()
	root.add_child(hud)
	hud.draw.connect(paint)
	for i in 6:
		idx=i
		game.split_feed(i)
		for j in 48: game.tick(1./240.)
		var press:=InputEventKey.new()
		press.keycode=KEY_UP
		press.pressed=true
		game._input(press)
		press.pressed=false
		game._input(press)
		for j in 48: game.tick(1./240.)
		assert(game.foot_phase==game.FootPhase.PLANTED)
		l=bone("ShoeL")
		r=bone("ShoeR")
		hip=bone("Hip")
		var base:Vector3=game.players[0].position
		cam.position=base+Vector3(.61,3.68,3.05)
		cam.fov=55.
		cam.look_at(base+Vector3(.61,1.25,0.))
		game.players[1].hide()
		game.arena.bird.hide()
		game.arena.footprint.hide()
		hud.queue_redraw()
		await RenderingServer.frame_post_draw
		var frame:=root.get_texture().get_image()
		frame.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(frame,Rect2i(360,155,720,496),Vector2i(4+724*(i%2),4+500*(i/2)))
	sheet.save_png("res://build/Aero-v0.48-Split.png")
	quit()

func paint():
	var names:=["左前","右前","左后","右后","左侧","右侧"]
	var order:="左右脚平行" if absf(l.z-r.z)<.01 else ("左脚前 · 右脚后" if l.z<r.z else "右脚前 · 左脚后")
	var load_name:="右脚蓄力" if game.players[0].footwork.push==1 else "左脚蓄力"
	hud.draw_rect(Rect2(360,155,720,66),Hud.INK)
	hud.txt(388,198,"0%d"%(idx+1),24,Hud.CYAN,true)
	hud.txt(448,199,names[idx],28,Hud.WHITE)
	hud.txt(628,198,order,22,Hud.WHITE)
	hud.txt(931,198,load_name,22,Hud.LIME)
	var mid:=Vector2(924,426)
	hud.panel(799,257,250,340,Hud.NAVY,16)
	hud.txt(mid.x,302,"球网方向 ↑",20,Hud.PALE,false,true)
	hud.draw_arc(mid,94,0,TAU,72,Color("3c596c"),2.,true)
	var delta:Vector3=game.landing-game.players[0].position
	var tip:=mid+Vector2(delta.x,delta.z).normalized()*94.
	hud.draw_line(mid,tip,Hud.LIME,2.5,true)
	hud.draw_circle(tip,5,Hud.LIME)
	for i in 2:
		var foot:=l if i==0 else r
		var pos:=mid+Vector2(foot.x,foot.z)*180.
		hud.draw_circle(pos,20,Hud.CYAN if i==0 else Hud.WHITE,true,-1,true)
		hud.txt(pos.x,pos.y+7,"左" if i==0 else "右",19,Hud.INK,false,true)
	hud.draw_circle(mid+Vector2(hip.x,hip.z)*180.,7,Hud.LIME,true,-1,true)
	hud.txt(mid.x,561,"前后差  %.1f cm"%(absf(l.z-r.z)*100.),20,Hud.WHITE,false,true)
