"""a small strength gym, lit by a window and ceiling panels, baked to textures: out/room.glb, out/env.hdr"""
import sys,os,math,random;sys.path.insert(0,'src')
import bpy,numpy as np
from mathutils import Matrix,Vector
bpy.ops.wm.read_factory_settings(use_empty=True)
from gear import *
MODE=sys.argv[-1]; m=mats(); random.seed(4); sc=bpy.context.scene
G=dict(floor=[],deck=[],wall=[],side=[],kit=[])
def node_mat(name,fn):
    mt=bpy.data.materials.new(name); mt.use_nodes=True; nt=mt.node_tree; b=nt.nodes['Principled BSDF']; N=lambda t,**k:setn(nt.nodes.new('ShaderNode'+t),k); fn(nt,b,N,lambda a,o,c,i:nt.links.new(a.outputs[o],c.inputs[i])); return mt
def setn(n,k):
    for a,v in k.items(): setattr(n,a,v) if hasattr(n,a) else n.inputs.__getitem__(a.replace('_',' ')).__setattr__('default_value',v)
    return n
def ramp(n,*st):
    e=n.color_ramp.elements
    while len(e)<len(st): e.new(.5)
    for x,(p,c) in zip(e,st): x.position=p; x.color=(*c,1)
    return n
def rubber(nt,b,N,L):
    g=N('NewGeometry'); v=N('TexVoronoi'); v.inputs['Scale'].default_value=95; r=ramp(N('ValToRGB'),(0,(1,1,1)),(.17,(1,1,1)),(.20,(0,0,0))); r.color_ramp.interpolation='LINEAR'
    n=N('TexNoise'); n.inputs['Scale'].default_value=40; c=ramp(N('ValToRGB'),(0,(.05,.09,.13)),(.46,(.05,.09,.13)),(.52,(.17,.17,.17)),(1,(.2,.2,.2))); w=N('TexWhiteNoise'); k=ramp(N('ValToRGB'),(.60,(0,0,0)),(.62,(1,1,1)))
    big=N('TexNoise'); big.inputs['Scale'].default_value=.9; bc=ramp(N('ValToRGB'),(.3,(.022,.022,.023)),(.75,(.036,.036,.037)))
    for t in(v,n,big): L(g,'Position',t,'Vector')
    L(v,'Color',w,'Vector'); L(w,'Value',k,'Fac'); mu=N('Math',operation='MULTIPLY'); L(v,'Distance',r,'Fac'); L(r,'Color',mu,0); L(k,'Color',mu,1); mx=N('MixRGB'); L(mu,'Value',mx,'Fac'); L(big,'Fac',bc,'Fac'); L(bc,'Color',mx,'Color1'); L(n,'Fac',c,'Fac'); L(c,'Color',mx,'Color2')
    # tile joints every metre
    s=N('SeparateXYZ'); L(g,'Position',s,0); js=[]
    for a in('X','Y'):
        ad=N('Math',operation='ADD'); ad.inputs[1].default_value=100.5; f=N('Math',operation='FRACT'); sb=N('Math',operation='SUBTRACT'); sb.inputs[1].default_value=.5; ab=N('Math',operation='ABSOLUTE'); gt=N('Math',operation='GREATER_THAN'); gt.inputs[1].default_value=.4965
        L(s,a,ad,0); L(ad,0,f,0); L(f,0,sb,0); L(sb,0,ab,0); L(ab,0,gt,0); js.append(gt)
    mm=N('Math',operation='MAXIMUM'); L(js[0],0,mm,0); L(js[1],0,mm,1); mj=N('MixRGB'); L(mm,0,mj,'Fac'); L(mx,'Color',mj,'Color1'); mj.inputs['Color2'].default_value=(.006,.006,.006,1); L(mj,'Color',b,'Base Color'); b.inputs['Roughness'].default_value=.8
