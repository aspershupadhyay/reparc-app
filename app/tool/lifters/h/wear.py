"""Clothes cut from the rest skin (y up, metres), hems with real binding, and an own-design training shoe."""
import sys; sys.path.insert(0,'h'); from topo import *; from scipy.sparse import coo_matrix,diags; from scipy.sparse.csgraph import connected_components; from scipy.spatial import cKDTree; from scipy.interpolate import PchipInterpolator as PI
nr=lambda v:v/np.maximum(np.linalg.norm(v,axis=-1,keepdims=True),1e-12); ss=lambda x:np.clip(x,0,1)**2*(3-2*np.clip(x,0,1))
def vn(V,T):
    a,b,c=V[T[:,0]],V[T[:,1]],V[T[:,2]]; f=np.cross(b-a,c-a); t=T.ravel(); return nr(np.stack([np.bincount(t,np.repeat(f[:,k],3),len(V)) for k in range(3)],1))
def tri(Q): T=np.concatenate([Q[:,[0,1,2]],Q[:,[0,2,3]]]); return T[(T[:,0]!=T[:,1])&(T[:,1]!=T[:,2])&(T[:,0]!=T[:,2])]
def clip(f,T):
    """keep f>0. returns a sparse map from old points to new ones, and triangles"""
    f=np.where(np.abs(f)<1e-7,1e-7,f); n=len(f); s=f>0; k=s[T].sum(1); O=[T[k==3]]; edge={}; r=[]
    def cut(i,j):
        a,b=min(i,j),max(i,j)
        if (a,b) not in edge: edge[a,b]=n+len(edge); t=f[a]/(f[a]-f[b]); r.append((a,b,t))
        return edge[a,b]
    out=[]
    for t in T[(k>0)&(k<3)]:
        p=[]
        for a in range(3):
            i,j=t[a],t[(a+1)%3]
            if s[i]: p.append(i)
            if s[i]!=s[j]: p.append(cut(i,j))
        out+=[(p[0],p[a],p[a+1]) for a in range(1,len(p)-1)]
    O=np.concatenate([O[0],np.array(out,int).reshape(-1,3)]); r=np.array(r).reshape(-1,3); m=len(r); C=sp.vstack([sp.eye(n),coo_matrix((np.r_[1-r[:,2],r[:,2]],(np.r_[:m,:m],np.r_[r[:,0],r[:,1]].astype(int))),(m,n))]).tocsr(); return C,O,n
def comp(X,T,seed):
    e=np.concatenate([T[:,[0,1]],T[:,[1,2]]]); _,l=connected_components(coo_matrix((np.ones(len(e)),(e[:,0],e[:,1])),(len(X),)*2),False); u=np.unique(T); return T[l[T[:,0]]==l[u[((X[u]-seed)**2).sum(1).argmin()]]]
def tidy(P,T,n0):
    m=np.arange(len(P)); e=np.unique(np.sort(np.concatenate([T[:,[0,1]],T[:,[1,2]],T[:,[2,0]]]),1),axis=0); d=np.linalg.norm(P[e[:,0]]-P[e[:,1]],axis=1); lim=.45*np.median(d); cut=np.arange(len(P))>=n0; o=np.argsort(d); used=np.zeros(len(P),bool)
    for i,j,l in zip(e[o,0],e[o,1],d[o]):
        if l>lim: break
        if used[i] or used[j]: continue
        if cut[i]!=cut[j]: a,b=(i,j) if cut[j] else (j,i)
        elif cut[i]: a,b=i,j
        else: continue
        m[a]=b; used[a]=used[b]=True
    T=m[T]; T=T[(T[:,0]!=T[:,1])&(T[:,1]!=T[:,2])&(T[:,2]!=T[:,0])]; _,k=np.unique(np.sort(T,1),axis=0,return_index=True); return T[np.sort(k)]
def edges(T):
    e=np.concatenate([T[:,[0,1]],T[:,[1,2]],T[:,[2,0]]]); u,c=np.unique(np.sort(e,1),axis=0,return_counts=True); return u,u[c==1]
