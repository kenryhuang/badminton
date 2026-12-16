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
var folder:="res://build/feet47"
var stationary:=false
var rings:=[]
var detail:=false
var realtime:=false
var lateral:=false
var overhead:=false

func _initialize(): call_deferred("run")

func feed(s:int):
	g.reset()
	g.phase=g.PLAY
	g.receiver=0
	g.assist=true
	g.guide=false
	g.player_guide=false
	a.serving=false
	if k==5:
		a.position=Vector3.ZERO
	else:
		a.position=Vector3(s*[1.02,.4,-.57,0.,1.38 if s<0 else .02][k],0,[2.38,2.98,3.92,3.12,3.17 if s<0 else 1.74][k])
	if stationary: a.position=Vector3(s*1.02,0,1.90)
	if k==4: s=-1
	a.pose(0.)
	g.ball=F.shot(Vector3(s*1.42,1.13,-1.26),F.NET,-1,s*.18,0,.34) if k<3 else F.shot(Vector3(s*1.14,2.42,-4.85),F.CLEAR,-1,s*.32,0,.66)
	g.plan()
	if k==5:
		a.position=Vector3(g.landing.x-s*1.6,0,g.landing.z)
		a.pose(0.)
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
	var offset:Vector3=Vector3.RIGHT*([1.76,1.88,2.04,2.12,2.22,1.75][k]*s-(pos.x+g.destination.x)*.5)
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
		if w.parallel: phase="双脚平行" if w.age>=w.split_time*.80 else "开合启动"
		if tick>=mark-1: phase="击球" if tick<=mark+12 else "收步"
		elif w.age>w.split_time:
			if stationary: phase="原地移重心"
			elif w.lunge>.985: phase="弓步接球"
			elif w.heel_roll>.55: phase="脚跟先落"
			elif w.lunge>.75: phase="屈膝缓冲"
			elif w.lunge>.36: phase="小腿前伸"
			elif w.lunge>.04: phase="提膝送髋"
			elif w.distance<.15: phase="右脚蹬地" if w.push==1 else "左脚蹬地"
			elif k==4 and s<0 and w.distance<.52: phase="左脚垫步"
			elif k>=3 and tick>mark-120: phase="背网反手" if a.hand<0 else ("侧身头顶" if k==4 else "正手侧身")
			elif w.finish>.98: phase="到位"
			else: phase=["跨步","并步","交叉步","先并步" if w.distance<.75 else "接交叉步"][w.pattern]
		frames.append([pose,g.ball.p+offset,g.ball.v,phase,a.reach_center()+offset,a.position.distance_to(pos)])
	print("case ",k," ",s," hit ",mark," hand ",a.struck_hand," gait ",a.footwork.pattern," length ",a.footwork.length)
	return frames

func press(code:int,down:=true):
	var event:=InputEventKey.new()
	event.keycode=code
	event.pressed=down
	g._input(event)

# Reproduce the same rally in both control modes. Only the recovery
# differs. Keep one uninterrupted simulation through the opponent's return.
func record_rally(auto_move:bool)->Array:
	k=3
	g.random.seed=10
	feed(-1)
	g.assist=auto_move
	k=6
	var frames:=[]
	var offset:=Vector3.RIGHT*(-1.13 if auto_move else 2.46)
	center=Vector3(0,.94,5.04)
	var start:=roundi(g.meet/DT)-1
	var reply:=-1
	for tick in 1600:
		var elapsed:=tick-start
		if not auto_move:
			if elapsed==65: press(KEY_W)
			if elapsed==186: press(KEY_W,false)
		if reply>=0 and tick==reply+48:
			press(KEY_DOWN)
			press(KEY_DOWN,false)
		if reply>=0 and tick==reply+126:
			g.begin_charge(1)
			g.charging=false
		g.tick(DT,DT)
		if g.rally==2 and reply<0: reply=tick
		if elapsed<0: continue
		var pose:=Replay.Pose.new(a)
		pose.position+=offset
		var phase:="击球 · 随挥"
		if g.rally>=3: phase="击球"
		elif reply>=0:
			match g.foot_phase:
				g.FootPhase.WAIT: phase="对方击球 · 等待"
				g.FootPhase.SPLIT: phase="按 ↓ · 开合"
				g.FootPhase.TRAVEL: phase=("右脚蹬地" if auto_move else "左脚蹬地") if a.footwork.distance<.18 else "向接球点移动"
				g.FootPhase.PLANTED: phase="到位 · 架拍"
		elif auto_move and elapsed>53:
			phase="自动回中" if a.position.distance_to(g.BASE_MARK)>.01 else "回中完成"
		elif not auto_move and elapsed>=65: phase="按住 W 回动" if elapsed<186 else "松键停步"
		frames.append([pose,g.ball.p+offset,g.ball.v,phase])
		if g.rally>=3: break
	print("recovery ",auto_move," reply ",reply-start," frames ",frames.size()," hits ",g.rally)
	assert(g.rally==3)
	mark=reply-start
	return frames