def wood(nt,b,N,L):
    g=N('NewGeometry'); mp=N('Mapping'); mp.inputs['Rotation'].default_value=(0,0,math.pi/2); L(g,'Position',mp,'Vector'); br=N('TexBrick'); br.offset=.37; br.inputs['Scale'].default_value=1; br.inputs['Brick Width'].default_value=1.15; br.inputs['Row Height'].default_value=.10; br.inputs['Mortar Size'].default_value=.0012; br.inputs['Color1'].default_value=(.34,.19,.085,1); br.inputs['Color2'].default_value=(.46,.275,.135,1); br.inputs['Mortar'].default_value=(.05,.025,.012,1); L(mp,'Vector',br,'Vector')
    mg=N('Mapping'); mg.inputs['Scale'].default_value=(38,2.2,1); L(g,'Position',mg,'Vector'); n=N('TexNoise'); n.inputs['Scale'].default_value=1.6; n.inputs['Detail'].default_value=9; n.inputs['Roughness'].default_value=.68; n.inputs['Distortion'].default_value=.6; L(mg,'Vector',n,'Vector'); r=ramp(N('ValToRGB'),(.30,(.60,.56,.52)),(.55,(1,1,1)),(.8,(.82,.78,.74)))
    L(n,'Fac',r,'Fac'); mu=N('MixRGB'); mu.blend_type='MULTIPLY'; mu.inputs['Fac'].default_value=1; L(br,'Color',mu,'Color1'); L(r,'Color',mu,'Color2')
    d=N('TexNoise'); d.inputs['Scale'].default_value=2.3; d.inputs['Detail'].default_value=5; dr=ramp(N('ValToRGB'),(.35,(.72,.70,.68)),(.62,(1,1,1))); L(g,'Position',d,'Vector'); L(d,'Fac',dr,'Fac'); m2=N('MixRGB'); m2.blend_type='MULTIPLY'; m2.inputs['Fac'].default_value=1; L(mu,'Color',m2,'Color1'); L(dr,'Color',m2,'Color2'); L(m2,'Color',b,'Base Color'); b.inputs['Roughness'].default_value=.45
def concrete(c0,c1):
    def f(nt,b,N,L):
        g=N('NewGeometry'); n=N('TexNoise'); n.inputs['Scale'].default_value=1.7; n.inputs['Detail'].default_value=12; n.inputs['Roughness'].default_value=.66; L(g,'Position',n,'Vector'); r=ramp(N('ValToRGB'),(.32,c0),(.70,c1)); L(n,'Fac',r,'Fac')
        v=N('TexVoronoi'); v.inputs['Scale'].default_value=9; vr=ramp(N('ValToRGB'),(0,(.55,.55,.55)),(.05,(1,1,1))); L(g,'Position',v,'Vector'); L(v,'Distance',vr,'Fac'); mu=N('MixRGB'); mu.blend_type='MULTIPLY'; mu.inputs['Fac'].default_value=.8; L(r,'Color',mu,'Color1'); L(vr,'Color',mu,'Color2'); L(mu,'Color',b,'Base Color'); b.inputs['Roughness'].default_value=.85
    return f
def brick(nt,b,N,L):
    g=N('NewGeometry'); s=N('SeparateXYZ'); L(g,'Position',s,0); a=N('Math',operation='ADD'); L(s,'X',a,0); L(s,'Y',a,1); cb=N('CombineXYZ'); L(a,0,cb,'X'); L(s,'Z',cb,'Y'); br=N('TexBrick'); br.inputs['Scale'].default_value=1; br.inputs['Brick Width'].default_value=.235; br.inputs['Row Height'].default_value=.078; br.inputs['Mortar Size'].default_value=.006; br.inputs['Mortar Smooth'].default_value=.4; br.inputs['Color1'].default_value=(.105,.108,.112,1); br.inputs['Color2'].default_value=(.145,.148,.152,1); br.inputs['Mortar'].default_value=(.06,.062,.065,1); L(cb,0,br,'Vector')
    n=N('TexNoise'); n.inputs['Scale'].default_value=6; n.inputs['Detail'].default_value=8; L(g,'Position',n,'Vector'); r=ramp(N('ValToRGB'),(.3,(.72,.72,.72)),(.7,(1.0,1.0,1.0))); L(n,'Fac',r,'Fac'); mu=N('MixRGB'); mu.blend_type='MULTIPLY'; mu.inputs['Fac'].default_value=1; L(br,'Color',mu,'Color1'); L(r,'Color',mu,'Color2'); L(mu,'Color',b,'Base Color')
    bp=N('Bump'); bp.inputs['Strength'].default_value=.55; bp.inputs['Distance'].default_value=.008; bp.invert=True; L(br,'Fac',bp,'Height'); L(bp,'Normal',b,'Normal'); b.inputs['Roughness'].default_value=.7
