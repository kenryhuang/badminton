extends Node3D
const Court=preload("res://court.gd")
const BLUE=Color("31d8ff")
const LIME=Color("ccff48")
const INK=Color("0a1937")
var cam:Camera3D
var bird:Node3D
var ring:MeshInstance3D
var reach_ring:MeshInstance3D
var footprint:MeshInstance3D
var spot:MeshInstance3D
var path=[]
var traces=[]
var tail=[]
var font=SystemFont.new()
var side_labels:Array[Label3D]=[]
var hall:Node3D
var end_stand:=MeshInstance3D.new()
var venue_signs=[]
var venue_index:=0
var focus_y:=1.18

enum { BASELINE, CORNER, SIDELINE, OVERHEAD, FOLLOW }
const VIEW_NAMES:=["底线全场","斜后方","场边","俯视","球员跟拍"]
const VIEW_BUTTON:=Rect2(1114,605,150,44)
const COURT_ZOOM:=1.30
const BASE_FOV:=44.
# Fit both doubles corners between the side panels at the default zoom.
const BASELINE_EYE:=Vector3(0,6.8,15.45)
const BASELINE_FOCUS:=Vector3(0,1.1,0)

# Keep the three contexts independent. A replay or a drill must not
# change the player's preferred match camera between rallies.
class View:
	var mode:int
	var yaw:=0.
	var tilt:=0.
	var zoom:=1.
	func _init(initial:int):
		mode=initial
	func select(index:int):
		mode=index
		yaw=0.
		tilt=0.
		zoom=1.

var match_view:=View.new(BASELINE)
var drill_view:=View.new(BASELINE)
var replay_view:=View.new(SIDELINE)
var close_view:=View.new(FOLLOW)
var replay_focus:=Vector3.ZERO
var replay_height:=10.

func current_view(g)->View:
	if g.replay.active: return replay_view
	if ((g.showing_drill() or g.multi) and g.split_camera!=0) or (g.phase==g.READY and g.pose_view!=0):
		return close_view
	if g.multi or g.drill_number>0 or g.showing_drill(): return drill_view
	return match_view

func view_label(g)->String:
	var v:=current_view(g)
	if v.yaw!=0. or v.tilt!=0.: return "自由视角"
	if v==close_view:
		if g.pose_view!=0: return "持拍近景" if g.pose_view==1 else "持拍侧面"
		return "步伐近景" if g.split_camera==1 else "步伐俯视"
	return VIEW_NAMES[v.mode]

func view_button_rect(g)->Rect2:
	# Leave the far player's feet visible in the sideline replay.
	return Rect2(1274,551,136,44) if g.replay.active else VIEW_BUTTON

func rotate_view(g,delta:Vector2):
	var v:=current_view(g)
	v.yaw=wrapf(v.yaw-delta.x*.006,-PI,PI)
	v.tilt+=delta.y*.005

func camera_input(g,e:InputEvent)->bool:
	var v:=current_view(g)
	var press:bool=e is InputEventKey and e.pressed and not e.echo
	var click:bool=e is InputEventMouseButton and e.pressed
	if (press and e.keycode in [KEY_C,KEY_HOME]) or (click and e.button_index==MOUSE_BUTTON_LEFT and not g.panels_hidden() and view_button_rect(g).has_point(e.position)):
		if v==close_view:
			g.pose_view=0
			g.split_camera=0
			v=current_view(g)
		if press and e.keycode==KEY_HOME:
			v.select(SIDELINE if g.replay.active else BASELINE)
		else:
			v.select(posmod(v.mode+(-1 if e.shift_pressed else 1),VIEW_NAMES.size()))
	elif e is InputEventMouseMotion and (e.button_mask&MOUSE_BUTTON_MASK_RIGHT)!=0:
		rotate_view(g,e.relative)
	elif click and e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		var steps:float=e.factor if e.factor>0. else 1.
		v.zoom=clampf(v.zoom*pow(1.12,steps if e.button_index==MOUSE_BUTTON_WHEEL_UP else -steps),.68,3.2)
	else:
		return false
	place_camera(g)
	g.hud.queue_redraw()
	return true

func paint(c:Color,lit:=false)->StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.albedo_color=c
	if not lit: m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	if c.a<1: m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	return m

func mesh_at(shape:Mesh,pos:Vector3,c:Color)->MeshInstance3D:
	var n:=MeshInstance3D.new()
	n.mesh=shape
	n.material_override=paint(c)
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.position=pos
	add_child(n)
	return n

