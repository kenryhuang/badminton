extends SceneTree
const F=preload("res://flight.gd")
var errors:=0

func check(ok:bool,label:String):
	if not ok:
		errors+=1
		if errors<=8: push_error(label)

func finish(f):
	while not (f.landed or f.hit_net) and f.elapsed<5.: f.step()
	return f

func _init():
	for kind in [F.SMASH,F.DRIVE,F.KILL,F.CLEAR,F.SERVE]:
		check(is_equal_approx(F.launch_speed(kind,.1)*3.6,100.),"10% launch "+F.NAMES[kind])
	for pair in [[0.,80.],[.1,100.],[.25,175.],[.5,300.],[.75,325.],[1.,350.]]:
		check(is_equal_approx(F.launch_speed(F.SMASH,pair[0])*3.6,pair[1]),"smash curve "+str(pair[0]))
	var samples:=0
	for k in F.DATA.size():
		var p:=Vector3(.8,2.4,4.5)
		if k in [F.LIFT,F.NET,F.CROSS,F.BLOCK]: p=Vector3(.5,1.05,1.28)
		if k==F.KILL: p.z=1.28
		if k>=F.SERVE: p=Vector3(.5,1.09,3.)
		for x in [-1.,0.,1.]:
			for d in [-1.,0.,1.]:
				var previous:=0.
				var unit:Vector3=F.shot(p,k,1,x,d,0.).v.normalized()
				for level in [0.,.1,.25,.5,.75,1.]:
					var v:Vector3=F.shot(p,k,1,x,d,level).v
					var other:Vector3=F.shot(Vector3(p.x,p.y,-p.z),k,-1,x,d,level).v
					check(v.z<0 and other.is_equal_approx(Vector3(v.x,v.y,-v.z)),"wrong court side")
					check(is_equal_approx(v.length(),F.launch_speed(k,level)),"aim changed speed")
					check(v.length()*3.6<=350.001,"launch cap "+F.NAMES[k])
					check(v.length()>previous,"non-increasing power "+F.NAMES[k])
					if k==F.DRIVE:
						check(is_equal_approx(atan2(v.x,-v.z),atan2(unit.x,-unit.z)),"drive changed yaw")
						if d==0: check(v.y<0.,"high drive should angle down")
					else: check(v.normalized().distance_to(unit)<.00001,"power changed direction")
					if k in [F.CLEAR,F.LIFT]: check(v.y>0,"upward stroke")
					if k in [F.DROP,F.SMASH,F.KILL]: check(v.y<0,"downward stroke")
					previous=v.length()
					samples+=1
	var low:=Vector3(0,1.15,4)
	for slot in [2,5]:
		check(F.choose(slot,low,Vector3.DOWN)==F.BLOCK,"low ball cannot be sliced downward")
	var origin:=Vector3(0,2.4,3.8)
	var light=finish(F.shot(origin,F.CLEAR,1,0,0,0.))
	var heavy=finish(F.shot(origin,F.CLEAR,1,0,0,1.))
	check(light.landed and heavy.landed and heavy.p.z<light.p.z-1.,"clear range")
	check(heavy.p.z< -6.7,"power should be able to overshoot")
	for height in [1.34,1.65,1.96]:
		for z in [2.7,4.,5.8]:
			for x in [-.9,0.,.9]:
				origin=Vector3(-.5,height,z)
				var net_x:float=origin.x+z*tan(deg_to_rad(F.bearing(origin,F.DRIVE,x)))
				for charge in [.1,.5,1.]:
					var drive=F.shot(origin,F.DRIVE,1,x,0.,charge)
					if height==1.65 and charge>=.5: check(absf(drive.v.normalized().y)<.04,"steep neutral drive")
					var gap:float=finish(drive).net_height-F.tape(net_x)
					check(gap>.04 and gap<.115,"drive tape clearance %.3f"%gap)
	origin=Vector3(0,1.34,3.8)
	check(finish(F.shot(origin,F.DRIVE,1,0,-1,.5)).hit_net,"player can still aim into net")
	check(finish(F.shot(origin,F.DRIVE,1,0,1,.5)).landed,"raised drive did not pass")
	print(samples," launch combinations per side")
	print("Power tests failed: ",errors)
	quit(mini(1,errors))