func bake():
	var clips:=[]
	var names:Array=a.bones.keys()
	var rest:Quaternion=a.rest[a.bones["Grip"]].get_rotation_quaternion()
	for mode in range(-1,6):
		stationary=mode<0
		k=maxi(mode,0)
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
			if stationary:
				label=("左" if s<0 else "右")+"前场 原地伸拍"
			elif k==5:
				label=("正左" if s<0 else "正右")+" 平行启动"
			elif k==4:
				label="左后场 马来步头顶" if s<0 else "左后场 并步接交叉转身反手"
			else:
				label=("左" if s<0 else "右")+["前场 直接跨步","前场 并步","前场 交叉步","后场 反手转身" if s<0 else "后场 正手侧身"][k]
			clips.append({"name":label,"split":ceili(a.footwork.split_time/DT),"frames":frames,"impact":hit,"target":[target.x,target.y,target.z]})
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
		var ring=arena.reach_ring.duplicate()
		arena.add_child(ring)
		ring.scale=Vector3(a.reach_radius,1.,a.reach_radius)
		rings.append(ring)
	hud=Hud.new()
	root.add_child(hud)
	hud.draw.connect(overlay)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var quick:=OS.get_cmdline_user_args().has("--quick")
	var n:=0
	detail=OS.get_cmdline_user_args().has("--legs")
	if detail:
		await leg_preview(arena,quick)
		quit()
		return
	lateral=OS.get_cmdline_user_args().has("--lateral")
	if lateral:
		folder="res://build/lateral47"
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	for mode in ([5,5] if lateral else ([6] if OS.get_cmdline_user_args().has("--rally") else [-1,0,1,2,3,4,5])):
		stationary=mode<0
		k=maxi(mode,0)
		overhead=lateral and n>0
		info=[record_rally(true),record_rally(false)] if k==6 else [record(-1),record(1)]
		arena.cam.set_orthogonal([4.25,4.62,5.28,5.12,5.55,4.35,5.72][k],.05,60.)
		arena.cam.position=center+Vector3(0,5.85,7.6)
		if overhead:
			center.y=.50
			arena.cam.position=center+Vector3(0,8,3.0)
		arena.cam.look_at(center)
		var end:=100 if lateral else mini(info[0].size(),info[1].size())
		for tick in range(0,end,2 if quick else 1):
			# Slow the split and first push, then play the long retreat at half speed.
			if not lateral and not quick and k>=3 and tick>80 and tick%2:
				if k!=6 or tick<mark or tick>mark+136: continue
			j=tick
			if quick and j not in [10,22,38,54,68,90,110,132,mark-4,mark,mark+48]: continue
			for i in 2:
				var frame=info[i][j]
				frame[0].apply(players[i],frame[0],0.)
				rings[i].visible=k<3 or k==5
				if rings[i].visible: rings[i].position=frame[4]+Vector3.UP*.028
				balls[i].position=frame[1]
				balls[i].quaternion=Quaternion(Vector3.UP,-frame[2].normalized())
			hud.queue_redraw()
			await RenderingServer.frame_post_draw
			var name:="check%d-%d"%[mode,j] if quick else "%04d"%n
			root.get_texture().get_image().save_jpg(folder+"/"+name+".jpg",.96)
			n+=1
	quit()

# Change the view of one captured pose sequence. All body offsets
# and the shuttle receive the same rigid transform, with no retiming
# between bones. Show the normal speed before the side-on breakdown.
func leg_preview(arena,quick:bool):
	folder="res://build/legs47"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	players[1].hide()
	balls[1].hide()
	for ring in rings: ring.hide()
	for ring in [arena.ring,arena.reach_ring,arena.spot,arena.footprint]: ring.hide()
	var n:=0
	for mode in 4:
		k=mode
		var frames:=record(-1 if k==1 else 1)
		info=[frames]
		var origin:Vector3=frames[0][0].position
		var route:Vector3=frames[mark][0].position-origin
		var angle:=route.signed_angle_to(Vector3.RIGHT,Vector3.UP)+.19
		var view:=Basis(Vector3.UP,angle)
		var focus:=Vector3(.0,1.03 if k<3 else 1.31,3.55)
		var offset:=Vector3(-.47*route.length()-.48,0,3.55)
		if k==3: offset.x+=.55
		players[0].rotation.y=angle
		arena.cam.set_orthogonal([2.82,2.96,3.18,3.75][k],.05,60.)
		arena.cam.position=focus+Vector3(0,1.2,5.)
		arena.cam.look_at(focus)
		await RenderingServer.frame_post_draw
		for ring in [arena.ring,arena.reach_ring,arena.spot,arena.footprint]: ring.hide()
		for full in [true,false]:
			realtime=full
			if full and quick: continue
			for tick in range(0,frames.size(),4 if full else 1):
				if not full and k==3 and tick>175 and tick<389 and tick%3!=0: continue
				if quick and tick not in [10,21,32,40,48,55,62,71,86,95,110,122,mark-1,mark+34]: continue
				j=tick
				var frame=frames[j]
				frame[0].apply(players[0],frame[0],0.)
				players[0].position=offset+view*(frame[0].position-origin)
				balls[0].position=offset+view*(frame[1]-origin)
				balls[0].quaternion=Quaternion(Vector3.UP,-(view*frame[2]).normalized())
				hud.queue_redraw()
				await RenderingServer.frame_post_draw
				var name:="test%d-%d"%[k,j] if quick else "%04d"%n
				root.get_texture().get_image().save_jpg(folder+"/"+name+".jpg",.96)
				n+=1