def lap(T,n):
    u,bd=edges(T); on=np.zeros(n,bool); on[bd.ravel()]=True; i=np.r_[u[:,0],u[:,1]]; j=np.r_[u[:,1],u[:,0]]; ok=~on[i]; i,j=np.r_[i[ok],bd[:,0],bd[:,1]],np.r_[j[ok],bd[:,1],bd[:,0]]; L=coo_matrix((np.ones(len(i)),(i,j)),(n,n)).tocsr(); d=np.asarray(L.sum(1)).ravel(); d[d==0]=1; return diags(1/d)@L,on
def loops(T):
    _,bd=edges(T); nb={}; [(nb.setdefault(a,[]).append(b),nb.setdefault(b,[]).append(a)) for a,b in bd]; seen=set(); O=[]
    for s in nb:
        if s in seen: continue
        L=[s]; seen.add(s); c=s
        while True:
            q=[x for x in nb[c] if x not in seen]
            if not q: break
            c=q[0]; seen.add(c); L.append(c)
        if len(L)>12: O.append(np.array(L))
    return O
class Garment:
    """a cut of the skin that follows it: any posed skin in, cloth out (spans hollows, never sinks in)"""
    def __init__(s,X,f,seed,off,relax,back=.6):
        T=tri(Q1); T=T[(f[T]>0).any(1)]; C,O,n0=clip(f,T); P=C@X; O=comp(P,O,seed); O=tidy(P,O,n0); u,O=np.unique(O,return_inverse=True); s.T=O.reshape(-1,3); s.C=C[u]; s.f=s.C@f; s.L,s.bd=lap(s.T,len(u)); s.relax=relax; s.back=back
        P=s.C@X; s.off=off(P,s.f); s.we=ss((s.f-.004)/.02)[:,None]
    def __call__(s,X,off=None):
        P=s.C@X; n=vn(P,s.T); y=P.copy()
        for _ in range(26): y[s.bd]=(.5*y+.5*(s.L@y))[s.bd]
        d=y-P; d-=n*(d*n).sum(1)[:,None]*(~s.bd[:,None]*0+.6); d[~s.bd]=0
        for _ in range(5): q=.5*d+.5*(s.L@d); d=np.where(s.bd[:,None],d,q)
        P=P+d; Y=P.copy()
        for _ in range(s.relax): Y=.5*Y+.5*(s.L@Y)
        m=n
        for _ in range(8): m=.5*m+.5*(s.L@m)
        m=nr(m); lost=((P-Y)*m).sum(1)
        for _ in range(20): lost=.5*lost+.5*(s.L@lost)
        Z=Y+m*np.maximum(lost,0)[:,None]*s.back; Z=P+m*((Z-P)*m).sum(1)[:,None]; Z=Z*s.we+P*(1-s.we); o=s.off if off is None else off
        h=((Z-P)*n).sum(1); e=1-ss((s.f-.012)/.03); return Z+m*(o+np.maximum(-h,0)*e)[:,None]   # the skin under the middle of the cloth is not drawn, so only the edges must stay outside it
