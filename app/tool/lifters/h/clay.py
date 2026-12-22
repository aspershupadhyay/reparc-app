import bpy,numpy as np,math,sys
def scene(w=700,h=700,spp=24):
    bpy.ops.wm.read_factory_settings(use_empty=True); s=bpy.context.scene; s.render.engine='CYCLES'; s.cycles.samples=spp; s.cycles.use_denoising=True; s.render.resolution_x=w; s.render.resolution_y=h; s.render.threads_mode='AUTO'; s.view_settings.view_transform='AgX'
    wd=bpy.data.worlds.new('w'); s.world=wd; wd.use_nodes=True; wd.node_tree.nodes['Background'].inputs[0].default_value=(.045,.05,.06,1)
    for loc,e,sz,c in(((-1.6,-1.8,2.6),60,.8,(1,.93,.84)),((2.2,-1.2,1.6),14,1.4,(.8,.88,1)),((1.2,2.2,2.6),70,.7,(.85,.92,1)),((-1.8,1.6,2.2),45,.6,(1,.8,.6))):
        L=bpy.data.lights.new('a','AREA'); L.energy=e; L.size=sz; L.color=c; o=bpy.data.objects.new('a',L); o.location=loc; s.collection.objects.link(o)
        c_=o.constraints.new('TRACK_TO'); t=bpy.data.objects.get('T') or bpy.data.objects.new('T',None); t.location=(0,0,1.3)
        if t.name not in s.collection.objects: s.collection.objects.link(t)
        c_.target=t; c_.track_axis='TRACK_NEGATIVE_Z'; c_.up_axis='UP_Y'
    return s
def mesh(V,F,x=0,sub=1,mat=None,name='m'):
    P=np.c_[V[:,0]+x,-V[:,2],V[:,1]]; m=bpy.data.meshes.new(name); m.from_pydata(P.tolist(),[],F.tolist()); m.shade_smooth(); o=bpy.data.objects.new(name,m); bpy.context.scene.collection.objects.link(o)
    if sub: k=o.modifiers.new('s','SUBSURF'); k.levels=k.render_levels=sub
    if mat is None:
        mat=bpy.data.materials.get('clay') or bpy.data.materials.new('clay'); mat.use_nodes=True; b=mat.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value=(.42,.30,.24,1); b.inputs['Roughness'].default_value=.5
    m.materials.append(mat); return o
def cam(pos,look,lens=85):
    from mathutils import Vector
    c=bpy.data.cameras.new('c'); c.lens=lens; o=bpy.data.objects.new('c',c); o.location=pos; d=Vector(look)-Vector(pos); o.rotation_euler=d.to_track_quat('-Z','Y').to_euler(); bpy.context.scene.collection.objects.link(o); bpy.context.scene.camera=o; return o
def shot(p): bpy.context.scene.render.filepath=p; bpy.ops.render.render(write_still=True)