def tex(name,size,sat=1.,val=1.,tint=(1,1,1),bump=.4,rmul=1.,swap=False,gam=1.):
    def f(nt,b,N,L):
        g=N('NewGeometry'); s=N('SeparateXYZ'); L(g,'Position',s,0); c=N('CombineXYZ'); [L(s,a,c,o) for a,o in(zip(('Z','Y','X'),'XYZ') if swap else zip('XYZ','XYZ'))]; mp=N('Mapping'); mp.inputs['Scale'].default_value=(1/size,)*3; L(c,0,mp,'Vector'); T={}
        for k in 'crn':
            t=N('TexImage'); t.image=bpy.data.images.load(os.path.abspath(f'dl/phtex/{name}_{k}.jpg'),check_existing=True); t.projection='BOX'; t.projection_blend=.15; L(mp,0,t,'Vector'); T[k]=t
            if k!='c': t.image.colorspace_settings.name='Non-Color'
        h=N('HueSaturation'); h.inputs['Saturation'].default_value=sat; h.inputs['Value'].default_value=val; L(T['c'],'Color',h,'Color'); gm=N('Gamma'); gm.inputs[1].default_value=gam; L(h,'Color',gm,0); m_=N('MixRGB'); m_.blend_type='MULTIPLY'; m_.inputs['Fac'].default_value=1; m_.inputs['Color2'].default_value=(*tint,1); L(gm,0,m_,'Color1'); L(m_,'Color',b,'Base Color')
        bw=N('RGBToBW'); L(T['r'],'Color',bw,0); mm=N('Math',operation='MULTIPLY'); mm.inputs[1].default_value=rmul; L(bw,0,mm,0); L(mm,0,b,'Roughness'); b2=N('RGBToBW'); L(T['c'],'Color',b2,0); bp=N('Bump'); bp.inputs['Strength'].default_value=bump; bp.inputs['Distance'].default_value=.004; L(b2,0,bp,'Height'); L(bp,'Normal',b,'Normal')
    return f
FL=node_mat('m_rubber',tex('rubber_tiles',2.4,.5,1.5,(1,1,1),.5)); WD=node_mat('m_oak',tex('oak_veneer_01',.9,.85,.92,(.92,.86,.80),.15,.7,gam=1.12)); BR=node_mat('m_walnut',tex('smoked_walnut_veneer',1.3,.95,.62,(.66,.50,.40),.2,.8,swap=True,gam=1.25)); CO=node_mat('m_conc',tex('concrete_wall_008',3.4,.22,.86,(.94,.96,1.0),.9)); FELT=M('felt',(.008,.008,.009),.95); CE=M('ceil',(.035,.036,.038),.9)
def box(c,s,mat,grp,bev=0,rot=None,sub=0):
    bm=bmesh.new(); bmesh.ops.create_cube(bm,size=1); bmesh.ops.scale(bm,verts=bm.verts,vec=s)
    if bev: bmesh.ops.bevel(bm,geom=bm.edges[:],offset=bev,segments=2,affect='EDGES')
    o=obj('b',bm,mat,angle=40); o.matrix_world=Matrix.Translation(c)@(rot or Matrix()); G[grp].append(o); return o
X,Y0,Y1,H=4.4,-4.6,3.7,3.5
# floor: rubber round a lifting platform; its top is z = 0
def plane(x0,x1,y0,y1,z,mat,grp):
    bm=bmesh.new(); bm.faces.new([bm.verts.new(p) for p in((x0,y0,z),(x1,y0,z),(x1,y1,z),(x0,y1,z))]); o=obj('p',bm,mat,smooth=False); G[grp].append(o)
