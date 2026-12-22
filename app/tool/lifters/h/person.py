"""The two lifters: scan identity (MHR) + skeleton proportions + muscle definition (MakeHuman CC0 targets)."""
import sys; sys.path.insert(0,'h'); import gzip,os
from wrap import *
TG=os.path.expanduser('~/.config/blender/5.3/extensions/user_default/mpfb/data/targets/'); PN=list(M.character_torch.parameter_transform.parameter_names); JN=list(M.character_torch.skeleton.joint_names); MHD=np.load('h/mh.npz')
def P(**k):
    p=np.zeros(204,np.float32)
    for n,v in k.items(): p[PN.index(n)]=v
    return p
def tgt(name):
    d=np.zeros((19158,3))
    for l in gzip.open(TG+name+'.target.gz','rt'):
        if l.strip() and l[0]!='#': a=l.split(); d[int(a[0])]=[float(x) for x in a[1:4]]
    return d[:13380]*.1
def both(n,v): return [(n.replace('/l-','/l-'),v),(n.replace('/l-','/r-'),v)]
WHO=dict(
 man=dict(idn={0:-.55,1:-1.7,2:.5,3:-.3,20:-.9,21:1.15,22:.25,23:.5,24:-1.5,26:-.6,29:.5,31:.4},scale=1.045,
   skel=dict(scale_shoulder_width=.17,scale_hip_width=-.03,scale_spine_length=.03,scale_uplegs=.10,scale_lowlegs=.08,scale_uparms=.05,scale_lowarms=.04,scale_neck_length=.03),
   cut=1.5,ex=dict(lipCornerPuller=.10,browLowerer=.06),mus=[('g1m100w50','g1m50w50',1.15)],t=[('torso/torso-vshape-incr',.35),('torso/torso-muscle-pectoral-incr',.45),('torso/torso-muscle-dorsi-incr',.4),('stomach/stomach-tone-incr',.8)]+both('arms/l-upperarm-muscle-incr',.7)+both('arms/l-upperarm-scale-depth-incr',.12)+both('arms/l-upperarm-scale-horiz-incr',.12)+both('arms/l-upperarm-shoulder-muscle-incr',.6)+both('arms/l-lowerarm-muscle-incr',.4)+both('legs/l-upperleg-muscle-incr',.35)+both('legs/l-lowerleg-muscle-incr',.3)+both('eyes/l-eye-scale-incr',.35)+both('cheek/l-cheek-volume-decr',.3)),
 woman=dict(idn={0:-1.2,1:.62,2:-.2,3:-.6,20:-1.75,21:-.55,22:-.05,24:-.35,25:-.5,28:.3,31:-.4},scale=.985,
   skel=dict(scale_shoulder_width=-.10,scale_hip_width=.04,scale_uplegs=.10,scale_lowlegs=.08,scale_neck_length=.05),
   cut=.75,ex=dict(lipCornerPuller=.34,dimpler=.06,lipsToward=.0),mus=[('g0m100w50','g0m50w50',.7)],t=[('buttocks/buttocks-volume-incr',.55),('stomach/stomach-tone-incr',.55)]+both('legs/l-upperleg-muscle-incr',.25)+both('arms/l-upperarm-shoulder-muscle-incr',.2)+both('eyes/l-eye-scale-incr',.5)+both('cheek/l-cheek-bones-incr',.35)+[('mouth/mouth-lowerlip-volume-incr',.28),('mouth/mouth-upperlip-volume-incr',.32),('nose/nose-scale-horiz-decr',.35),('nose/nose-volume-decr',.3),('chin/chin-width-decr',.3)]))
