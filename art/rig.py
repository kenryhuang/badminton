"""Blender rig for the right-handed player. Points use Godot axes/metres."""
import bpy
from math import exp
from mathutils import Vector

def vec(p):
    x,y,z=p
    return Vector((x,-z,y))

def smooth_armholes(shirt,sleeve_blends):
    """Distribute the change from chest to arm influences across the seam."""
    neighbours=[[] for v in shirt.data.vertices]
    for edge in shirt.data.edges:
        a,b=edge.vertices
        neighbours[a].append(b)
        neighbours[b].append(a)
    region={i for i,t in sleeve_blends.items() if t<.94}
    region.update(j for i in list(region) for j in neighbours[i])
    weights=[{g.group:g.weight for g in v.groups} for v in shirt.data.vertices]
    for _ in range(6):
        updated=weights.copy()
        for i in region:
            nearby=neighbours[i]
            groups={}
            for j in [i]+nearby:
                for g,w in weights[j].items():
                    groups[g]=groups.get(g,0)+w/(len(nearby)+1)
            updated[i]=groups
        weights=updated
    for i in region:
        strongest=sorted(weights[i].items(),key=lambda item:-item[1])[:4]
        total=sum(w for _,w in strongest)
        for g in [item.group for item in shirt.data.vertices[i].groups]:
            shirt.vertex_groups[g].remove([i])
        for g,w in strongest:
            shirt.vertex_groups[g].add([i],w/total,'REPLACE')

