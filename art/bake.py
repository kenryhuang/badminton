"""Run art/sample.gd first, then blender -b --factory-startup -P art/bake.py."""
import bpy, json, pathlib, math, sys
from mathutils import Vector, Matrix, Quaternion

root=pathlib.Path(__file__).resolve().parents[1]
steps='--footwork' in sys.argv
data=json.loads((root/('build/footwork.json' if steps else 'build/poses.json')).read_text(encoding='utf8'))
bpy.ops.wm.open_mainfile(filepath=str(root/'art/ace.blend'))
bpy.context.preferences.filepaths.save_version=0
scene=bpy.context.scene
rig=next(o for o in scene.objects if o.type=='ARMATURE')
body=next(o for o in scene.objects if o.type=='MESH')
bones=rig.pose.bones
rig.data.display_type='STICK'
rig.show_in_front=True
for p in bones:
    p.rotation_mode='QUATERNION'
with bpy.data.libraries.load(str(root/'art/racket.blend')) as (src,dst):
    dst.objects=['Frame']
racket=dst.objects[0]
scene.collection.objects.link(racket)
racket.parent=rig
racket.parent_type='BONE'
racket.parent_bone='Grip'
grip=rig.data.bones['Grip']
# Convert the imported Grip axes back to the Blender racket's +Z shaft.
c=Matrix.Rotation(math.pi/2,3,'X')
ci=c.transposed()
rest=grip.matrix_local.to_3x3()
racket.matrix_basis=Matrix.Translation((0,-grip.length,0)) @ (rest.transposed() @ c @ Quaternion(data['grip']).to_matrix() @ ci).to_4x4()
assert len(bones)==52
assert all(1<=len(v.groups)<=4 for v in body.data.vertices)
weighted={body.vertex_groups[g.group].name for v in body.data.vertices for g in v.groups if g.weight>0}
assert weighted==set(bones.keys()),set(bones.keys())-weighted
assert set(data['names'])==set(bones.keys())
assert all(abs(sum(g.weight for g in v.groups)-1)<.0001 for v in body.data.vertices)
for n in ['Elbow','Knee','ForeTwist','Scapula','Deltoid','UpperTwist','Pronator','Toe','Seat',
          'UpperMuscle','Triceps','Forearm','Quad','Hamstring','Gastroc']:
    for side in 'LR':
        group=body.vertex_groups[n+side].index
        assert any(any(g.group==group and .01<g.weight<.99 for g in v.groups) for v in body.data.vertices)
print('Skin OK',len(body.data.vertices),'vertices,',sum(len(v.groups)>1 for v in body.data.vertices),'blended')
rest={n:bones[n].bone.matrix_local.to_3x3() for n in data['names']}
anim=rig.animation_data_create()
scene.render.fps=120
scene.frame_start=1
scene.frame_end=max(len(clip['frames']) for clip in data['actions'])
worst=0
clips=[]
for idx,clip in enumerate(data['actions']):
    action=bpy.data.actions.new('%02d  %s'%(idx+1,clip['name']))
    action.use_fake_user=True
    anim.action=action
    clips.append(action)
    previous={}
    for f,frame in enumerate(clip['frames'],1):
        # Each Godot delta is relative to the original global rest orientation.
        # Conjugate by Blender's bone rest to preserve the authored bone roll.
        delta={}
        for n,row in zip(data['names'],frame):
            delta[n]=c @ Quaternion(row[:4]).to_matrix() @ ci
            p=bones[n]
            rel=delta[p.parent.name].transposed() @ delta[n] if p.parent else delta[n]
            q=(rest[n].transposed() @ rel @ rest[n]).to_quaternion()
            if n in previous and previous[n].dot(q)<0: q.negate()
            previous[n]=q.copy()
            p.rotation_quaternion=q
            p.keyframe_insert(data_path='rotation_quaternion',frame=f,group=n)
            if not p.parent:
                p.location=rest[n].transposed() @ (c @ Vector(row[4:])-p.bone.head_local)
                p.keyframe_insert(data_path='location',frame=f,group=n)
            elif len(row)==13:
                p.location=Vector(row[7:10])
                p.scale=Vector(row[10:13])
                p.keyframe_insert(data_path='location',frame=f,group=n)
                p.keyframe_insert(data_path='scale',frame=f,group=n)
    scene.frame_set(1)
    scene.frame_set(clip.get('impact',333))
    err=(racket.matrix_world @ Vector((0,0,.535))-c @ Vector(clip['target'])).length
    print(action.name,'impact error',err)
    worst=max(worst,err)
    assert err<.002,(action.name,err)
    anim.action=None
print('Actions checked',len(clips),'worst error',worst)
anim.action=clips[-1]
if steps:
    # Each action has its own contact time and covers the recovery.
    for action,clip in zip(clips,data['actions']):
        action.use_frame_range=True
        action.frame_start=1
        action.frame_end=len(clip['frames'])
        for name,f in [('开合启动',1),('蹬地',clip['split']),('击球',clip['impact']),('回位',clip['impact']+60)]:
            action.pose_markers.new(name).frame=f
    anim.action=clips[-2]
    scene.frame_set(data["actions"][-2]["split"])
else:
    for label,frame in [('向右半侧身',93),('微屈膝',141),('双脚起跳',177),('抬肘架拍',213),
                        ('反弓收腿',249),('左臂下收',265),('倒拍',281),('顶肘',293),
                        ('前臂伸展',309),('正面击球',333),('高肘下压',369),('高肘收拍',421),('回到准备位',523),
                        ('左脚落地',493),('右脚承重',533),('回位',577)]:
        scene.timeline_markers.new(label,frame=frame)
    scene.frame_set(333)
bpy.context.view_layer.objects.active=rig
bpy.ops.object.select_all(action='DESELECT')
rig.select_set(True)
for area in bpy.context.screen.areas:
    if area.type=='VIEW_3D':
        space=area.spaces.active
        space.shading.type='SOLID'
        space.shading.color_type='MATERIAL'
        space.overlay.show_floor=True
        view=space.region_3d
        view.view_location=Vector((-0.93,1.,.94)) if steps else Vector((0,0,1.46))
        view.view_distance=6.65 if steps else 4.95
        view.view_rotation=Vector((3.3,-3.0,.92)).to_track_quat('Z','Y')
        view.view_perspective='ORTHO'
    elif area.type=='DOPESHEET_EDITOR':
        area.spaces.active.mode='ACTION'
output='build/Aero-v0.47-Footwork.blend' if steps else 'build/Aero-v0.39-Strokes.blend'
bpy.ops.wm.save_as_mainfile(filepath=str(root/output),compress=True)
