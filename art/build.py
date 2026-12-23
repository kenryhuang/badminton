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
def loft(p,sections,c,n=16,shape=None):
    pts=[]; faces=[]
    for j,row in enumerate(sections):
        y,rx,rz,*off=row
        dx,dz=off or (0,0)
        for i in range(n):
            a=2*pi*i/n
            pt=(p[0]+dx+rx*sin(a),p[1]+y,p[2]+dz+rz*cos(a))
            pts.append(shape(*pt) if shape else pt)
            if j:
                k=(j-1)*n+i; h=(j-1)*n+(i+1)%n
                faces.append((k,h,h+n,k+n))
    faces.extend([tuple(reversed(range(n))),tuple(range(len(pts)-n,len(pts)))])
    add(pts,faces,c)

def muscle(sections,skin,shape):
    # Interpolate the longitudinal profile before skinning. Extra loops
    # can take their own bend weights instead of spanning the joint.
    rows=[(*r,0,0) if len(r)==3 else r for r in sections]
    refined=[]
    for i,(a,b) in enumerate(zip(rows,rows[1:])):
        prev=rows[max(i-1,0)]
        nxt=rows[min(i+2,len(rows)-1)]
        refined.append(a)
        refined.append(tuple((9*(u+v)-p-q)/16 for p,u,v,q in zip(prev,a,b,nxt)))
    loft((0,0,0),refined+[rows[-1]],skin,32,shape)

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

def bulge(x,center,radius):
    return math.exp(-((x-center)/radius)**2)

def section(rows,y):
    """Interpolate a cross section for details sewn onto a curved surface."""
    for a,b in zip(rows,rows[1:]):
        if y<=b[0]:
            t=(y-a[0])/(b[0]-a[0])
            return [p+t*(q-p) for p,q in zip(a[1:],b[1:])]
    return rows[-1][1:]

