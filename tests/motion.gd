extends SceneTree
const Player=preload("res://athlete.gd")
const F=preload("res://flight.gd")
const STEP=1.0/120
var errors:=0
var count:=0

func _initialize():
	call_deferred("run_test")

func check(ok:bool,context:String):
	if not ok:
		errors+=1
		if errors<=6: push_error(context)

func check_guard(player,label:String):
	var rig:Skeleton3D=player.rig
	var grip:=rig.get_bone_global_pose(rig.find_bone("Grip"))
	var head:=grip*Vector3(0,.535,0)
	check(grip.origin.x>0.0 and head.x<grip.origin.x-.12 and head.x>0.0,label+" inward")
	check(head.y>grip.origin.y and head.z<grip.origin.z,label+" up and forward")

func run_test():
	for team in [1,-1]:
		var player=Player.new(team)
		root.add_child(player)
		var rig:Skeleton3D=player.rig
		check(rig.get_bone_count()==20,"rig size")
		for service in [false,true]:
			player.reset_motion()
			player.serving=service
			player.pose(STEP)
			check_guard(player,"service" if service else "ready")
		for h in [1,-1]:
			for shot in F.DATA.size():
				if shot>=F.SERVE and h<0: continue
				var height:float=[2.42,2.19,1.37,2.38,.89,1.02,.91,2.13,1.23,1.09,1.09][shot]
				var point:=Vector3(h*.47,height,-.51 if height>1.8 else -.92)
				if shot>=F.SERVE: point=Vector3(.206,1.09,-.575)
				var world:Vector3=player.to_global(point)
				var outgoing:=F.direction(world,shot,team,.6,-.4)
				player.reset_motion()
				player.serving=shot>=F.SERVE
				var path:=0.0
				var post:=0.0
				var last:=Vector3.ZERO
				var largest:=0.0
				for j in range(-65,70):
					if j<0: player.prepare(world,h,-STEP*j,shot,.78,true,outgoing)
					if j==0: player.strike(world,h,shot,.78,outgoing)
					player.pose(STEP)
					var socket:=rig.get_bone_global_pose(rig.find_bone("Grip"))
					var tip:=socket*Vector3(0,.535,0)
					check(tip.is_finite(),"invalid pose")
					check(absf(player.shoulder_position.distance_to(player.elbow_position)-.34)<.0002,"upper arm length")
					check(absf(player.elbow_position.distance_to(player.grip_position)-.345)<.0002,"forearm length")
					if j==0:
						check(tip.distance_to(point)<.002,"contact %s %s %s"%[team,h,shot])
						count+=1
					if j>-23 and j<=0: path+=tip.distance_to(last)
					if j>0 and j<=27: post+=tip.distance_to(last)
					if j>-65: largest=maxf(largest,tip.distance_to(last))
					last=tip
				check_guard(player,"recovery")
				check(path>.12 and post>.06,"static stroke %s %s"%[h,shot])
				check(largest<.45,"snap %s %s %.3f"%[h,shot,largest])
		player.free()
	print("Rig contacts checked: ",count,"  failed: ",errors)
	quit(mini(1,errors))
