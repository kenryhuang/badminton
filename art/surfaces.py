"""Bake the two shared linear detail maps in Blender, before skinning.

RG = tangent normal XY, B = local tone around 0.5, A = roughness.
Coordinates below use the same top-left origin as the exported GLB.
"""
import bpy
import numpy as np
from math import atan2, tau, pi
from anatomy import bulge


def detail_layer(mesh):
    layer=mesh.uv_layers.new(name='Detail')
    layer.data.foreach_set('uv',np.zeros(2*len(mesh.loops),dtype=np.float32))
    return layer


def skin_uv(mesh, skin):
    # A whole number of repeats around each limb keeps the join closed.
    # Split UVs only at the wrap, leaving the original smooth normals intact.
    layer=detail_layer(mesh)
    turns=4 if mesh.name.startswith('Head') else 3 if mesh.name.startswith('Thigh') else 2
    uv=[(atan2(x,back)/tau+.5, y/.16) for x,back,y in (v.co for v in mesh.vertices)]
    for f in mesh.polygons:
        if mesh.materials[f.material_index]!=skin: continue
        values=[uv[i] for i in f.vertices]
        angles=[u for u,_ in values]
        wrap=max(angles)-min(angles)>.5
        for i,(u,v) in zip(f.loop_indices,values):
            layer.data[i].uv=(turns*(u+int(wrap and u<.5)),v)


def jersey_uv(mesh, panels, ink):
    # The body wraps once. Both sleeves share the lower panel, with the
    # seam under the arm. Flat prints keep their own smooth finish.
    layer=detail_layer(mesh)
    for face in mesh.polygons:
        if face.index<len(panels):
            for i,(u,v) in zip(face.loop_indices,panels[face.index]):
                layer.data[i].uv=(u,1-v)
        elif mesh.materials[face.material_index]==ink:
            # Reserve (1,1) in the GLB for the number and chest logo.
            # Both share a material with the white shoes and headband.
            for i in face.loop_indices:
                layer.data[i].uv=(1,0)


def shorts_uv(mesh):
    # The outer thigh runs down the centre of the pattern. Split at the
    # inseam so the front never interpolates across the rear panel.
    layer=detail_layer(mesh)
    for f in mesh.polygons:
        coords=[mesh.vertices[j].co for j in f.vertices]
        side=1 if f.center.y>=0 else -1
        for i,(x,back,y) in zip(f.loop_indices,coords):
            a=atan2(back,abs(x)-.10)
            if abs(a)>pi*.75 and side*a<0: a+=side*tau
            layer.data[i].uv=(.122+.078*a/pi,1-(.699-y))


def shoe_uv(mesh,first,last):
    layer=detail_layer(mesh)
    for f in mesh.polygons[first:last]:
        for i,j in zip(f.loop_indices,f.vertices):
            x,back,y=mesh.vertices[j].co
            layer.data[i].uv=(.88+.51*x+.041*atan2(x,y+.076),1-(.769+.83*back))


def cloth_vertex(x,back,y,shorts):
    # Store the side blend and a signed fold height in the spare GB
    # channels. Zero at the waistband, sleeve edges and printed numbers.
    u=abs(x)
    side=min(1,max(0,.5+x/.14))
    if shorts:
        d=-y
        wave=d-.30*(u-.10)+.15*back
        relief=(bulge(wave,.102,.023)-.65*bulge(wave,.135,.017)
                +.63*bulge(wave,.162,.024))
        relief*=bulge(d,.125,.067)*bulge(u,.134,.086)
    else:
        line=y-.60*(u-.130)+.075*back
        relief=bulge(line,.263,.026)-.62*bulge(line,.222,.024)
        waist=y+.32*(u-.13)+.055*x
        relief+=.68*bulge(waist,.088,.018)-.52*bulge(waist,.121,.019)
        relief*=bulge(u,.156,.048)*bulge(y,.185,.196)
    return side,.5+.5*relief


def noise(rng,n,cells):
    # Periodic smooth noise at a chosen scale. No runtime noise functions.
    field=rng.standard_normal((cells,cells)).astype(np.float32)
    t=np.arange(n,dtype=np.float32)*(cells/n)
    i=t.astype(int)
    t-=i
    t=t*t*(3-2*t)
    for _ in range(2):
        field=(field[:,i]*(1-t)+field[:,(i+1)%cells]*t).T
    return field


def save(path,height,tone,rough):
    # Positive V in tangent space runs up the image.
    dx=(np.roll(height,1,1)-np.roll(height,-1,1))*.5
    dy=(np.roll(height,-1,0)-np.roll(height,1,0))*.5
    scale=.5/np.sqrt(1+dx*dx+dy*dy)
    pixels=np.stack((.5+dx*scale,.5+dy*scale,tone,rough),axis=-1)
    n=len(height)
    image=bpy.data.images.new(path.stem,width=n,height=n,alpha=True)
    image.colorspace_settings.name='Non-Color'
    image.alpha_mode='CHANNEL_PACKED'
    image.pixels.foreach_set(np.clip(pixels[::-1],0,1).astype(np.float32).ravel())
    image.filepath_raw=str(path)
    image.file_format='PNG'
    image.save()
    bpy.data.images.remove(image)


