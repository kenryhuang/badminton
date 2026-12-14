extends SceneTree
const F=preload("res://flight.gd")
func _init():
	var errors:=0
	for k in F.DATA.size():
		var a:=Vector3(.8,2.54,5.2)
		if k in [2,8]: a.y=1.34
		if k>=4: a.z=1.28
		if k in [4,5,6,8]: a.y=1.05
		if k in [9,10]: a=Vector3(.5,1.09,3.0)
		var previous:=0.0
		var results:=[]
		for level in [0.,.25,.50,.75,1.]:
			var b:=F.solve(a,k,1,-2 if k==6 else -.8,0,1,level)
			var f=F.new(a,b)
			while not (f.landed or f.hit_net) and f.elapsed<5: f.step()
			results.append("%.1f / %.2f"%[b.length()*3.6,-f.p.z])
			if not f.landed or f.p.z>=0 or f.p.z< -6.7 or b.length()<=previous:
				errors+=1
				print("Failed ",F.NAMES[k]," ",level," ",f.p)
			previous=b.length()
		print(F.NAMES[k]," ",results)
	print("Power tests failed: ",errors)
	quit(errors)
