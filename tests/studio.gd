extends SceneTree
## In-engine inspection of the same character and stroke sampler used by match.gd.
const F=preload("res://flight.gd")
const Arena=preload("res://arena.gd")
const Player=preload("res://athlete.gd")
const STEPS=156
const CONTACT=90
const CASES=[
	[1,F.SMASH,2.39,.71],[-1,F.CLEAR,2.36,-.68],
	[1,F.DRIVE,1.39,1.12],[-1,F.DRIVE,1.34,-.88],
	[1,F.LIFT,.79,1.17],[-1,F.NET,.93,-1.05]]
var a
var hall
var hud
var frame:=0
var bird
var font=SystemFont.new()
var snapshots:=false
var count:=0
var error:=0.0

func _initialize():
	call_deferred("start")

func start():
	hall=Arena.new()
	root.add_child(hall)
	a=Player.new(1)
	hall.add_child(a)
	a.position=Vector3(0,0,3.1)
	hall.ring.position=Vector3(0,.026,3.1)
	hall.spot.hide()
	hall.cam.fov=36
	hud=Node2D.new()
	root.add_child(hud)
	hud.draw.connect(draw_labels)
	font.font_names=["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC"]
	font.font_weight=650
	snapshots=OS.get_cmdline_user_args().has("--stills")
	for k in CASES.size():
		var c:Array=CASES[k]
		var h:int=c[0]
		var height:float=c[2]
		var angle:float=c[3]
		a.reset_motion()
		var point:Vector3=Vector3(h*.47,height,-.51 if height>=1.8 else -.92)+a.position
		var aim:Vector3=a.position+Vector3(0,1.29,0)
		hall.cam.position=aim+Vector3(sin(angle)*4.72,.67,cos(angle)*4.72)
		hall.cam.look_at(aim)
		var outgoing:=F.direction(point,c[1],1,-.4*h,0)
		var approach=F.new(point,Vector3(.24*h,-5.7 if height>1.8 else -1.2,2.5 if height>1.8 else 5.9))
		var incoming=[point]
		# Reverse from impact to obtain the incoming section for the close-up.
		for i in 175:
			var v:Vector3=approach.v
			var prev:=v-(F.GRAV-F.K*v.length()*v)*F.DT
			if prev.length()>97: break
			approach.p-=(v+prev)*F.DT*.5
			approach.v=prev
			incoming.append(approach.p)
		for j in STEPS:
			frame=j+k*STEPS
			var t:float=(j-CONTACT)/120.0
			if j<CONTACT:
				a.prepare(point,h,-t,c[1],.84,smoothstep(.0,.5,j/120.0)>.38,outgoing)
				hall.bird.visible=2*(CONTACT-j)<incoming.size()
				if hall.bird.visible:
					hall.bird.position=incoming[2*(CONTACT-j)]
					hall.bird.quaternion=Quaternion(Vector3.UP,(hall.bird.position-incoming[2*(CONTACT-j)-1]).normalized())
			else:
				if j==CONTACT:
					a.strike(point,h,c[1],.84,outgoing)
					bird=F.shot(point,c[1],1,-.4*h,0,.84)
				else:
					bird.step()
					bird.step()
				hall.bird.visible=not bird.landed
				hall.bird.position=bird.p
				hall.bird.quaternion=Quaternion(Vector3.UP,-bird.v.normalized())
			hall.bird.scale=Vector3.ONE*1.29
			hall.footprint.position=Vector3(hall.bird.position.x,.02,hall.bird.position.z)
			hall.footprint.visible=hall.bird.visible
			a.pose(1.0/120)
			hud.queue_redraw()
			if not snapshots or j in [4,59,77,83,87,90,96,110,143]:
				await RenderingServer.frame_post_draw
				if snapshots: root.get_texture().get_image().save_png("res://build/motion/%02d_%03d.png"%[k,j])
			if j==CONTACT:
				var measured:Vector3=a.racket.to_global(Vector3(0,.535,0))
				print("contact ",k," error ",measured.distance_to(point)," m")
				error=maxf(error,measured.distance_to(point))
	quit(1 if error>.003 else 0)

func draw_labels():
	var i:=floori(frame/float(STEPS))
	var c:Array=CASES[i]
	var j:=frame%STEPS
	var stage:="准备"
	if j>=26: stage="架拍"
	if j>=68: stage="倒拍"
	if j>=78: stage="提肘"
	if j>=84: stage="挥拍"
	if j>=90: stage="触球"
	if j>=93: stage="随挥"
	if j>=111: stage="收拍"
	if j>=130: stage="回位"
	var lime:=Color("c4ff4e")
	hud.draw_rect(Rect2(38,34,300,90),Color("071a30ed"))
	hud.draw_rect(Rect2(38,34,6,90),lime)
	hud.draw_string(font,Vector2(62,74),("正手" if c[0]>0 else "反手")+F.NAMES[c[1]],HORIZONTAL_ALIGNMENT_LEFT,-1,28,Color.WHITE)
	hud.draw_string(font,Vector2(63,105),"A E R O    /    0%d    ·    0.25×"%(i+1),HORIZONTAL_ALIGNMENT_LEFT,-1,17,Color("8cdbff"))
	hud.draw_rect(Rect2(1175,36,218,56),Color("071a30ed"))
	hud.draw_string(font,Vector2(1193,72),stage,HORIZONTAL_ALIGNMENT_LEFT,-1,23,lime)
	hud.draw_string(font,Vector2(1260,71),"%+04d ms"%roundi((j-CONTACT)*1000.0/120),HORIZONTAL_ALIGNMENT_LEFT,-1,20,Color.WHITE)
	hud.draw_rect(Rect2(1175,92,218.0*j/STEPS,4),lime)