def bake(folder):
    rng=np.random.default_rng(82)
    n=256
    pores=noise(rng,n,192)
    grain=noise(rng,n,66)
    flush=noise(rng,n,11)
    oil=noise(rng,n,5)
    save(folder/'skin_detail.png',.09*pores+.065*grain,
         .5+.040*pores+.028*grain+.034*flush,.48+.045*grain+.03*flush+.035*oil)

    n=1024
    u=(np.arange(n,dtype=np.float32)+.5)/n
    v=u[:,None]
    def bell(d,w): return np.exp(-(d/w)**2)
    # Fine interlocking knit, with a staggered ventilation mesh at the
    # side panels. The texture importer filters the weave at court scale.
    yarn=np.cos(tau*(u*256+.21*np.sin(tau*204*v)))
    knit=yarn*.26+.12*np.cos(tau*(v*204+u*128))
    side=np.minimum(abs(u-.5),np.minimum(u,1-u))
    vent=bell(side,.057)*bell(v-.361,.18)
    holes=np.maximum(0,np.cos(tau*(u*128+v*64))*np.cos(tau*v*128))**3*vent
    grain=noise(rng,n,320)
    # Broad folds are painted in the shirt pattern, so the highlights move
    # with the cloth even as the shoulder seam twists across the chest.
    x=(u%.5)-.25
    d=abs(x)
    y=.58-v
    front=u<.5
    folds=np.zeros((n,n),dtype=np.float32)
    shade=np.zeros_like(folds)
    def crease(line,width,mask,depth):
        valley=bell(line,width)*mask
        ridge=bell(line-1.65*width,1.32*width)*mask
        folds[:]+=depth*(ridge-valley)
        shade[:]+=depth*(.095*valley-.026*ridge)
    # Tension from the armholes, across the flank, and from the waistband.
    diagonal=y-.69*(d-.15)+.030*np.sin(11*x)
    crease(diagonal-.280,.009,bell(d-.164,.076),1.35)
    crease(diagonal-.247,.006,bell(d-.170,.049),.78)
    crease(y-.318-.40*d,.007,bell(d-.136,.058)*front,.72)
    crease(y-.286-.62*d,.009,bell(d-.125,.068)*(~front),1.1)
    hem=y+.35*(d-.128)+.022*np.sin(14*x+front)
    for level,width,depth in [(.059,.008,1.25),(.093,.006,.9),(.128,.011,.85)]:
        crease(hem-level,width,bell(d-.137,.080),depth)
    # Double stitching below the yoke and at the hem. Keep the folds
    # clear of the collar and turn the sleeve vertically down to the cuff.
    stitch=.65+.35*np.cos(tau*184*u)
    for seam in (.136,.556,.914):
        crease(v-seam,.0018,stitch,.48)
        crease(v-seam-.005,.0012,stitch,.32)
    crease(v-.820-.032*np.sin(tau*2*u),.008,bell(u-.5,.19),1.05)
    crease(v-.857+.019*np.sin(tau*2*u),.006,bell(u-.5,.15),.74)
    height=folds+.68*knit-.36*holes+.050*grain
    tone=.5+.22*knit-.27*holes-.045*vent+.020*grain-shade
    rough=.78+.11*knit+.042*grain+.11*holes
    # Use the margins of the sleeve panel for shorts and shoes. Leave
    # padding for mipmaps. No extra texture lookup on the player.
    shorts=(u<.238)&(v>.653)
    folds.fill(0)
    shade.fill(0)
    hip=(u-.122)*3.7
    drop=v-.699
    diagonal=drop+.35*hip+.22*hip*hip
    for centre,width,depth in [(.053,.008,1.20),(.095,.010,1.55),(.135,.007,.9)]:
        crease(diagonal-centre,width,bell(hip,.169)*bell(drop-.115,.092),depth)
    crease(drop-.166+.14*hip,.005,bell(hip,.113),.78)
    crease(hip-.014,.006,stitch,.56)
    height=np.where(shorts,folds+.36*knit+.035*grain,height)
    tone=np.where(shorts,.5-shade+.12*knit+.014*grain,tone)
    shoe=(u>.766)&(v>.654)
    mesh=np.maximum(0,np.cos(tau*172*u)*np.cos(tau*164*v))**2
    height=np.where(shoe,.11*knit-.30*mesh,height)
    tone=np.where(shoe,.47-.22*mesh+.11*knit,tone)
    save(folder/'jersey_detail.png',height,tone,rough)