func bar(pos:Vector3,sz:Vector3,c:Color)->MeshInstance3D:
	var shape=BoxMesh.new()
	shape.size=sz
	return mesh_at(shape,pos,c)

func title(t:String,pos:Vector3,size:float,c:Color,rot:=0.0):
	var n=Label3D.new()
	n.font=font
	n.font_size=100
	n.pixel_size=size/100.0
	n.text=t
	n.modulate=c
	n.outline_size=0
	n.rotation.y=rot
	if absf(pos.x)>5.8: side_labels.append(n)
	n.position=pos
	n.alpha_cut=Label3D.ALPHA_CUT_DISCARD
	add_child(n)
	return n

func hoop(radius:float,w:float,c:Color):
	var shape=TorusMesh.new()
	shape.inner_radius=radius-w
	shape.outer_radius=radius+w
	shape.ring_segments=64
	shape.rings=48
	return mesh_at(shape,Vector3.ZERO,c)

# The original baseline is open for the broadcast camera. Reuse the
# opposite end's mesh surfaces when the orbit looks back towards it.
func build_end_stand():
	var source:Mesh=hall.get_node("Arena").mesh
	var end:=ArrayMesh.new()
	for i in source.get_surface_count():
		var mat:=source.surface_get_material(i)
		if mat.resource_name not in ["0C1834","142848","1C3D69","255180","1A3658","152E50","0F2244"]: continue
		end.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,source.surface_get_arrays(i))
		end.surface_set_material(end.get_surface_count()-1,mat)
	end_stand.mesh=end
	end_stand.rotation.y=PI
	end_stand.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	end_stand.visible=false
	hall.add_child(end_stand)

