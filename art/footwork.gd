extends SceneTree
## Run with --resolution 1440x810 -s art/footwork.gd [-- --quick].
## Compare two real feeds on a single court at 240 Hz. The preview moves
## each origin sideways for clarity, keeping every foot displacement.
## With -- --bake, write unshifted full-rate animation for art/bake.py.
const F=preload("res://flight.gd")
const A=preload("res://athlete.gd")
const Replay=preload("res://replay.gd")
const Hud=preload("res://hud.gd")
const DT:=1./240.
var g
var a
var hud
var k:=0
var j:=0
var mark:=0
var info:=[]
var players:=[]
var balls:=[]
var center:=Vector3.ZERO
var folder:="res://build/feet43"

func _initialize(): call_deferred("run")

func feed(s:int):
	g.reset()
	g.phase=g.PLAY
	g.receiver=0
	g.assist=true
	g.guide=false
	g.player_guide=false
	a.serving=false
	a.position=Vector3(s*[1.02,.4,-.57,0.,1.38 if s<0 else .02][k],0,[1.90,2.98,3.92,3.12,3.17 if s<0 else 2.42][k])
	if k==4: s=-1
	a.pose(0.)
	g.ball=F.shot(Vector3(s*1.42,1.13,-1.26),F.NET,-1,s*.18,0,.34) if k<3 else F.shot(Vector3(s*1.14,2.42,-4.85),F.CLEAR,-1,s*.32,0,.66)
	g.plan()
	var event:=InputEventKey.new()
	event.keycode=KEY_LEFT if s<0 else KEY_RIGHT
	event.pressed=true
	g._input(event)
	event.pressed=false
	g._input(event)
	g.begin_charge(1)
	g.charging=false
	g.power=.52

func record(s:int)->Array:
	feed(s)
	var frames:=[]
	var pos:Vector3=a.position
	var offset:Vector3=Vector3.RIGHT*([1.44,1.37,1.55,1.76,1.85][k]*s-(pos.x+g.destination.x)*.5)
	center=(pos+g.destination)*.5
	center.x=0.
	center.y=.94 if k>=3 else 1.04
	mark=roundi(g.meet/DT)
	for tick in mark+72:
		g.tick(DT,DT)
		var pose:=Replay.Pose.new(a)
		pose.position+=offset
		var w=a.footwork
		var phase:="开合 · 左脚在前" if w.split_foot(-1).z<0 else "开合 · 右脚在前"
		if tick>=mark: phase="击球" if tick<=mark+12 else "收步"
		elif tick>22:
			if w.lunge>.06: phase="右脚弓步"
			elif tick<32: phase="右脚蹬地" if w.push==1 else "左脚蹬地"
			elif k==4 and s<0 and tick<53: phase="左脚垫步"
			elif k>=3 and tick>mark-120: phase="背网反手" if a.hand<0 else ("侧身头顶" if k==4 else "正手侧身")
			elif w.finish>.98: phase="到位"
			else: phase=["跨步","并步","交叉步","先并步" if w.distance<.75 else "接交叉步"][w.pattern]
		frames.append([pose,g.ball.p+offset,g.ball.v,phase])
	print("case ",k," ",s," hit ",mark," hand ",a.struck_hand)
	return frames