def cuts(who,X,J):
    man=who=='man'; x,y,z=X.T; A=np.c_[np.abs(x),y,z]; sh,nk,hip,kn,an,wa=J['upperarm01.L'],J['neck01'],J['upperleg01.L'],J['lowerleg01.L'],J['foot.L'],J['spine04']; ell=lambda c,r:(np.sqrt((((A-np.array(c))/np.array(r))**2).sum(1))-1)*min(r)
    def neck(c,rx,rf,rb,tilt): t=np.radians(tilt); e=np.array([0,-np.sin(t),np.cos(t)]); v=X-np.array(c); q=v@e; r=np.where(q>0,rf,rb); return (np.sqrt((v[:,0]/rx)**2+(q/r)**2)-1)*rx
    leg=lambda d:np.where(np.abs(x)>.02,d,d); o={}
    if man:
        hem=hip[1]-.045; o['top']=np.minimum.reduce([y-hem,neck((0,nk[1]-.020,nk[2]-.030),.084,.125,.086,48),nk[1]+.050-y,ell((sh[0]+.035,sh[1]+.005,sh[2]),(.090,.128,9))]); axis=nr(kn-hip); t=((A-hip)@axis)/np.linalg.norm(kn-hip); o['bottom']=np.minimum(hip[1]+.085-y,(.66-t)*np.linalg.norm(kn-hip)); o['top']=np.minimum(o['top'],sh[0]+.022+(sh[1]-.10-y)*.35-A[:,0]); o['seedT']=np.array([0,J['spine03'][1],.15]); o['seedB']=np.array([.09,hip[1],.1]); o['sock']=np.minimum(an[1]+.115-y,y-(an[1]-.012))
    else:
        o['top']=np.minimum.reduce([y-(J['spine03'][1]-.012+.010*np.clip(z/.1,-1,1)),neck((0,nk[1]-.014,nk[2]-.026),.074,.125,.084,46),nk[1]+.045-y,ell((sh[0]+.045,sh[1]+.004,sh[2]-.004),(.088,.118,9))]); o['bottom']=np.minimum(wa[1]+.012+.010*np.clip(z/.1,-1,1)-y,y-(an[1]+.075)); o['top']=np.minimum(o['top'],sh[0]+.018+(sh[1]-.092-y)*.35-A[:,0]); o['seedT']=np.array([0,J['spine01'][1]-.05,.13]); o['seedB']=np.array([.09,hip[1],.1]); o['sock']=np.minimum(an[1]+.055-y,y-(an[1]-.012))
    o['sock']=np.where(np.abs(x)>.02,o['sock'],-1); return o
def hem(P,N,loop,w,h,inward,rings=None):
    """a rolled binding along a cloth edge: closed tube of flat section. returns points, triangles, source loop index"""
    p=P[loop]; n=N[loop]; k=len(loop); d=np.r_[0,np.cumsum(np.linalg.norm(np.roll(p,-1,0)-p,axis=1))]; m=max(40,int(d[-1]/.0055)); q=np.linspace(0,d[-1],m,endpoint=False); f=np.interp(q,d,np.arange(k+1)); i=f.astype(int)%k; j=(i+1)%k; t=(f-f.astype(int))[:,None]; c=p[i]*(1-t)+p[j]*t; nn=nr(n[i]*(1-t)+n[j]*t); sm=lambda a,r:sum(np.roll(a,s,0) for s in range(-r,r+1))/(2*r+1)
    c=sm(sm(c,2),2); nn=nr(sm(nn,4)); tg=nr(np.roll(c,-1,0)-np.roll(c,1,0)); b=nr(np.cross(tg,nn)); b*=np.sign((b*(inward-c)).sum(1).mean()) or 1; prof=np.array([(-.10,-.4),(-.16,.30),(-.02,.85),(.25,1.),(.75,.95),(.97,.55),(1.,-.1),(.6,-.5)]); R=[]; 
    for a,g in prof: R.append(c+b*(a*w)+nn*(g*h))
    V=np.stack(R,1).reshape(-1,3); K=len(prof); F_=[]
    for a in range(K-1): u=np.arange(m)*K+a; v=(np.arange(m)+1)%m*K+a; F_+=[np.c_[u,v,v+1],np.c_[u,v+1,u+1]]
    F_=np.concatenate(F_); 
    if (np.cross(V[F_[0,1]]-V[F_[0,0]],V[F_[0,2]]-V[F_[0,0]])@nn[0])*1<0 and False: F_=F_[:,::-1]
    g=np.cross(V[F_[:,1]]-V[F_[:,0]],V[F_[:,2]]-V[F_[:,0]]); cc=(V[F_].mean(1)-np.repeat(c,K,0)[F_[:,0]]-np.repeat(b,K,0)[F_[:,0]]*w*.4); 
    if (g*cc).sum(1).mean()<0: F_=F_[:,::-1]
    return V,F_,np.repeat(loop[np.where(t[:,0]<.5,i,j)],K)
