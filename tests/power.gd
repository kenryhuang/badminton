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

func check_net_touch():
	var p:=Vector3(.5,1.05,1.5)
	check(F.choose(2,p,Vector3.DOWN)==F.NET,"front K should play a net shot")
	var touch=finish(F.shot(p,F.NET,1,0.,0.,.25))
	var gap:float=touch.net_height-F.tape(p.x)-.014
	check(touch.landed and gap>.02 and gap<.15,"light net shot clearance")
	check(-touch.p.z>.5 and -touch.p.z<2.1,"light net shot landed too short or deep")
	check(finish(F.shot(p,F.NET,1,0.,0.,0.)).landed,"tap at a normal contact hit the net")
	var near:=Vector3(.5,1.3,.5)
	check(is_equal_approx(F.contact_speed(near,F.NET,.1),F.launch_speed(F.NET,.1)),"close touch changed")
	for kind in [F.NET,F.CROSS]:
		var low:=Vector3(1.45,.30,2.10)
		check(finish(F.shot(low,kind,1,0.,0.,0.)).hit_net,"underhit low touch should still fail")
		for z in [.45,.80,1.10,1.40,1.70,2.10]:
			for y in [.30,.50,.75,1.05,1.25,1.45,1.65,1.90]:
				var origin:=Vector3(1.45,y,z)
				var previous:=0.
				var last_depth:=0.
				for q in [0.,.1,.2,.3,.5,.75,1.]:
					var f=F.shot(origin,kind,1,0.,0.,q)
					var speed:float=f.v.length()
					check(speed>previous,"stronger net shot lost speed")
					previous=speed
					finish(f)
					if q>=.1:
						check(f.landed and -f.p.z>last_depth,"net shot stalled or lost depth")
						last_depth=-f.p.z
				check(is_equal_approx(previous,F.launch_speed(kind,1.)),"net shot changed full power")

func check_slice():
	var high:=Vector3(.3,2.4,4.5)
	check(F.choose(2,high,Vector3.DOWN)==F.DROP,"K changed")
	check(F.choose(5,high,Vector3.DOWN)==F.SLICE,"O must slice")
	check(F.choose(5,Vector3(.3,2.4,1.8),Vector3.DOWN)==F.CROSS,"front O changed")
	for z in [2.2,3.5,5.2,6.5]:
		for y in [1.95,2.45,2.85]:
			for steer in [-.65,0.,.65]:
				var origin:=Vector3(-1.5*signf(steer),y,z)
				var last_depth:=INF
				var previous_launch:=0.
				var last_time:=INF
				var last_speed:=0.
				for q in [0.,.25,.5,.6,.75,1.]:
					var f=F.shot(origin,F.SLICE,1,steer,0.,q)
					check(f.v.length()>previous_launch,"stronger cut lost launch speed")
					previous_launch=f.v.length()
					while f.p.z>1. and f.elapsed<3. and not f.landed: f.step()
					var approach:float=Vector2(f.v.x,f.v.z).length()
					while f.net_height<0. and f.elapsed<3. and not f.landed: f.step()
					var at:float=f.elapsed
					var crossing:float=Vector2(f.v.x,f.v.z).length()
					finish(f)
					var tag:=" y %.2f z %.1f aim %.2f charge %.2f"%[y,z,steer,q]
					if q==1.:
						check(f.hit_net,"overhit slice auto-cleared"+tag)
						continue
					check(f.landed and f.net_height>1.55 and f.net_height<1.8,"slice clearance"+tag)
					check(-f.p.z<last_depth and -f.p.z>.35,"slice depth"+tag)
					check(f.elapsed-at<last_time and -f.v.y>last_speed,"slice drop rate"+tag)
					if q>=.5:
						var forward:float=Vector2(f.v.x,f.v.z).length()
						check(crossing<approach*.70,"slice braking started too late"+tag)
						check(forward<crossing*.65 and forward>-.20*f.v.y,"slice stalled or carried through"+tag)
					last_depth=-f.p.z
					last_time=f.elapsed-at
					last_speed=-f.v.y
					if z==5.2 and y==2.45 and steer==0.:
						print("Slice %.0f%% depth %.2f m, after tape %.3f s, down %.2f m/s"%[q*100,last_depth,last_time,last_speed])
	var controlled=finish(F.shot(high,F.SLICE,1,0.,0.,.6))
	var forced=finish(F.shot(high,F.SLICE,1,0.,0.,.9))
	var lifted=finish(F.shot(high,F.SLICE,1,0.,1.,.9))
	check(controlled.landed and -controlled.p.z<1.5,"medium slice lost its short finish")
	check(forced.hit_net and lifted.landed,"overhit slice ignored the racket angle")

func _init():
	check_net_touch()
	check_slice()
	for kind in [F.SMASH,F.DRIVE,F.KILL,F.CLEAR,F.FLAT_CLEAR,F.SERVE]:
		check(is_equal_approx(F.launch_speed(kind,.1)*3.6,100.),"10% launch "+F.NAMES[kind])
	for pair in [[0.,80.],[.1,100.],[.25,175.],[.5,300.],[.75,325.],[1.,350.]]:
		check(is_equal_approx(F.launch_speed(F.SMASH,pair[0])*3.6,pair[1]),"smash curve "+str(pair[0]))
	var samples:=0
	for k in F.DATA.size():
		var p:=Vector3(.8,2.4,4.5)
		if k in [F.LIFT,F.NET,F.CROSS,F.BLOCK]: p=Vector3(.5,1.05,1.28)
		if k==F.KILL: p.z=1.28
		if k==F.PUSH: p=Vector3(.5,1.62,2.7)
		if k==F.HIGH_LIFT: p=Vector3(.5,1.05,1.28)
		if k>=F.SERVE: p=Vector3(.5,1.09,3.)
		for x in [-1.,0.,1.]:
			for d in [-1.,0.,1.]:
				var previous:=0.
				var unit:Vector3=F.shot(p,k,1,x,d,0.).v.normalized()
				for level in [0.,.1,.25,.5,.75,1.]:
					var v:Vector3=F.shot(p,k,1,x,d,level).v
					var other:Vector3=F.shot(Vector3(p.x,p.y,-p.z),k,-1,x,d,level).v
					check(v.z<0 and other.is_equal_approx(Vector3(v.x,v.y,-v.z)),"wrong court side")
					check(is_equal_approx(v.length(),F.contact_speed(p,k,level)),"aim changed speed")
					check(v.length()*3.6<=350.001,"launch cap "+F.NAMES[k])
					check(v.length()>previous,"non-increasing power "+F.NAMES[k])
					if k in [F.DRIVE,F.SLICE,F.NET,F.CROSS,F.PUSH,F.HIGH_LIFT,F.LIFT]:
						check(is_equal_approx(atan2(v.x,-v.z),atan2(unit.x,-unit.z)),"charge changed yaw")
						if k==F.DRIVE and d==0: check(v.y<0.,"high drive should angle down")
					else: check(v.normalized().distance_to(unit)<.00001,"power changed direction")
					if k in [F.CLEAR,F.FLAT_CLEAR,F.LIFT,F.HIGH_LIFT]: check(v.y>0,"upward stroke")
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