func bake():
	var clips:=[]
	var names:Array=a.bones.keys()
	var rest:Quaternion=a.rest[a.bones["Grip"]].get_rotation_quaternion()
	for mode in 5:
		k=mode
		for s in [-1,1]:
			feed(s)
			var base:Vector3=a.position
			var frames:=[]
			var hit:=0
			var target:Vector3
			for tick in 680:
				g.tick(DT,DT)
				var frame:=[]
				for i in names.size():
					var pose:Transform3D=a.rig.get_bone_global_pose(i)
					var q:Quaternion=(pose.basis*a.rest[i].transposed()).get_rotation_quaternion()
					var p:Vector3=pose.origin+a.position-base
					frame.append([q.w,q.x,q.y,q.z,p.x,p.y,p.z])
				frames.append(frame)
				if not hit and g.rally:
					hit=frames.size()
					target=g.start-base
				if hit and frames.size()>=hit+82: break
			if hit==0:
				push_error("Footwork sample missed")
				quit(1)
				return
			var label:String
			if k==4:
				label="左后场 马来步头顶" if s<0 else "左后场 并步接交叉转身反手"
			else:
				label=("左" if s<0 else "右")+["前场 直接跨步","前场 并步","前场 交叉步","后场 反手转身" if s<0 else "后场 正手侧身"][k]
			clips.append({"name":label,"frames":frames,"impact":hit,"target":[target.x,target.y,target.z]})
			print(label," impact ",hit)
	var file:=FileAccess.open("res://build/footwork.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"actions":clips,"grip":[rest.w,rest.x,rest.y,rest.z],"names":names}))
	file.close()
	quit()

func run():
	g=load("res://main.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	g.set_physics_process(false)
	g.hud.hide()
	g.settings.hide()
	a=g.players[0]
	if OS.get_cmdline_user_args().has("--bake"):
		bake()
		return
	for p in g.players: p.hide()
	var arena=g.arena
	for o in [arena.ring,arena.reach_ring,arena.footprint,arena.spot,arena.bird]+arena.traces+arena.path: o.hide()
	for i in 2:
		var player=A.new(1)
		arena.add_child(player)
		players.append(player)
		var ball=arena.bird.duplicate()
		arena.add_child(ball)
		ball.show()
		balls.append(ball)
	hud=Hud.new()
	root.add_child(hud)
	hud.draw.connect(overlay)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var quick:=OS.get_cmdline_user_args().has("--quick")
	var n:=0
	for mode in 5:
		k=mode
		info=[record(-1),record(1)]
		arena.cam.set_orthogonal([3.95,4.25,4.62,5.12,5.55][k],.05,60.)
		arena.cam.position=center+Vector3(0,5.85,7.6)
		arena.cam.look_at(center)
		for tick in range(0,mini(info[0].size(),info[1].size()),2 if quick else 1):
			# Slow the split and first push, then play the long retreat at half speed.
			if not quick and k>=3 and tick>80 and tick%2: continue
			j=tick
			if quick and j not in [10,22,38,54,68,90,110,132,mark-4,mark,mark+48]: continue
			for i in 2:
				var frame=info[i][j]
				frame[0].apply(players[i],frame[0],0.)
				balls[i].position=frame[1]
				balls[i].quaternion=Quaternion(Vector3.UP,-frame[2].normalized())
			hud.queue_redraw()
			await RenderingServer.frame_post_draw
			var name:="check%d-%d"%[k,j] if quick else "%04d"%n
			root.get_texture().get_image().save_jpg(folder+"/"+name+".jpg",.96)
			n+=1
	quit()

func overlay():
	var ink:=Color("061429")
	hud.draw_rect(Rect2(0,0,1440,69),ink)
	hud.draw_rect(Rect2(0,746,1440,64),ink)
	hud.draw_line(Vector2(720,76),Vector2(720,739),Color("c5eeff77"),2.)
	hud.txt(36,47,"AERO",29,hud.LIME,true)
	hud.txt(720,46,["01    近距离   /   直接跨步","02    中距离   /   并步上网","03    远距离   /   交叉步上网","04    后场高球   /   转身与侧身","05    左后场   /   马来步头顶与转身反手"][k],29,hud.WHITE,false,true)
	hud.txt(1265,46,"0.5x" if k>=3 and j>80 else "0.25x",24,hud.CYAN,true)
	for i in 2:
		var x:=720*i
		var label:String=(["左后场","右后场"] if k==3 else ["左前场","右前场"])[i]
		if k==4: label=["左后 · 近","左后 · 远"][i]
		hud.txt(x+32,787,label,25,hud.WHITE)
		hud.txt(x+360,787,info[i][j][3],25,hud.LIME,false,true)
		hud.txt(x+550,787,"%+04d ms"%roundi((j-mark)*1000.*DT),21,hud.CYAN,true)
