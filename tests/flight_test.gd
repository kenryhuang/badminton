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
		var b:=F.solve(a,k,1,-2 if k==6 else -.8,0,1)
		var f=F.new(a,b)
		var speed=-1
		while not (f.landed or f.hit_net) and f.elapsed<5:
			f.step()
			if f.elapsed>=.2 and speed<0: speed=roundi(f.v.length()*3.6)
		print("%s %d -> %d at 200ms | apex %.2f net %.2f depth %.2f time %.2f" % [F.NAMES[k],b.length()*3.6,speed,f.peak,f.net_height,-f.p.z,f.elapsed])
		if k==F.SMASH and (speed<0 or speed>b.length()*3.6*.45): errors+=1
		if k==F.CLEAR and f.peak<5.0: errors+=1
		if k==F.DROP and f.net_height>1.85: errors+=1
		if not f.landed or f.p.z>=0 or absf(f.p.z)>6.7 or absf(f.p.x)>2.59: errors+=1
	var near=Vector3(1.33,.75,.48)
	var lift=F.new(near,F.solve(near,F.LIFT,1,-1,0,1))
	while not (lift.landed or lift.hit_net) and lift.elapsed<5: lift.step()
	if not lift.landed or lift.p.z>=0: errors+=1
	print("Flight tests failed: ",errors)
	quit(errors)
