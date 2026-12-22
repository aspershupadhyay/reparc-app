"""Wrap the MakeHuman skin mesh (eyelids, lips, mouth, UVs) onto the MHR scan surface."""
import sys; sys.path.insert(0,'h'); import numpy as np,time
from mhr import *
from scipy.interpolate import RBFInterpolator
from scipy.spatial import cKDTree
import scipy.sparse as sp, scipy.sparse.linalg as sl
nr=lambda v:v/np.maximum(np.linalg.norm(v,axis=-1,keepdims=True),1e-12)
def tris(Q): T=np.concatenate([Q[:,[0,1,2]],Q[:,[0,2,3]]]); return T[(T[:,0]!=T[:,1])&(T[:,1]!=T[:,2])&(T[:,0]!=T[:,2])]
def vnorm(V,T): n=np.cross(V[T[:,1]]-V[T[:,0]],V[T[:,2]]-V[T[:,0]]); o=np.zeros_like(V); [np.add.at(o,T[:,k],n) for k in range(3)]; return nr(o)
def closest(P,A,B,C):
    """closest point on triangles, barycentric (Ericson), arrays of matching shape"""
    ab,ac,ap=B-A,C-A,P-A; d=lambda a,b:(a*b).sum(-1); d1,d2=d(ab,ap),d(ac,ap); bp=P-B; d3,d4=d(ab,bp),d(ac,bp); cp=P-C; d5,d6=d(ab,cp),d(ac,cp)
    vc=d1*d4-d3*d2; vb=d5*d2-d1*d6; va=d3*d6-d5*d4; dn=1/np.where(np.abs(va+vb+vc)<1e-20,1e-20,va+vb+vc); v,w=vb*dn,vc*dn
    def put(m,a,b): nonlocal v,w; v=np.where(m,a,v); w=np.where(m,b,w)
    s=lambda a,b:a/np.where(np.abs(b)<1e-20,1e-20,b)
    put((va<=0)&(d4-d3>=0)&(d5-d6>=0),1-s(d4-d3,(d4-d3)+(d5-d6)),s(d4-d3,(d4-d3)+(d5-d6))); put((vb<=0)&(d2>=0)&(d6<=0),0,s(d2,d2-d6)); put((vc<=0)&(d1>=0)&(d3<=0),s(d1,d1-d3),0)
    put((d6>=0)&(d5<=d6),0,1); put((d3>=0)&(d4<=d3),1,0); put((d1<=0)&(d2<=0),0,0); return np.stack([1-v-w,v,w],-1)
class Surf:
    def __init__(s,V,T,sel=None): s.V=V; s.T=T if sel is None else T[sel]; s.id=np.arange(len(T)) if sel is None else np.where(sel)[0]; s.N=vnorm(V,T); s.c=V[s.T].mean(1); s.fn=nr(np.cross(V[s.T[:,1]]-V[s.T[:,0]],V[s.T[:,2]]-V[s.T[:,0]])); s.k=cKDTree(s.c)
    def near(s,P,N=None,k=24,w=.012):
        _,j=s.k.query(P,k=k); t=s.T[j]; b=closest(P[:,None],s.V[t[...,0]],s.V[t[...,1]],s.V[t[...,2]]); q=(b[...,None]*s.V[t]).sum(2); d=np.linalg.norm(q-P[:,None],axis=-1)
        cost=d if N is None else d+w*(1-(s.fn[j]*N[:,None]).sum(-1)); i=cost.argmin(1); r=np.arange(len(P)); return j[r,i],b[r,i],q[r,i],d[r,i]
