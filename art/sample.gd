extends SceneTree
# Sample the live motion solver in player-local coordinates for Blender.
const Player=preload("res://athlete.gd")
const F=preload("res://flight.gd")
const STEP=1./480.
const HEIGHTS=[2.39,2.29,1.5,2.39,.82,1.11,1.14,2.08,1.23,2.36,2.39,1.62,.89,1.09,1.09]

func _initialize(): call_deferred("run")

static func bone_row(a:Player,i:int,offset:Vector3)->Array:
	var pose:=a.rig.get_bone_global_pose(i)
	var p:=pose.origin+offset
	var q:=(pose.basis*a.rest[i].transposed()).get_rotation_quaternion()
	var row:=[q.w,q.x,q.y,q.z,p.x,p.y,p.z]
	# Muscle leaves have identity rest relative to the fitted segment.
	if a.shape.get_bone_parent(i)>=0:
		var move:=a.shape.get_bone_pose_position(i)
		var size:=a.shape.get_bone_pose_scale(i)
		row.append_array([move.x,move.y,move.z,size.x,size.y,size.z])
	return row

func run():
	var a:=Player.new(1)
	root.add_child(a)
	a.position=Vector3(0,0,3.5)
	var records:=[]
	var names:=a.bones.keys()
	var rest:=a.rest[a.bones["Grip"]].get_rotation_quaternion()
	for take in F.DATA.size()+1:
		var airborne:=take==F.DATA.size()
		var kind:=F.SMASH if airborne else take
		for hand in [1,-1]:
			if (kind>=F.SERVE or airborne) and hand<0: continue
			var label:String=("正手" if hand>0 else "反手")+F.NAMES[kind]
			var p:=Vector3(.47*hand,HEIGHTS[kind],-.51 if HEIGHTS[kind]>1.8 else -.87)
			if kind==F.SERVE: p=Player.Stroke.SERVE_CONTACT
			if kind==F.SHORT: p=Vector3(.206,1.09,-.575)
			if airborne:
				label="正手跳杀"
				p.y=2.89
			a.reset_motion()
			var point:=a.to_global(p)
			var out:=F.direction(point,kind,1,0.,0.,airborne)
			a.serving=kind>=F.SERVE
			var frames:=[]
			for j in range(-332,268):
				if airborne: a.jump_pose(.52,j*STEP)
				if j<0: a.prepare(point,hand,-j*STEP,kind,.82,true,out)
				if j==0: a.strike(point,hand,kind,.82,out)
				a.pose(STEP)
				var frame:=[]
				for i in names.size():
					frame.append(bone_row(a,i,Vector3.UP*a.position.y))
				frames.append(frame)
			records.append({"name":label,"target":[p.x,p.y,p.z],"frames":frames})
	var data:={"names":names,"grip":[rest.w,rest.x,rest.y,rest.z],"actions":records}
	var file=FileAccess.open("res://build/poses.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	quit()
