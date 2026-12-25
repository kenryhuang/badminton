"""Blender 5: blender -b --factory-startup -P art/build.py
Authoring coordinates are Godot metres; convert to Blender when building meshes.
"""
import bpy, math, random, pathlib, sys
from math import sin,cos,pi,sqrt
from mathutils import Vector
root=pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0,str(root/"art"))
import rig
import anatomy
import surfaces
from anatomy import bulge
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

def limb(rows,side,sculpt,color,samples):
    # Reflect the coordinates, not the winding, for the opposite limb.
    def shape(x,y,z):
        u,y,z=sculpt(x*side,y,z)
        return u*side,y,z
    stations=[(y,w,d,side*dx,dz) for y,w,d,dx,dz in anatomy.profile(rows)]
    loft((0,0,0),stations,color,samples,shape)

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

def fabric_tone(x,y,z):
    # Low-frequency occlusion in the folds, independent of team colours.
    u=abs(x)
    if z<0:
        line=y-.29*(u-.086)
        shade=.12*bulge(line,.307,.025)*bulge(u,.095,.069)
        shade+=.09*bulge(y-.16*u,.428,.016)*bulge(u,.107,.063)
        shade+=.10*bulge(u-.51*(y-.370),.149,.017)*bulge(y,.396,.043)
    else:
        line=y-.48*(u-.105)
        shade=.14*bulge(line,.318,.030)*bulge(u,.108,.055)
        shade+=.11*bulge(u,.049+.48*(y-.380),.022)*bulge(y,.398,.064)
        shade+=.08*bulge(y+.36*u,.439,.021)*bulge(u,.093,.052)
    shade+=.09*bulge(u,0,.026)*bulge(y,.376,.086)
    shade+=.20*bulge(u,.184,.042)*bulge(y,.330,.050)
    shade+=.09*bulge(u,.164,.023)*bulge(y,.418,.068)
    shade+=.10*bulge(y-.31*(u-.230),.354,.024)*bulge(u,.232,.044)
    shade+=.14*bulge(u,.076,.042)*bulge(y,.528,.022)
    shade+=.10*bulge(u,.126,.065)*bulge(y+.38*(u-.124)+.045*x,.091,.018)
    return 1-shade

