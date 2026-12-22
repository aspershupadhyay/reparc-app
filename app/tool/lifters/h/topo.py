"""Topology shared by both people: head / body split, Catmull-Clark as one sparse matrix, UV layouts."""
import sys; sys.path.insert(0,'h'); import numpy as np, scipy.sparse as sp
d=np.load('h/mh.npz'); Q=d['Q']; QU=d['QU'].copy(); NB=13380
def cc(Q,n):
    """one Catmull-Clark step on quads (a repeated last index is a triangle): matrix, new quads, corner recipe"""
    nf=len(Q); tri=Q[:,2]==Q[:,3]; a=np.concatenate([Q[:,[k,(k+1)%4]] for k in range(4)]); fi=np.tile(np.arange(nf),4); ok=a[:,0]!=a[:,1]; E,inv=np.unique(np.sort(a[ok],1),axis=0,return_inverse=True); ne=len(E); eid=np.full(len(a),-1); eid[ok]=inv.ravel(); eid=eid.reshape(4,nf).T; ef=fi[ok]; cnt=np.bincount(inv.ravel(),minlength=ne)
    fw=sp.csr_matrix((np.where(tri,1/3,1/4).repeat(4)*np.where(np.tile([0,0,0,1],nf)&tri.repeat(4),0,1),(np.arange(nf).repeat(4),Q.ravel())),(nf,n))
    ex=sp.csr_matrix((np.ones(2*ne),(np.arange(ne).repeat(2),E.ravel())),(ne,n)); inter=cnt==2; EF=sp.csr_matrix((np.ones(len(ef)),(inv.ravel(),ef)),(ne,nf))
    ep=sp.diags(np.where(inter,.25,.5))@ex+sp.diags(np.where(inter,.25,0))@(EF@fw)
    bd=np.zeros(n,bool); bd[E[~inter].ravel()]=True; VF=sp.csr_matrix((np.ones(nf*4)*np.where(np.tile([0,0,0,1],nf)&tri.repeat(4),0,1),(Q.ravel(),np.arange(nf).repeat(4))),(n,nf)); val=np.asarray(VF.sum(1)).ravel(); VE=ex.T.tocsr(); I=sp.eye(n).tocsr(); v1=np.maximum(val,1)
    vi=sp.diags(1/v1**2)@(VF@fw)+sp.diags(2/v1**2)@(VE@(ex*.5))+sp.diags((v1-3)/v1)@I; be=ex[~inter]; vb=I*.5+sp.diags(1/np.maximum(np.asarray(be.sum(0)).ravel(),1)*.5)@(be.T@(be*.5)); vp=sp.diags((~bd).astype(float))@vi+sp.diags(bd.astype(float))@vb
    S=sp.vstack([vp,ep,fw]).tocsr(); NQ,rec=[],[]
    for k in range(4):
        p=(k-1)%4; m=np.ones(nf,bool); e0=eid[:,k].copy(); e1=eid[:,p].copy(); km=np.full(nf,(k+1)%4); pm=np.full(nf,p)
        if k==2: km=np.where(tri,0,km); e0=np.where(tri,eid[:,3],e0)
        if k==3: m=~tri
        if k==0: pm=np.where(tri,2,pm); e1=np.where(tri,eid[:,3],e1)
        NQ.append(np.c_[Q[:,k],n+e0,n+ne+np.arange(nf),n+e1][m]); rec.append(np.c_[np.arange(nf),np.full(nf,k),km,pm,tri][m])
    return S,np.concatenate(NQ),np.concatenate(rec)
def ccuv(U,rec):
    f,k,a,b,t=rec.T; c=np.where(t[:,None]>0,U[f,:3].mean(1),U[f].mean(1)); return np.stack([U[f,k],(U[f,k]+U[f,a])/2,c,(U[f,k]+U[f,b])/2],1)
# UV islands: the head is the one that holds the nose tip
key=np.round(QU*1e5).astype(np.int64); kk=key[...,0]*10**6+key[...,1]; u,inv=np.unique(kk*20000+Q,return_inverse=True); inv=inv.reshape(-1,4)
from scipy.sparse.csgraph import connected_components
e=np.concatenate([inv[:,[0,1]],inv[:,[1,2]],inv[:,[2,3]]]); _,lab=connected_components(sp.coo_matrix((np.ones(len(e)),(e[:,0],e[:,1])),(len(u),len(u))),False); fl=lab[inv[:,0]]
V0=d['V'][:NB]; hv=V0[:,1]>1.45; nose=np.where(hv)[0][np.argmax(V0[hv,2])]; HEAD=fl==fl[np.where((Q==nose).any(1))[0][0]]
hu=QU[HEAD].reshape(-1,2); LO,HI=hu.min(0)-.003,hu.max(0)+.003
S1,Q1,R1=cc(Q,NB); QU1=ccuv(QU,R1); HEAD1=HEAD[R1[:,0]]
HUV=(QU1-LO)/(HI-LO)
if __name__=='__main__': print('head faces',HEAD.sum(),'box',LO,HI,'subd',S1.shape,len(Q1),'row sums',abs(np.asarray(S1.sum(1)).ravel()-1).max()); print('islands',np.bincount(fl)[np.argsort(-np.bincount(fl))][:14])
