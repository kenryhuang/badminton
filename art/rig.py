"""Blender rig for the right-handed player. Points use Godot axes/metres."""
import bpy
from mathutils import Vector

def vec(p):
    x,y,z=p
    return Vector((x,-z,y))

def bind():
    # Neutral pose faces -Z. Vertical limbs rest straight down.
    parts={o.name:o for o in bpy.context.scene.objects if o.type=='MESH'}
    data=bpy.data.armatures.new("Badminton")
    rig=bpy.data.objects.new("PlayerRig",data)
    bpy.context.collection.objects.link(rig)
    bpy.context.view_layer.objects.active=rig
    rig.select_set(True)
    rig.show_in_front=True
    data.display_type='OCTAHEDRAL'
    bpy.ops.object.mode_set(mode='EDIT')
    def bone(name,parent,a,b):
        bb=data.edit_bones.new(name)
        bb.head=vec(a); bb.tail=vec(b)
        if parent: bb.parent=data.edit_bones[parent]
    bone('Hip',None,(0,.95,0),(0,1.02,0))
    bone('Spine','Hip',(0,.95,0),(0,1.15,0))
    bone('Chest','Spine',(0,1.15,0),(0,1.47,0))
    bone('Neck','Chest',(0,1.47,0),(0,1.54,0))
    bone('Head','Neck',(0,1.54,0),(0,1.87,0))
    for s,suffix in [(-1,'L'),(1,'R')]:
        sx=.231*s
        lx=.109*s
        bone('Collar'+suffix,'Chest',(0,1.374,0),(sx,1.374,0))
        bone('Arm'+suffix,'Collar'+suffix,(sx,1.374,0),(sx,1.034,0))
        bone('Wrist'+suffix,'Arm'+suffix,(sx,1.034,0),(sx,.744,0))
        bone('Hand'+suffix,'Wrist'+suffix,(sx,.744,0),(sx,.655,0))
        bone('Thigh'+suffix,'Hip',(lx,.95,0),(lx,.53,0))
        bone('Calf'+suffix,'Thigh'+suffix,(lx,.53,0),(lx,.11,0))
        bone('Shoe'+suffix,'Calf'+suffix,(lx,.11,0),(lx,.11,-.16))
    bone('Grip','HandR',(.231,.689,0),(.231,.689,-.12))
    bpy.ops.object.mode_set(mode='OBJECT')
    bpy.ops.object.select_all(action='DESELECT')
    for n,o in parts.items():
        pos=data.bones[n].head_local
        for v in o.data.vertices:
            x,y,z=v.co
            if n=='Chest':
                v.co.z+=.95
            elif n=='Head':
                v.co.z+=.95
            elif n.startswith(('Arm','Wrist','Hand','Thigh','Calf')):
                scale=1 if not n.startswith(('Thigh','Calf')) else (.42/.405 if n.startswith('Thigh') else .42/.41)
                v.co=pos+Vector((x,-y,-z*scale))
            else: v.co+=pos
        o.location=(0,0,0)
        group=o.vertex_groups.new(name=n)
        if n=='Chest':
            base=o.vertex_groups.new(name='Spine')
            for v in o.data.vertices:
                w=min(1,max(0,(v.co.z-1.02)/.225))
                if w>0: group.add([v.index],w,'REPLACE')
                if w<1: base.add([v.index],1-w,'REPLACE')
        else: group.add(list(range(len(o.data.vertices))),1,'REPLACE')
        o.select_set(True)
    bpy.context.view_layer.objects.active=parts['Hip']
    bpy.ops.object.join()
    body=bpy.context.object
    body.name="Athlete"
    body.data.name="Athlete"
    body.parent=rig
    body.modifiers.new('Body skin','ARMATURE').object=rig
    rig.select_set(True)
    bpy.context.view_layer.objects.active=rig