func _ready():
	font.font_names=["Bahnschrift","Arial","DejaVu Sans"]
	font.font_weight=800
	hall=preload("res://models/court.glb").instantiate()
	add_child(hall)
	build_end_stand()
	for i in hall.get_node("Court").mesh.get_surface_count():
		var mat=hall.get_node("Court").mesh.surface_get_material(i)
		if mat.resource_name=="0FA48D": mat.albedo_color=Color("0b8069")
		if mat.resource_name=="078C88": mat.albedo_color=Color("066a6c")
	hall.get_node("Arena").cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var env=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("09152c")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("dae8ff")
	env.ambient_light_energy=.39
	var world=WorldEnvironment.new()
	world.environment=env
	add_child(world)
	var sun=DirectionalLight3D.new()
	add_child(sun)
	sun.rotation_degrees=Vector3(-60,-35,0)
	sun.light_energy=.57
	sun.shadow_enabled=true
	sun.directional_shadow_max_distance=33
	sun.shadow_blur=1.5
	sun.shadow_opacity=.68
	var fill=DirectionalLight3D.new()
	add_child(fill)
	fill.rotation_degrees=Vector3(-32,140,0)
	fill.light_color=Color("94d8ff")
	fill.light_energy=.25
	cam=Camera3D.new()
	add_child(cam)
	cam.current=true
	cam.fov=BASE_FOV
	cam.position=BASELINE_EYE
	cam.look_at(BASELINE_FOCUS)
	# Contrasting architectural light strips and painted fascia
	for i in [-1,1]:
		bar(Vector3(i*5.852,.8,0),Vector3(.033,.04,18),BLUE)
		bar(Vector3(i*5.852,.06,0),Vector3(.033,.065,18),Color("1972c0"))
		for z in range(-7,10,4):
			title("A E R O   /   0 1" if z%8==1 else "///   FLIGHT",Vector3(i*5.84,.424,z),.38,Color("d6efff"),-i*PI/2)
		for j in range(4):
			bar(Vector3(i*(11.0-j*.62),4.1+j*1.22,0),Vector3(.085,.065,27),BLUE)
		for j in range(7):
			bar(Vector3(i*(4.6+j*1.3),5.8,-13.5),Vector3(.12,3.8,.13),Color("1972be")).rotation.z=-.45*i
		for j in range(2):
			venue_signs.append(title("///  AERO" if j else "FLIGHT  CLUB",Vector3(i*(1.44+j*2.99),.39,-8.945),.36,Color("d5edff") if j else BLUE))
		for j in range(8):
			bar(Vector3(i*(.34+j*.323),.81+j*.385,-9.57-j*.61),Vector3(.046,.041,.47),Color("298fca"))
	bar(Vector3(0,.79,-8.96),Vector3(11.8,.044,.04),BLUE)
	bar(Vector3(0,4.44,-13.59),Vector3(24,.12,.12),BLUE)
	# Keep the end sign below the score strip in the tighter crop.
	bar(Vector3(0,1.50,-9.31),Vector3(4.84,1.38,.10),INK)
	bar(Vector3(0,.83,-9.22),Vector3(4.83,.03,.018),BLUE)
	for j in range(3):
		bar(Vector3(-1.46+j*.20,1.54,-9.22),Vector3(.13,.595,.012),LIME).rotation.z=-.39
	title("A E R O",Vector3(.51,1.50,-9.20),.87,Color.WHITE)
	for i in [-1,1]:
		for j in range(3):
			bar(Vector3(i*(4.67+j*.193),.002,3.61),Vector3(.11,.01,.82),Color("518ebb")).rotation.y=-.38
		var n=title("AERO",Vector3(i*4.79,.003,2.56),.46,Color("518ebb"))
		n.rotation.x=-PI/2
	# Thin woven net with derivative-based filtering
	var net=QuadMesh.new()
	net.size=Vector2(2*Court.DOUBLES,Court.NET_DEPTH)
	net.subdivide_width=31
	var weave=mesh_at(net,Vector3(0,Court.CENTER-Court.NET_DEPTH*.5,0),INK)
	var sm=ShaderMaterial.new()
	sm.shader=Shader.new()
	sm.shader.code="""shader_type spatial;
render_mode unshaded,cull_disabled;
uniform float sag;
uniform float half_width;
void vertex(){
 float t=VERTEX.x/half_width;
 VERTEX.y+=sag*t*t;
}
void fragment(){
 vec2 p=UV*vec2(340.,42.);
 vec2 f=max(fwidth(p),vec2(0.001));
 vec2 a=1.-smoothstep(vec2(.0),f*.68+.04,abs(fract(p)-.5));
 a*=min(vec2(1.),.19/f);
 ALBEDO=vec3(.003,.014,.048);
 ALPHA=.075+.72*max(a.x,a.y);
}"""
	sm.set_shader_parameter("sag",Court.POST-Court.CENTER)
	sm.set_shader_parameter("half_width",Court.DOUBLES)
	weave.material_override=sm
	const WIDTH:=Court.DOUBLES*2./32
	for i in 32:
		var x:=(i-15.5)*WIDTH
		var h0:=Court.height(x-WIDTH*.5)
		var h1:=Court.height(x+WIDTH*.5)
		var y:=(h0+h1)*.5
		var slope:=atan2(h1-h0,WIDTH)
		bar(Vector3(x,y-Court.BAND*.5,0),Vector3(WIDTH,Court.BAND,.012),Color("effbff")).rotation.z=slope
		bar(Vector3(x,y-Court.NET_DEPTH+.004,0),Vector3(WIDTH,.008,.008),Color("94c3dd")).rotation.z=slope
	bird=preload("res://models/feather.glb").instantiate()
	add_child(bird)
	bird.scale=Vector3.ONE*2.18
	ring=hoop(preload("res://athlete.gd").INNER_RADIUS,.017,LIME)
	reach_ring=hoop(1.,.009,Color(.79,1.,.54,.72))
	spot=hoop(.245,.018,Color("ffe476"))
	footprint=hoop(.093,.068,Color(0,0.06,.14,.38))
	footprint.scale.y=.02
	for j in 44:
		var dot=SphereMesh.new()
		dot.radius=.027
		dot.height=.054
		dot.radial_segments=8
		dot.rings=4
		var m=mesh_at(dot,Vector3.ZERO,Color(.82,1,.42,.8) if j<12 else Color(.93,1,1,.73))
		if j<12: traces.append(m)
		else: path.append(m)

# Crop the original perspective without moving the eye or pitching the
# court. Keep more of the near side so the player's feet stay in frame.
func frame_court(fov:float,near_clip:float,zoom:float,mode:int,rise:float):
	var height:=2.*near_clip*tan(deg_to_rad(fov*.5))/(COURT_ZOOM*zoom)
	if mode==BASELINE:
		# Open up for a clear around the near baseline. Keeping the line
		# at 93% of the frame leaves room to see a shuttle land long.
		var headroom:=height*.16*maxf(0.,rise-.08)
		cam.set_frustum(height+headroom,Vector2(0,headroom*.43-height*.08),near_clip,4000.)
		return
	# The fixed corner camera needs headroom above the far baseline.
	var extra:=height*.11*maxf(0.,rise-1.5) if mode==CORNER else 0.
	cam.set_frustum(height+extra,Vector2(0,extra*.5-height*.055),near_clip,4000.)

