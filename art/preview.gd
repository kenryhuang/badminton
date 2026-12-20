extends SceneTree
const A=preload("res://athlete.gd")
const F=preload("res://flight.gd")
const H=preload("res://hud.gd")
const Arena=preload("res://arena.gd")
const CASES=[
	[F.SMASH,1,2.89,"正面击球    /    高肘下压    /    高肘收拍"],
	[F.SMASH,1,2.39,"蹬转发力    /    向下随挥"],
	[F.CLEAR,1,2.39,"转肩伸展    /    向上送拍"],
	[F.DROP,1,2.29,"控制拍速    /    切击收拍"],
	[F.CLEAR,-1,2.36,"背网转身    /    提肘反抽"],
	[F.DRIVE,1,1.50,"短引拍    /    水平挥击"],
	[F.LIFT,1,.82,"屈膝下沉    /    向上挑送"],
	[F.CROSS,-1,1.14,"网前伸拍    /    横向变线"],
	[F.KILL,1,2.08,"抢点击球    /    短促下压"]]
var arena
var a
var b
var hud=H.new()
var count:=CASES.size()
var index:=0
var jump_demo:=false
var realtime:=false
var j:=0.
var trail=[]
var tip:Vector3
var contact:Vector3
func _initialize():call_deferred("run")
func run():
	arena=Arena.new()
	root.add_child(arena)
	for o in [arena.ring,arena.reach_ring,arena.footprint,arena.spot,arena.bird]+arena.traces+arena.path: o.hide()
	arena.cam.set_orthogonal(4.06,.05,60.)
	arena.cam.position=Vector3(0,2.06,9.6)
	arena.cam.look_at(Vector3(0,1.55,3.5))
	a=A.new(1)
	b=A.new(1)
	arena.add_child(a)
	arena.add_child(b)
	a.position=Vector3(-1.58,0,3.5)
	b.position=Vector3(1.44,0,3.5)
	root.add_child(hud)
	if OS.get_cmdline_user_args().has("--turn"):
		await turn_preview()
		quit()
		return
	hud.draw.connect(overlay)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/frames39"))
	var quick:=OS.get_cmdline_user_args().has("--quick")
	var n:=0
	jump_demo=OS.get_cmdline_user_args().has("--jump")
	if quick or jump_demo or OS.get_cmdline_user_args().has("--smash"): count=2
	for k in count:
		index=k
		realtime=jump_demo and k==0
		var c:Array=CASES[0 if jump_demo else k]
		trail=[]
		a.rotation.y=-1.65 if c[1]>0 else 1.14
		b.rotation.y=PI if jump_demo or (quick and k==0) else (-.38 if c[1]>0 else .42)
		contact=Vector3(.47*c[1],c[2],-.51 if c[2]>1.8 else -.87)
		var dir:=F.direction(contact+Vector3(0,0,3.5),c[0],1,0,0,k==0 or jump_demo)
		for player in [a,b]: player.reset_motion()
		for f in range(-332,241):
			j=f*.25
			for player in [a,b]:
				if k==0 or jump_demo: player.jump_pose(.52,j/120.)
				var p:Vector3=player.to_global(contact)-Vector3.UP*player.position.y
				var v:Vector3=player.global_basis*dir
				if j<0: player.prepare(p,c[1],-j/120.,c[0],.82,true,v)
				if j==0: player.strike(p,c[1],c[0],.82,v)
				player.pose(1./480)
			if j< -66: continue
			tip=b.to_global(b.sweet_spot)
			if j>=-22:
				trail.push_front(arena.cam.unproject_position(tip))
				if trail.size()>56: trail.pop_back()
			if realtime and f%8!=0: continue
			if quick and (f%4!=0 or int(j) not in [-5,-3,-1,0,2,4,6,9,12,15,18,22,25,30,39,46]): continue
			hud.queue_redraw()
			await RenderingServer.frame_post_draw
			var im=root.get_texture().get_image()
			if quick:
				im.save_png("res://build/pose39_%d_%d.png"%[index,j])
			else:
				im.save_jpg("res://build/frames39/%04d.jpg"%n,.96)
				n+=1
				if (k==0 or jump_demo) and not realtime and j==22: im.save_png("res://build/Aero-v0.39-Jump.png")

	quit()
