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
var venue_signs=[]
var venue_index:=0
var cam_z:=12.02
var focus_y:=1.18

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

func _ready():
	font.font_names=["Bahnschrift","Arial","DejaVu Sans"]
	font.font_weight=800
	hall=preload("res://models/court.glb").instantiate()
	add_child(hall)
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
	cam.fov=44
	cam.position=Vector3(0,4.85,cam_z)
	cam.look_at(Vector3(0,focus_y,0))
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
	bar(Vector3(0,3.29,-11.73),Vector3(7.93,2.25,.17),INK)
	bar(Vector3(0,2.19,-11.58),Vector3(7.92,.049,.03),BLUE)
	for j in range(3):
		bar(Vector3(-2.39+j*.327,3.36,-11.59),Vector3(.214,.976,.019),LIME).rotation.z=-.39
	title("A E R O",Vector3(.84,3.29,-11.55),1.43,Color.WHITE)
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
	ring=hoop(.46,.017,LIME)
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

func update_view(game,dt:float):
	var p:Vector3=game.ball.p
	var v:Vector3=game.ball.v
	var home:Vector3=game.players[0].position
	var view:=1.1
	var distance:=12.02+maxf(home.z-3.95,0)*1.34
	if game.phase==1:
		# Pull back early for high clears, keeping near baseline and apex in view.
		var top:float=maxf(p.y,game.apex-.5) if v.y>0 else p.y
		view+=maxf(0,top-3.45)*.76
		distance+=maxf(0,top-3.8)*1.58
	cam_z=lerpf(cam_z,distance,1-exp(-dt*4.8))
	focus_y=lerpf(focus_y,view,1-exp(-dt*5.6))
	cam.position=Vector3(0,4.85+(cam_z-12.02)*.09,cam_z)
	cam.look_at(Vector3(0,focus_y,0))
	if game.phase==0 and game.pose_view!=0:
		cam.fov=36
		cam.position=home+(Vector3(.25,2.02,3.57) if game.pose_view==1 else Vector3(3.76,1.47,.16))
		cam.look_at(home+Vector3(.06,.82,-.10))
	else:
		cam.fov=44
	if game.showing_drill() and game.split_camera!=0:
		if game.overhead_drill(): home.y=0.
		cam.fov=49. if game.overhead_drill() else 36.
		cam.position=home+(Vector3(.0,2.45,3.30) if game.split_camera==1 else Vector3(0.,4.4,.12))
		if game.overhead_drill() and game.split_camera==1: cam.position.z+=.85
		var target_y:=1.69 if game.overhead_drill() else .76
		cam.look_at(home+Vector3.UP*(target_y if game.split_camera==1 else .25))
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
	spot.visible=game.phase==1 and game.guide
	spot.position=Vector3(game.landing.x,.028,game.landing.z)
	footprint.position=Vector3(p.x,.017,p.z)
	for j in traces.size():
		var n=traces[j]
		n.visible=game.guide and j<tail.size() and game.phase==1
		if n.visible:
			n.position=tail[j]
			n.scale=Vector3.ONE*(1.43-.102*j)
	for j in path.size():
		path[j].visible=game.guide and game.phase==1 and j<game.prediction.size()
		if path[j].visible: path[j].position=game.prediction[j]


# Look along the width of the court. From +X, the player attacks left to right.
func begin_side_view(frames:Array):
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
	var focus:=Vector3(0,center/up.y,(left+right)*.5)
	cam.position=focus+offset
	cam.look_at(focus)
	# Clip the seats and fascia between the sideline and the camera.
	cam.set_orthogonal(height,10.1,60.)
	for label in side_labels: label.visible=false
	ring.visible=false
	reach_ring.visible=false
	spot.visible=false
	for dot in path: dot.visible=false
	for dot in traces: dot.visible=false

func show_replay(p:Vector3,v:Vector3):
	bird.position=p
	bird.quaternion=Quaternion(Vector3.UP,-v.normalized()) if v.length()>.1 else Quaternion.IDENTITY
	footprint.position=Vector3(p.x,.017,p.z)

func end_side_view(game):
	cam.set_perspective(44.,.05,4000.)
	for label in side_labels: label.visible=true
	update_view(game,0.)


const SURFACES:=[
	["0b8069","066a6c","1a4776","31d8ff","214371","HANGZHOU"],
	["1954b1","143e90","0c2244","4ae3ff","12648c","TOKYO"],
	["844194","5b337a","341e49","ffb759","813c63","PARIS"]]

func set_venue(index:int,opposite:=false):
	venue_index=index
	var colors:Array=SURFACES[index]
	for m in [hall.get_node("Court"),hall.get_node("Arena")]:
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
	# The follow camera stays behind the player. Reverse the floor markings
	# but keep the open end of the stands behind the camera.
	hall.get_node("Court").rotation.y=PI if opposite else 0.
