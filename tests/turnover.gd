extends SceneTree
const P=preload("res://athlete.gd")
const F=preload("res://flight.gd")
const DT:=1./240.
var errors:=0

func _initialize(): call_deferred("run")

func check(ok:bool,label:String):
	if not ok:
		errors+=1
		if errors<12: push_error(label)

func run():
	var a:=P.new(1)
	root.add_child(a)
	a.position=Vector3(0.,0.,3.)
	for h in [1,-1]:
		for kind in [F.DRIVE,F.CLEAR,F.SMASH,F.DROP,F.SLICE,F.LIFT,F.NET,F.BLOCK,F.KILL]:
			var p:=Vector3(h*.47,2.37,-.51)
			if kind==F.DRIVE: p=Vector3(h*1.12,1.37,-.19)
			if kind in [F.NET,F.BLOCK,F.LIFT]: p=Vector3(h*.62,.93,-.84)
			if kind==F.KILL: p=Vector3(h*.56,1.94,-.82)
			var target:=a.to_global(p)
			var out:=F.direction(target,kind,1,0.,0.)
			a.reset_motion()
			a.serving=false
			var ref_e:=Vector3.ZERO
			var ref_s:=Vector3.ZERO
			var ref_w:=Vector3.ZERO
			var ref_b:=Basis.IDENTITY
			var prev:=Basis.IDENTITY
			var drift:=0.
			var shift:=0.
			var slip:=0.
			var post:=0.
			var spin:=0.
			var after:=0.
			var peak:=0.
			var wrist_shift:=0.
			var brake_at:=0.
			var returned:=0.
			for j in range(-96,16):
				if j<0: a.prepare(target,h,-j*DT,kind,.73,true,out)
				if j==0: a.strike(target,h,kind,.73,out)
				a.pose(DT)
				var s:Vector3=a.rig.get_bone_global_pose(a.bones.ArmR).origin
				var e:Vector3=a.rig.get_bone_global_pose(a.bones.WristR).origin
				var hand:Basis=a.rig.get_bone_global_pose(a.bones.HandR).basis*a.rest[a.bones.HandR].transposed()
				var grip:Transform3D=a.rig.get_bone_global_pose(a.bones.Grip)
				var w:=grip.origin
				var b:=grip.basis
				var twist:=rad_to_deg((Quaternion(-prev.y,-hand.y)*prev.x).signed_angle_to(hand.x,-hand.y))
				if j==-10:
					ref_e=e
					ref_s=s
				if j>=-10 and j<=0:
					drift=maxf(drift,e.distance_to(ref_e))
					shift=maxf(shift,(e-s).distance_to(ref_e-ref_s))
					spin+=twist
				if j==0:
					ref_s=s
					ref_e=e
					ref_w=w
					ref_b=b
					check(a.sweet_spot.distance_to(p)<.003,"contact")
				if j>0 and j<= (12 if h>0 else 10):
					post=maxf(post,(e-s).distance_to(ref_e-ref_s))
					slip=maxf(slip,e.distance_to(ref_e))
					after+=twist
					wrist_shift=maxf(wrist_shift,(w-e).distance_to(ref_w-ref_e))
				if j>0:
					var turn:=rad_to_deg(ref_b.y.angle_to(b.y))
					peak=maxf(peak,turn)
					if j==6: brake_at=peak
					if j==15: returned=turn
				prev=hand
			var label:=" hand %d shot %d"%[h,kind]
			check(shift<.004 and drift<.007,"elbow moved before impact"+label)
			check(post<.002 and slip<.003,"upper arm swept during turnover"+label)
			check(h*spin<0. and h*after<0.,"wrong spin direction"+label)
			if h<0:
				check(peak<28.5 and peak-brake_at<.02 and returned<peak,"missing backhand brake"+label)
				check(wrist_shift<.001,"hand carried backwards"+label)
			elif kind==F.DRIVE:
				check(spin< -80. and after< -45. and wrist_shift<.001,"drive used shoulder instead of forearm"+label)
			print(h," ",F.NAMES[kind]," elbow %.1f/%.1f mm, axial %.1f/%.1f, peak %.1f"%[1000*drift,1000*slip,spin,after,peak])
	print("Turnover tests failed: ",errors)
	quit(int(errors>0))