plane(-X,X,Y0,Y1,-.03,FL,'floor'); box((0,0,-.0145),(1.36,2.44,.029),WD,'deck',.002); 
for s in(1,-1): box((s*1.0,0,-.0145),(.638,2.44,.029),FL,'deck',.003)
SF=M('frame',(.018,.018,.02),.4,.2)
for s in(1,-1): box((s*1.345,0,-.015),(.05,2.54,.034),SF,'deck',.003); box((0,s*1.245,-.015),(2.74,.05,.034),SF,'deck',.003)
# walls
box((0,Y1+.05,H/2),(2*X+.2,.1,H),FELT,'wall'); SH=2.62; nS=112
for i in range(nS): box((-X+(i+.5)*2*X/nS,Y1-.022,SH/2+.06),(.046,.044,SH-.12),BR,'wall',.004)
box((0,Y1-.09,SH+.30),(2*X,.18,.52),SF,'wall',.004); box((0,Y1-.06,.06),(2*X,.10,.12),SF,'wall',.004)
box((0,Y0-.05,H/2),(2*X+.2,.1,H),CO,'side'); box((X+.05,(Y0+Y1)/2,H/2),(.1,Y1-Y0,H),CO,'side'); box((0,(Y0+Y1)/2,H+.05),(2*X+.2,Y1-Y0+.2,.1),CE,'side')
wz0,wz1,wy0,wy1=.18,3.05,-4.0,2.9                         # window opening, left wall (x = -X)
for c,s in(((-X-.05,(Y0+Y1)/2,wz0/2),(.1,Y1-Y0,wz0)),((-X-.05,(Y0+Y1)/2,(wz1+H)/2),(.1,Y1-Y0,H-wz1)),((-X-.05,(Y0+wy0)/2,(wz0+wz1)/2),(.1,wy0-Y0,wz1-wz0)),((-X-.05,(Y1+wy1)/2,(wz0+wz1)/2),(.1,Y1-wy1,wz1-wz0))): box(c,s,CO,'side')
for i in range(6): box((-X-.03,wy0+(wy1-wy0)*i/5,(wz0+wz1)/2),(.06,.05,wz1-wz0),SF,'kit',.004)
for z in(wz0,wz0+2.05,wz1): box((-X-.03,(wy0+wy1)/2,z),(.06,wy1-wy0,.05),SF,'kit',.004)
box((X-.012,(Y0+Y1)/2,.08),(.024,Y1-Y0,.16),SF,'side',.004)
# ceiling: beams, ducts, light panels
for y in(-3.2,-1.4,.4,2.2): box((0,y,H-.14),(2*X,.12,.28),CE,'side',.004)
d=lathe('duct',[(-X,.19),(X,.19)],m['steel'],seg=40); d.location=(0,3.05,3.05); G['kit'].append(d)
EM=bpy.data.materials.new('panel'); EM.use_nodes=True; EM.node_tree.nodes['Principled BSDF'].inputs['Emission Color'].default_value=(1,.93,.84,1); EM.node_tree.nodes['Principled BSDF'].inputs['Emission Strength'].default_value=11; panels=[]
LINES=[(-1.75,-.6,5.6),(1.75,-.6,5.6)]
for x,y,l in LINES: o=box((x,y,3.02),(.05,l,.02),EM,'kit'); G['kit'].remove(o); panels.append(o); box((x,y,3.05),(.085,l+.04,.045),SF,'kit',.005); [box((x,y+q*l*.42,3.26),(.008,.008,.40),SF,'kit') for q in(-1,1)]
EC=EM.copy(); EC.node_tree.nodes['Principled BSDF'].inputs['Emission Color'].default_value=(1,.66,.36,1); EC.node_tree.nodes['Principled BSDF'].inputs['Emission Strength'].default_value=9; o=box((0,Y1-.075,SH+.032),(2*X-.1,.02,.012),EC,'kit'); G['kit'].remove(o); panels.append(o)
# window glow
WG=bpy.data.materials.new('sky'); WG.use_nodes=True; b=WG.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value=(0,0,0,1); b.inputs['Emission Strength'].default_value=2.6; _n=WG.node_tree; _g=_n.nodes.new('ShaderNodeNewGeometry'); _s=_n.nodes.new('ShaderNodeSeparateXYZ'); _r=_n.nodes.new('ShaderNodeValToRGB'); _d=_n.nodes.new('ShaderNodeMath'); _d.operation='DIVIDE'; _d.inputs[1].default_value=3.2; _n.links.new(_g.outputs['Position'],_s.inputs[0]); _n.links.new(_s.outputs['Z'],_d.inputs[0]); _n.links.new(_d.outputs[0],_r.inputs[0]); ramp(_r,(.0,(.10,.07,.09)),(.22,(.25,.13,.12)),(.36,(1.0,.42,.20)),(.55,(.95,.42,.34)),(1,(.24,.30,.55))); _n.links.new(_r.outputs[0],b.inputs['Emission Color'])
bm=bmesh.new(); bm.faces.new([bm.verts.new(p) for p in((-X-.09,wy0,wz0),(-X-.09,wy1,wz0),(-X-.09,wy1,wz1),(-X-.09,wy0,wz1))]); sky=obj('sky',bm,WG,smooth=False); panels.append(sky)
# power rack behind the platform
ry0,ry1=1.95,3.05
for x in(-.61,.61):
    for y in(ry0,ry1):
        box((x,y,1.19),(.075,.075,2.38),SF,'kit',.006)
        for k in range(36): c=lathe('hole',[(0,0),(0,.0085)],M('hole',(.001,.001,.001),1),seg=10); c.matrix_world=Matrix.Translation((x,y-.0382,.18+k*.06))@Matrix.Rotation(-math.pi/2,4,'Z'); G['kit'].append(c)
    box((x,(ry0+ry1)/2,.04),(.075,ry1-ry0,.075),SF,'kit',.006); box((x,(ry0+ry1)/2,2.34),(.075,ry1-ry0,.075),SF,'kit',.006); box((x,ry0-.05,1.22),(.05,.10,.09),m['red'],'kit',.008); box((x,ry0-.095,1.275),(.05,.018,.07),m['red'],'kit',.004)