func overlay():
	var c:Array=CASES[0 if jump_demo else index]
	var ink=Color("061429")
	var lime=hud.LIME
	var cyan=hud.CYAN
	hud.draw_rect(Rect2(720,0,720,810),Color("061429bd"))
	hud.draw_rect(Rect2(0,0,1440,79),ink)
	hud.draw_rect(Rect2(0,738,1440,72),ink)
	hud.draw_line(Vector2(720,79),Vector2(720,738),Color("61accc88"),2)
	hud.stripe(36,51,lime)
	hud.txt(82,53,"AERO",32,hud.WHITE,true)
	hud.txt(200,50,"%02d   /   %02d"%[index+1,count],19,cyan,true)
	hud.txt(354,53,"正手跳杀" if index==0 or jump_demo else ("正手" if c[1]>0 else "反手")+F.NAMES[c[0]],29)
	hud.txt(746,50,"正面骨骼" if jump_demo else "骨骼分解",23,cyan)
	if jump_demo:
		hud.txt(920,50,"肩 · 肘 · 腕 · 拍头",19,lime)
		hud.txt(1114,50,"→ 掌心方向",19,Color("ffab68"))
	else: hud.txt(953,50,"肩  ·  肘  ·  腕  ·  拍头",19,lime)
	hud.txt(1294,52,"1.0×" if realtime else "0.125×",26,hud.WHITE,true)
	hud.draw_rig(b,arena.cam,4.)
	for i in range(1,trail.size()):
		hud.draw_line(trail[i-1],trail[i],Color(lime,1.-i/56.),3.,true)
	if jump_demo and j>=-5 and j<=30:
		var hand:int=b.bones["HandR"]
		var palm:Vector3=-(b.rig.get_bone_global_pose(hand).basis*b.rest[hand].transposed()).x
		var origin:Vector2=arena.cam.unproject_position(b.to_global(b.grip_position))
		var end:Vector2=arena.cam.unproject_position(b.to_global(b.grip_position+.39*palm))
		var dir:Vector2=(end-origin).normalized()
		var color:=Color("ffab68")
		if origin.distance_to(end)>19.:
			hud.draw_line(origin,end,ink,8.,true)
			hud.draw_line(origin,end,color,4.,true)
			for side in [-1,1]:
				hud.draw_line(end,end-dir.rotated(side*.56)*13.,color,4.,true)
	if abs(j)<=3:
		for player in [a,b]:
			var pos=arena.cam.unproject_position(player.to_global(contact)-Vector3.UP*player.position.y)
			hud.draw_arc(pos,17+abs(j)*3,0,TAU,36,lime,3,true)
			hud.draw_circle(pos,5,Color.WHITE)
	hud.txt(38,782,c[3],22)
	var phase:="准备" if j< -22 else ("引拍" if j< -7 else ("加速" if j<0 else ("触球" if j==0 else ("随挥" if j<=21 else "回位"))))
	if index==0 or jump_demo:
		if j< -50: phase="低位持拍"
		elif j< -39: phase="屈膝蹬地"
		elif j< -27: phase="腾空抬肘"
		elif j< -17: phase="反弓收腿"
		elif j< -7: phase="倒拍顶肘"
		elif j>0 and j<7: phase="前臂内旋"
		elif j>=7 and j<14: phase="高肘下压"
		elif j>=14 and j<23: phase="高肘收拍"
		elif j>=23 and j<39: phase="回位"
		elif j>=39 and j<=51: phase="落地缓冲"
	hud.txt(720,783,phase,23,lime)
	hud.txt(1372,782,"%+04d ms"%roundi(j*1000./120),20,hud.WHITE,true,true)
	hud.draw_line(Vector2(854,772),Vector2(1295,772),Color("3d5b7f"),4)
	var x:=854.+441.*(j+66.)/126.
	hud.draw_line(Vector2(854,772),Vector2(x,772),cyan,4)
	hud.draw_line(Vector2(1085,762),Vector2(1085,782),lime,3)
	hud.draw_circle(Vector2(x,772),6,hud.WHITE)

# Render at 1440x810 with --turn. All three clips share the same
# impact clock, shown at 1/4 speed when encoded at 60 fps.
func turn_preview():
	var players=[a,b,A.new(1)]
	arena.add_child(players[2])
	var folder:="res://build/turn39"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	hud.draw.connect(turn_overlay)
	var n:=0
	for view in 2:
		index=view
		for i in 3:
			var player=players[i]
			player.reset_motion()
			player.position=Vector3((i-1)*2.40-(.17 if view else 0.),0,3.5)
			player.rotation.y=-PI/2 if view else 0.
		for f in range(-332,241):
			j=f*.25
			for i in 3:
				var player=players[i]
				var shot:=F.CLEAR if i==0 else F.SMASH
				var local:=Vector3(.47,2.89 if i==2 else 2.39,-.51)
				if i==2: player.jump_pose(.52,j/120.)
				var p:Vector3=player.to_global(local)-Vector3.UP*player.position.y
				var v:Vector3=player.global_basis*F.direction(local+Vector3(0,0,3.5),shot,1,0.,0.,i==2)
				if j<0: player.prepare(p,1,-j/120.,shot,.82,true,v)
				if j==0: player.strike(p,1,shot,.82,v)
				player.pose(1./480)
			if f%2: continue
			hud.queue_redraw()
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg(folder+"/%04d.jpg"%n,.96)
			n+=1

func turn_overlay():
	var ink:=Color("061429")
	hud.draw_rect(Rect2(0,0,1440,76),ink)
	hud.draw_rect(Rect2(0,740,1440,70),ink)
	for i in 3:
		var x:=i*480
		if i>0: hud.draw_line(Vector2(x,18),Vector2(x,740),Color("65b3d877"),2)
		hud.txt(x+140,49,"0%d"%(i+1),24,hud.LIME,true)
		hud.txt(x+204,50,["正手高远","原地杀球","跳起杀球"][i],30)
	hud.txt(34,784,"AERO",28,hud.WHITE,true)
	hud.txt(166,783,"背面   /   球网在前方" if index==0 else "右侧面   /   球网在右侧",22,hud.CYAN)
	var phase:="向右半侧身" if j< -26 else ("转髋带肩" if j< -8 else ("挥拍" if j<0 else ("触球" if j==0 else ("随挥" if j<=22 else "回位"))))
	hud.txt(720,783,phase,24,hud.LIME,false,true)
	hud.txt(1144,783,"%+04d ms"%roundi(j*1000./120),22,hud.CYAN,true)
	hud.txt(1314,783,"0.25×",23,hud.WHITE,true)