def surface_tones():
    # Author in local metres before binding. The shirt uses a neutral
    # multiplier so that the same shading survives every kit selection.
    mat=material(skin)
    mat.name='Skin'
    nodes=mat.node_tree
    if not nodes.nodes.get('Skin tint'):
        tint=nodes.nodes.new('ShaderNodeVertexColor')
        tint.name='Skin tint'
        tint.layer_name='Tone'
        tint.location=(-400,270)
        nodes.links.new(tint.outputs['Color'],nodes.nodes['Principled BSDF'].inputs['Base Color'])
    r,g,b,_=mat.diffuse_color
    for obj in bpy.context.scene.objects:
        if obj.type!='MESH': continue
        attr=obj.data.color_attributes.new(name='Tone',type='BYTE_COLOR',domain='POINT')
        skin_points={i for f in obj.data.polygons if obj.data.materials[f.material_index]==mat
                     for i in f.vertices}
        if skin_points:
            surfaces.skin_uv(obj.data,mat)
        side=1 if obj.name.endswith('R') else -1
        for v in obj.data.vertices:
            x,back,y=v.co
            if v.index not in skin_points:
                tone=fabric_tone(x,y,-back) if obj.name=='Chest' else 1
                if obj.name in ('Hip','Chest'):
                    if obj.name=='Hip':
                        tone-=.31*bulge(y,-.048,.040)+.20*bulge(x,0,.048)
                    mix,fold=surfaces.cloth_vertex(x,back,y,obj.name=='Hip')
                    attr.data[v.index].color=(tone,mix,fold,1)
                    continue
                if obj.name.startswith('Shoe'):
                    tone-=.22*bulge(back,-.03,.045)*bulge(y,.012,.038)
                    tone-=.23*bulge(y,-.071,.010)
                if obj.name.startswith('Calf'):
                    tone-=.16*bulge(abs(x),.017,.010)*bulge(y,.352,.045)*max(0,back/.040)
                    tone-=.14*bulge(y,.392,.020)
                attr.data[v.index].color=(tone,tone,tone,1)
                continue
            shade=warm=0
            if obj.name.startswith('Thigh'):
                shade=.34*bulge(y,.194,.046)+.20*bulge(y,.641,.024)
                shade+=.19*bulge(y,.407,.028)*max(0,back/.06)
                shade+=.12*bulge(abs(x),.032,.012)*bulge(y,.410,.022)*max(0,-back/.062)
                shade+=.105*bulge(x*side,.010,.012)*bulge(y,.535,.080)*max(0,-back/.046)
                # Shallow separation of the lateral quad from the
                # hamstrings, and the two heads behind the shin.
                shade+=.18*bulge(back,.009-.30*(y-.28),.022)*bulge(y,.29,.076)*max(0,side*x/.08)
                shade+=.085*bulge(x,0,.021)*bulge(y,.515,.062)*max(0,back/.07)
                shade+=.14*bulge(x*side,-.028+.32*(y-.35),.022)*bulge(y,.354,.031)*max(0,-back/.07)
                shade+=.09*bulge(back,.020,.017)*bulge(y,.543,.065)
                warm=.145*bulge(y,.403,.052)
            elif obj.name.startswith('Arm'):
                shade=.36*bulge(y,.140,.041)+.23*bulge(y,.531,.024)
                shade+=.16*bulge(y-.18*side*x,.329,.016)*max(0,-back/.04)
                shade+=.09*bulge(y,.343,.026)*bulge(abs(x),.021,.010)*max(0,back/.040)
                shade+=.20*bulge(back,.004+.29*(y-.24),.018)*bulge(y,.23,.055)
                shade+=.09*bulge(x*side,.028-.29*(y-.40),.018)*bulge(y,.412,.070)*max(0,-back/.044)
                warm=.135*bulge(y,.341,.042)
            elif obj.name.startswith('Wrist'):
                shade=.22*bulge(y,.244,.012)
            elif obj.name=='Neck':
                shade=.36*bulge(y,.105,.041)+.17*bulge(abs(x),.001+.38*y,.009)*max(0,back/.05)
                shade+=.10*bulge(x,0,.011)*bulge(y,.079,.038)*max(0,-back/.05)
                shade+=.21*bulge(y,.018,.017)
            elif obj.name=='Head':
                shade=.20*bulge(y,.738,.019)
                front=max(0,back/.084)
                shade+=front*(.17*bulge(abs(x),.032,.020)*bulge(y,.700,.010)
                              +.18*bulge(abs(x),.012,.017)*bulge(y,.659,.007)
                              +.14*bulge(abs(x),.030,.020)*bulge(y,.711,.006)
                              +.12*bulge(x,0,.017)*bulge(y,.626,.006)
                              +.08*bulge(abs(x),.050,.015)*bulge(y,.648,.021))
                warm=.105*bulge(abs(x),.045,.024)*bulge(y,.679,.019)
                warm+=.075*front*bulge(x,0,.020)*bulge(y,.664,.013)
            attr.data[v.index].color=(r*(1-shade),g*(1-shade-warm),b*(1-shade-.68*warm),1)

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
    def ribbon(path,color,offset):
        pts=[]
        for x,y,r in path:
            for t in (-1,1):
                h=y+t*r
                pts.append((x,h,front(x,h)-offset))
        add(pts,[(i,i+1,i+3,i+2) for i in range(0,len(pts)-2,2)],color)
    def eye_surface(x,y):
        # A shared convex patch keeps the iris and catchlight clear of
        # the whites even where the socket crosses a skull profile ring.
        u=abs(x)-.030
        return front(x,.702)-.0024+.08*(y-.702)+3.8*u*u
    def iris(x,y,r,offset,color):
        pts=[(x,y,eye_surface(x,y)-offset)]
        for i in range(16):
            u=x+r*cos(pi*i/8)
            v=y+r*sin(pi*i/8)
            pts.append((u,v,eye_surface(u,v)-offset))
        add(pts,[(0,(i+1)%16+1,i+1) for i in range(16)],color)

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
        points=[]; faces=[]; upper=[]; lower=[]
        for i in range(17):
            u=i/16
            x=s*(.016+.030*u)
            mid=.700+.0028*u
            curve=sin(pi*u)**.76
            upper.append((x,mid+.0058*curve,.00035+.00063*curve))
            lower.append((x,mid-.0042*curve,.00021+.00029*curve))
            for t in (-1,0,1):
                y=mid+(.0058 if t>0 else .0042)*max(.07,curve)*t
                points.append((x,y,eye_surface(x,y)))
            if i:
                for k in (3*i,3*i+1):
                    f=(k-3,k-2,k+1,k)
                    faces.append(f if s==1 else f[::-1])
        add(points,faces,'F4E4D4')
        iris(s*.030,.702,.0049,.0004,hair)
        iris(s*.030,.702,.0042,.0006,'914F41')
        iris(s*.030,.702,.003,.00085,hair)
        iris(s*.030+.0015,.704,.00105,.0011,'F4E4D4')
        ribbon(upper,hair,.0034)
        ribbon(lower,'C57954',.0023)
        ribbon([(x,h+.0029,r*.54) for x,h,r in upper[2:-1]],'C57954',.0011)
        ribbon([(s*x,y,r) for x,y,r in [(.013,.713,.0005),(.016,.714,.002),
            (.023,.715,.0026),(.032,.717,.0028),(.040,.718,.0024),
            (.046,.717,.0016),(.052,.714,.0003)]],hair,.0015)
    # Taper both lips into the cheeks. A single fine line marks closure.
    lip=[]; mouth=[]
    for i in range(-12,13):
        t=i/12
        x=.022*t
        mid=.634+.0008*t*t
        thick=(1-t*t)*(.003+.0008*bulge(abs(t),.32,.19))
        lip.append((x,mid-.0004,thick+.00015))
        mouth.append((x,mid+.00045*bulge(t,0,.20),.00036+.00034*(1-t*t)))
    ribbon(lip,'C57954',.0015)
    ribbon(mouth,'914F41',.0021)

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
        u=abs(x)
        tendon=bulge(u,.006+.48*y,.010)*bulge(y,.074,.049)
        z-=max(0,-z/.047)*(.005*tendon+.003*bulge(u,0,.013)*bulge(y,.076,.019))
        z+=max(0,z/.060)*(.004*bulge(u,.024,.015)-.002*bulge(u,0,.011))*bulge(y,.074,.046)
        x*=1+.06*bulge(y,.033,.017)*max(0,z/.055)
        return x,y,z
    neck_rows=[(-.065,.087,.066,0,.002),(-.029,.071,.059,0,.003),
        (.005,.062,.055,0,.004),(.025,.058,.054,0,.005),
        (.039,.055,.054,0,.006),(.056,.050,.052,0,.007),
        (.074,.048,.053,0,.008),(.089,.049,.056,0,.009),
        (.102,.053,.058,0,.010),(.135,.058,.059,0,.010)]
    loft((0,0,0),anatomy.profile(neck_rows),skin,48,neck)
    finish("Neck")
    # Pelvis, obliques, rib cage, pectorals and a sloping trapezius line.
    jersey=[(-.052,.186,.126,0,.002),(-.026,.181,.123,0,.002),
        (.012,.172,.118,0,0),(.035,.166,.113,0,-.001),
        (.055,.161,.110,0,-.002),(.073,.157,.108,0,-.003),
        (.091,.154,.106,0,-.004),(.110,.152,.105,0,-.005),
        (.130,.151,.105,0,-.006),(.148,.152,.106,0,-.006),
        (.168,.154,.107,0,-.005),(.195,.159,.110,0,-.003),
        (.229,.170,.113,0,0),(.267,.183,.117,0,.002),
        (.296,.190,.119,0,.002),(.316,.195,.122,0,.002),
        (.330,.197,.124,0,.003),(.343,.199,.125,0,.003),
        (.356,.200,.126,0,.004),(.369,.202,.126,0,.004),
        (.382,.204,.125,0,.005),(.395,.206,.124,0,.005),
        (.408,.207,.122,0,.006),(.421,.208,.120,0,.006),
        (.434,.209,.118,0,.006),(.447,.209,.115,0,.007),
        (.460,.208,.111,0,.007),(.472,.206,.106,0,.008),
        (.484,.203,.101,0,.008),(.495,.198,.094,0,.008),
        (.504,.190,.088,0,.008),(.511,.178,.083,0,.008),
        (.518,.156,.079,0,.008),(.527,.133,.075,0,.008),
        (.536,.111,.071,0,.008),(.541,.097,.070,0,.008),
        # Roll the neckline inwards on the same grid, without a
        # separate floating collar or a cap underneath the neck.
        (.544,.092,.071,0,.008),(.550,.081,.069,0,.008),
        (.556,.069,.064,0,.008),(.557,.064,.060,0,.008),
        (.555,.060,.056,0,.008),(.549,.050,.048,0,.008)]
    def contour(x,y,z):
        u=abs(x)
        front=z<0
        # Separate the pecs at the sternum and sweep them up to the
        # anterior deltoid. The back has a longer, oblique scapular ridge.
        if front:
            level=y-.29*(u-.086)
            relief=.019*bulge(u,.086,.070)*bulge(level,.363,.062)
            relief-=.005*bulge(u,.090,.073)*bulge(level,.303,.021)
            clavicle=y-.16*u+.009*bulge(u,.046,.036)
            relief+=.007*bulge(u,.095,.065)*bulge(clavicle,.454,.017)
            relief-=.004*bulge(u,.111,.054)*bulge(clavicle,.482,.018)
            relief-=.006*bulge(u,0,.021)*bulge(y,.371,.081)
            # Taper the pectoral into the fold at the front of the arm.
            relief+=.006*bulge(u,.145,.032)*bulge(level,.372,.036)
        else:
            ridge=.100+.48*(y-.380)
            relief=.016*bulge(u,ridge,.047)*bulge(y,.388,.075)
            relief-=.004*bulge(u,ridge-.051,.018)*bulge(y,.377,.051)
            relief+=.011*bulge(u,.143,.044)*bulge(y,.293,.060)
            relief-=.007*bulge(u,0,.020)*bulge(y,.380,.113)
            relief+=.011*bulge(u,.065,.055)*bulge(y+.36*u,.493,.046)
        z+=(-1 if front else 1)*relief*min(1,abs(z)/.080)
        # Cloth pulls diagonally from the armpit towards the ribs.
        crease=y-.62*(u-.135)
        z+=z/.11*bulge(u,.129,.044)*(.005*bulge(crease,.284,.022)
                                      -.004*bulge(crease,.252,.018))
        # Short diagonal tension folds anchored at the side seams. Keep
        # the centre of the back flat underneath the number.
        side=bulge(u,.126,.068)
        line=y+.38*(u-.124)+.045*x
        drape=side*(.007*bulge(line,.068,.017)-.005*bulge(line,.091,.014)
                   +.004*bulge(line,.112,.019)-.003*bulge(y-.34*u,.111,.016))
        z+=drape*z/.11
        x+=drape*x/.16
        # The neck opening dips towards the sternum. Raise the
        # trapezius behind it to slope down into the shoulder cap.
        top=bulge(y,.553,.041)
        y+=top*(.006*bulge(u,.092,.052)-.021*bulge(u,0,.065)*max(0,-z/.063))
        return x,y,z
    # Cut two armholes in the same fabric grid. Each rim is shared
    # with the first sleeve strip, including its normals and skin weights.
    n=80
    half=8  # half the armhole width in grid cells
    low=15
    high=low+2*half
    grid={}
    def vertex(p):
        index=len(V)
        x,y,z=p
        V.append((x,-z,y))
        return index
    panels=[]
    def quad(indices,color,u,width,top,bottom,reverse=False):
        uv=((u,top),(u+width,top),(u+width,bottom),(u,bottom))
        if reverse:
            indices,uv=indices[::-1],uv[::-1]
        panels.append(uv)
        F.append(indices)
        C.append(color)
    for k,(y,w,d,_,dz) in enumerate(jersey):
        for i in range(n):
            if low<k<high and abs(i%(n//2)-n//4)<half:
                continue
            # Narrow a column of the actual shirt for the side stripe.
            # It shares vertices with the lifted hem and cannot float off.
            station=i
            if k<low:
                if i==17: station=16.38
                if i==63: station=63.62
            a=2*pi*station/n
            grid[k,i]=vertex(contour(w*sin(a),y,dz+d*cos(a)))
    for k in range(len(jersey)-1):
        height=jersey[k][0]
        color=dark if k<2 or height>=.541 else (accent if .447<=height<.472 else shade if height>=.472 else base)
        for i in range(n):
            if low<=k<high and -half<=i%(n//2)-n//4<half:
                continue
            h=(i+1)%n
            panel_color=accent if 2<=k<low and i in (16,63) else color
            quad((grid[k,i],grid[k,h],grid[k+1,h],grid[k+1,i]),panel_color,
                 ((i-n//4)%n)/n,1/n,.58-height,.58-jersey[k+1][0])
    # Shoulder cap to cuff. The angle turns the hoop from vertical at
    # the chest to horizontal at the biceps. Keep the inner seam short.
    # centre x/y, radial width, depth, tilt, blend towards upper arm
    rings=[
        (.192,.418,.095,.085,87,.055),(.206,.418,.094,.090,79,.16),
        (.219,.414,.092,.092,65,.28),(.227,.410,.089,.092,51,.40),
        (.232,.401,.084,.088,36,.52),(.234,.386,.080,.083,23,.64),
        (.234,.368,.075,.078,12,.75),(.233,.346,.071,.074,5,.85),
        (.232,.327,.069,.071,1,.94),(.231,.305,.067,.069,0,1.),
        (.231,.291,.066,.068,0,1.),(.231,.284,.066,.068,0,1.),
        (.231,.275,.066,.068,0,1.),(.231,.275,.051,.051,0,1.)]
    sleeve_blends={}
    for s in (-1,1):
        centre=n//4 if s==1 else 3*n//4
        rim=[grid[k,centre+s*half] for k in range(low,high)]
        rim+=[grid[high,centre+s*i] for i in range(half,-half,-1)]
        rim+=[grid[k,centre-s*half] for k in range(high,low,-1)]
        rim+=[grid[low,centre+s*i] for i in range(-half,half)]
        count=len(rim)
        strips=[rim]
        cuff=[.680,.702,.719,.737,.756,.776,.795,.814,.836,.861,.884,.902,.911,.922,.938]
        for k,(cx,cy,w,d,tilt,t) in enumerate(rings):
            a=math.radians(tilt)
            ring=[]
            for i in range(count):
                b=(i-half)*2*pi/count
                cap=bulge(t,.54,.25)
                u=(w+.008*cap*max(0,sin(b)))*sin(b)
                under=max(0,-sin(b))
                # Ease the inner seam over the armpit as the arm lifts.
                y=cy+u*sin(a)-.007*under**2*bulge(cy,.384,.031)
                # Distinct anterior and posterior heads with the lower
                # edge swept towards the outside of the upper arm.
                crest=bulge(t+.10*cos(b),.56,.28)
                depth=d+crest*(.008*bulge(sin(b),.47,.38)-.005*bulge(sin(b),-.20,.30))
                y-=.008*bulge(t,.73,.15)*max(0,sin(b))**2
                depth+=.004*bulge(t,.78-.10*sin(b),.066)*under
                index=vertex((s*(cx+u*cos(a)),y,.004*(1-t)-depth*cos(b)))
                sleeve_blends[index]=t**(1+.40*under)
                ring.append(index)
            strips.append(ring)
            color=accent if cy==.284 else shade if cy<=.305 else base
            for i in range(count):
                h=(i+1)%count
                prev=strips[-2]
                q=(prev[i],prev[h],ring[h],ring[i])
                quad(q,color,.25+.5*((i+half)%count)/count,.5/count,cuff[k],cuff[k+1],s<0)
        # Blend the rectangular corners into the oval shoulder cap.
        for _ in range(4):
            changes={}
            for k,ring in enumerate(strips[:8]):
                for i,index in enumerate(ring):
                    adjacent=[ring[i-1],ring[(i+1)%count],strips[k+1][i]]
                    if k: adjacent.append(strips[k-1][i])
                    changes[index]=tuple((2*c+sum(V[v][j] for v in adjacent))/(2+len(adjacent))
                                         for j,c in enumerate(V[index]))
            for index,p in changes.items(): V[index]=p
    def surface(x,y,sign=1):
        w,d,_,dz=section(jersey,y)
        return contour(x,y,dz+sign*(d*sqrt(1-(x/w)**2)+.003))
    # Printed details follow the fabric as flat strips. No individual
    # capped cylinders or small shadows at every stroke of the number.
    def print_strip(rows,color):
        pts=[p for row in rows for p in row]
        add(pts,[(i,i+1,i+3,i+2) for i in range(0,len(pts)-2,2)],color)
    for x,segments in [(-.047,'abcdef'),(.047,'bc' if variant else 'abc')]:
        for k,(dx,dy) in enumerate([(0,.354),(.030,.311),(.030,.225),(0,.182),(-.030,.225),(-.030,.311)]):
            if 'abcdef'[k] in segments:
                a,b=(0,.044) if dx else (.031,0)
                tx,ty=(.007,0) if dx else (0,-.007)
                print_strip([[surface(x+dx+i*a/3+t*tx,dy+i*b/3+t*ty)
                              for t in (-1,1)] for i in range(-3,4)],white)
    for i in range(3):
        x=-.124+i*.019
        rod(surface(x,.356,-1),surface(x+.014,.381,-1),.005,white)
        rod(surface(-.037+i*.027,.394),surface(-.024+i*.027,.417),.006,accent)
    shirt=finish("Chest")
    surfaces.jersey_uv(shirt.data,panels,material(white))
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
    for drop,w,d,offset in [(-.012,.165,.111,.003),(.018,.183,.118,.006),
                             (.048,.196,.123,.009),(.064,.200,.125,.010),
                             (.080,.202,.125,.011)]:
        row=[]
        for i in range(48):
            a=i*pi/24
            x=w*sin(a)
            rear=max(0,cos(a))
            z=offset+d*cos(a)+.013*rear*bulge(abs(x),.086,.074)
            row.append(vertex(x,-drop-.026*rear**4*(drop/.08)**2,z))
        if ring: strip(ring,row)
        ring=row
    bridge=[]
    for i in range(1,8):
        t=i/8
        bridge.append(vertex(0,-.080-.026*t-.037*sin(pi*t),.011-.125*cos(pi*t)))
    for s in (-1,1):
        top=[ring[s*i] for i in range(25)]+bridge
        # Taper into the quadriceps, then turn the fabric under the
        # opening. The return sits inside the upper leg even from below.
        for drop,w,d,offset in [(.118,.099,.118,.011),(.154,.098,.111,.007),
                                 (.181,.096,.105,.003),(.203,.095,.102,.001),
                                 (.216,.095,.102,.001),(.220,.094,.101,.001),
                                 (.221,.090,.097,.001),(.218,.077,.084,.001)]:
            row=[]
            for i in range(32):
                a=(i-4)*pi/16
                x=.104+w*sin(a)+max(0,w-.098)*max(0,-sin(a))**3
                y=-drop+.006*max(0,sin(a))**3*bulge(drop,.22,.058)
                # Follow the seat into the back of each thigh. Lower
                # the inner seam gradually as it leaves the shared saddle.
                y-=max(0,.174-drop)*(.30*max(0,cos(a))+.49*max(0,-sin(a)))
                # A little ease over the outer quadriceps, tapering to
                # zero at the saddle so the two inseams stay apart.
                fold=bulge(drop,.205,.061)*max(0,sin(a))
                x+=fold*(.002+.0025*sin(6*a+.6*s))
                z=offset+d*cos(a)+fold*.003*sin(5*a+18*drop)
                row.append(vertex(s*x,y,z))
            # Only the hip fold needs extra rows when a lunge stretches
            # the fabric. Keep the whole garment at one subdivision.
            if drop in (.118,.154):
                mid=[]
                for a,b in zip(top,row):
                    mid.append(len(V))
                    V.append(tuple((u+v)*.5 for u,v in zip(V[a],V[b])))
                strip(top,mid,s)
                top=mid
            strip(top,row,s,drop>.21)
            top=row
    shorts=finish('Hip')
    bpy.context.view_layer.objects.active=shorts
    surface=shorts.modifiers.new('Seat and rolled hems','SUBSURF')
    surface.levels=1
    bpy.ops.object.modifier_apply(modifier=surface.name)
    surfaces.shorts_uv(shorts.data)

def export(name):
    if '--court' not in sys.argv or name=='court':
        bpy.ops.wm.save_as_mainfile(filepath=str(root/'art'/(name+'.blend')))
        bpy.ops.export_scene.gltf(filepath=str(root/'models'/(name+'.glb')),export_format='GLB',export_yup=True,
                                  export_cameras=False,export_animations=False,export_all_vertex_colors=False,
                                  export_vertex_color='ACTIVE' if name in ('ace','rival') else 'MATERIAL')
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete()
white='F3FBFF'; dark='11203B'; skin='F4B395'; hair='201E31'; lime='CCFF36'
if '--court' not in sys.argv:
    surfaces.bake(root/'models')
for j,(base,accent,shade) in enumerate([('0988FC','50F5FF','0948B8'),('FF483D','FFCC56','B22246')]):
    sleeve_blends=torso(base,accent,shade,j)
    head(base,j)
    for s,side in [(-1,'L'),(1,'R')]:
        limb(anatomy.ARM,s,anatomy.arm,skin,44)
        finish('Arm'+side)
        limb(anatomy.WRIST,s,anatomy.wrist,skin,24)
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
                # One continuous finger instead of a ball at every joint.
                loft((0,0,0),[(base_y,.010,.010,x,.002),
                    ((base_y+tip)/2,.009,.009,x*1.17,.003),
                    (tip-.017,.008,.008,x*1.26,.010),
                    (tip,.007,.007,x*1.30,.019),
                    (tip+.005,.005,.005,x*1.30,.021),
                    (tip+.007,.002,.002,x*1.30,.021)],skin,10)
            rod((.023,.026,0),(.049,.062,.009),.016,skin,14,.012)
            rod((.049,.062,.009),(.061,.091,.020),.012,skin,14,.009)
            ell((.061,.091,.020),(.009,.010,.009),skin)
            finish('HandL')
        limb(anatomy.LEG,s,anatomy.leg,skin,52)
        finish('Thigh'+side)
        limb(anatomy.SOCK,s,anatomy.ankle,white,40)
        for i,face in enumerate(F):
            drop=sum(V[j][2] for j in face)/len(face)
            if .238<drop<.248 or .258<drop<.268:
                C[i]=base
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
        shoe_band([(-1,-.097,.0062),(1,-.097,.0062),
                   (1,-.094,.0062),(-1,-.094,.0062)],base)
        curve=[(1,0,0),(.99,.33,0),(.92,.59,0),(.78,.79,0),
               (.58,.92,0),(.31,.98,0)]
        first=len(F)
        shoe_band([(-1,0,0)]+curve+[(0,1,0)]+[(-x,y,0) for x,y,_ in curve[:0:-1]],white)
        last=len(F)
        def panel(rows,color):
            pts=[p for row in rows for p in row]
            add(pts,[(i,i+1,i+3,i+2) for i in range(0,len(pts)-2,2)],color)
        # Lay the heel counter and lateral reinforcements over the actual
        # upper profile. Each pair is a station along the shoe.
        def overlay(stations,color,pad=.002):
            for sg in (-1,1):
                rows=[]
                for z,lo,hi in stations:
                    w,h=section(profile[::-1],z)
                    row=[]
                    for t in (lo,hi):
                        dx=section([(level,r) for r,level,_ in curve]+[(1,0)],t)[0]
                        row.append((sg*(w*dx+pad),-.076+t*(h+.076)+max(0,-z-.16)*.27,z))
                    rows.append(row)
                panel(rows,color)
        overlay([(.080,.06,.44),(.066,.03,.43),(.046,.04,.32),(.019,.05,.20),(-.009,.07,.11)],shade)
        overlay([(.066,.46,.57),(.046,.31,.47),(.019,.19,.35),(-.009,.12,.26),
                 (-.037,.12,.25),(-.059,.23,.36),(-.079,.43,.54),(-.098,.69,.73)],base,.003)
        overlay([(-.016,.07,.09),(-.037,.04,.14),(-.059,.05,.18),(-.079,.17,.30),
                 (-.098,.35,.47),(-.117,.66,.68)],accent,.003)
        overlay([(-.136,.02,.06),(-.154,.01,.25),(-.175,.02,.40),(-.195,.02,.52),
                 (-.209,.03,.62),(-.218,.05,.74)],white)
        # Padded opening. Keep it clear of the heel and toe contact planes.
        pts=[]; faces=[]
        for k in range(24):
            a=k*pi/12
            for radius,rise in [(1.07,-.026),(1.05,.003),(.98,.008),(.87,.006),(.83,-.006)]:
                pts.append((.045*radius*sin(a),.041+.005*cos(a)+rise,.005+.053*radius*cos(a)))
            for edge in range(4):
                i=k*5+edge
                faces.append((i,i+1,(i+6)%120,(i+5)%120))
        add(pts,faces,shade)
        def vamp(t,z,lift):
            w,h=section(profile[::-1],z)
            return w*t,h-.25*t*t*(h+.076)+lift,z
        panel([[vamp(t,z,.002) for t in (-.37,.37)] for z in
               (-.036,-.049,-.064,-.079,-.098,-.117,-.136)],base)
        for sg in (-1,1):
            panel([[vamp(sg*t,z,.004) for t in (.40,.62)] for z in
                   (-.038,-.054,-.070,-.086,-.102,-.118,-.134)],shade)
            for i in range(5):
                z=-.049-.016*i
                panel([[vamp(t*sg,z+.014*t+dz,.007+.001*sg)
                        for dz in (-.0028,.0028)] for t in (-.53,-.27,0,.27,.53)],white)
        shoe=finish('Shoe'+side)
        surfaces.shoe_uv(shoe.data,first,last)
    surface_tones()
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