# ------------------------------------------------------------------ shoe
def shoe(L,Wd,th):
    """L length, Wd width of the foot; origin at heel ground (y=0 is the foot's sole), +z to the toe, +x to the outside. th sole thickness"""
    s=[0,.03,.10,.28,.5,.68,.80,.90,.965,1]; k=Wd/.108; xo=PI(s,np.array([0,.020,.035,.038,.044,.0545,.052,.042,.024,0])*k); xi=PI(s,np.array([0,-.020,-.035,-.036,-.037,-.047,-.047,-.039,-.022,0])*k); Le=L+.026; z0=-.012; parts={}
    n=96; u=np.linspace(0,1,n//2+1); e=(1-np.cos(np.pi*u))/2; sc=np.r_[e,e[::-1][1:-1]]; side=np.r_[np.ones(len(e)),-np.ones(len(e)-2)]; ox=np.where(side>0,xo(sc),xi(sc)); oz=z0+sc*Le; m=len(sc)
    # collar loop: an oval round the ankle, matched by angle to the outline
    so=.045; s1=.425; tt=np.linspace(0,1,len(e)); cz=lambda q:z0+(so+(s1-so)*(1-np.cos(np.pi*q))/2)*Le; cw=PI([0,.12,.4,.75,1],np.array([0,.027,.0400,.031,0])*k); zz=np.r_[cz(tt),cz(tt)[::-1][1:-1]]; cx=np.r_[cw(tt),-cw(tt)[::-1][1:-1]]; q=np.r_[tt,tt[::-1][1:-1]]; ch=PI([0,.18,.5,.8,1],[.082,.069,.061,.074,.090])(q)*(L/.26)
    R=14; V=[]
    for r in range(R+1):
        v=r/R*np.pi/2; a=1-np.cos(v)**1.0; hgt=np.sin(v); front=ss((q-.6)/.4); a_=a; dome=hgt*(1-.30*front)+.30*front*a; bul=np.sin(2*v)*.0035*(1-front); X_=ox*(1-a_)+cx*a_; Z_=oz*(1-a_)+zz*a_; V.append(np.c_[X_+np.sign(ox)*bul*(np.abs(ox)>.01),ch*dome,Z_])
    V=np.array(V)
    for _ in range(14): U_=(np.roll(V,1,1)+np.roll(V,-1,1))/2; W_=(V[:-2]+V[2:])/2; V[1:-1]=.4*V[1:-1]+.3*U_[1:-1]+.3*W_
    Vr=V[-1].copy(); inn=Vr*[.86,1,1]+[0,-.010,0]; inn[:,2]=(Vr[:,2]-Vr[:,2].mean())*.93+Vr[:,2].mean(); lip=(Vr+inn)/2+[0,.0065,0]; V=np.concatenate([V,lip[None],inn[None],(inn+[0,-.03,0])[None]]); K=len(V); idx=lambda r:r*m+np.arange(m); T=[]
    for r in range(K-1): a,b=idx(r),idx(r+1); T+=[np.c_[a,np.roll(a,-1),np.roll(b,-1)],np.c_[a,np.roll(b,-1),b]]
    parts['upper']=[V.reshape(-1,3),np.concatenate(T)]
    # sole: foxing, midsole, outsole
    ce=np.array([0,0,z0+Le/2]); out=nr(np.c_[ox,0*ox,oz]-np.c_[0*ox,0*ox,z0+np.clip(oz-z0,.045,Le-.05)]); base=np.c_[ox,0*ox,oz]; pr=[(-.002,.010),(.0025,.0115),(.0045,.008),(.0052,.0),(.0050,-th*.55),(.0035,-th*.62),(.0040,-th*.70),(.0030,-th*.95),(-.001,-th),(-.018,-th)]; S=[base+out*a+[0,b,0] for a,b in pr]; toe=ss((sc-.80)/.2)*.006; S=[p+np.c_[0*toe,toe*(1 if i>=4 else .6),0*toe] for i,p in enumerate(S)]; S.append(np.tile(np.array([0,-th,z0+Le*.5]),(m,1))*[1,1,0]+np.c_[ox*.2,toe*0,z0+np.clip((oz-z0),.05,Le-.05)]); S=np.array(S); T=[]
    for r in range(len(S)-1): a,b=idx(r),idx(r+1); T+=[np.c_[a,b,np.roll(b,-1)],np.c_[a,np.roll(b,-1),np.roll(a,-1)]]
    parts['sole']=[S.reshape(-1,3),np.concatenate(T)]
    # height of the upper over the instep, for tongue, eyestay and laces
    tree=cKDTree(parts['upper'][0][:(R+1)*m][:,[0,2]]); up=parts['upper'][0][:(R+1)*m]
    def top(x,z): d,i=tree.query(np.c_[x,z],k=6); w=1/(d+1e-4)**2; return (up[i,1]*w).sum(1)/w.sum(1)
    def sheet(P): a,b=P.shape[:2]; i=np.arange(a-1)[:,None]*b+np.arange(b-1); i=i.ravel(); return [P.reshape(-1,3),np.concatenate([np.c_[i,i+b,i+b+1],np.c_[i,i+b+1,i+1]])]
    g=np.linspace(-1,1,13); r=np.linspace(0,1,16); zt=z0+Le*(.60-.24*r); w=(.013+.013*r)*k; P=np.array([[ (g_*w_,0,z_) for g_ in g] for z_,w_ in zip(zt,w)]); y_=np.array([top(np.zeros(1),np.array([min(max(z_,z0+Le*.43),9)]))[0] for z_ in zt]); lift=np.clip((r-.70)/.30,0,1); P[...,1]=(y_+.0045+lift**1.2*.034)[:,None]-.010*g**2*(1-.2*lift[:,None]); P[...,2]+=(-lift**1.5*.004)[:,None]; back=P.copy(); back[...,1]-=.004; a=sheet(P); parts['tongue']=a
    Vs,Ts,o=[],[],0
    def tube(C,rx,ry,upv=np.array([0,1.,0])):
        nonlocal o; C=np.array(C); t=nr(np.gradient(C,axis=0)); sd=nr(np.cross(t,upv)); u_=np.cross(sd,t); ph=np.linspace(0,2*np.pi,9)[:-1]; P=C[:,None]+sd[:,None]*(np.cos(ph)*rx)[None,:,None]+u_[:,None]*(np.sin(ph)*ry)[None,:,None]; k_=len(C); T=[]
        for r in range(k_-1): a=o+r*8+np.arange(8); b=o+(r+1)*8+np.arange(8); T+=[np.c_[a,b,np.roll(b,-1)],np.c_[a,np.roll(b,-1),np.roll(a,-1)]]
        Vs.append(P.reshape(-1,3)); Ts.append(np.concatenate(T)[:,::-1]); o+=k_*8
    for j in range(6):
        zc=z0+Le*(.605-.032*j); wx=(.0145+.0012*j)*k; g=np.linspace(-1,1,15)
        for sl in((1,-1) if j else (0,)): z_=zc+sl*g*Le*.014; tube(np.c_[g*wx,np.maximum(top(g*wx,z_)+.0015,np.interp(z_,zt[::-1],y_[::-1])+.0045-.010*(g*wx/((.013+.013*.4)*k))**2+.0014)+.0008*(1-g**2)+(.0012 if sl>0 else 0),z_],.0030,.0011)
    zc=z0+Le*.448; hh=float(np.interp(zc,zt[::-1],y_[::-1]))+.0065
    for sg in(1,-1): a=np.linspace(0,2*np.pi,26); tube(np.c_[sg*(.004+.020*np.sin(a/2)**1.0*np.abs(np.sin(a/2))),hh-.012*np.sin(a/2)**2+.002*np.sin(a),zc+.0075*np.sin(a)+.006*np.sin(a/2)],.0026,.0011); b=np.linspace(0,1,14); tube(np.c_[sg*(.003+.024*b),hh-.020*b**1.4,zc+.006+.022*b],.0026,.0011)
    tube(np.c_[np.linspace(-.006,.006,7),hh+.001+0*np.linspace(0,1,7),zc+0*np.linspace(0,1,7)],.0045,.0030)
    parts['lace']=[np.concatenate(Vs),np.concatenate(Ts)]; return parts