for y in(ry0,ry1): box((0,y,2.34),(1.22,.075,.075),SF,'kit',.006)
c=lathe('pull',[(-.6,.016),(.6,.016)],m['steel'],seg=20); c.location=(0,ry0-.10,2.36); G['kit'].append(c)
def add(e,loc,rot=Matrix()):
    o=joinmats(e); o.matrix_world=Matrix.Translation(loc)@rot; G['kit'].append(o); return o
add(barbell('bb',[P20],m,1),(0,ry0-.064,1.282))
for i,(s,kg,R,t,col) in enumerate(((1,20,.225,.066,'blue'),(1,10,.225,.04,'green'),(-1,20,.225,.066,'blue'),(-1,15,.225,.052,'red'))):
    e=bpy.data.objects.new('pl',None); sc.collection.objects.link(e); plate(0,1,R,t,kg,col,m,e,1); add(e,(s*.655,ry1-.02 if i%2 else ry1-.02,.55+.52*(i%2)),Matrix() if s>0 else Matrix.Rotation(math.pi,4,'Z'))
# dumbbell rack along the back wall
rx,ry=-2.75,3.18
for z,yo in((.42,-.13),(.78,.0),(1.14,.13)):
    for q in(-.075,.075): box((rx,ry+yo+q,z),(2.1,.05,.012),SF,'kit',.003,Matrix.Rotation(math.radians(14),4,'X'))
for s in(-1,1):
    box((rx+s*1.05,ry+.02,.62),(.06,.09,1.24),SF,'kit',.006,Matrix.Rotation(math.radians(-16),4,'X')); box((rx+s*1.05,ry-.02,.03),(.07,.62,.06),SF,'kit',.006)
kgs=[[30,28,26,24,22],[20,18,16,14,12,10],[9,8,7,6,5,4]]
for (z,yo),row in zip(((.42,-.13),(.78,0),(1.14,.13)),kgs):
    for i,kg in enumerate(row):
        af=.074+.0021*kg if kg<20 else .096+.00125*kg; hl=.040+.0018*kg; e=dumbbell('d',kg,af,hl,m,1); w=2.0/len(row); add(e,(rx-1.0+w*(i+.5),ry+yo,z+.012+af/2+.004),Matrix.Rotation(math.radians(-90+random.uniform(-3,3)),4,'Z')@Matrix.Rotation(math.radians(random.choice((0,60,120))+90),4,'X')@Matrix.Rotation(0,4,'X'))
# bench
LE=M('leather',(.028,.028,.03),.42); R=Matrix.Translation((2.55,1.55,0))@Matrix.Rotation(math.radians(24),4,'Z')
for c,s,mt,bv in(((0,-.12,.42),(.28,.84,.075),LE,.022),((0,.50,.42),(.28,.36,.075),LE,.022),((0,.1,.345),(.06,1.05,.06),SF,.005),((0,-.42,.17),(.05,.05,.34),SF,.004),((0,.62,.17),(.05,.05,.34),SF,.004),((0,-.46,.025),(.42,.06,.05),SF,.005),((0,.66,.025),(.52,.06,.05),SF,.005)):
    o=box((0,0,0),s,mt,'kit',bv); o.matrix_world=R@Matrix.Translation(c)