func leg_overlay():
	var cam:Camera3D=g.arena.cam
	var p=players[0]
	var readout:=""
	for side in ["L","R"]:
		var coords:=PackedVector2Array()
		var points:=PackedVector3Array()
		for bone in ["Thigh","Calf","Shoe","Toe"]:
			var v:Vector3=p.rig.global_transform*p.rig.get_bone_global_pose(p.bones[bone+side]).origin
			points.append(v)
			coords.append(cam.unproject_position(v))
		var angle:=rad_to_deg((points[0]-points[1]).angle_to(points[2]-points[1]))
		if side=="R": readout="右膝夹角   %d°"%roundi(angle)
		if realtime: continue
		var tint:Color=hud.LIME if side=="R" else hud.CYAN
		hud.draw_polyline(coords,hud.INK,8.,true)
		hud.draw_polyline(coords,tint,4.,true)
		for pt in coords:
			hud.draw_circle(pt,7.,hud.INK,true,-1,true)
			hud.draw_circle(pt,4.5,tint,true,-1,true)
	hud.draw_rect(Rect2(0,0,1440,70),hud.INK)
	hud.draw_rect(Rect2(0,739,1440,71),hud.INK)
	hud.txt(35,47,"AERO   /   0.47",27,hud.LIME,true)
	hud.txt(720,46,["右前场     单步蹬跨","左前场     并步接弓步","右前场     交叉步上网","右后场     侧身后退"][k],28,hud.WHITE,false,true)
	var rate:="1.00x" if realtime else ("0.75x" if k==3 and j>175 and j<389 else "0.25x")
	hud.txt(1280,46,rate,25,hud.CYAN,true)
	hud.txt(35,785,"左腿",23,hud.CYAN)
	hud.txt(123,785,"右腿",23,hud.LIME)
	hud.txt(296,785,info[0][j][3],24,hud.WHITE)
	hud.txt(670,785,readout,23,hud.WHITE)
	hud.txt(985,785,"移动  %.2f m"%info[0][j][5],22,hud.WHITE)
	hud.txt(1255,785,"%04d ms"%roundi((j+1)*DT*1000),23,hud.CYAN,true)
	hud.draw_line(Vector2(0,739),Vector2(1440.*(j+1)/info[0].size(),739),hud.LIME,4.)

func overlay():
	if detail:
		leg_overlay()
		return
	var ink:=Color("061429")
	hud.draw_rect(Rect2(0,0,1440,69),ink)
	hud.draw_rect(Rect2(0,746,1440,64),ink)
	hud.draw_line(Vector2(720,76),Vector2(720,739),Color("c5eeff77"),2.)
	hud.txt(36,47,"AERO",29,hud.LIME,true)
	hud.txt(720,46,["01    圈内来球   /   原地伸拍" if stationary else "02    近距离   /   直接跨步","03    中距离   /   并步上网","04    远距离   /   交叉步上网","05    后场高球   /   转身与侧身","06    左后场   /   马来步头顶与转身反手","平行启动   /   斜俯视" if overhead else "07    两侧来球   /   平行启动","回动与再启动   /   对手击球后轻按方向键"][k],29,hud.WHITE,false,true)
	var fast:=k>=3 and j>80 and (k!=6 or j<mark or j>mark+136)
	hud.txt(1265,46,"0.125x" if lateral else ("0.5x" if fast else "0.25x"),24,hud.CYAN,true)
	for i in 2:
		var x:=720*i
		var label:String=(["左后场","右后场"] if k==3 else ["左前场","右前场"])[i]
		if k==4: label=["左后 · 近","左后 · 远"][i]
		if k==5: label=["正左方","正右方"][i]
		if k==6: label=["自动模式","手动模式"][i]
		hud.txt(x+32,787,label,25,hud.WHITE)
		hud.txt(x+360,787,info[i][j][3],25,hud.LIME,false,true)
		if k!=6:
			hud.txt(x+545,787,"移动 %.2f m"%info[i][j][5],21,hud.CYAN)
			continue
		hud.txt(x+550,787,"%+04d ms"%roundi(((j+1) if lateral else (j-mark))*1000.*DT),21,hud.CYAN,true)
