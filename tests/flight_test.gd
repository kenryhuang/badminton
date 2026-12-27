extends SceneTree
const F=preload("res://flight.gd")

func check_smash_decay()->int:
	# Sample equal flight distances, not equal time intervals. While the
	# shuttle is fast, each 2 m should retain about exp(-K * 2) of speed.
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
	if speeds.size()!=5 or not b.landed or absf(b.elapsed-.50)>.02 or absf(-b.p.z-5.16)>.10:
		push_error("Unexpected jump smash trajectory")
		return 1
	for i in range(1,speeds.size()):
		if absf(speeds[i]/speeds[i-1]-exp(-F.K*2.))>.012:
			push_error("Unexpected drag at %d m"%(2*i))
			return 1
	return 0

func check_clears()->int:
	var origin:=Vector3(0.,2.4,5.2)
	var flat=F.shot(origin,F.FLAT_CLEAR,1,0.,0.,.4)
	var high=F.shot(origin,F.CLEAR,1,0.,0.,.5)
	if not is_equal_approx(rad_to_deg(asin(flat.v.normalized().y)),31.) or not is_equal_approx(rad_to_deg(asin(high.v.normalized().y)),46.5):
		push_error("clear launch angles")
		return 1
	for shot in [flat,high]:
		while not (shot.landed or shot.hit_net) and shot.elapsed<5.: shot.step()
		print("Clear apex %.2f net %.2f depth %.2f time %.2f"%[shot.peak,shot.net_height,-shot.p.z,shot.elapsed])
	if not flat.landed or not high.landed or flat.hit_net or F.Court.singles_out(flat.p) or -flat.p.z<5.4 or flat.p.z>=high.p.z or flat.peak>=high.peak or flat.elapsed>=high.elapsed:
		push_error("a lighter flat clear should land deeper, lower and sooner")
		return 1
	for side in [-1,1]:
		for sample in [[1.97,1.2,F.LIFT],[1.97,1.55,F.LIFT],[1.99,1.2,F.LIFT],[1.99,1.55,F.PUSH],
				[3.1,1.85,F.PUSH],[3.1,2.1,F.FLAT_CLEAR],[3.66,1.55,F.FLAT_CLEAR],[5.,2.3,F.FLAT_CLEAR]]:
			var p:=Vector3(0.,sample[1],side*sample[0])
			var expected:=F.CLEAR if p.y>1.80 else F.HIGH_LIFT
			if F.choose(1,p,Vector3.DOWN)!=sample[2] or F.choose(F.HIGH_CLEAR_SLOT,p,Vector3.DOWN)!=expected:
				push_error("wrong J or Shift+J stroke at "+str(p))
				return 1
	var lift=F.shot(Vector3(0.,1.05,1.28),F.HIGH_LIFT,1,0.,0.,.5)
	while not (lift.landed or lift.hit_net) and lift.elapsed<5.: lift.step()
	if not lift.landed or -lift.p.z<5.4 or F.Court.singles_out(lift.p) or lift.peak<high.peak-.5:
		push_error("low Shift+J should rise like a rear court clear")
		return 1
	return 0