# kettlebells and slam balls by the right wall
def kettle(kg,loc,col):
    r=.058+.0022*kg; e=bpy.data.objects.new('kb',None); sc.collection.objects.link(e)
    b=lathe('kbb',[(-r*.86,0),(-r*.86,r*.55)]+[(r*math.sin(t),r*math.cos(t)) for t in [math.radians(-56+i*146/20) for i in range(21)]],m['rub'],e,40); b.matrix_world=Matrix.Rotation(-math.pi/2,4,'Y')
    bm=bmesh.new(); pts=[(-r*.62,r*.55),(-r*.80,r*1.15),(-r*.66,r*1.62),(-r*.35,r*1.78),(r*.35,r*1.78),(r*.66,r*1.62),(r*.80,r*1.15),(r*.62,r*.55)]; cu=bpy.data.curves.new('h','CURVE'); cu.dimensions='3D'; sp=cu.splines.new('NURBS'); sp.points.add(len(pts)-1); [setattr(sp.points[i],'co',(p[0],0,p[1],1)) for i,p in enumerate(pts)]; sp.use_endpoint_u=True; cu.bevel_depth=.0165; cu.bevel_resolution=6; o=bpy.data.objects.new('h',cu); sc.collection.objects.link(o); dg=bpy.context.evaluated_depsgraph_get(); me=bpy.data.meshes.new_from_object(o.evaluated_get(dg)); bpy.data.objects.remove(o); bm.free(); h=bpy.data.objects.new('h',me); sc.collection.objects.link(h); me.materials.clear(); me.materials.append(m['black']); h.parent=e
    ring=lathe('kr',[(-.004,.019),(-.004,.022),(.004,.022),(.004,.019)],m[col],e,24)
    for s in(-1,1): q=lathe('kr',[(-.006,.0168),(-.006,.0195),(.006,.0195),(.006,.0168)],m[col],e,24); q.matrix_world=Matrix.Translation((s*r*.76,0,r*1.12))@Matrix.Rotation(math.pi/2,4,'Y')
    bpy.data.objects.remove(ring); add(e,(loc[0],loc[1],loc[2]+r*.86),Matrix.Rotation(random.uniform(1.2,1.9),4,'Z'))
box((X-.32,.2,.40),(.44,2.3,.03),SF,'kit',.004); box((X-.32,.2,.06),(.44,2.3,.03),SF,'kit',.004)
for y in(-.92,.2,1.32): box((X-.32,y,.21),(.40,.04,.40),SF,'kit',.004)
for i,(kg,c) in enumerate(((8,'blue'),(12,'blue'),(16,'red'),(20,'red'),(24,'green'),(28,'green'))): kettle(kg,(X-.32,-.75+i*.38,.415),c)
for i,(kg,c) in enumerate(((32,'red'),(32,'red'),(24,'green'),(20,'blue'))): kettle(kg,(X-.32,-.65+i*.55,.075),c)
# wall name, and a mirror strip replaced by slats on the back wall
t=text('REPARC',.26,EM,Vector((-2.75,Y1-.19,SH+.21)),Matrix.Rotation(math.pi/2,4,'X'),None,.012); panels.append(t)
# ---- lights ----
world=bpy.data.worlds.new('w'); world.use_nodes=True; world.node_tree.nodes['Background'].inputs[0].default_value=(.6,.7,.8,1); world.node_tree.nodes['Background'].inputs[1].default_value=.03; sc.world=world
def area(loc,rot,sx,sy,e,col):
    l=bpy.data.lights.new('a','AREA'); l.shape='RECTANGLE'; l.size=sx; l.size_y=sy; l.energy=e; l.color=col; o=bpy.data.objects.new('a',l); o.matrix_world=Matrix.Translation(loc)@rot; sc.collection.objects.link(o); o.visible_camera=False
area((-X+.05,(wy0+wy1)/2,1.7),Matrix.Rotation(-math.pi/2,4,'Y'),2.6,6.6,230,(1,.60,.42))
for x,y,l in LINES: area((x,y,2.99),Matrix(),.06,l,95,(1,.90,.78))
area((0,Y1-.075,SH+.018),Matrix.Rotation(math.radians(-6),4,'X'),2*X-.1,.03,95,(1,.62,.32)); area((X-.16,-.2,.03),Matrix.Rotation(math.pi,4,'X')@Matrix.Rotation(math.radians(8),4,'Y'),.03,6.4,26,(1,.62,.32))
area((0,-1.0,3.1),Matrix.Rotation(math.radians(-16),4,'X'),1.3,1.3,140,(1,.93,.84))
sc.render.engine='CYCLES'; sc.cycles.use_denoising=True; sc.cycles.max_bounces=5; sc.cycles.caustics_reflective=False
def cam(loc,look,lens,pano=False):
    c=bpy.data.cameras.new('c'); o=bpy.data.objects.new('c',c); sc.collection.objects.link(o); o.location=loc; o.rotation_euler=(Vector(loc)-Vector(look)).to_track_quat('Z','Y').to_euler(); c.lens=lens; sc.camera=o
    if pano: c.type='PANO'; c.panorama_type='EQUIRECTANGULAR'
