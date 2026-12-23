extends SceneTree
const F=preload("res://flight.gd")

func check_smash_decay()->int:
	# Sample equal flight distances, not equal time intervals. While the
	# shuttle is fast, each 2 m should retain about exp(-0.22 * 2) of speed.
	var b=F.shot(Vector3(.43,2.94,5.),F.SMASH,1,0.,0.,1.,true)
	var distance:=0.
	var speeds:Array[float]=[b.v.length()*3.6]
	while not (b.landed or b.hit_net) and b.elapsed<1.:
		var start:Vector3=b.p
		var speed:float=b.v.length()*3.6
		b.step()
		var segment:=start.distance_to(b.p)
		var target:=2.*speeds.size()
		if target<=8. and distance+segment>=target:
			speeds.append(lerpf(speed,b.v.length()*3.6,(target-distance)/segment))
		distance+=segment
	print("Jump smash at 0/2/4/6/8 m (km/h): ",speeds)
	if speeds.size()!=5 or not b.landed or absf(b.elapsed-.435)>.015 or absf(-b.p.z-5.25)>.10:
		push_error("Unexpected jump smash trajectory")
		return 1
	for i in range(1,speeds.size()):
		if absf(speeds[i]/speeds[i-1]-exp(-.22*2.))>.012:
			push_error("Unexpected drag at %d m"%(2*i))
			return 1
	return 0

func check_clears()->int:
	var origin:=Vector3(0.,2.4,5.2)
	var flat=F.shot(origin,F.FLAT_CLEAR,1,0.,0.,.4)
	var high=F.shot(origin,F.CLEAR,1,0.,0.,.5)
	if not is_equal_approx(rad_to_deg(asin(flat.v.normalized().y)),32.) or not is_equal_approx(rad_to_deg(asin(high.v.normalized().y)),48.):
		push_error("clear launch angles")
		return 1
	for shot in [flat,high]:
		while not (shot.landed or shot.hit_net) and shot.elapsed<5.: shot.step()
		print("Clear apex %.2f net %.2f depth %.2f time %.2f"%[shot.peak,shot.net_height,-shot.p.z,shot.elapsed])
	if not flat.landed or not high.landed or flat.hit_net or F.Court.singles_out(flat.p) or -flat.p.z<5.4 or flat.p.z>=high.p.z or flat.peak>=high.peak or flat.elapsed>=high.elapsed:
		push_error("a lighter flat clear should land deeper, lower and sooner")
		return 1
	for slot in [1,F.HIGH_CLEAR_SLOT]:
		if F.choose(slot,Vector3(0.,1.1,1.4),Vector3.DOWN)!=F.LIFT:
			push_error("front court J must still lift")
			return 1
	return 0

func _init():
	var errors:=check_smash_decay()+check_clears()
	for k in F.DATA.size():
		var a:=Vector3(.8,2.54,5.2)
		if k==F.DRIVE: a.y=1.95
		if k in [F.LIFT,F.NET,F.CROSS,F.KILL,F.BLOCK]: a.z=1.28
		if k in [F.LIFT,F.NET,F.CROSS,F.BLOCK]: a.y=1.05
		if k in [F.SERVE,F.SHORT]: a=Vector3(.5,1.09,3.0)
		var f=F.shot(a,k,1,0,0,.5)
		var b:Vector3=f.v
		var speed=-1
		while not (f.landed or f.hit_net) and f.elapsed<5:
			f.step()
			if f.elapsed>=.2 and speed<0: speed=roundi(f.v.length()*3.6)
		print("%s %d -> %d at 200ms | apex %.2f net %.2f depth %.2f time %.2f" % [F.NAMES[k],b.length()*3.6,speed,f.peak,f.net_height,-f.p.z,f.elapsed])
		if k==F.SMASH and (speed<0 or speed>b.length()*3.6*.45): errors+=1
		if k==F.CLEAR and f.peak<5.0: errors+=1
		if k==F.DROP and f.net_height>1.85: errors+=1
		if k in [F.SERVE,F.SHORT] and F.Court.service_out(f.p,1,0): errors+=1
		if k==F.SHORT and (f.net_height>1.75 or -f.p.z>2.5): errors+=1
		if k in [F.SERVE,F.LIFT] and (-f.p.z<5.4 or -f.p.z>6.3): errors+=1
		if not f.landed or f.p.z>=0 or F.Court.singles_out(f.p): errors+=1
	var near=Vector3(1.33,.75,.48)
	var lift=F.shot(near,F.LIFT,1,-.5,0,.5)
	while not (lift.landed or lift.hit_net) and lift.elapsed<5: lift.step()
	if not lift.landed or lift.p.z>=0: errors+=1
	print("Flight tests failed: ",errors)
	quit(errors)