def head(base,variant):
    # Head coordinates relative to the same hip datum as the shirt.
    # Taper the jaw at the sides while retaining the chin in profile.
    skull=[
        (.595,.014,.020,0,-.066),(.598,.024,.032,0,-.056),
        (.606,.037,.045,0,-.045),(.616,.048,.057,0,-.031),
        (.629,.056,.067,0,-.022),(.640,.061,.074,0,-.016),
        (.651,.064,.083,0,-.005),(.664,.067,.090,0,.004),
        (.675,.070,.096,0,.009),(.686,.074,.100,0,.012),
        (.695,.075,.099,0,.013),(.704,.075,.098,0,.014),
        (.714,.075,.102,0,.014),(.724,.076,.103,0,.014),
        (.744,.079,.101,0,.014),(.760,.082,.096,0,.014),
        (.778,.081,.090,0,.014),(.797,.074,.078,0,.014),
        (.813,.056,.062,0,.014),(.824,.033,.037,0,.014),
        (.828,.010,.012,0,.014)]
    def face(x,y,z):
        if z<0:
            u=abs(x)
            # Cheekbones, eye sockets, bridge and the ridge above the brow.
            z+=min(1,-z/.046)*(
                -.009*bulge(u,.044,.018)*bulge(y,.683,.017)
                +.004*bulge(u,.031,.016)*bulge(y,.703,.008)
                -.006*bulge(u,.028,.019)*bulge(y,.716,.007)
                -.010*bulge(u,0,.010)*bulge(y,.688,.026)
                -.004*bulge(u,.015,.014)*bulge(y,.642,.015))
        return x,y,z
    loft((0,0,0),skull,skin,64,face)
    def front(x,y):
        w,d,_,dz=section(skull,y)
        return face(x,y,dz-d*sqrt(1-(x/w)**2))[2]
    def line(path,color):
        for (x,y,r),(u,v,t) in zip(path,path[1:]):
            rod((x,y,front(x,y)-.0008),(u,v,front(u,v)-.0008),r,color,10,t)

    loft((0,0,0),[(.657,.004,.006,0,-.088),(.661,.012,.010,0,-.090),
        (.666,.012,.013,0,-.094),(.671,.009,.014,0,-.094),
        (.679,.007,.012,0,-.091),(.700,.006,.009,0,-.086),
        (.713,.004,.006,0,-.085)],skin,20)
    for s in (-1,1):
        ell((s*.075,.687,.010),(.011,.027,.016),skin,20)
        ell((s*.082,.689,.006),(.004,.016,.009),'C57954')
        ell((s*.010,.664,-.095),(.006,.005,.006),skin)
        ell((s*.008,.661,-.100),(.003,.0015,.0018),'914F41')
        # Almond shaped eyelids follow the orbital surface.
        points=[]; faces=[]
        for i in range(17):
            u=i/16
            x=s*(.017+.028*u)
            mid=.701+.002*u
            for t in (-1,0,1):
                y=mid+(.005 if t>0 else .0035)*max(.1,sin(pi*u))*t
                points.append((x,y,front(x,y)-.0015-.001*(1-t*t)))
            if i:
                for k in (3*i,3*i+1):
                    f=(k-3,k-2,k+1,k)
                    faces.append(f if s==1 else f[::-1])
        add(points,faces,'F4E4D4')
        ell((s*.031,.702,front(.031,.702)-.0025),(.0048,.0045,.0019),hair)
        line([(s*(.017+.028*i/8),.701+.002*i/8+.005*sin(pi*i/8),.0012)
              for i in range(9)],hair)
        line([(s*x,y,r) for x,y,r in [(.014,.713,.002),(.024,.715,.003),
            (.037,.718,.003),(.044,.718,.0023),(.052,.714,.0006)]],hair)
        line([(0,.634,.002),(s*.006,.635,.0023),(s*.014,.634,.0017),
              (s*.021,.633,.0005)],'914F41')
    ell((0,.631,-.090),(.013,.0025,.0017),'C57954')

    # Follow the occiput behind the ears. A second set of rings forms
    # the short sweep above the band, with a slightly off-centre part.
    loft((0,0,0),[(.638,.035,.019,0,.053),(.652,.053,.032,0,.055),
        (.667,.063,.043,0,.058),(.682,.071,.054,0,.057),
        (.695,.075,.062,0,.053),(.706,.077,.071,0,.046),
        (.720,.079,.084,0,.037),(.731,.081,.095,0,.025),
        (.744,.082,.101,0,.017)],hair,48)
    def crop(x,y,z):
        t=max(0,(y-.756)/.092)
        side=1 if variant else -1
        ridge=sin(350*(x-.48*side*(y-.75))+65*z)*.0012
        lift=t*(.004*side*sin(28*x)+ridge)
        return (x+.009*side*t,y+lift,z-.004*t)
    loft((0,0,0),[(.738,.080,.103,0,.014),(.754,.086,.104,0,.014),
        (.766,.087,.102,0,.014),(.783,.086,.100,0,.013),
        (.799,.083,.095,0,.009),(.814,.077,.089,0,.006),
        (.828,.068,.078,0,.002),(.839,.052,.061,0,-.005),
        (.845,.033,.042,0,-.011),(.847,.010,.018,0,-.014)],hair,56,crop)
    for s in (-1,1):
        loft((s*.072,.70,-.014),[(-.018,.002,.004),(.001,.005,.013),
             (.022,.006,.024),(.033,.006,.026)],hair,20)
    loft((0,0,.014),[(.728,.085,.109),(.731,.086,.110),
        (.751,.088,.110),(.755,.087,.108)],white,48)
    box((0,.741,-.096),(.031,.008,.002),base)
    finish('Head')

