extends SceneTree
const Player=preload("res://athlete.gd")
const F=preload("res://flight.gd")
const S=preload("res://stroke.gd")
const DT:=1./120.
var errors:=0

func check(ok:bool,label:String):
	if not ok:
		errors+=1
		if errors<10: push_error(label)

func _initialize(): call_deferred("run")

func run():
	var a:=Player.new(1)
	root.add_child(a)
	a.position=Vector3(0,0,4)
	for h in [1,-1]:
		a.reset_motion()
		var p:=a.to_global(Vector3(h*.47,2.39,-.51))
		var out:=F.direction(p,F.SMASH,1,0,0)
		var last:=Basis.IDENTITY
		var peak:=0.
		var elbow:=Vector3.ZERO
		var hand:=Vector3.ZERO
		var head:=Vector3.ZERO
		var start:=Vector3.ZERO
		var previous_tip:=Vector3.ZERO
		var drift:=0.
		var angles:=[]
		var angle_pre:=0.
		var max_step:=0.
		var speed_at_hit:=0.
		for j in range(-74,67):
			if j<0: a.prepare(p,h,-j*DT,F.SMASH,.7,true,out)
			if j==0: a.strike(p,h,F.SMASH,.7,out)
			a.pose(DT)
			var s:=a.rig.get_bone_global_pose(a.bones["ArmR"]).origin
			var lower:=a.rig.get_bone_global_pose(a.bones["WristR"])
			var e:=lower.origin
			var grip:=a.rig.get_bone_global_pose(a.bones["Grip"])
			var w:=grip.origin
			var r:=grip*Vector3(0,S.LENGTH,0)
			var bend:=rad_to_deg((s-e).angle_to(w-e))
			var wrist:=rad_to_deg((e-w).angle_to(r-w))
			check(absf(r.distance_to(w)-S.LENGTH)<.0001,"racket changed radius")
			if j in [-24,-13,-6,0,24]: angles.append("%d/%d"%[roundi(bend),roundi(wrist)])
			if j>=-23:
				var angle:=last.get_rotation_quaternion().angle_to(lower.basis.get_rotation_quaternion())
				max_step=maxf(max_step,rad_to_deg(angle))
			last=lower.basis
			if j==-24: start=e
			if j==-13:
				check(r.y<w.y and e.y>start.y+.20,"racket drop must follow elbow lift")
				check(bend>=75 and bend<=110,"backswing elbow")
			if j==-6:
				elbow=e
				angle_pre=bend
				if h>0:
					check(r.z>w.z+.35 and r.y<w.y,"racket should trail during extension")
					check(r.x<w.x+.30,"racket swung out to the side")
				else: check(a.last_twist*h<-.8,"backhand not loaded")
			if j==-4 and h>0:
				check(bend>140. and absf(r.y-w.y)<.09 and r.z>w.z+.45,"hand must lead a trailing, level shaft")
			if j==-2 and h>0:
				check(bend>150. and r.z>w.z+.29,"elbow must open before the racket catches up")
				hand=w
			if h>0 and j>=-2 and j<=1:
				check(r.z<previous_tip.z and r.x<previous_tip.x+.01,"racket doubled back at contact")
			if j>=-6 and j<=0:
				drift=maxf(drift,e.distance_to(elbow))
				peak=maxf(peak,r.distance_to(previous_tip)/DT)
			if j==0:
				speed_at_hit=r.distance_to(previous_tip)/DT
				check(r.distance_to(a.to_local(p))<.0005,"contact")
				check(bend>155 and bend<168 and wrist>140 and wrist<155,"high impact angles")
				check(bend>angle_pre+22 and drift<.015,"elbow translation during release")
				check(h*grip.basis.z.dot(-out)>.95,"face at contact")
				if h>0: check(w.distance_to(hand)<.035,"grip did not brake before impact")
				hand=w
				head=r
			if j==3:
				check(a.last_twist*h>.25,"wrong rotation after contact")
				if h<0: check(w.distance_to(hand)<.075 and r.distance_to(head)>.12,"backhand punch")
			if j==24 and h>0: check(w.x<0 and r.y<1.4,"forehand cross-body finish")
			previous_tip=r
		check(max_step<42,"forearm flipped")
		check(speed_at_hit>=peak-.1,"racket speed peaked early")
		print("hand ",h," angles ",angles," elbow drift %.2f mm, forearm max step %.2f deg, impact %.1f m/s"%[drift*1000,max_step,speed_at_hit])
	a.free()
	print("Swing tests failed: ",errors)
	quit(mini(1,errors))