# Rebuild the view from its anchor rather than incrementally rotating
# the camera. This also supports a paused replay and a planted drill.
func place_camera(g):
	var v:=current_view(g)
	var court_view:=v==match_view or v==drill_view
	# Use the broadcast camera's smoothed clear height, never a replay's
	# previous rally. Only back off the tighter presets for high shots.
	var rise:=maxf(0.,focus_y-1.1) if court_view else 0.
	var home:Vector3=g.players[0].position
	home.y=0.
	var focus:=BASELINE_FOCUS
	var offset:=BASELINE_EYE-focus
	var fov:=BASE_FOV
	var size:=0.
	var side:=false
	if v==close_view:
		if g.pose_view!=0:
			focus=home+Vector3(.06,.82,-.10)
			fov=36.
			offset=home+(Vector3(.25,2.02,3.57) if g.pose_view==1 else Vector3(3.76,1.47,.16))-focus
		else:
			var rear:bool=g.overhead_drill()
			var close_up:bool=g.split_camera==1
			focus=home+Vector3.UP*((1.69 if rear else .76) if close_up else .25)
			fov=49. if rear else 36.
			offset=home+(Vector3(0,2.45,4.15 if rear else 3.30) if close_up else Vector3(0,4.4,.12))-focus
	elif v.mode==CORNER:
		focus=Vector3(0,1.58,0)
		offset=Vector3(9.65,8.5,14.78)
		fov=46.
	elif v.mode==SIDELINE:
		side=true
		# Open up above the net while keeping the floor in frame.
		var extra:=maxf(0.,rise-2.5)*1.4
		focus=replay_focus if g.replay.active else Vector3(0,3.55+extra*.5,0)
		offset=Vector3(15.,3.45,0)
		size=replay_height if g.replay.active else 12.35/COURT_ZOOM+extra
	elif v.mode==OVERHEAD:
		focus=Vector3(0,1.,0)
		offset=Vector3(1.6,19.,0)
		size=12.1/COURT_ZOOM if court_view else 12.1
	elif v.mode==FOLLOW:
		var lift:=minf(rise*.84,4.5)
		focus=home+Vector3(0,1.36+lift,-.35)
		offset=Vector3(0,1.08 if court_view else 1.32,4.7+lift*2.5+2.75*smoothstep(.08,.72,lift))
		fov=46.+lift*2.
	elif g.replay.active:
		focus=Vector3(0,1.48,0)
		offset=Vector3(0,4.25,14.4)
	if v.yaw!=0. or v.tilt!=0.:
		var elevation:=asin(offset.normalized().y)
		v.tilt=clampf(v.tilt,deg_to_rad(2.)-elevation,deg_to_rad(89.)-elevation)
		var yaw:=atan2(offset.x,offset.z)+v.yaw
		offset=Vector3.BACK.rotated(Vector3.RIGHT,-elevation-v.tilt).rotated(Vector3.UP,yaw)*offset.length()
	cam.position=focus+offset
	cam.look_at(focus)
	# Cut away the near stands when looking across the court.
	var near_clip:=.05
	if v.mode in [CORNER,SIDELINE,OVERHEAD] or v.yaw!=0. or v.tilt!=0.:
		var ceiling:=maxf(8.25,g.ball.p.y+.25) if court_view else 8.25
		var extents:=Vector3(3.75,maxf(3.9,ceiling-focus.y),7.75) if v.mode!=FOLLOW else Vector3(1.95,2.05,1.95)
		near_clip=maxf(.05,offset.length()-offset.normalized().abs().dot(extents))
	if size>0.:
		cam.set_orthogonal(size/v.zoom,near_clip,60.)
	elif court_view:
		frame_court(fov,near_clip,v.zoom,v.mode,rise)
	else:
		if v.zoom!=1.: fov=rad_to_deg(2.*atan(tan(deg_to_rad(fov*.5))/v.zoom))
		cam.set_perspective(fov,near_clip,4000.)
	end_stand.visible=cam.position.z<-.1
	for label in side_labels: label.visible=not (side or g.replay.active)

