"""barbell, bumper plates, hex dumbbells -> out/gear.glb ; also used by room.py"""
import bpy,bmesh,math,sys
from mathutils import Matrix,Vector
def M(name,col,rough,metal=0,spec=.5):
    m=bpy.data.materials.get(name)
    if m: return m
    m=bpy.data.materials.new(name); m.use_nodes=True; b=m.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value=(*col,1); b.inputs['Roughness'].default_value=rough; b.inputs['Metallic'].default_value=metal; b.inputs['Specular IOR Level'].default_value=spec; return m
def mats():
    return dict(rub=M('rubber',(.022,.022,.024),.62),chrome=M('chrome',(.62,.62,.63),.16,1),steel=M('steel',(.42,.42,.43),.34,1),knurl=M('knurl',(.46,.46,.47),.42,1),white=M('print',(.72,.72,.70),.7),black=M('blacksteel',(.02,.02,.022),.38,.3),red=M('red',(.42,.02,.018),.5),blue=M('blue',(.012,.05,.26),.5),green=M('green',(.01,.13,.05),.5))
def obj(name,bm,mat,parent=None,smooth=True,angle=35):
    me=bpy.data.meshes.new(name); bm.to_mesh(me); bm.free(); o=bpy.data.objects.new(name,me); bpy.context.scene.collection.objects.link(o); me.materials.append(mat)
    if smooth:
        me.polygons.foreach_set('use_smooth',[True]*len(me.polygons)); me.set_sharp_from_angle(angle=math.radians(angle))
    if parent: o.parent=parent
    return o
def lathe(name,prof,mat,parent=None,seg=64,angle=30):
    """prof: (x along the axis, radius); axis = X"""
    bm=bmesh.new(); uv=bm.loops.layers.uv.new('UVMap'); R=[]
    for x,r in prof: R.append([bm.verts.new((x,r*math.cos(2*math.pi*k/seg),r*math.sin(2*math.pi*k/seg))) for k in range(seg)] if r>1e-6 else [bm.verts.new((x,0,0))])
    s=0
    for j,(a,b) in enumerate(zip(R,R[1:])):
        l=math.hypot(prof[j+1][0]-prof[j][0],prof[j+1][1]-prof[j][1])
        for k in range(seg):
            if len(a)==1 and len(b)==1: continue
            v=[a[k%len(a)],b[k%len(b)],b[(k+1)%len(b)],a[(k+1)%len(a)]]; u=[(k,s),(k,s+l),(k+1,s+l),(k+1,s)]
            q,uu=[],[]
            for i,x in enumerate(v):
                if x not in q: q.append(x); uu.append(u[i])
            if len(q)<3: continue
            f=bm.faces.new(q); rr=max(prof[j][1],prof[j+1][1])
            for lp,c in zip(f.loops,uu): lp[uv].uv=(c[0]/seg*2*math.pi*rr*10,c[1]*10)
        s+=l
    bmesh.ops.recalc_face_normals(bm,faces=bm.faces); return obj(name,bm,mat,parent,angle=angle)
def text(t,size,mat,loc,rotm,parent,depth=.0009,bend=0):
    c=bpy.data.curves.new('t','FONT'); c.body=t; c.size=size; c.align_x='CENTER'; c.align_y='CENTER'; c.extrude=depth; c.bevel_depth=.0002; c.offset=size*.012; c.resolution_u=3; c.space_character=1.08
    o=bpy.data.objects.new('t',c); bpy.context.scene.collection.objects.link(o); dg=bpy.context.evaluated_depsgraph_get(); me=bpy.data.meshes.new_from_object(o.evaluated_get(dg)); bpy.data.objects.remove(o)
    if bend:
        for v in me.vertices: a=-v.co.x/bend; r=bend+v.co.y; v.co=Vector((-r*math.sin(a),r*math.cos(a)-0,v.co.z))
    o=bpy.data.objects.new('text',me); bpy.context.scene.collection.objects.link(o); me.materials.clear(); me.materials.append(mat); o.matrix_world=Matrix.Translation(loc)@rotm; me.transform(o.matrix_world); o.matrix_world=Matrix(); 
    if parent: o.parent=parent
    return o
