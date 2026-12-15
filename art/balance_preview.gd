extends SceneTree
const A=preload("res://athlete.gd")
const H=preload("res://hud.gd")
const Arena=preload("res://arena.gd")
## Sample with art/footwork.gd -- --bake first. Recenter the hips for both views.
var shown:=0
var phase:=""
var stage:=0
var hud=H.new()
func _initialize():call_deferred("run")
func run():
	var court=Arena.new()
	root.add_child(court)
	for child in court.get_children():
		if child is Node3D and not child is Light3D and not child is Camera3D: child.hide()
	var floor_mesh=BoxMesh.new()
	floor_mesh.size=Vector3(35,.02,35)
	var mat=StandardMaterial3D.new()
	mat.albedo_color=Color("152c49")
	floor_mesh.material=mat
	var floor_node=MeshInstance3D.new()
	floor_node.mesh=floor_mesh
	floor_node.position.y=-.01
	court.add_child(floor_node)
	var actors=[A.new(1),A.new(1)]
	for a in actors: court.add_child(a)
	court.cam.set_orthogonal(3.05,.05,60.)
	court.cam.position=Vector3(0,2.86,6.5)
	court.cam.look_at(Vector3(0,1.,0))
	var data=JSON.parse_string(FileAccess.get_file_as_string("res://build/footwork.json"))
	var quick=OS.get_cmdline_user_args().has("--quick")
	var folder="res://build/arm42/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	root.add_child(hud)
	hud.draw.connect(overlay)
	var n=0
	for idx in [0,2,4]:
		stage=idx/2
		var clip=data.actions[idx]
		var frames=clip.frames
		for j in range(frames.size()):
			if quick and (idx!=4 or j not in [0,18,38,68,96,120,143,159,190,214,235]):continue
			var frame=frames[j]
			shown=j+1-int(clip.impact)
			phase="开合启动" if j<22 else ("右脚蹬地" if j<40 else ("右脚弓步" if shown>=-40 else "移动"))
			if shown>=0: phase="触球" if shown<=8 else "回位"
			for i in 2:
				var a=actors[i]
				a.rotation.y=PI-.38 if i==0 else -.58
				a.position=Vector3(-1.29 if i==0 else 1.32,0,0)
				for b in data.names.size():
					var row=frame[b]
					var name=data.names[b]
					if name=="Hip": a.rig.set_bone_pose_position(a.bones[name],Vector3(0,row[5],0))
					a.orient(name,Basis(Quaternion(row[1],row[2],row[3],row[0]).normalized()))
				a.grip_socket.transform=a.rig.get_bone_global_pose(a.bones["Grip"])
			hud.queue_redraw()
			await RenderingServer.frame_post_draw
			var file:="check%d"%j if quick else "%04d"%n
			root.get_texture().get_image().save_jpg(folder+file+".jpg",.96)
			n+=1
	quit()
func overlay():
	var ink:=Color("061429")
	hud.draw_rect(Rect2(0,0,1440,66),ink)
	hud.draw_rect(Rect2(0,747,1440,63),ink)
	hud.draw_line(Vector2(720,66),Vector2(720,747),Color("c5eeff55"),2.)
	hud.txt(35,45,"AERO",28,hud.LIME,true)
	hud.txt(720,45,"左前场    /    "+["直接跨步","并步上网","交叉步上网"][stage],28,hud.WHITE,false,true)
	hud.txt(1280,45,"0.25x",24,hud.CYAN,true)
	hud.txt(37,787,"正面",23,hud.WHITE)
	hud.txt(763,787,"背面",23,hud.WHITE)
	hud.txt(352,787,phase,24,hud.LIME,false,true)
	hud.txt(1275,787,"%+04d ms"%roundi(shown*1000./240),22,hud.CYAN,true)