func update_view(game,dt:float):
	var p:Vector3=game.ball.p
	var v:Vector3=game.ball.v
	var view:=1.1
	if game.phase==1:
		# Anticipate the apex without moving the baseline as the player runs.
		var top:float=maxf(p.y,game.apex-.5) if v.y>0 else p.y
		view+=maxf(0,top-3.45)*.76
	focus_y=lerpf(focus_y,view,1-exp(-dt*5.6))
	place_camera(game)
	bird.position=p
	if v.length()>.1:
		bird.quaternion=Quaternion(Vector3.UP,-v.normalized())
	else: bird.rotation=Vector3.ZERO
	var center:Vector3=game.players[0].reach_center()
	ring.visible=game.player_guide
	ring.position=Vector3(center.x,.028,center.z)
	reach_ring.visible=ring.visible
	if reach_ring.visible:
		var radius:float=game.players[0].reach_radius
		reach_ring.scale=Vector3(radius,1.,radius)
		reach_ring.position=ring.position
	spot.visible=game.phase==1 and game.guide and not (game.receiver==0 and game.reading_return)
	spot.position=Vector3(game.landing.x,.028,game.landing.z)
	footprint.visible=not game.split_only or game.guide
	footprint.position=Vector3(p.x,.017,p.z)
	for j in traces.size():
		var n=traces[j]
		n.visible=game.guide and j<tail.size() and game.phase==1
		if n.visible:
			n.position=tail[j]
			n.scale=Vector3.ONE*(1.43-.102*j)
	for j in path.size():
		path[j].visible=spot.visible and j<game.prediction.size()
		if path[j].visible: path[j].position=game.prediction[j]


# Look along the width of the court. From +X, the player attacks left to right.
func prepare_replay(frames:Array):
	# Fit the recorded arc in camera space, leaving the scoreboard and
	# timeline clear even on a high lift or an opponent's long return.
	var offset:=Vector3(15.,3.45,0)
	var up:=Vector3(-offset.y,offset.x,0).normalized()
	var left:=-7.1
	var right:=7.1
	var low:=-.80
	var high:=3.6
	for frame in frames:
		var y:=up.dot(frame.point)
		low=minf(low,y)
		high=maxf(high,y)
		left=minf(left,frame.point.z)
		right=maxf(right,frame.point.z)
	var height:=maxf((right-left+1.4)*9./16.,(high-low)/.68)
	var center:=maxf(low+height*.29,high-height*.35)
	replay_focus=Vector3(0,center/up.y,(left+right)*.5)
	replay_height=height
	ring.visible=false
	reach_ring.visible=false
	spot.visible=false
	for dot in path: dot.visible=false
	for dot in traces: dot.visible=false

func show_replay(p:Vector3,v:Vector3):
	bird.position=p
	bird.quaternion=Quaternion(Vector3.UP,-v.normalized()) if v.length()>.1 else Quaternion.IDENTITY
	footprint.position=Vector3(p.x,.017,p.z)

func end_replay(game):
	update_view(game,0.)


const SURFACES:=[
	["0b8069","066a6c","1a4776","31d8ff","214371","HANGZHOU"],
	["1954b1","143e90","0c2244","4ae3ff","12648c","TOKYO"],
	["844194","5b337a","341e49","ffb759","813c63","PARIS"]]

func set_venue(index:int,opposite:=false):
	venue_index=index
	var colors:Array=SURFACES[index]
	for m in [hall.get_node("Court"),hall.get_node("Arena"),end_stand]:
		for i in m.mesh.get_surface_count():
			var source=m.mesh.surface_get_material(i)
			var k:String=source.resource_name
			var slot:=["0FA48D","078C88","1A4776"].find(k)
			if slot<0 and k in ["214371","284E83","1C3D69","255180"]: slot=4
			if slot<0: continue
			var mat=source.duplicate()
			mat.albedo_color=Color(colors[slot])
			m.set_surface_override_material(i,mat)
	for child in get_children():
		if child is MeshInstance3D and child.material_override is StandardMaterial3D:
			var mat=child.material_override
			if not mat.has_meta("strip") and mat.albedo_color.is_equal_approx(BLUE): mat.set_meta("strip",true)
			if mat.has_meta("strip"): mat.albedo_color=Color(colors[3])
	for j in venue_signs.size():
		venue_signs[j].text=("///  AERO" if j%2 else colors[5]) + ("  B" if opposite else "  A")
		venue_signs[j].modulate=Color(colors[3]) if j%2==0 else Color.WHITE
	# Change court ends without flipping the active view.
	hall.get_node("Court").rotation.y=PI if opposite else 0.
