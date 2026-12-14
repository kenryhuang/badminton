extends SceneTree
const Court=preload("res://court.gd")
const F=preload("res://flight.gd")
var errors:=0
func check(ok:bool,msg:String):
	if not ok:
		errors+=1
		push_error(msg)

func check_edges(mesh:Mesh,material:String,axis:int,expected:Array):
	var actual:=[]
	for i in mesh.get_surface_count():
		if mesh.surface_get_material(i).resource_name!=material: continue
		for p in mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
			if material=="F3FBFF" and axis!=1 and p.y>.01: continue
			var mm:=roundi(absf(p[axis])*1000)
			if mm not in actual: actual.append(mm)
	actual.sort()
	print(material," axis ",axis," mm ",actual)
	check(actual==expected,"incorrect court geometry "+material)

func _init():
	var scene=preload("res://models/court.glb").instantiate()
	var mesh:Mesh=scene.get_node("Court").mesh
	check_edges(mesh,"F3FBFF",0,[20,2550,2590,3010,3050])
	check_edges(mesh,"F3FBFF",2,[1980,2020,5900,5940,6660,6700])
	var post_top:=0.
	for i in mesh.get_surface_count():
		if mesh.surface_get_material(i).resource_name=="F3FBFF":
			for p in mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
				post_top=maxf(post_top,p.y)
	check(absf(post_top-1.55)<.0001,"net post height")
	for side in [-1.,1.]:
		check(not Court.singles_out(Vector3(2.59*side,0,6.70*side)),"corner counts as in")
		check(Court.singles_out(Vector3(2.591*side,0,0)),"outside singles sideline")
		check(Court.singles_out(Vector3(0,0,6.701*side)),"outside baseline")
		check(is_equal_approx(F.tape(3.05*side),1.55),"sideline net height")
	check(is_equal_approx(F.tape(0),1.524),"net height")
	scene.free()
	print("Court tests failed: ",errors)
	quit(mini(1,errors))