def torso(base,accent,shade,variant):
    def neck(x,y,z):
        # Sternocleidomastoid runs diagonally from behind the ear to the clavicle.
        z-=.004*bulge(abs(x),.019+.31*y,.008)*max(0,-z/.047)
        return x,y,z
    loft((0,0,0),[(-.065,.106,.085,0,.009),(-.029,.089,.074,0,.009),
        (.005,.069,.064,0,.008),(.029,.058,.058,0,.008),
        (.048,.054,.056,0,.009),(.074,.052,.056,0,.010),
        (.102,.054,.058,0,.011),(.135,.058,.059,0,.010)],skin,36,neck)
    finish("Neck")
    # Pelvis, obliques, rib cage, pectorals and a sloping trapezius line.
    jersey=[(-.052,.186,.126,0,.002),(-.026,.181,.123,0,.002),
        (.012,.172,.118,0,0),(.050,.159,.107,0,-.002),
        (.092,.149,.102,0,-.004),(.131,.145,.101,0,-.006),
        (.162,.148,.104,0,-.006),(.195,.156,.108,0,-.003),
        (.229,.167,.113,0,0),(.267,.179,.119,0,.002),
        (.296,.186,.121,0,.002),(.316,.190,.124,0,.002),
        (.340,.194,.128,0,.003),(.366,.198,.129,0,.004),
        (.393,.203,.127,0,.005),(.420,.207,.123,0,.006),
        (.449,.209,.116,0,.007),(.471,.208,.109,0,.008),
        (.496,.202,.096,0,.008),(.520,.180,.079,0,.008),
        (.526,.153,.076,0,.008),(.535,.112,.072,0,.008),
        (.546,.084,.066,0,.008),(.551,.067,.060,0,.008)]
    def contour(x,y,z):
        u=abs(x)
        front=z<0
        # A shallow centre line between the pecs / scapulae.
        bump=bulge(u,.089,.060)*bulge(y,.354 if front else .379,.061)
        cleft=bulge(u,0,.024)*bulge(y,.352,.090)
        z+=(1 if front else -1)*(.005*cleft-.010*bump)*min(1,abs(z)/.080)
        return x,y,z
    # Cut two armholes in the same fabric grid. Each rim is shared
    # with the first sleeve strip, including its normals and skin weights.
    n=40
    low,high=11,19
    grid={}
    def vertex(p):
        index=len(V)
        x,y,z=p
        V.append((x,-z,y))
        return index
    def quad(indices,color):
        F.append(indices)
        C.append(color)
    for k,(y,w,d,_,dz) in enumerate(jersey):
        for i in range(n):
            if low<k<high and abs(i%20-10)<4:
                continue
            a=2*pi*i/n
            grid[k,i]=vertex(contour(w*sin(a),y,dz+d*cos(a)))
    for k in range(len(jersey)-1):
        color=dark if k<2 else (accent if k==16 else shade if k>16 else base)
        for i in range(n):
            if low<=k<high and 6<=i%20<14:
                continue
            h=(i+1)%n
            quad((grid[k,i],grid[k,h],grid[k+1,h],grid[k+1,i]),color)
    # Shoulder cap to cuff. The angle turns the hoop from vertical at
    # the chest to horizontal at the biceps. Keep the inner seam short.
    # centre x/y, radial width, depth, tilt, blend towards upper arm
    rings=[
        (.193,.418,.098,.086,87,.055),(.207,.417,.097,.092,79,.16),
        (.219,.414,.094,.094,65,.28),(.227,.410,.090,.092,51,.40),
        (.232,.401,.085,.087,36,.52),(.234,.386,.080,.082,23,.64),
        (.234,.368,.075,.078,12,.75),(.233,.346,.071,.074,5,.85),
        (.232,.327,.069,.071,1,.94),(.231,.305,.067,.069,0,1.),
        (.231,.291,.066,.068,0,1.),(.231,.284,.066,.068,0,1.),
        (.231,.275,.066,.068,0,1.),(.231,.275,.051,.051,0,1.)]
    sleeve_blends={}
    for s in (-1,1):
        centre=10 if s==1 else 30
        rim=[grid[k,centre+s*4] for k in range(low,high)]
        rim+=[grid[high,centre+s*i] for i in range(4,-4,-1)]
        rim+=[grid[k,centre-s*4] for k in range(high,low,-1)]
        rim+=[grid[low,centre+s*i] for i in range(-4,4)]
        strips=[rim]
        for cx,cy,w,d,tilt,t in rings:
            a=math.radians(tilt)
            ring=[]
            for i in range(32):
                b=(i-4)*pi/16
                u=w*sin(b)
                under=max(0,-sin(b))
                # Ease the inner seam over the armpit as the arm lifts.
                y=cy+u*sin(a)-.007*under**2*bulge(cy,.384,.031)
                index=vertex((s*(cx+u*cos(a)),y,.004*(1-t)-d*cos(b)))
                sleeve_blends[index]=t**(1+.40*under)
                ring.append(index)
            strips.append(ring)
            color=accent if cy==.284 else shade if cy<=.305 else base
            for i in range(32):
                h=(i+1)%32
                prev=strips[-2]
                q=(prev[i],prev[h],ring[h],ring[i])
                quad(q if s>0 else q[::-1],color)
        # Blend the rectangular corners into the oval shoulder cap.
        for _ in range(4):
            changes={}
            for k,ring in enumerate(strips[:8]):
                for i,index in enumerate(ring):
                    adjacent=[ring[i-1],ring[(i+1)%32],strips[k+1][i]]
                    if k: adjacent.append(strips[k-1][i])
                    changes[index]=tuple((2*c+sum(V[v][j] for v in adjacent))/(2+len(adjacent))
                                         for j,c in enumerate(V[index]))
            for index,p in changes.items(): V[index]=p
    loft((0,0,.008),[(.537,.108,.078),(.545,.092,.074),
                       (.554,.076,.069),(.559,.065,.064)],dark,40)
    def surface(x,y,sign=1):
        w,d,_,dz=section(jersey,y)
        return contour(x,y,dz+sign*(d*sqrt(1-(x/w)**2)+.002))
    for s in (-1,1):
        for a,b in zip(jersey[2:11],jersey[3:12]):
            rod(surface(s*a[1]*.95,a[0]),surface(s*b[1]*.95,b[0]),.005,accent)
    for x,segments in [(-.047,'abcdef'),(.047,'bc' if variant else 'abc')]:
        for k,(dx,dy) in enumerate([(0,.354),(.030,.311),(.030,.225),(0,.182),(-.030,.225),(-.030,.311)]):
            if 'abcdef'[k] in segments:
                a,b=(0,.044) if dx else (.031,0)
                for i in range(-3,3):
                    rod(surface(x+dx+i*a/3,dy+i*b/3),surface(x+dx+(i+1)*a/3,dy+(i+1)*b/3),.007,white)
    for i in range(3):
        x=-.124+i*.019
        rod(surface(x,.356,-1),surface(x+.014,.381,-1),.005,white)
        rod(surface(-.037+i*.027,.394),surface(-.024+i*.027,.417),.006,accent)
    finish("Chest")
    shorts_mesh(base,shade)
    return sleeve_blends