def outer(V,T,extra=None,nd=96):
    from mathutils.bvhtree import BVHTree; from mathutils import Vector
    VV,TT=(V,T) if extra is None else (np.r_[V,extra[0]],np.r_[T,extra[1]+len(V)]); t=BVHTree.FromPolygons([Vector(p) for p in VV],TT.tolist()); N=vnorm(V,T); g=np.random.default_rng(0).normal(size=(nd,3)); g=nr(g); o=np.zeros(len(V))
    for i in range(len(V)):
        ds=g[(g@N[i])>.12]; p=Vector(V[i]+N[i]*.0004); o[i]=np.mean([t.ray_cast(p,Vector(d),.35)[0] is None for d in ds[:24]])
    return o
if __name__=='__main__':
    t0=time.time(); d=np.load('h/mh.npz'); T=tris(d['Q']); nb=13380; V0=d['V'][:nb]; assert T.max()<nb; V1=ev()[0][0]; s=ev()[1][0]; JN=M.character_torch.skeleton.joint_names; P1={n:s[i,:3]/100 for i,n in enumerate(JN)}; J0=dict(zip(d['names'],d['J'])); T0=dict(zip(d['names'],d['T']))
    A,B=[],[]
    def pair(a,b): A.append(a); B.append(b)
    def fr(a,b,ref): u=nr(b-a); r=nr(ref-u*(ref@u)); return np.stack([u,r,np.cross(u,r)])
    def seg(m0,m1,h0,h1,r0,r1,rad,n=3):
        f0,f1=fr(m0,m1,r0),fr(h0,h1,r1)
        for q in np.linspace(0,1,n):
            a,b=m0+(m1-m0)*q,h0+(h1-h0)*q; pair(a,b)
            for k in(1,2):
                for sg in(1,-1): pair(a+sg*rad*f0[k],b+sg*rad*f1[k])
    X=np.array([1.,0,0]); Z=np.array([0,0,1.])
    for S_,p in(('L','l_'),('R','r_')):
        m=lambda n:J0[f'{n}.{S_}']; h=lambda n:P1[p+n]
        seg(m('upperleg01'),m('lowerleg01'),h('upleg'),h('lowleg'),Z,Z,.07); seg(m('lowerleg01'),m('foot'),h('lowleg'),h('foot'),Z,Z,.05); 
        k0=(m('finger2-1')-m('finger5-1')); k1=(h('index1')-h('pinky1'))
        seg(m('upperarm01'),m('lowerarm01'),h('uparm'),h('lowarm'),Z,Z,.045); seg(m('lowerarm01')*.7+m('wrist')*.3,m('wrist'),h('lowarm')*.7+h('wrist')*.3,h('wrist'),k0,k1,.03,2)
        for q,f in((2,'index'),(3,'middle'),(4,'ring'),(5,'pinky')):
            c0=[m(f'finger{q}-{i}') for i in(1,2,3)]+[T0[f'finger{q}-3.{S_}']]; c1=[h(f'{f}{i}') for i in(1,2,3)]+[h(f'{f}_null')]
            for i in range(3): seg(c0[i],c0[i+1],c1[i],c1[i+1],k0,k1,.009,2)
        c0=[m(f'finger1-{i}') for i in(1,2,3)]+[T0[f'finger1-3.{S_}']]; c1=[h(f'thumb{i}') for i in(1,2,3)]+[h('thumb_null')]; n0,n1=np.cross(k0,m('finger3-1')-m('wrist')),np.cross(k1,h('middle1')-h('wrist'))
        for i in range(3): seg(c0[i],c0[i+1],c1[i],c1[i+1],n0,n1,.01,2)
        sl0=V0[(V0[:,0]*(1 if S_=='L' else -1)>.02)&(V0[:,1]<.09)]; sl1=V1[(V1[:,0]*(1 if S_=='L' else -1)>.02)&(V1[:,1]<.09)]
        for ax,ex in((2,max),(2,min)):
            i=np.argmax(sl0[:,2]) if ex is max else np.argmin(sl0[:,2]); j=np.argmax(sl1[:,2]) if ex is max else np.argmin(sl1[:,2]); pair(sl0[i],sl1[j]); 
        for f in(0.25,.6):
            z0=np.quantile(sl0[:,2],f); z1=np.quantile(sl1[:,2],f)
            for side in(max,min):
                a=sl0[np.abs(sl0[:,2]-z0)<.01]; b=sl1[np.abs(sl1[:,2]-z1)<.01]; pair(a[np.argmax(a[:,0]) if side is max else np.argmin(a[:,0])],b[np.argmax(b[:,0]) if side is max else np.argmin(b[:,0])])
    seg((J0['upperleg01.L']+J0['upperleg01.R'])/2,J0['spine01'],(P1['l_upleg']+P1['r_upleg'])/2,(P1['c_spine2']+P1['c_spine3'])/2,X,X,.09,4)
    seg(J0['neck01'],J0['head'],P1['c_neck'],P1['c_head'],X,X,.04,2)
    L=np.load('h/lm.npz'); ok=~(np.isnan(L['mh']).any(1)|np.isnan(L['mhr']).any(1)); irs=np.arange(478)>=468; ok&=~irs; A+=list(L['mh'][ok][::3]); B+=list(L['mhr'][ok][::3]); pair(V0[V0[:,1].argmax()],V1[V1[:,1].argmax()]); h0,h1=V0[V0[:,1]>1.5],V1[V1[:,1]>1.58]; pair(h0[h0[:,2].argmin()],h1[h1[:,2].argmin()])
    A,B=np.array(A),np.array(B); u,ix=np.unique(np.round(A,4),axis=0,return_index=True); A,B=A[ix],B[ix]
    X_=RBFInterpolator(A,B,kernel='cubic',degree=1,smoothing=1e-6)(V0); print('rbf',len(A),time.time()-t0)
    from lmk import np as _np
    eye=[]; th=np.linspace(0,np.pi,9); ph=np.linspace(0,2*np.pi,17); Sp=np.array([[np.sin(a)*np.cos(b),np.cos(a),np.sin(a)*np.sin(b)] for a in th for b in ph]); SF=np.array([[i*17+j,i*17+j+1,(i+1)*17+j+1] for i in range(8) for j in range(16)]+[[i*17+j,(i+1)*17+j+1,(i+1)*17+j] for i in range(8) for j in range(16)])
    vis=outer(V0,T,(np.concatenate([J0['eye.L']+Sp*.0118,J0['eye.R']+Sp*.0118]),np.r_[SF,SF+len(Sp)])); print('vis',time.time()-t0,(vis<.12).sum())
    ears=np.zeros(nb,bool); e=d['G_ears']; ears[e[e<nb]]=True
    E=np.unique(np.sort(np.concatenate([T[:,[0,1]],T[:,[1,2]],T[:,[2,0]]]),1),axis=0); I,Jj=E.T; ne=len(E); D=sp.csr_matrix((np.r_[np.ones(ne),-np.ones(ne)],(np.r_[:ne,:ne],np.r_[I,Jj])),(ne,nb))
    S=Surf(V1,F)
    # the head keeps its own proportions: hidden parts and ears come from one rigid scale, not from the warp
    a,b_=L['mh'][ok],L['mhr'][ok]; ca,cb=a.mean(0),b_.mean(0); U,sg,Vt=np.linalg.svd((a-ca).T@(b_-cb)); Rh=(U@Vt).T; sc=sg.sum()/((a-ca)**2).sum(); H0=(V0-ca)@Rh.T*sc+cb; hw=np.clip((V0[:,1]-1.44)/.05,0,1)*np.clip((V0[:,2]-X_[:,2]*0+.2)/.1,0,1)
    hid=(vis<.12)&(V0[:,1]>1.45); hw=np.where(V0[:,1]>1.44,hw,0)[:,None]; rest=X_*(1-hw)+H0*hw; X=X_.copy(); X[hid|ears]=H0[hid|ears]; print('head scale',sc)
    from scipy.sparse.csgraph import dijkstra
    G=sp.csr_matrix((np.linalg.norm(H0[I]-H0[Jj],axis=1),(I,Jj)),(nb,nb)); gd=dijkstra(G+G.T,indices=np.where(~hid)[0],min_only=True); want=np.minimum(.0045,.7*gd); inn=hid&~ears
    # landmark rows
    li=np.where(ok)[0]; tri=T[L['mhi'][li]]; bc=closest(L['mh'][li],V0[tri[:,0]],V0[tri[:,1]],V0[tri[:,2]]); LM=sp.csr_matrix((bc.ravel(),(np.repeat(np.arange(len(li)),3),tri.ravel())),(len(li),nb)); lt=L['mhr'][li]
    wd0=np.clip((vis-.10)/.2,0,1); wd0[ears]*=.15
    for it in range(26):
        al=[3,1.2,.5,.25][min(3,it//7)]
        aw=np.where(hid[I]&hid[Jj],6.,np.where(ears[I]&ears[Jj],5.,1.))**.5

        # local rotations
        R=np.zeros((nb,3,3)); e0=rest[I]-rest[Jj]; e1=X[I]-X[Jj]; O=e0[:,:,None]*e1[:,None,:]; np.add.at(R,I,O); np.add.at(R,Jj,O); U,_,Vt=np.linalg.svd(R); dt=np.sign(np.linalg.det(np.einsum('nji,nkj->nik',Vt,U))); Vt[:,2]*=dt[:,None]; R=np.einsum('nji,nkj->nik',Vt,U)
        rhs=.5*np.einsum('nij,nj->ni',R[I]+R[Jj],e0); wl=aw/np.maximum(np.linalg.norm(e0,axis=1),.002)*.006
        N=vnorm(X,T); j,b,q,dist=S.near(X,N); cn=(S.fn[j]*N).sum(1); w=wd0*np.clip((cn-.2)/.5,0,1)*(dist<[.05,.03,.02,.015][min(3,it//7)]); fn=nr((b[...,None]*S.N[S.T[j]]).sum(1))
        sd=((X-q)*fn).sum(1); bad=inn&(sd>-want)&(dist<.03); q=np.where(bad[:,None],q-fn*want[:,None],q); w=np.where(inn,0,w); w=np.where(bad,1.5,w)
        # point to plane + a little point to point
        WD=sp.diags(np.sqrt(w)); rows=[sp.kron(sp.diags(np.sqrt(al)*wl)@D,sp.eye(3)),sp.kron(sp.diags(np.sqrt(w)*.35),sp.eye(3)),sp.csr_matrix(((np.sqrt(w)[:,None]*fn).ravel(),(np.repeat(np.arange(nb),3),np.arange(3*nb))),(nb,3*nb)),sp.kron(LM*np.sqrt(.8 if it<18 else .3),sp.eye(3))]
        rh=[(np.sqrt(al)*wl[:,None]*rhs).ravel(),(np.sqrt(w)*.35)[:,None]*q,np.sqrt(w)*(fn*q).sum(1),(np.sqrt(.8 if it<18 else .3)*lt)]
        K=sp.vstack(rows).tocsr(); y=np.concatenate([np.ravel(a) for a in rh]); H=(K.T@K+1e-7*sp.eye(3*nb)).tocsr(); X=sl.cg(H,K.T@y,x0=X.ravel(),rtol=1e-6,maxiter=260,M=sp.diags(1/H.diagonal()))[0].reshape(-1,3)
        if it%5==4 or it==25: print(it,round(time.time()-t0,1),'mean mm',round(1000*dist[w>.3].mean(),2),'p95',round(1000*np.quantile(dist[w>.3],.95),2),'lm',round(1000*np.linalg.norm(LM@X-lt,axis=1).mean(),2),flush=True)
    np.savez('h/reg.npz',X=X,init=X_,vis=vis,T=T,ears=ears)
