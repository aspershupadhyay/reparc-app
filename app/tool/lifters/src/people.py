import bpy,addon_utils,os,glob,contextlib,io
from importlib import import_module
addon_utils.enable('bl_ext.user_default.mpfb',default_set=True)
P='bl_ext.user_default.mpfb.services.'
HS=import_module(P+'humanservice').HumanService; TS=import_module(P+'targetservice').TargetService
DATA=os.path.expanduser('~/.config/blender/5.3/extensions/.user/user_default/mpfb/data/')
TG=os.path.expanduser('~/.config/blender/5.3/extensions/user_default/mpfb/data/targets/')
WHO={
 'man':dict(macro=dict(gender=1.0,age=0.52,muscle=0.82,weight=0.46,proportions=0.85,height=0.56,cupsize=0.5,firmness=0.5,race=dict(asian=0.25,caucasian=0.65,african=0.1)),
   targets=[('torso/torso-vshape-incr',.35),('torso/torso-muscle-pectoral-incr',.35),('torso/torso-muscle-dorsi-incr',.35),('mouth/mouth-angles-up',.2),('chin/chin-prominent-incr',.2),('eyebrows/eyebrows-angle-down',.15),('eyes/l-eye-scale-incr',.15),('eyes/r-eye-scale-incr',.15)],
   skin='young_caucasian_male2',hair='short04',brow='eyebrow010',lash='eyelashes01',shoes='shoes05',clothes=['male_casualsuit06']),
 'woman':dict(macro=dict(gender=0.0,age=0.5,muscle=0.68,weight=0.44,proportions=0.85,height=0.55,cupsize=0.36,firmness=0.7,race=dict(asian=0.3,caucasian=0.5,african=0.2)),
   targets=[('buttocks/buttocks-volume-incr',.4),('breast/breast-point-decr',1.0),('head/head-oval',.5),('chin/chin-width-decr',.45),('chin/chin-height-decr',.2),('eyes/l-eye-scale-incr',.35),('eyes/r-eye-scale-incr',.35),('mouth/mouth-lowerlip-volume-incr',.4),('mouth/mouth-upperlip-volume-incr',.35),('mouth/mouth-angles-up',.35),('nose/nose-scale-horiz-decr',.3),('nose/nose-volume-decr',.25),('eyebrows/eyebrows-trans-up',.3),('cheek/l-cheek-bones-incr',.25),('cheek/r-cheek-bones-incr',.25),('torso/torso-muscle-dorsi-incr',.2)],
   skin='young_caucasian_female2',hair='ponytail01',brow='eyebrow001',lash='eyelashes02',shoes='shoes06',clothes=['female_sportsuit01'])}
def make(who,extra=(),clothes=True):
    w=WHO[who]; h=HS.create_human(macro_detail_dict=w['macro'],detailed_helpers=True); h.name=who
    for t,v in list(w['targets'])+list(extra):
        fs=glob.glob(TG+t+'.target.gz'); assert fs,t
        TS.load_target(h,fs[0],weight=v)
    HS.set_character_skin(f"{DATA}skins/{w['skin']}/{w['skin']}.mhmat",h,skin_type='GAMEENGINE')
    rig=HS.add_builtin_rig(h,'default'); parts={'body':h}
    def add(kind,name,typ):
        f=glob.glob(f'{DATA}{kind}/{name}/*.mhclo')[0]
        parts[kind if kind!='clothes' else name]=HS.add_mhclo_asset(f,h,asset_type=typ,subdiv_levels=0)
    add('eyes','high-poly','Eyes');add('eyebrows',w['brow'],'Eyebrows');add('eyelashes',w['lash'],'Eyelashes');add('hair',w['hair'],'Hair');add('teeth','teeth_base','Teeth');add('tongue','tongue01','Tongue')
    if clothes:
        for c in w['clothes']+[w['shoes']]: add('clothes',c,'Clothes')
    return rig,parts
def studio(res=(700,1100),samples=24,cam=(0,-6,1.0),look=(0,0,.95),lens=85):
    from mathutils import Vector
    sc=bpy.context.scene; sc.render.engine='CYCLES'; sc.cycles.samples=samples; sc.cycles.use_denoising=True
    sc.render.resolution_x,sc.render.resolution_y=res; sc.view_settings.view_transform='AgX'; sc.view_settings.look='AgX - Medium High Contrast'
    w=bpy.data.worlds.new('w'); w.use_nodes=True; w.node_tree.nodes['Background'].inputs[0].default_value=(.5,.5,.52,1); w.node_tree.nodes['Background'].inputs[1].default_value=.5; sc.world=w
    for n,e,s,l in (('k',260,1.2,(-2.4,-3,3.2)),('f',70,2.5,(3,-2.5,1.5)),('r',260,1,(1.5,3,2.8))):
        ld=bpy.data.lights.new(n,'AREA');ld.energy=e;ld.size=s;o=bpy.data.objects.new(n,ld);o.location=l;o.rotation_euler=(Vector(l)-Vector((0,0,1))).to_track_quat('Z','Y').to_euler();sc.collection.objects.link(o)
    bpy.ops.mesh.primitive_plane_add(size=20)
    cd=bpy.data.cameras.new('c');cd.lens=lens;c=bpy.data.objects.new('c',cd);c.location=cam;c.rotation_euler=(Vector(cam)-Vector(look)).to_track_quat('Z','Y').to_euler();sc.collection.objects.link(c);sc.camera=c
    return c
def shot(path):
    bpy.context.scene.render.filepath=path; bpy.ops.render.render(write_still=True)