def shorts_mesh(base,shade):
    # One continuous shell. Both legs share the saddle from the centre
    # front to the centre back, including normals and skin influences.
    def vertex(x,y,z):
        V.append((x,-z,y))
        return len(V)-1
    def strip(top,bottom,side=1,hem=False):
        for i in range(len(top)):
            j=(i+1)%len(top)
            quad=(top[i],bottom[i],bottom[j],top[j])
            F.append(quad if side>0 else quad[::-1])
            C.append(shade if hem else base if len(top)==32 and i==8 else dark)
    ring=[]
    for drop,w,d,offset in [(-.012,.165,.111,.003),(.018,.179,.119,.006),
                             (.048,.192,.126,.009),(.080,.199,.128,.011)]:
        row=[]
        for i in range(48):
            a=i*pi/24
            x=w*sin(a)
            rear=max(0,cos(a))
            z=offset+d*cos(a)+.021*rear*bulge(abs(x),.091,.063)
            row.append(vertex(x,-drop-.026*rear**4*(drop/.08)**2,z))
        if ring: strip(ring,row)
        ring=row
    bridge=[]
    for i in range(1,8):
        t=i/8
        bridge.append(vertex(0,-.080-.026*t-.037*sin(pi*t),.010-.128*cos(pi*t)))
    for s in (-1,1):
        top=[ring[s*i] for i in range(25)]+bridge
        # Taper into the quadriceps, then turn the fabric under the
        # opening. The return sits inside the upper leg even from below.
        for drop,w,d,offset in [(.118,.102,.127,.009),(.154,.103,.119,.004),
                                 (.181,.101,.112,0),(.203,.099,.108,-.002),
                                 (.216,.099,.108,-.002),(.220,.098,.107,-.002),
                                 (.221,.094,.103,-.002),(.218,.086,.093,-.002)]:
            row=[]
            for i in range(32):
                a=(i-4)*pi/16
                x=.104+w*sin(a)
                y=-drop+.016*max(0,sin(a))**3*bulge(drop,.22,.058)
                # Follow the seat into the back of each thigh. Lower
                # the inner seam gradually as it leaves the shared saddle.
                y-=max(0,.174-drop)*(.30*max(0,cos(a))+.49*max(0,-sin(a)))
                row.append(vertex(s*x,y,offset+d*cos(a)))
            strip(top,row,s,drop>.21)
            top=row
    shorts=finish('Hip')
    bpy.context.view_layer.objects.active=shorts
    surface=shorts.modifiers.new('Seat and rolled hems','SUBSURF')
    surface.levels=1
    bpy.ops.object.modifier_apply(modifier=surface.name)