def bind(sleeve_blends):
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
    # Four independent rotation centres from the pelvis to the ribs.
    bone('Spine','Hip',(0,.95,0),(0,1.05,0))
    bone('Lumbar','Spine',(0,1.05,0),(0,1.15,0))
    bone('Chest','Lumbar',(0,1.15,0),(0,1.25,0))
    bone('Thorax','Chest',(0,1.25,0),(0,1.47,0))
    bone('Neck','Thorax',(0,1.47,0),(0,1.54,0))
    bone('Head','Neck',(0,1.54,0),(0,1.79,0))
    for s,suffix in [(-1,'L'),(1,'R')]:
        sx=.231*s
        lx=.109*s
        bone('Collar'+suffix,'Thorax',(0,1.374,0),(.145*s,1.374,0))
        bone('Scapula'+suffix,'Collar'+suffix,(.145*s,1.374,0),(sx,1.374,0))
        bone('Arm'+suffix,'Scapula'+suffix,(sx,1.374,0),(sx,1.034,0))
        bone('Wrist'+suffix,'Arm'+suffix,(sx,1.034,0),(sx,.744,0))
        bone('Hand'+suffix,'Wrist'+suffix,(sx,.744,0),(sx,.655,0))
        bone('Thigh'+suffix,'Hip',(lx,.95,0),(lx,.53,0))
        bone('Seat'+suffix,'Hip',(lx,.95,0),(lx,.83,0))
        bone('Calf'+suffix,'Thigh'+suffix,(lx,.53,0),(lx,.11,0))
        bone('Shoe'+suffix,'Calf'+suffix,(lx,.11,0),(lx,.041,-.116))
        bone('Toe'+suffix,'Shoe'+suffix,(lx,.041,-.116),(lx,.041,-.215))
        bone('Deltoid'+suffix,'Arm'+suffix,(sx,1.374,0),(sx,1.30,0))
        bone('UpperTwist'+suffix,'Arm'+suffix,(sx,1.374,0),(sx,1.17,0))
        bone('Pronator'+suffix,'Wrist'+suffix,(sx,1.034,0),(sx,.82,0))
        # Auxiliary deform bones share a joint origin with the primary
        # chain. The fixed-length arm, grip and shoe hierarchy is intact.
        bone('Elbow'+suffix,'Arm'+suffix,(sx,1.034,0),(sx,.974,0))
        bone('ForeTwist'+suffix,'Wrist'+suffix,(sx,1.034,0),(sx,.874,0))
        bone('Knee'+suffix,'Thigh'+suffix,(lx,.53,0),(lx,.45,0))
        # Leaf deformers share their parent's bind frame. Local Z faces
        # forward, local Y runs down the limb. No joint rides on them.
        bone('UpperMuscle'+suffix,'Arm'+suffix,(sx,1.374,0),(sx,1.16,0))
        bone('Triceps'+suffix,'Arm'+suffix,(sx,1.374,0),(sx,1.16,0))
        bone('Forearm'+suffix,'ForeTwist'+suffix,(sx,1.034,0),(sx,.93,0))
        bone('Quad'+suffix,'Thigh'+suffix,(lx,.95,0),(lx,.66,0))
        bone('Hamstring'+suffix,'Thigh'+suffix,(lx,.95,0),(lx,.66,0))
        bone('Gastroc'+suffix,'Calf'+suffix,(lx,.53,0),(lx,.39,0))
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
        def weight(v, name, amount, mode='REPLACE'):
            if amount<=1e-7: return
            assert name in data.bones, name
            group=o.vertex_groups.get(name) or o.vertex_groups.new(name=name)
            group.add([v.index],amount,mode)

        def blend(v,d,stops,side='',strength=1.):
            for (a,prev),(b,nxt) in zip(stops,stops[1:]):
                if d<=b or nxt==stops[-1][1]:
                    if prev==nxt:
                        weight(v,prev+side,strength)
                        return
                    t=min(1,max(0,(d-a)/(b-a)))
                    # Ease the last part of the bend into the forearm
                    # and calf with zero slope and curvature at the end.
                    if prev in ('Elbow','Knee'):
                        t=t*t*(6-8*t+3*t*t)
                    else:
                        t=t*t*(3-2*t)
                    weight(v,prev if prev=='Hip' else prev+side,(1-t)*strength)
                    weight(v,nxt+side,t*strength)
                    return

        for v in o.data.vertices:
            x,y,z=v.co
            if n=='Chest' and v.index in sleeve_blends:
                side='R' if x>0 else 'L'
                t=sleeve_blends[v.index]
                weight(v,'Scapula'+side,(1-t)**2)
                weight(v,'Deltoid'+side,2*t*(1-t))
                weight(v,'UpperTwist'+side,t*t)
            elif n=='Chest':
                side='R' if x>0 else 'L'
                # Carry the outer pec and shoulder blade with the girdle.
                # Fade the influence before the collar opening and spine.
                lateral=min(1,max(0,(abs(x)-.041)/.16))
                rise=min(1,max(0,(z-1.205)/.17))
                seam=lateral*lateral*(3-2*lateral)*rise*rise*(3-2*rise)
                seam*=.88 if y>0 else .94
                blend(v,z,[(.97,'Hip'),(1.045,'Spine'),(1.145,'Lumbar'),
                            (1.245,'Chest'),(1.375,'Thorax')],strength=1-seam)
                blend(v,abs(x),[(.086 if y>0 else .063,'Collar'),(.190,'Scapula')],side,seam)
            elif n.startswith('Arm'):
                # On the inside the skin must travel further along the
                # bisector before it can safely follow the flexing limb.
                band=.077+.027*min(1,max(0,.5+y/.08))
                drop=1.374-z
                # Opposing heads overlap only along the sides of the arm.
                # Leave the sleeve, elbow crease and wristband anchored.
                if drop<.34:
                    front=min(1,max(0,.5+(y+.003)/.067))
                    front=front*front*(3-2*front)
                    fade=min(1,max(0,min(drop-.146,.321-drop)/.049))
                    biceps=.96*front*fade*exp(-((drop-.222)/.055)**2)
                    triceps=.93*(1-front)*fade*exp(-((drop-.210)/.066)**2)
                    weight(v,'UpperMuscle'+n[-1],biceps)
                    weight(v,'Triceps'+n[-1],triceps)
                    flex=biceps+triceps
                else:
                    outer=(abs(x)-.231)/.045
                    flex=.86*exp(-((drop-.427+.015*outer)/.056)**2)
                    flex*=min(1,max(0,min(drop-.354,.516-drop)/.040))
                    flex*=min(1,max(0,.75+.32*outer+6*y))
                    weight(v,'Forearm'+n[-1],flex)
                blend(v,drop,[(.34-band,'Arm'),(.34,'Elbow'),(.34+1.22*band,'ForeTwist'),
                      (.516,'Pronator')],n[-1],1-flex)
            elif n.startswith('Wrist'):
                blend(v,1.374-z,[(.606,'Wrist'),(.663,'Hand')],n[-1])
            elif n=='Hip':
                # The waistband stays with the pelvis. Across the seat
                # share the load between hips, then follow each thigh
                # fully at the cuff, even on the inside of the leg.
                drop=.95-z
                # Intermediate rotations keep the seat round through
                # flexion. Share both sides only near the saddle.
                t=min(1,max(0,(drop-.003)/.184))
                # Lift the front panel with the hip crease before the
                # cuff turns up. Leave the shared saddle and seat stable.
                panel=min(1,max(0,(abs(x)-.045)/.055))*min(1,max(0,(y+.018)/.095))
                t+=.24*panel*t*(1-t)
                # Share more of the rear panel between legs so a deep
                # lunge cannot drag the centre seam down to a point.
                rear=min(1,max(0,(-y-.015)/.105))
                span=max(.0005,(.080+.125*rear)*(1-t))
                right=min(1,max(0,.5+.5*x/span))
                right+=rear*(right*right*(3-2*right)-right)
                # Overlap the two transitions on the outside of the
                # leg. At the centre keep at most four influences.
                overlap=.19*min(1,max(0,(abs(x)-max(.06,span))/.04))
                u=min(1,t/(.5+overlap))
                vleg=max(0,(t-.5+overlap)/(.5+overlap))
                hip=1-u*u*(3-2*u)
                thigh=vleg*vleg*(3-2*vleg)
                weight(v,'Hip',hip)
                for side,share in [('L',1-right),('R',right)]:
                    weight(v,'Seat'+side,share*(1-hip-thigh))
                    weight(v,'Thigh'+side,share*thigh)
            elif n.startswith('Thigh'):
                band=.114+.037*min(1,max(0,.5-y/.114))
                drop=.95-z
                lateral=(abs(x)-.109)/.08
                # Offset the medial and lateral heads. Leave the patella,
                # tibial crest and the fabric of the sock out of the mask.
                if drop<.42:
                    # One muscle per vertex along the posterior crease.
                    # Leave space for the three bones spanning the knee.
                    if y<-.027:
                        peak=.291+.018*lateral
                        amount=.88*exp(-((drop-peak)/.065)**2)*min(1,(-y-.027)/.039)
                        group='Hamstring'
                    else:
                        peak=.309-.034*lateral
                        amount=.94*exp(-((drop-peak)/.064)**2)*min(1,(y+.027)/.055)
                        group='Quad'
                    amount*=min(1,max(0,min(drop-.218,.398-drop)/.044))
                    weight(v,group+n[-1],amount)
                else:
                    peak=.553-.019*lateral
                    amount=.93*exp(-((drop-peak)/.060)**2)*min(1,max(0,(.032-y)/.066))
                    amount*=min(1,max(0,min(drop-.46,.65-drop)/.04))
                    weight(v,'Gastroc'+n[-1],amount)
                # Roll the posterior crease over both segments instead of pinning
                # a flat strip of skin to the knee bisector in deep flexion.
                fold=.18*(1-amount)*min(1,max(0,(-y-.006)/.037))*exp(-((drop-.42)/.043)**2)
                blend(v,drop,[(.42-band,'Thigh'),(.42,'Knee'),(.42+1.22*band,'Calf')],
                      n[-1],1-amount-2*fold)
                for segment in ('Thigh','Calf'):
                    weight(v,segment+n[-1],fold,'ADD')
            elif n.startswith('Shoe'):
                blend(v,y,[(.082,'Shoe'),(.152,'Toe')],n[-1])
            elif n=='Neck':
                # Anchor the base inside the shirt as the head tips back.
                blend(v,z,[(1.465,'Thorax'),(1.525,'Neck'),(1.58,'Head')])
            else:
                weight(v,n,1)
        if n=='Chest': smooth_armholes(o,sleeve_blends)
        for poly in o.data.polygons:
            material=o.data.materials[poly.material_index].name
            if material not in ['201E31','342D42']:
                # The underside of the chin is visible during overhead shots.
                poly.use_smooth=material=='Skin' or abs(poly.normal.z)<.94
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
