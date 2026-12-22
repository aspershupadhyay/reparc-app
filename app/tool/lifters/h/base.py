"""MakeHuman (CC0) base mesh: skin surface, UVs, rig joints and weights, for a given macro. y up, faces +z, metres."""
import sys; sys.path[:0]=['src','h']
import numpy as np,bpy,json
from people import *
def grab(macro,targets=()):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    import addon_utils; addon_utils.enable('bl_ext.user_default.mpfb',default_set=True)
    h=HS.create_human(macro_detail_dict=macro,detailed_helpers=True)
    for t,v in targets: TS.load_target(h,glob.glob(TG+t+'.target.gz')[0],weight=v)
    dg=bpy.context.evaluated_depsgraph_get()
    kb=h.data.shape_keys.key_blocks; n=len(h.data.vertices); base=np.empty(n*3); kb[0].data.foreach_get('co',base); V=base.copy()
    for k in kb[1:]:
        a=np.empty(n*3); k.data.foreach_get('co',a); V+=(a-base)*k.value
    V=V.reshape(-1,3); return h,np.c_[V[:,0],V[:,2],-V[:,1]]
if __name__=='__main__':
    mac=lambda g,m=.5,w=.5:dict(gender=g,age=.5,muscle=m,weight=w,proportions=.5,height=.5,cupsize=.4,firmness=.6,race=dict(asian=.33,caucasian=.34,african=.33))
    h,V=grab(mac(.5)); me=h.data; gi={g.index:g.name for g in h.vertex_groups}
    body=np.zeros(len(V),bool); G={}
    for v in me.vertices:
        for g in v.groups: G.setdefault(gi[g.group],[]).append(v.index)
    print(sorted((k,len(v)) for k,v in G.items())[:80])
    body[G['body']]=True
    P=[tuple(p.vertices) for p in me.polygons]; keep=[i for i,p in enumerate(P) if all(body[j] for j in p)]; uv=np.empty(len(me.loops)*2); me.uv_layers[0].data.foreach_get('uv',uv); uv=uv.reshape(-1,2)
    Q=np.array([P[i] if len(P[i])==4 else P[i]+(P[i][2],) for i in keep]); QU=np.array([(lambda u:np.vstack([u,u[2:]])[:4])(uv[list(me.polygons[i].loop_indices)]) for i in keep])
    rig=HS.add_builtin_rig(h,'default'); A=rig.data.bones; names=[b.name for b in A]; mw=rig.matrix_world; f=lambda v:(v[0],v[2],-v[1])
    J=np.array([f(mw@b.head_local) for b in A]); T=np.array([f(mw@b.tail_local) for b in A]); par=np.array([names.index(b.parent.name) if b.parent else -1 for b in A])
    gi={g.index:g.name for g in h.vertex_groups}; W=np.zeros((len(V),len(names)),np.float32)
    for v in me.vertices:
        for g in v.groups:
            if gi[g.group] in names: W[v.index,names.index(gi[g.group])]=g.weight
    W/=np.maximum(W.sum(1,keepdims=True),1e-9)
    ex={}
    for g,m,w in((1,.5,.5),(1,1,.5),(1,1,.42),(1,.85,.45),(0,.5,.5),(0,1,.5),(0,.8,.45)): ex[f'g{g}m{int(m*100)}w{int(w*100)}']=grab(mac(g,m,w))[1]
    np.savez_compressed('h/mh.npz',V=V,body=body,Q=Q,QU=QU,J=J,T=T,names=names,par=par,W=W,**ex,**{'G_'+k:np.array(v) for k,v in G.items() if not k.startswith('joint')})
    print(V.shape,body.sum(),Q.shape,V[body].min(0),V[body].max(0),len(names))