FACE={1:Matrix(((0,0,1),(1,0,0),(0,1,0))).to_4x4(),-1:Matrix(((0,0,-1),(-1,0,0),(0,1,0))).to_4x4()}
def hexhead(name,x0,x1,af,mat,parent,seg=5):
    """rounded hex prism along x with bevelled ends. af: across flats"""
    R=af/2; rc=R*.30; pts=[]
    for k in range(6):
        c=math.radians(60*k+30); cx,cy=(R-rc)/math.cos(math.radians(30))*math.cos(c),(R-rc)/math.cos(math.radians(30))*math.sin(c)
        for j in range(seg+1): a=c+math.radians(-30+60*j/seg); pts.append((cx+rc*math.cos(a),cy+rc*math.sin(a)))
    b=.011; L=x1-x0; prof=[(0,.60),(.0012,.62)]+[(b*(1-math.cos(t))+.0022,1-b/R*(1-math.sin(t))) for t in [math.pi/2*i/6 for i in range(7)]]
    prof=[(0.0025,0),(0.0025,.50),(.0005,.54),(0,.60)]+[(b*(1-math.cos(t))+.0002,1-b/R*(1-math.sin(t))) for t in [math.pi/2*i/6 for i in range(7)]]
    full=prof+[(L-x,s) for x,s in reversed(prof)]; bm=bmesh.new(); uv=bm.loops.layers.uv.new('UVMap'); rings=[]
    for x,s in full: rings.append([bm.verts.new((x0+x,p[0]*s,p[1]*s)) for p in pts] if s>0 else [bm.verts.new((x0+x,0,0))])
    for a,c in zip(rings,rings[1:]):
        n=len(pts)
        for k in range(n):
            q=[]; [q.append(v) for v in(a[k%len(a)],c[k%len(c)],c[(k+1)%len(c)],a[(k+1)%len(a)]) if v not in q]
            if len(q)>2:
                f=bm.faces.new(q)
                for l in f.loops: l[uv].uv=(l.vert.co.y*10+l.vert.co.x*10,l.vert.co.z*10)
    bmesh.ops.recalc_face_normals(bm,faces=bm.faces); return obj(name,bm,mat,parent,angle=50)
def dumbbell(name,kg,af,hl,m,lod=0):
    e=bpy.data.objects.new(name,None); bpy.context.scene.collection.objects.link(e); g=.064; r=.0165
    seg=16 if lod else 48
    prof=[(-g-.006,.0135),(-g,.0135)]+[(x*g,(.0138+(r-.0138)*(1-abs(x)**3.2))) for x in [i/14 for i in range(-14,15)]]+[(g,.0135),(g+.006,.0135)]
    if lod: prof=[(-g,.014),(0,r),(g,.014)]
    lathe(name+'_grip',prof,m['knurl'],e,seg)
    for s in(1,-1):
        a,b=(g+.004,g+.004+hl) if s>0 else (-g-.004-hl,-g-.004); hexhead(f'{name}_head{s}',a,b,af,m['rub'],e,2 if lod else 5)
        if not lod: lathe(f'{name}_neck{s}',[(s*(g-.003),.0142),(s*(g-.003),.0205),(s*(g+.001),.0215),(s*(g+.0055),.0215)],m['chrome'],e,40)
        text(str(kg),af*.30,m['white'],Vector((s*(g+.004+hl-.0022),0,af*.035)),FACE[s],e,.0010 if not lod else .0002); text('KG',af*.10,m['white'],Vector((s*(g+.004+hl-.0022),0,-af*.155)),FACE[s],e,.0008 if not lod else .0002)
    return e
