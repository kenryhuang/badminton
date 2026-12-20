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

def racket_fist():
    # Sculpt in hand space, +Y towards the thumb and +Z on the dorsum.
    loft((0,0,0),[
        (-.046,.012,.006,-.006,.033),(-.041,.027,.013,-.005,.033),
        (-.029,.036,.017,-.004,.032),(-.009,.041,.019,-.003,.032),
        (.016,.042,.019,-.003,.032),(.026,.036,.016,0,.032),
        (.032,.025,.010,0,.033),(.034,.012,.005,0,.033)],skin,20)
    # Fill the heel up to the thumb web on the wrist side of the handle.
    loft((0,0,0),[
        (-.040,.007,.012,-.027,.014),(-.033,.013,.022,-.029,.011),
        (-.018,.018,.029,-.030,.006),(.002,.019,.032,-.031,.004),
        (.019,.017,.029,-.031,.003),(.030,.013,.022,-.032,.004),
        (.036,.009,.012,-.034,.005)],skin,18)

    def finger(path,n=12):
        # Continuous rings through the knuckles, tapering at the fingertip.
        pts=[]; faces=[]
        centers=[Vector(p[:3]) for p in path]
        for i,(_,_,_,radius) in enumerate(path):
            t=(centers[min(i+1,len(path)-1)]-centers[max(i-1,0)]).normalized()
            w=t.cross(Vector((0,1,0))).normalized()
            v=w.cross(t)
            for k in range(n):
                a=2*pi*k/n
                pts.append(centers[i]+radius*(v*cos(a)+w*sin(a)))
                if i:
                    j=(i-1)*n+k; h=(i-1)*n+(k+1)%n
                    faces.append((j,h,h+n,j+n))
        faces.extend([tuple(reversed(range(n))),tuple(range(len(pts)-n,len(pts)))])
        add(pts,faces,skin)

    # The web is on the wrist side (-X) of the handle. The index
    # knuckle and thumb rise on opposite sides of the strings (Z=0).
    web=(-.034,.023,0,.012)
    for y,r,tip in [(.036,.0115,-.019),(.010,.012,-.024),
                    (-.012,.011,-.021),(-.032,.010,-.013)]:
        root=[web,(-.030,.034,.020,.013),(-.012,.037,.034,.013),
              (.010,.038,.035,.012)] if y>.03 else [(.011,y,.033,r)]
        finger(root+[(.025,y,.029,r*1.12),(.033,y,.019,r),
                (.038,y,.002,r),(.037,y-.001,-.009,r*1.04),
                (.029,y-.002,-.023,r),(.018,y-.003,-.033,r),
                (.007,y-.003,-.037,r), (tip*.65,y-.002,-.035,r*.94),
                (tip,y,-.031,r*.72),(tip-.004,y,-.028,r*.32)])
    # The web opens towards the shaft. The thumb crosses the curled fingers.
    finger([web,(-.037,.034,-.015,.015),
            (-.030,.026,-.032,.014),(-.019,.018,-.044,.013),
            (-.006,.009,-.049,.012),(.001,.005,-.049,.009),
            (.005,.003,-.048,.004)])
    # The frame spans hand X/Y. The palm faces -Z. Convert from
    # Blender mesh coordinates into the Grip bone's bind frame.
    for i,(x,y,z) in enumerate(V):
        V[i]=(x,z,-y)
    finish('Grip')

