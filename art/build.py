"""Blender 5: blender -b --factory-startup -P art/build.py
Authoring coordinates are Godot metres; convert to Blender when building meshes.
"""
import bpy, math, random, pathlib, sys
from math import sin,cos,pi,sqrt
from mathutils import Vector
root=pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0,str(root/"art"))
import rig
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version=0
rng=random.Random(104)
materials={}
def material(color):
    if color not in materials:
        m=bpy.data.materials.new(color)
        m.diffuse_color=[(int(color[i:i+2],16)/255)**2.2 for i in (0,2,4)]+[1]
        m.roughness=.86
        shader=m.node_tree.nodes.get("Principled BSDF")
        shader.inputs["Base Color"].default_value=m.diffuse_color
        shader.inputs["Roughness"].default_value=.84
        shader.inputs["Specular IOR Level"].default_value=.16
        materials[color]=m
    return materials[color]
V,F,C=[],[],[]
def add(points, faces, c):
    n=len(V)
    V.extend((x,-z,y) for x,y,z in points)
    for f in faces:
        F.append(tuple(n+i for i in f))
        C.append(c)
def finish(name, at=(0,0,0)):
    mesh=bpy.data.meshes.new(name)
    mesh.from_pydata(V,[],F)
    colors=list(dict.fromkeys(C))
    for c in colors: mesh.materials.append(material(c))
    for f,c in zip(mesh.polygons,C): f.material_index=colors.index(c)
    o=bpy.data.objects.new(name,mesh)
    bpy.context.collection.objects.link(o)
    o.location=(at[0],-at[2],at[1])
    V.clear(); F.clear(); C.clear()
    return o
def box(p,sz,c,ang=0):
    pts=[]
    for i in range(8):
        x,y,z=[(.5 if i&(1<<k) else -.5)*sz[k] for k in range(3)]
        pts.append((p[0]+x*cos(ang)-y*sin(ang),p[1]+x*sin(ang)+y*cos(ang),p[2]+z))
    add(pts,[(0,2,3,1),(4,5,7,6),(0,1,5,4),(2,6,7,3),(0,4,6,2),(1,3,7,5)],c)
def loft(p,sections,c,n=16):
    pts=[]; faces=[]
    for j,row in enumerate(sections):
        y,rx,rz,*off=row
        dx,dz=off or (0,0)
        for i in range(n):
            a=2*pi*i/n
            pts.append((p[0]+dx+rx*sin(a),p[1]+y,p[2]+dz+rz*cos(a)))
            if j:
                k=(j-1)*n+i; h=(j-1)*n+(i+1)%n
                faces.append((k,h,h+n,k+n))
    faces.extend([tuple(reversed(range(n))),tuple(range(len(pts)-n,len(pts)))])
    add(pts,faces,c)
def ell(p,s,c,n=14):
    x,y,z=s
    loft(p,[(y*sin(a*pi/8),x*max(.015,cos(a*pi/8)),z*max(.015,cos(a*pi/8))) for a in range(-4,5)],c,n)