# BV1u64y1V792, 30 fps. Mirror the far player onto +Z. These are neutral
# racket inputs, without stamina/stance modifiers. Compare time at the
# receiver's depth, not the later, hypothetical landing of a returned ball.
static func match_samples()->Array:
	# Timestamp, origin, stroke, aim, depth, power, receiving depth (0 = floor),
	# estimated net km/h, flight seconds, endpoint height, free landing depth.
	return [
		["18.68",Vector3(.37,1.29,.95),F.CROSS,0.,1.,.20,1.11,12.,.83,1.09,1.43],
		["19.51",Vector3(-2.05,1.03,1.07),F.LIFT,.95,.21,.56,5.60,70.,1.47,3.07,6.15],
		["20.98",Vector3(1.32,3.09,5.55),F.SMASH,.35,0.,1.,0.,88.,.65,.02,5.32],
		["25.83",Vector3(1.82,2.17,4.98),F.DRIVE,-1.,1.,.46,3.23,49.,.62,.98,4.24],
		["31.11",Vector3(-1.76,2.49,4.89),F.SMASH,-.16,1.,.29,3.11,58.,.48,1.09,4.65],
		["34.62",Vector3(1.65,1.89,5.22),F.FLAT_CLEAR,-1.,1.,.75,5.26,54.,1.08,2.63,6.51],
		["35.70",Vector3(-1.86,2.57,5.50),F.SMASH,-.09,1.,.31,2.53,53.,.45,1.25,4.47],
		["54.95",Vector3(-.26,1.14,2.23),F.SHORT,0.,1.,.10,1.20,17.,.67,1.36,2.13],
		["56.74",Vector3(2.20,2.46,4.80),F.DROP,-.16,1.,.12,1.35,20.,.80,.92,1.85],
		["64.55",Vector3(-.26,1.10,1.47),F.LIFT,.61,1.,.33,5.53,57.,1.07,1.75,6.40],
	]

func check_match_samples()->int:
	var errors:=0
	for row in match_samples():
		var b=F.shot(row[1],row[2],1,row[3],row[4],row[5],row[6]==0.)
		var launch:float=b.v.length()*3.6
		var crossing:=-1.
		var time:=-1.
		var height:=0.
		while not (b.landed or b.hit_net) and b.elapsed<4.:
			var p:Vector3=b.p
			var v:Vector3=b.v
			b.step()
			if p.z>0. and b.p.z<=0.:
				crossing=v.lerp(b.v,inverse_lerp(p.z,b.p.z,0.)).length()*3.6
			if row[6]>0. and p.z> -row[6] and b.p.z<= -row[6]:
				var fraction:=inverse_lerp(p.z,b.p.z,-row[6])
				time=b.elapsed-F.DT*(1.-fraction)
				height=lerpf(p.y,b.p.y,fraction)
		if row[6]==0.:
			time=b.elapsed
			height=b.p.y
		print("%s %s %.1f -> %.1f km/h | endpoint %.3fs h%.2f | floor %.3fs x%.2f depth %.2f"%
			[row[0],F.NAMES[row[2]],launch,crossing,time,height,b.elapsed,b.p.x,-b.p.z])
		if not b.landed or F.Court.singles_out(b.p) or absf(b.p.z+row[10])>.20 or absf(crossing-row[7])>4. or absf(time-row[8])>.075 or absf(height-row[9])>.31:
			push_error("Flight outside calibration window at "+row[0])
			errors+=1
	return errors

func _init():
	var errors:=check_smash_decay()+check_clears()+check_match_samples()
	if not is_equal_approx(F.K,.245): errors+=1
	for k in F.DATA.size():
		var a:=Vector3(.8,2.54,5.2)
		if k==F.DRIVE: a.y=1.95
		if k in [F.LIFT,F.NET,F.CROSS,F.KILL,F.BLOCK]: a.z=1.28
		if k in [F.LIFT,F.NET,F.CROSS,F.BLOCK]: a.y=1.05
		if k==F.PUSH: a=Vector3(.5,1.62,2.7)
		if k==F.HIGH_LIFT: a=Vector3(.5,1.05,1.28)
		if k in [F.SERVE,F.SHORT]: a=Vector3(.5,1.09,3.0)
		var f=F.shot(a,k,1,0,0,.5)
		var b:Vector3=f.v
		var net_speed:=-1.
		while not (f.landed or f.hit_net) and f.elapsed<5:
			var z:float=f.p.z
			var v:Vector3=f.v
			f.step()
			if z>0. and f.p.z<=0.: net_speed=v.lerp(f.v,inverse_lerp(z,f.p.z,0.)).length()*3.6
		print("%s %.1f -> %.1f km/h at net | apex %.2f net %.2f depth %.2f time %.2f" % [F.NAMES[k],b.length()*3.6,net_speed,f.peak,f.net_height,-f.p.z,f.elapsed])
		if net_speed<=0. or (k==F.SMASH and net_speed>b.length()*3.6*.45): errors+=1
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