class Person:
    def __init__(s,who):
        s.who=who; w=WHO[who]; s.w=w; s.W=Wrap(); s.idn=np.zeros(45); 
        for k,v in w['idn'].items(): s.idn[k]=v
        s.k=w['scale']; s.sk=P(**w['skel']); s.ex0=face(**w['ex']); v,st=ev(s.idn,s.sk,s.ex0); s.V0=v[0]; s.fr0=s.W.frames(s.V0); s.st0=st[0]
        X0=MHD['V'][:13380]; T=s.W.T; N0=vnorm(X0,T); s.T=T
        # turn from the MakeHuman pose into ours, vertex by vertex
        E=s.W.E; nb=13380; I,J=np.r_[E[:,0],E[:,1]],np.r_[E[:,1],E[:,0]]; R=np.zeros((nb,3,3)); Xw=s.W(s.V0); O=(X0[I]-X0[J])[:,:,None]*(Xw[I]-Xw[J])[:,None,:]; np.add.at(R,I,O); 
        L=sp.csr_matrix((np.ones(len(I)),(I,J)),(nb,nb)); L=sp.diags(1/np.maximum(np.asarray(L.sum(1)).ravel(),1))@L; R=R.reshape(nb,9)
        for _ in range(6): R=.5*R+.5*(L@R)
        U,_,Vt=np.linalg.svd(R.reshape(-1,3,3)); dt=np.sign(np.linalg.det(np.einsum('nji,nkj->nik',Vt,U))); Vt[:,2]*=dt[:,None]; Ra=np.einsum('nji,nkj->nik',Vt,U)
        D=np.zeros((nb,3)); s.L=L
        for a,b,q in w['mus']:
            d=(MHD[a]-MHD[b])[:nb]; dn=(d*N0).sum(1); keep=np.clip((X0[:,1]-1.36)/.05,0,1); D+=q*N0*(dn*(1-keep))[:,None]
        for n,q in w['t']: D+=q*tgt(n)
        # cut: deepen the lines between muscles (the fine part of the lean muscular shape, minus the soft one)
        g=w['mus'][0][0]; lean=MHD['g1m100w42'][:nb] if who=='man' else MHD[g][:nb]
        def det(V,it=14):
            Y=V.copy()
            for _ in range(it): Y=.5*Y+.5*(s.L@Y)
            return ((V-Y)*vnorm(V,T)).sum(1)
        body=(1-np.clip((X0[:,1]-1.33)/.05,0,1))*np.clip((X0[:,1]-.12)/.08,0,1)*np.clip((.42-np.abs(X0[:,0]))/.04,0,1); D+=N0*(np.clip(det(lean)-.4*det(X0),-.004,.004)*w['cut']*body*(1-.85*np.exp(-((X0[:,1]-MHD['J'][list(MHD['names']).index('lowerleg01.L')][1])/.075)**2)))[:,None]
        s.D=np.einsum('nij,nj->ni',Ra,D); s.loc=np.einsum('nji,nj->ni',s.fr0,s.D)      # definition stored in the skin's own frame
        # the mouth bag is pulled in so it never shows under a small chin; eyelid rims and lips located once
        r=np.load('h/reg.npz'); vis=r['vis']; hid=(vis<.12)&(X0[:,1]>1.45); JM=dict(zip(MHD['names'],MHD['J'])); e0=JM['eye.L']; near=lambda c,d:np.linalg.norm(X0-c,axis=1)<d
        lipc=X0[s.W.lips].mean(0); s.bag=hid&(np.abs(X0[:,0])<.05)&(X0[:,1]<lipc[1]+.035)&(X0[:,1]>lipc[1]-.08)&~r['ears']&~s.W.lips
        from scipy.sparse.csgraph import dijkstra
        g_=dijkstra(sp.csr_matrix((np.linalg.norm(X0[E[:,0]]-X0[E[:,1]],axis=1),(E[:,0],E[:,1])),(nb,nb)),directed=False,indices=np.where(~hid|s.W.lips)[0],min_only=True); s.bw=np.where(s.bag,np.clip((g_-.004)/.02,0,1),0)*.38
        s.rim={}
        for S_ in 'LR':
            c=JM['eye.'+S_]; a,b=E[:,0],E[:,1]; m=(vis[a]<.12)!=(vis[b]<.12); q=np.unique(np.r_[a[m],b[m]]); s.rim[S_]=q[np.linalg.norm(X0[q]-c,axis=1)<.024]
        s.rest=s.shape(s.V0); s.eyes(s.rest)
    def shape(s,V,gain=None,head=None):
        """our mesh for any MHR vertices; gain: per-point muscle tension (1 = relaxed). head=(rotation, position now, position at rest): hidden parts are solved in the head's own frame"""
        if head is not None: R,p1,p0=head; return ((s.shape((V-p1)@R+p0,gain)/s.k-p0)@R.T+p1)*s.k
        d=np.einsum('nij,nj->ni',s.W.frames(V),s.loc if gain is None else s.loc*gain[:,None]); hid=s.W.w<.5
        p=(s.W.b[...,None]*V[F[s.W.j]]).sum(1)+np.einsum('nij,nj->ni',s.W.frames(V),s.W.off); X=s.W.X+s.W.lu.solve(s.W.Wd@(p-s.W.X)); X=X+np.where(hid[:,None],s.D,d); c=X[s.bag].mean(0) if hasattr(s,'bag') else 0; X=X+(s.bw[:,None]*(c+np.array([0,.004,-.004])-X) if hasattr(s,'bag') else 0); return X*s.k
    def eyes(s,X,r=.0123):
        from scipy.optimize import least_squares
        s.er=r*s.k; s.ec={}
        for S_,q in s.rim.items(): Pn=X[q]; m=Pn.mean(0); s.ec[S_]=least_squares(lambda c:np.r_[np.linalg.norm(Pn-c,axis=1)-(s.er+.0007),(c-m)[:2]*.5],m-[0,0,s.er*.9]).x
        z=(s.ec['L']+s.ec['R']*[-1,1,1])/2; s.ec=dict(L=z,R=z*[-1,1,1]); return s.ec
    def joints(s,st=None): st=s.st0 if st is None else st; return {n:st[i,:3]/100*s.k for i,n in enumerate(JN)}
if __name__=='__main__':
    from clay import *; from t2 import light