def export(name):
    if '--court' not in sys.argv or name=='court':
        bpy.ops.wm.save_as_mainfile(filepath=str(root/'art'/(name+'.blend')))
        bpy.ops.export_scene.gltf(filepath=str(root/'models'/(name+'.glb')),export_format='GLB',export_yup=True,export_cameras=False,export_animations=False)
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete()
white='F3FBFF'; dark='11203B'; skin='FFAE78'; hair='201E31'; lime='CCFF36'
for j,(base,accent,shade) in enumerate([('0988FC','50F5FF','0948B8'),('FF483D','FFCC56','B22246')]):
    sleeve_blends=torso(base,accent,shade,j)
    head(base,j)
    for s,side in [(-1,'L'),(1,'R')]:
        # Limb coordinates run down from the joint, +Z is anterior.
        # Let the biceps and triceps peak at different levels. Flatten
        # the inside of the elbow and pick up the lateral forearm ridge.
        def arm(x,y,z):
            front=max(0,z/.055)
            back=max(0,-z/.055)
            z+=.007*front*bulge(y,.212,.043)*bulge(x,-s*.010,.031)
            z-=.006*back*bulge(y,.180,.058)*bulge(x,s*.012,.037)
            z-=.005*back*bulge(y,.341,.024)*bulge(x,0,.022)
            # Brachialis runs past the biceps into the outer forearm.
            x+=s*.0025*bulge(y,.366,.082)*bulge(x,s*.039,.024)
            z+=.003*front*bulge(y,.301,.044)*bulge(x,-s*.019,.024)
            z+=front*(.004*bulge(y,.304,.023)+.0018*bulge(y,.377,.036))
            return x,y,z
        muscle([
            (.112,.052,.054),(.125,.055,.058),
            (.148,.056,.058),(.166,.055,.058),
            (.188,.054,.058),(.207,.053,.057,0,.002),
            (.224,.049,.054,0,.003),(.244,.047,.052,0,.003),
            (.266,.045,.049,0,.002),(.287,.043,.046,0,.001),
            (.304,.042,.044),(.316,.042,.043,0,-.001),
            (.329,.043,.042,0,-.002),(.340,.043,.042,0,-.002),
            (.351,.0425,.0425,0,-.001),(.364,.0424,.043),
            (.380,.0425,.0438,0,.0007),(.399,.0425,.0445,0,.0013),
            (.418,.042,.0446,0,.0016),(.438,.041,.044,0,.0017),
            (.458,.0395,.0427,0,.0015),(.485,.037,.040,0,.001),
            (.508,.0345,.037,0,.0005),(.533,.032,.0336),(.561,.030,.030)],skin,arm)
        finish('Arm'+side)
        loft((0,0,0),[(.196,.032,.034),(.227,.029,.028),(.259,.029,.025),
                       (.278,.030,.024),(.289,.031,.025),(.308,.030,.026)],skin,24)
        loft((0,0,0),[(.188,.036,.038),(.191,.037,.039),(.216,.035,.035),
                      (.241,.033,.032),(.248,.032,.031)],white if s==1 else shade,24)
        loft((0,0,0),[(.227,.035,.035),(.235,.034,.034)],accent,24)
        finish('Wrist'+side)
        if side=='R':
            # The heel bridges the wrist and the rigid grip.
            ell((0,.022,0),(.032,.036,.035),skin)
            finish('HandR')
            racket_fist()
        else:
            loft((0,0,0),[(-.013,.026,.020),(.008,.031,.021),
                (.033,.037,.022),(.058,.039,.020),(.078,.038,.017),
                (.090,.030,.013)],skin,24)
            for i,tip in enumerate((.138,.156,.164,.155)):
                x=(i-1.5)*.018
                base_y=.074 if i==0 else .081
                finger=[(x,base_y,.002),(x*1.17,(base_y+tip)/2,.003),
                        (x*1.26,tip-.017,.010),(x*1.30,tip,.019)]
                for k,(a,b) in enumerate(zip(finger,finger[1:])):
                    r=.010-.001*k
                    rod(a,b,r,skin,12,r-.001)
                    ell(b,(r-.001,)*3,skin,12)
            rod((.023,.026,0),(.049,.062,.009),.016,skin,14,.012)
            rod((.049,.062,.009),(.061,.091,.020),.012,skin,14,.009)
            ell((.061,.091,.020),(.009,.010,.009),skin)
            finish('HandL')
        # Full quadriceps taper into the kneecap. The medial head
        # ends lower than the lateral one, above the inside of the knee.
        def leg(x,y,z):
            inner=bulge(x,-s*.048,.031)
            outer=bulge(x,s*.055,.040)
            z+=max(0,z/.08)*(.009*inner*bulge(y,.348,.034)
                +.008*outer*bulge(y,.275,.063)
                +.010*bulge(x,0,.034)*bulge(y,.404,.027))
            z-=max(0,-z/.07)*(.0035*inner*bulge(y,.524,.066)
                +.0025*outer*bulge(y,.507,.070)
                +.004*bulge(y,.358,.035)+.002*bulge(y,.457,.046))
            return x,y,z
        muscle([
            (.163,.089,.096,-s*.005,0),(.184,.094,.101,-s*.005,.002),
            (.211,.093,.099,-s*.005,.003),(.235,.090,.097,-s*.005,.004),
            (.258,.086,.092,-s*.005,.005),(.280,.081,.087,-s*.005,.006),(.304,.075,.081,-s*.004,.006),
            (.325,.069,.075,-s*.003,.005),(.342,.066,.070,-s*.003,.005),
            (.358,.064,.068,-s*.002,.005),(.373,.062,.065,-s*.001,.004),
            (.388,.061,.063,0,.004),(.400,.061,.062,0,.004),
            (.411,.061,.062,0,.003),(.424,.060,.061,0,.001),
            (.439,.0585,.061,0,-.002),(.454,.0576,.061,0,-.0045),
            (.476,.057,.0615,-s*.0005,-.0075),(.495,.0567,.062,-s*.001,-.0095),
            (.517,.056,.062,-s*.0015,-.011),(.541,.0546,.0605,-s*.002,-.012),
            (.563,.0524,.0578,-s*.002,-.0125),(.586,.0496,.0544,-s*.0015,-.0124),
            (.606,.0465,.0508,-s*.0008,-.0117),(.632,.0423,.046,0,-.010),
            (.655,.039,.042,0,-.009),(.680,.036,.039,0,-.007)],skin,leg)
        finish('Thigh'+side)
        # Taper the sock into the Achilles and flare over the ankle.
        loft((0,0,0),[(.229,.046,.051,0,-.010),(.249,.044,.047,0,-.009),
            (.277,.040,.043,0,-.008),(.316,.036,.039,0,-.006),
            (.350,.034,.037,0,-.004),(.370,.034,.038,0,-.004),
            (.388,.037,.041,0,-.003),(.411,.038,.045)],white,28)
        for v in [.238,.258]:
            w=.047-(v-.238)*.145
            loft((0,0,0),[(v,w,w+.005,0,-.01),(v+.010,w-.001,w+.004,0,-.009)],base,28)
        finish('Calf'+side)
        # Preserve heel and toe contact coordinates. The upper narrows
        # into the arch, then fans out towards the ball of the foot.
        profile=[(.085,.019,-.016),(.080,.036,.001),(.066,.045,.034),
            (.046,.049,.051),(.019,.050,.046),(-.009,.049,.047),
            (-.037,.048,.050),(-.059,.048,.037),(-.079,.050,.017),
            (-.098,.053,.001),(-.117,.056,-.013),(-.136,.058,-.023),
            (-.154,.058,-.030),(-.175,.056,-.034),(-.195,.049,-.041),
            (-.209,.037,-.050),(-.218,.014,-.061)]
        def shoe_band(section,color):
            pts=[]; faces=[]
            count=len(section)
            for k,(z,w,h) in enumerate(profile):
                lift=max(0,-z-.16)*.27
                arch=bulge(z,-.043,.044)
                for dx,level,pad in section:
                    x=dx*(w+pad)
                    y=level if level<0 else -.076+level*(h+.076)
                    y+=.009*arch*max(0,-dx*s) if y<-.09 else 0
                    pts.append((x,y+lift,z))
                if k:
                    for i in range(count):
                        a=(k-1)*count+i; b=(k-1)*count+(i+1)%count
                        faces.append((a,a+count,b+count,b))
            faces.extend([tuple(range(count)),tuple(reversed(range(len(pts)-count,len(pts))))])
            add(pts,faces,color)
        def sole(lo,hi,pad,c):
            shoe_band([(-.94,lo,pad),(.94,lo,pad),(1,lo+.004,pad),
                       (1,hi-.003,pad),(.97,hi,pad),(-.97,hi,pad),
                       (-1,hi-.003,pad),(-1,lo+.004,pad)],c)
        sole(-.110,-.098,.005,shade)
        sole(-.098,-.075,.006,white)
        curve=[(1,0,0),(.99,.33,0),(.92,.59,0),(.78,.79,0),
               (.58,.92,0),(.31,.98,0)]
        shoe_band([(-1,0,0)]+curve+[(0,1,0)]+[(-x,y,0) for x,y,_ in curve[:0:-1]],white)
        for sg in (-1,1):
            rod((sg*.048,-.028,.050),(sg*.050,-.063,-.076),.008,base)
            rod((sg*.050,-.063,-.076),(sg*.055,-.048,-.128),.005,accent)
        for i in range(5):
            z=-.048-.016*i
            w,h=section(profile[::-1],z)
            for sg in (-1,1):
                rod((0,h+.003,z),(sg*w*.54,h-.006,z+.005),.0035,shade)
        finish('Shoe'+side)
    rig.bind(sleeve_blends)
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