def plate(x,s,R,t,kg,col,m,parent,lod=0):
    """bumper plate, inner face at x, growing along s"""
    h=.0255; P=[(0,h+.028),(0,R*.40),(.004,R*.44),(.004,R*.80),(0,R*.845),(0,R*.975),(.004,R*.997),(.007,R),(t-.007,R),(t-.004,R*.997),(t,R*.975),(t,R*.845),(t-.004,R*.80),(t-.004,R*.44),(t,R*.40),(t,h+.028)]
    seg=40 if lod else 96; lathe('plate',[(x+s*a,r) for a,r in P],m['rub'],parent,seg,28); lathe('ring',[(x+s*a,r) for a,r in((-.0002,R*.80),(-.0002,R*.83))] if 0 else [(x+s*(t-.0036),R*.735),(x+s*(t-.0036),R*.775)],m[col],parent,seg)
    lathe('hub',[(x+s*a,r) for a,r in((0,h+.029),(-.001,h+.026),(-.001,h),(t+.001,h),(t+.001,h+.026),(t,h+.029))],m['steel'],parent,seg)
    f=FACE[s]; X=x+s*(t-.0040)
    if not lod or 1:
        text('REPARC',R*.17,m['white'],Vector((X,0,0)),f,parent,.0010,bend=R*.60)
        text(f'{kg} KG',R*.17,m['white'],Vector((X,0,0)),f@Matrix.Rotation(math.pi,4,'Z'),parent,.0010,bend=R*.60)
def barbell(name,plates,m,lod=0):
    e=bpy.data.objects.new(name,None); bpy.context.scene.collection.objects.link(e); seg=20 if lod else 40; r=.0142
    for a,b,mt in((-.655,-.50,'steel'),(-.50,-.075,'knurl'),(-.075,.075,'steel'),(.075,.50,'knurl'),(.50,.655,'steel')): lathe('shaft',[(a,r-(.0004 if mt=='steel' else 0)),(b,r-(.0004 if mt=='steel' else 0))],m[mt],e,seg)
    for s in(1,-1):
        lathe('collar',[(s*x,q) for x,q in((.653,r),(.653,.030),(.655,.034),(.672,.034),(.676,.031),(.682,.031),(.684,.0245),(1.092,.0245),(1.096,.0225),(1.096,.013),(1.093,.012),(1.093,0))],m['chrome'],e,seg)
        x=.684
        for kg,R,t,col in plates: plate(s*x,s,R,t,kg,col,m,e,lod); x+=t+.0015
        lathe('clamp',[(s*(x+a),q) for a,q in((0,.0247),(0,.040),(.003,.043),(.027,.043),(.030,.040),(.030,.0247))],m['black'],e,seg)
        bm=bmesh.new(); bmesh.ops.create_cube(bm,size=1); bmesh.ops.scale(bm,verts=bm.verts,vec=(.018,.014,.05)); bmesh.ops.translate(bm,verts=bm.verts,vec=(s*(x+.015),.040,.012)); bmesh.ops.bevel(bm,geom=bm.edges[:],offset=.003,segments=3,affect='EDGES'); obj('lever',bm,m['red'],e)
    return e
P20=(20,.225,.066,'blue');P10=(10,.225,.040,'green');P5=(5,.115,.024,'red')
def joinmats(e):
    """one mesh per prop, materials kept"""
    ch=[c for c in e.children]; n=e.name; bpy.ops.object.select_all(action='DESELECT'); [c.select_set(True) for c in ch]; bpy.context.view_layer.objects.active=ch[0]; bpy.ops.object.join(); o=ch[0]; o.parent=None; bpy.data.objects.remove(e); o.name=n; return o
if __name__=='__main__':
    bpy.ops.wm.read_factory_settings(use_empty=True); m=mats()
    o=[joinmats(x) for x in(barbell('bar_man',[P20,P10],m),barbell('bar_woman',[P10],m),dumbbell('db_man',16,.112,.072,m),dumbbell('db_woman',8,.092,.052,m))]
    print({x.name:len(x.data.polygons) for x in o})
    bpy.ops.export_scene.gltf(filepath='out/gear.glb',export_format='GLB',export_yup=True)
    import os;print(os.path.getsize('out/gear.glb')/1e6)
    sys.path.insert(0,'src'); from people import studio,shot
    o[0].location=(0,.35,.225); o[0].rotation_euler=(0,0,math.radians(38)); o[1].hide_render=True; o[2].location=(.0,-.75,.056); o[2].rotation_euler=(math.radians(30),0,math.radians(-28)); o[3].location=(.42,-.62,.046); o[3].rotation_euler=(math.radians(30),0,math.radians(55))
    studio((1400,800),48,cam=(1.3,-3.0,1.0),look=(.25,-.15,.12),lens=62); shot(sys.argv[-1])
