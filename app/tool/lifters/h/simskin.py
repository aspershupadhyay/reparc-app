"""every lift, every frame -> cache/<who>_<lift>.npz (posed skin in mm int16, bone deltas, face coefficients, props)"""
import sys; sys.path.insert(0,'h'); from drive import *; import time
who=sys.argv[1]; names=sys.argv[2].split(',') if len(sys.argv)>2 and sys.argv[2]!='rig' else [] if len(sys.argv)>2 else list(lifts.LIFTS); d=Drive(who); b=d.b; t=time.time()
for name in names:
    r=lifts.LIFTS[name](b,who); A=Act(name,r,who,SEED[name]); ex=A.coef(); g=tension(d,name,r,A); X,st=d.skin(r['P'],ex,g,r['breath']); P=r['P']
    e=max(np.abs(st[f,JI['l_wrist'],:3]/100*d.p.k-P[f].P['wrist.L']).max() for f in range(0,len(P),20)); miss=max(p.miss for p in P); acc=np.diff(np.concatenate([X[:,::40],X[:2,::40]]),2,axis=0)*FPS*FPS
    np.savez(f'cache/{who}_{name}.npz',X=X.astype(np.float32),names=np.array(b.names),D=np.array([[p.D[n] for n in b.names] for p in P],np.float32),P=np.array([[p.P[n] for n in b.names] for p in P],np.float32),look=np.array([p.look for p in P]),blink=np.array([p.blink for p in P]),effort=A.effort,out=A.out,breath=r['breath'],phase=r['phase'],bar=np.array([getattr(p,'bar',np.zeros(3)) for p in P]))
    print(who,name,len(P),'frames',round(time.time()-t,1),'s | joint mm',round(e*1e3,2),'reach miss mm',round(miss*1e3,1),'floor mm',round(X[:,:,1].min()*1e3,1),'peak accel',round(np.linalg.norm(acc,axis=2).max(),1),flush=True)
L0=lifts.Lift(b,who,30,1); grips={f'{nm}_{i}':np.c_[motion.frame(g[i][1],-b.hands[i].n),g[i][0]] for nm,g in(('bar',L0.gbar),('db',L0.gdb)) for i in SD}
np.savez(f'cache/{who}_rest.npz',**grips,X=d.p.rest,J=np.array([b.J[n] for n in b.names]),names=np.array(b.names),eL=d.p.ec['L'],eR=d.p.ec['R'],er=d.p.er)

# rig weights: MHR's own skinning gathered onto the export bones, carried through the binding
i=B['character_torch.linear_blend_skinning.skin_indices_flattened']; w=B['character_torch.linear_blend_skinning.skin_weights_flattened']; v=B['character_torch.linear_blend_skinning.vert_indices_flattened']; W=np.zeros((18439,127)); np.add.at(W,(v,i),w)
BN=['hips','spine_01','spine_02','spine_03','chest','neck','head','jaw','eye_L','eye_R']+[f'{a}_{q}' for q in 'LR' for a in ['clavicle','upperarm_twist','upperarm','lowerarm','lowerarm_twist','hand']+[f'{f}_0{j}' for f in('thumb','index','middle','ring','pinky') for j in(1,2,3)]+['thigh_twist','thigh','shin','foot','toe']]; bi={n:k for k,n in enumerate(BN)}; M_=np.zeros((127,len(BN)))
base=dict(body_world='hips',root='hips',c_spine0='spine_01',c_spine1='spine_02',c_spine2='spine_03',c_spine3='chest')
for k,n in enumerate(JN):
    if n in base: M_[k,bi[base[n]]]=1; continue
    if n.startswith('c_'): M_[k,bi['neck' if 'neck' in n else 'head']]=1; continue
    q='_'+n[0].upper(); m=n[2:]; tw=lambda a,b,t:(M_.__setitem__((k,bi[a+q]),1-t),M_.__setitem__((k,bi[b+q]),t))
    if m.startswith('eye'): M_[k,bi['head']]=1
    elif m=='clavicle': M_[k,bi['clavicle'+q]]=1
    elif m.startswith('uparm'): tw('upperarm_twist','upperarm',int(m[11])/4 if 'twist' in m else 1)
    elif m.startswith('lowarm'): tw('lowerarm','lowerarm_twist',int(m[12])/5 if 'twist' in m else 0)
    elif m=='wrist_twist': tw('lowerarm','lowerarm_twist',1)
    elif m in('wrist','pinky0','thumb0'): M_[k,bi['hand'+q]]=1
    elif m.startswith('upleg'): tw('thigh_twist','thigh',int(m[11])/4 if 'twist' in m else 1)
    elif m.startswith('lowleg'): M_[k,bi['shin'+q]]=1
    elif m in('foot','talocrural','subtalar','transversetarsal'): M_[k,bi['foot'+q]]=1
    elif m=='ball': M_[k,bi['toe'+q]]=1
    else: f=m.split('_')[0].rstrip('0123'); j=m[-1] if m[-1] in '123' else '3'; M_[k,bi[f'{f}_0{j}'+q]]=1
W=W@M_; Wp=d.p.W; w0=(Wp.b[...,None]*W[F[Wp.j]]).sum(1); w0=np.clip(Wp.lu.solve(Wp.Wd@w0),0,None); hd=(d.p.W.w<.5)&(d.p.rest[:,1]>b.J['head'][1]+.0); w0/=w0.sum(1,keepdims=True); w0[hd]=np.eye(len(BN))[bi['head']]
np.savez(f'cache/{who}_rigw.npz',W=w0.astype(np.float32),bones=np.array(BN),bag=d.p.bag,rimL=d.p.rim['L'],rimR=d.p.rim['R'],lips=d.p.W.lips,low=d.p.W.low,vis=d.p.W.vis,T=d.p.T); print(who,'rig',len(BN),'bones')