def rod(a,b,r,c,n=8,r2=None):
    u=Vector(b)-Vector(a); u.normalize()
    v=u.orthogonal().normalized()
    w=u.cross(v)
    pts=[Vector(p)+radius*(v*cos(i*2*pi/n)+w*sin(i*2*pi/n)) for p,radius in [(a,r),(b,r if r2 is None else r2)] for i in range(n)]
    add(pts,[(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]+[tuple(reversed(range(n))),tuple(range(n,2*n))],c)
def export(name):
    if '--court' not in sys.argv or name=='court':
        bpy.ops.wm.save_as_mainfile(filepath=str(root/'art'/(name+'.blend')))
        bpy.ops.export_scene.gltf(filepath=str(root/'models'/(name+'.glb')),export_format='GLB',export_yup=True,export_cameras=False,export_animations=False)
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete()
white='F3FBFF'; dark='11203B'; skin='FFAE78'; hair='201E31'; lime='CCFF36'
for j,(base,accent,shade) in enumerate([('0988FC','50F5FF','0948B8'),('FF483D','FFCC56','B22246')]):
    rod((0,-.024,0),(0,.123,0),.09,skin,16)
    finish("Neck")
    # Body meshes are placed in bind pose and weighted by rig.bind().
    loft((0,0,0),[(-.08,.196,.128),(.06,.19,.14),(.27,.203,.14),(.42,.25,.156),(.49,.221,.135),(.52,.102,.1)],base)
    loft((0,0,0),[(-.09,.20,.131),(.01,.196,.144),(.06,.195,.143)],shade)
    loft((0,0,0),[(.45,.251,.154),(.50,.215,.141),(.53,.115,.102)],accent)
    rod((0,.51,0),(0,.545,0),.117,dark,16)
    for s in (-1,1):
        rod((s*.178,.055,.07),(s*.228,.41,.07),.018,accent)
        rod((s*.09,.505,.078),(s*.245,.463,.05),.017,white)
    # Sewn number 07 on a curved jersey.
    for x,segments in [(-.065,'abcdef'),(.065,'abc')]:
        for k,(dx,y) in enumerate([(0,.355),(.045,.30),(.045,.199),(0,.144),(-.045,.199),(-.045,.30)]):
            if 'abcdef'[k] in segments:
                X=x+dx
                box((X,y,.152-X*X*1.4),(.1 if dx==0 else .022,.024 if dx==0 else .115,.019),white)
    for k in range(3):
        box(((k-1)*.045,.41,.156),(.023,.041,.009),white,-.43)
    finish("Chest")
    loft((0,.71,0),[(-.131,.064,.094,0,-.043),(-.09,.15,.145,0,-.022),(.02,.184,.18),(.15,.186,.181),(.225,.112,.11)],skin,20)
    ell((0,.835,.029),(.204,.18,.18),hair,20)
    ell((0,.768,.094),(.175,.139,.098),hair)
    for s in (-1,1):
        ell((s*.174,.737,0),(.045,.058,.041),skin)
        ell((s*.074,.739,-.171),(.019,.03,.012),dark)
        rod((s*.044,.786,-.173),(s*.112,.797,-.149),.009,hair)
        ell((s*.161,.802,-.051),(.029,.074,.074),hair)
    ell((0,.706,-.195),(.017,.014,.016),skin)
    rod((-.026,.655,-.171),(.026,.655,-.171),.004,dark)
    loft((0,0,0),[(.799,.207,.211),(.853,.209,.217)],white,24)
    for i in range(20):
        a=i*pi/10
        x=.117*sin(a); z=.111*cos(a)
        rod((x,.916,z),(x*1.48+.046,.998+rng.random()*.075,z*1.25+.059),.082,hair if i%3 else '342D42',8,.008)
    box((0,.826,-.214),(.073,.027,.009),base)
    finish('Head')
    loft((0,0,0),[(-.105,.179,.137),(.033,.183,.14),(.064,.177,.134)],dark)
    finish('Hip',(0,.87,0))
    for s,side in [(-1,'L'),(1,'R')]:
        ell((0,0,0),(.091,.089,.088),base)
        rod((0,0,0),(0,.225,0),.1,base,14,.081)
        rod((0,.19,0),(0,.225,0),.085,accent,14)
        rod((0,.215,0),(0,.34,0),.067,skin,12,.055)
        ell((0,.34,0),(.056,.057,.056),skin)
        finish('Arm'+side,(s*.31,.99,0))
        rod((0,0,0),(0,.287,0),.059,skin,12,.043)
        rod((0,.2,0),(0,.26,0),.055,white if s==1 else shade,12)
        ell((0,.287,0),(.045,.044,.044),skin)
        finish('Wrist'+side)
        ell((0,.046,0),(.052,.072,.05),skin)
        for finger in range(4):
            y=.022+finger*.019
            rod((s*.024,y,-.028),(-s*.027,y+.003,-.036),.013,skin)
            ell((-s*.027,y+.003,-.032),(.013,.013,.017),skin)
        rod((-s*.04,.016,.01),(-s*.043,.055,-.028),.021,skin)
        finish('Hand'+side)
        rod((0,0,0),(0,.405,0),.103,skin,12,.068)
        ell((0,.405,0),(.069,.07,.069),skin)
        rod((0,-.02,0),(0,.25,0),.107,dark,16,.119)
        rod((0,.235,0),(0,.26,0),.12,shade,16)
        box((s*.11,.127,0),(.019,.21,.058),base)
        finish('Thigh'+side,(s*.13,.41,0))
        loft((0,0,0),[(0,.064,.066),(.126,.069,.078),(.394,.046,.05)],skin)
        rod((0,.169,0),(0,.41,0),.07,white,14,.05)
        for v in [.18,.211]: rod((0,v,0),(0,v+.019,0),.071,base,14)
        finish('Calf'+side,(s*.36,.42,0))
        loft((0,0,0),[(-.095,.091,.175,0,-.046),(-.036,.097,.184,0,-.046),(.013,.085,.162,0,-.039),(.068,.073,.091)],white)
        rod((-.087,-.008,.049),(.087,-.008,.049),.052,base)
        loft((0,0,0),[(-.107,.093,.182,0,-.046),(-.074,.097,.187,0,-.046)],shade)
        for i in range(3): box((0,.029-i*.013,-.099-.031*i),(.092,.014,.014),accent)
        finish('Shoe'+side,(s*.15,.107,0))
    rig.bind()
    export(['ace','rival'][j])
if '--athletes' in sys.argv: sys.exit(0)
rod((0,-.09,0),(0,.122,0),.025,dark,12)
for i in range(11): rod((0,-.087+i*.019,0),(0,-.082+i*.019,0),.026,'365175')
rod((0,.106,0),(0,.396,0),.009,white,12)
rod((0,.1,0),(0,.15,0),.025,lime,12,.01)
def rim(a):return (.136*sin(a),.535+.169*cos(a),0)
for i in range(48): rod(rim(i*pi/24),rim((i+1)*pi/24),.011,lime if i%24<9 else dark)
for i in range(-8,9):
    s=i/9; t=sqrt(1-s*s)
    rod((.136*s,.535-.169*t,0),(.136*s,.535+.169*t,0),.0019,white,4)
    rod((-.136*t,.535+.169*s,0),(.136*t,.535+.169*s,0),.0019,white,4)
finish('Frame')
export('racket')
ell((0,-.006,0),(.013,.014,.013),white)
rod((0,-.004,0),(0,.005,0),.013,dark,20)
for i in range(16):
    a=i*pi/8
    rod((.01*sin(a),0,.01*cos(a)),(.032*sin(a+.25),.066,.032*cos(a+.25)),.0013,white,6,.003)
    rod((.019*sin(a+.15),.03,.019*cos(a+.15)),(.031*sin(a+.25),.066,.031*cos(a+.25)),.002,'FFFFE9',6,.0065)
for y,r in [(.02,.017),(.024,.0185)]: rod((0,y,0),(0,y+.002,0),r,white,20)
finish('Shuttle')
export('feather')
# Court, posts, retractable stands and structural ribs
box((0,-.117,0),(34,.2,36),'1A4776')
box((0,-.063,0),(7.46,.12,14.7),'078C88')
# BWF Diagram A. Centre the 40 mm strips inside their legal edges.
half, singles, doubles, line = 6.70, 2.59, 3.05, .04
short, long = 1.98, half-.76
box((0,-.025,0),(2*doubles,.05,2*half),'0FA48D')
for s in [-1,1]:
    for x in (singles-line/2,doubles-line/2):
        box((s*x,.00025,0),(line,.0005,2*half),white)
    for z in (short+line/2,long-line/2,half-line/2):
        box((0,.00025,s*z),(2*doubles,.0005,line),white)
    box((0,.00025,s*(half+short)/2),(line,.0005,half-short),white)
    box(((doubles+.13)*s,.095,0),(.26,.19,.59),dark)
    box(((doubles+.13)*s,.2,0),(.19,.078,.48),'FFB715')
    pole=(doubles+.025)*s
    rod((pole,0,0),(pole,1.5125,0),.025,'FFD32E',16)
    rod((pole,1.5125,0),(pole,1.55,0),.025,white,16)
    for i in range(4): box((s*(3.97+.072*i),-.013,0),(.023,.004,14.7),'38A3BB')
finish('Court')
box((0,5,-15),(32,11,.25),'0C1834')
for s in [-1,1]:
    box((s*12,5,0),(.22,11,32),'0D1B35')
    box((s*5.96,.39,0),(.16,.8,19),'102648')
    for k in range(9):
        y=.76+k*.385
        x=6.48+.61*k
        box((s*x,y-.21,0),(.65,.42,23),'132647')
        for i in range(-19,20):
            if abs(i)%12 in (5,6): continue
            c=rng.choice(['214371','284E83','163567','1A325A','173463'])
            box((x*s,y+.08,i*.578),(.41,.084,.46),c)
            box(((x+.16)*s,y+.239,i*.578),(.083,.36,.46),c,-s*.16)
    for k in range(9):
        z=-9.56-k*.61; y=.76+k*.385
        box((s*5.75,y-.21,z),(11.5,.42,.65),'142848')
        for i in range(19):
            if i%8 in [0,1]: continue
            c=rng.choice(['1C3D69','1A3658','255180','152E50'])
            box((s*i*.58,y+.08,z),(.48,.08,.41),c)
            box((s*i*.58,y+.235,z-.16),(.48,.34,.08),c)
    for i in range(7):
        z=-14+i*4
        rod((s*12,3,z),(s*9,9,z),.18,'20375A')
        rod((s*9,9,z),(0,10,z),.16,'1C2A44')
box((0,.394,-9.08),(12,.8,.2),'0F2244')
finish('Arena')
export('court')