def export(name):
    if '--court' not in sys.argv or name=='court':
        bpy.ops.wm.save_as_mainfile(filepath=str(root/'art'/(name+'.blend')))
        bpy.ops.export_scene.gltf(filepath=str(root/'models'/(name+'.glb')),export_format='GLB',export_yup=True,export_cameras=False,export_animations=False)
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete()
white='F3FBFF'; dark='11203B'; skin='FFAE78'; hair='201E31'; lime='CCFF36'
for j,(base,accent,shade) in enumerate([('0988FC','50F5FF','0948B8'),('FF483D','FFCC56','B22246')]):
    loft((0,0,0),[(-.04,.078,.074),(-.012,.069,.067),(.015,.063,.062),
        (.036,.059,.060),(.06,.06,.062),(.09,.064,.068),(.123,.069,.071)],skin,24)
    finish("Neck")
    # A single fitted shirt. Extra cross sections maintain the waist
    # silhouette when the pelvis rotates ahead of the shoulder girdle.
    jersey=[(-.071,.172,.119),(-.022,.179,.123),(.014,.182,.126),
            (.056,.169,.119),(.101,.163,.113),(.14,.165,.116),
            (.185,.172,.120),(.23,.183,.125),(.275,.198,.136),
            (.318,.210,.142),(.363,.218,.144),(.402,.219,.139),
            (.433,.217,.130),(.458,.201,.120),(.478,.162,.106),(.512,.084,.079)]
    def panel(rows,color,extra=.002):
        loft((0,0,0),[(y,x+extra,z+extra) for y,x,z in rows],color,32)
    panel(jersey,base,0)
    panel(jersey[:4],shade)
    panel(jersey[12:],shade)
    panel(jersey[12:14],accent,.003)
    loft((0,0,0),[(.498,.109,.094),(.515,.087,.082),(.524,.082,.08)],dark,28)
    for sgn in (-1,1):
        for i in range(2,12):
            def seam(k):
                y,x,z=jersey[k]
                a=.35+.085*sin(k*.45)
                return (sgn*x*cos(a),y,z*sin(a))
            rod(seam(i),seam(i+1),.009,accent)
        rod((sgn*.085,.5,.049),(sgn*.189,.463,.045),.009,white)
    # Number and chest insignia follow the fabric instead of a billboard.
    def surface(x,y,sign=1):
        for (y0,w0,d0),(y1,w1,d1) in zip(jersey,jersey[1:]):
            if y<=y1:
                u=(y-y0)/(y1-y0)
                return (x,y,sign*((d0+u*(d1-d0))*sqrt(1-(x/(w0+u*(w1-w0)))**2)+.002))
    for x,segments in [(-.052,'abcdef'),(.052,'bc' if j else 'abc')]:
        for k,(dx,dy) in enumerate([(0,.352),(.035,.309),(.035,.222),(0,.18),(-.035,.222),(-.035,.309)]):
            if 'abcdef'[k] in segments:
                a,b=(0,.045) if dx else (.036,0)
                for t in (-1,0):
                    rod(surface(x+dx+t*a,dy+t*b),surface(x+dx+(t+1)*a,dy+(t+1)*b),.010,white)
    for i in range(3):
        x=-.129+i*.022
        rod(surface(x,.345,-1),surface(x+.015,.373,-1),.007,white)
        rod(surface(-.041+i*.031,.384),surface(-.027+i*.031,.409),.007,accent)
    finish("Chest")
    # Adult proportions, tapered jaw, layered hair and a fabric headband.
    loft((0,0,0),[(.571,.037,.055,0,-.035),(.588,.067,.077,0,-.026),
        (.625,.091,.10,0,-.012),(.67,.103,.116),(.721,.106,.119),
        (.762,.099,.106),(.795,.072,.082),(.811,.025,.039)],skin,28)
    ell((0,.742,.023),(.113,.107,.124),hair,24)
    ell((0,.684,.083),(.09,.08,.057),hair,18)
    for sg in (-1,1):
        ell((sg*.1,.667,.003),(.019,.031,.018),skin)
        ell((sg*.044,.676,-.105),(.014,.010,.006),white)
        ell((sg*.043,.676,-.11),(.007,.010,.004),dark)
        rod((sg*.025,.693,-.115),(sg*.067,.702,-.091),.005,hair)
        ell((sg*.097,.713,-.029),(.015,.044,.039),hair)
    ell((0,.648,-.115),(.011,.012,.011),skin)
    rod((-.018,.615,-.107),(.018,.615,-.107),.0028,'914F41')
    loft((0,0,0),[(.709,.114,.124),(.736,.116,.128),(.743,.114,.127)],white,32)
    for i in range(19):
        a=i*2*pi/19
        x=.076*sin(a); z=.083*cos(a)
        rod((x,.766,z),(x*1.22+(.027 if not j else -.025),.819+rng.random()*.035,z+.037),
            .037,hair if i%4 else '342D42',9,.007)
    box((0,.725,-.126),(.044,.014,.004),base)
    finish('Head')
    loft((0,0,0),[(-.105,.179,.137),(.033,.183,.14),(.064,.177,.134)],dark)
    finish('Hip',(0,.87,0))
    for s,side in [(-1,'L'),(1,'R')]:
        # A flared sleeve runs from the shirt seam to the cuff. Rotate the
        # section normals from lateral at the chest to axial at mid-arm.
        # (lateral offset, drop, angle, width, depth) in the bind pose.
        rings=[(-.093,.026,90,.074,.089),(-.064,.021,88,.078,.094),
               (-.037,.021,76,.075,.094),(-.014,.021,61,.070,.09),
               (0,.023,45,.062,.085),(.001,.043,26,.070,.084),
               (.001,.063,12,.075,.082),(0,.093,0,.073,.077),
               (0,.134,0,.070,.073),(0,.171,0,.067,.070)]
        pts=[]; faces=[]
        for k,(dx,drop,angle,w,d) in enumerate(rings):
            a=math.radians(angle)
            for i in range(24):
                u=w*sin(i*pi/12)
                if u*s<0 and 2<=k<=6: u*=1-.10*sin(pi*(k-1)/6)
                pts.append((s*dx+u*cos(a),drop-s*u*sin(a),d*cos(i*pi/12)))
                if k:
                    b=(k-1)*24+i
                    h=(k-1)*24+(i+1)%24
                    faces.append((b,h,h+24,b+24))
        # Fair the sleeve along its length, leaving both end rings fixed.
        for _ in range(2):
            pts=pts[:24]+[tuple((a+2*b+c)/4 for a,b,c in zip(pts[n-24],pts[n],pts[n+24]))
                            for n in range(24,len(pts)-24)]+pts[-24:]
        add(pts,faces,base)
        loft((0,0,0),[(.136,.072,.075),(.151,.071,.074),(.172,.069,.072)],shade,24)
        loft((0,0,0),[(.151,.072,.075),(.160,.071,.074)],accent,24)
        finish('UpperTwist'+side)
        # The inner elbow crease and the olecranon lie on opposite
        # sides of the flexion plane. Local -Z becomes posterior in bind().
        loft((0,0,0),[
            (.138,.056,.058),(.172,.058,.060),(.206,.059,.063,0,.003),
            (.241,.055,.058,0,.004),(.274,.047,.051,0,.002),
            (.298,.044,.047),(.315,.043,.044,0,-.001),
            (.328,.043,.043,0,-.003),(.340,.044,.044,0,-.004),
            (.351,.043,.044,0,-.003),(.366,.044,.046,0,-.001),
            (.386,.047,.048,0,.001),(.410,.049,.051,0,.002),
            (.437,.048,.050,0,.003),(.469,.045,.047),
            (.51,.039,.043),(.54,.036,.038),(.558,.035,.037)],skin,24)
        finish('Arm'+side)
        # The wristband covers the seam between the radius and hand.
        loft((0,0,0),[(.21,.036,.037),(.255,.031,.034),
                       (.29,.032,.032),(.31,.031,.031)],skin,24)

        loft((0,0,0),[(.188,.042,.046),(.2,.044,.046),(.23,.039,.042),
                       (.258,.038,.039),(.264,.036,.037)],white if s==1 else shade,20)
        rod((0,.236,0),(0,.245,0),.042,accent,20)
        finish('Wrist'+side)
        if side=='R':
            # The heel bridges the wrist and the rigid grip.
            ell((0,.022,0),(.032,.036,.035),skin)
            finish('HandR')
            racket_fist()
        else:
            ell((0,.048,0),(.039,.055,.024),skin)
            for i in range(4):
                x=(i-1.5)*.017
                tip=(.131,.146,.152,.145)[i]
                rod((x,.067,0),(x*1.28,tip,.016),.009,skin,10,.007)
                ell((x*1.28,tip,.016),(.007,.008,.007),skin,10)
            rod((.028,.034,0),(.061,.091,.014),.014,skin,10,.01)
            finish('HandL')
        # Continuous quadriceps, knee and calf under the shorts and sock.
        loft((0,0,0),[
            (.22,.098,.11),(.275,.087,.095),(.321,.078,.084),
            (.364,.068,.074),(.387,.066,.072,0,.006),(.405,.066,.073,0,.009),
            (.425,.063,.067,0,.007),(.451,.06,.064),(.492,.065,.073,0,-.007),
            (.535,.065,.075,0,-.011),(.572,.058,.064,0,-.008),
            (.61,.05,.054)],skin,20)
        loft((0,0,0),[(-.045,.083,.101),(.009,.103,.12),(.064,.111,.125),
              (.14,.109,.124),(.23,.106,.118),(.251,.109,.118)],dark,24)
        rod((0,.235,0),(0,.26,0),.118,shade,24)
        box((s*.105,.127,0),(.019,.21,.058),base)
        finish('Thigh'+side,(s*.13,.41,0))
        loft((0,0,0),[(.155,.070,.076),(.21,.067,.071),(.32,.053,.057),
                       (.41,.049,.052)],white,16)
        for v in [.18,.211]: rod((0,v,0),(0,v+.019,0),.071,base,14)
        finish('Calf'+side,(s*.36,.42,0))
        # Continuous heel-to-toe sections with extra loops at the ball.
        profile=[(.085,.028,.0),(.066,.057,.042),(.026,.064,.062),
            (-.024,.062,.057),(-.07,.058,.031),(-.094,.064,.014),
            (-.115,.067,.002),(-.136,.069,-.006),(-.17,.068,-.016),
            (-.198,.055,-.024),(-.218,.026,-.041)]
        def shoe_band(lo,hi,c,pad):
            pts=[]; faces=[]
            for k,(z,w,h) in enumerate(profile):
                lift=max(0,-z-.16)*.27
                for dx,dy in [(-1,0),(1,0),(.91,1),(-.91,1)]:
                    top=h if hi is None else hi
                    pts.append((dx*(w+pad),lo+dy*(top-lo)+lift,z))
                if k:
                    for i in range(4):
                        a=(k-1)*4+i; b=(k-1)*4+(i+1)%4
                        faces.append((a,a+4,b+4,b))
            faces.extend([(0,1,2,3),tuple(reversed(range(len(pts)-4,len(pts))))])
            add(pts,faces,c)
        shoe_band(-.11,-.095,shade,.004)
        shoe_band(-.095,-.074,white,.005)
        shoe_band(-.074,None,white,0)
        for sg in (-1,1):
            rod((sg*.059,-.014,.04),(sg*.06,-.055,-.095),.012,base)
            rod((sg*.064,-.055,-.095),(sg*.065,-.037,-.156),.008,accent)
        for i in range(4): box((0,.05-i*.014,-.044-.021*i),(.079,.011,.012),shade)
        finish('Shoe'+side)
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

