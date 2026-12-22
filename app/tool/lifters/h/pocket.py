"""The scan's mouth pocket is so deep that its lower end comes out through the throat. Shorten it, the same way in the rest shape and in every frame."""
import numpy as np, scipy.sparse as sp
def outside(V,T,bag):
    """pocket points that are outside the body: winding number against the skin without the pocket"""
    m=np.zeros(len(V),bool); m[bag]=1; F=V[T[~m[T].any(1)]]; c=V[bag].mean(0); F=F[np.linalg.norm(F.mean(1)-c,axis=1)<.6]; o=np.zeros(len(bag))
    for k in range(0,len(bag),32):
        A=F[None]-V[bag[k:k+32]][:,None,None]; a,b,c_=A[:,:,0],A[:,:,1],A[:,:,2]; la,lb,lc=[np.linalg.norm(x,axis=-1) for x in(a,b,c_)]; o[k:k+32]=(2*np.arctan2((a*np.cross(b,c_)).sum(-1),la*lb*lc+(a*b).sum(-1)*lc+(b*c_).sum(-1)*la+(c_*a).sum(-1)*lb)).sum(1)/(4*np.pi)
    return o<.5
def pocket(X,T,bag,lip):
    """matrix that pulls deep pocket points towards the pocket's middle; lip points stay"""
    n=len(X); mid=X[bag].mean(0); top=X[bag][:,1].max(); low=lip[1]-X[bag][:,1]; a=np.where(low>.009,np.clip(1-(.009+.05*(low-.009))/np.maximum(low,1e-6),0,1),0); near=np.argsort(np.linalg.norm(X[bag]-[0,lip[1]-.004,mid[2]],axis=1))[:24]
    k=len(bag); R=np.r_[np.arange(n),np.repeat(bag,24)]; C=np.r_[np.arange(n),np.tile(bag[near],k)]; w=np.ones(n); w[bag]=1-a; return sp.csr_matrix((np.r_[w,np.repeat(a/24,24)],(R,C)),(n,n)),a