if MODE=='look':
    sc.view_settings.view_transform='AgX'; sc.cycles.samples=40; sc.render.resolution_x,sc.render.resolution_y=1200,720; cam((1.5,-4.1,1.5),(0,.2,1.0),24); sc.render.filepath='out2/room_look.png'; bpy.ops.render.render(write_still=True); sys.exit()
if MODE=='env':
    sc.cycles.samples=160; sc.render.resolution_x,sc.render.resolution_y=1024,512; cam((0,-.1,1.25),(5,-.1,1.25),30,True); sc.render.image_settings.media_type='IMAGE' if hasattr(sc.render.image_settings,'media_type') else None; sc.render.image_settings.file_format='HDR'; sc.render.filepath='out2/env.hdr'; bpy.ops.render.render(write_still=True); sys.exit()
# ---- join and bake ----
def join(l,name):
    bpy.ops.object.select_all(action='DESELECT'); [o.select_set(True) for o in l]; bpy.context.view_layer.objects.active=l[0]; bpy.ops.object.join(); l[0].name=name; return l[0]
O={k:join(v,'room_'+k) for k,v in G.items()}; PN=join(panels,'room_lights'); size=int(os.environ.get('SIZE','2048')); sc.cycles.samples=int(os.environ.get('SPP','64'))
grp=MODE; o=O[grp]; me=o.data
for u in list(me.uv_layers): me.uv_layers.remove(u)
me.uv_layers.new(name='bake'); bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active=o
bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
if grp in('floor','deck'): bpy.ops.uv.smart_project(angle_limit=math.radians(50),island_margin=.006,scale_to_bounds=False)
else: bpy.ops.uv.smart_project(angle_limit=math.radians(66),island_margin=.0028)
bpy.ops.object.mode_set(mode='OBJECT')
im=bpy.data.images.new('bake_'+grp,size,size,float_buffer=True,alpha=False)
for s in me.materials:
    n=s.node_tree.nodes.new('ShaderNodeTexImage'); n.image=im; s.node_tree.nodes.active=n
    b=s.node_tree.nodes['Principled BSDF']; mv=b.inputs['Metallic'].default_value
    if mv>.5: b.inputs['Metallic'].default_value=.0; c=b.inputs['Base Color'].default_value; b.inputs['Base Color'].default_value=(c[0]*.34,c[1]*.34,c[2]*.35,1)
bpy.ops.object.bake(type='COMBINED',pass_filter={'DIRECT','INDIRECT','DIFFUSE','EMIT'},margin=5)
a=np.zeros(size*size*4,np.float32); im.pixels.foreach_get(a); a=a.reshape(size,size,4)[::-1,:,:3]; np.save(f'out2/bake_{grp}.npy',a.astype(np.float16)); print(grp,'mean',a.mean(),'p99',np.percentile(a,99))
from PIL import Image
s=np.clip(a*1.0,0,1); s=np.where(s<=.0031308,s*12.92,1.055*np.power(np.maximum(s,1e-6),1/2.4)-.055); Image.fromarray((s*255+.5).astype(np.uint8)).save(f'out2/room_{grp}.webp',quality=88)
me.materials.clear(); mt=bpy.data.materials.new('baked_'+grp); me.materials.append(mt); me.polygons.foreach_set('material_index',[0]*len(me.polygons))
bpy.ops.object.select_all(action='DESELECT'); o.select_set(True)
if grp=='kit': PN.select_set(True)
bpy.ops.export_scene.gltf(filepath=f'out2/room_{grp}.glb',export_format='GLB',use_selection=True,export_yup=True,export_normals=grp=='zz',export_materials='EXPORT')
print('polys',len(me.polygons),os.path.getsize(f'out2/room_{grp}.glb')/1e6)
