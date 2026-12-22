"""Everything into one standard .glb per person: skin, face, eyes, teeth, hair, clothes, shoes, 60-odd bones, motion morphs, five lifts."""
import sys,json,struct,pickle,os; sys.path.insert(0,'h'); from wear import *; from groom import ribbon; from PIL import Image
who=sys.argv[1]; man=who=='man'; LIFTS=['squat','deadlift','curl','press','lunge']; FPS=30; SITE=sys.argv[2] if len(sys.argv)>2 else 'viewer'
R0=np.load(f'cache/{who}_rest.npz'); G0=np.load(f'cache/{who}_rigw.npz'); W=G0['W'].astype(float); BN=[str(b) for b in G0['bones']]; bi={n:i for i,n in enumerate(BN)}; X0=R0['X']; en=[str(n) for n in R0['names']]; EJ=dict(zip(en,R0['J'])); wear=pickle.load(open(f'cache/{who}_wear.pkl','rb')); gr=pickle.load(open(f'o2/{who}_groom.pkl','rb')); CL={l:dict(np.load(f'cache/{who}_{l}.npz')) for l in LIFTS}
if not man:
    from pocket import pocket; _b=np.asarray(G0['bag']); _b=np.where(_b)[0] if _b.dtype==bool else _b; _M=pocket(X0.astype(float),G0['T'],_b,np.load(f'o2/{who}_marks.npz')['lipc'])[0]; X0=_M@X0
    for l in LIFTS: _x=CL[l]['X']; CL[l]['X']=(_M@_x.transpose(1,0,2).reshape(len(X0),-1)).reshape(len(X0),-1,3).transpose(1,0,2).astype(np.float32)
E_={'hips':'root','spine_01':'spine05','spine_02':'spine04','spine_03':'spine02','chest':'spine01','neck':'neck03','head':'head','jaw':'head','eye_L':'eye.L','eye_R':'eye.R'}; PA={'hips':None,'spine_01':'hips','spine_02':'spine_01','spine_03':'spine_02','chest':'spine_03','neck':'chest','head':'neck','jaw':'head','eye_L':'head','eye_R':'head'}
for q in 'LR':
    e='.'+q; u='_'+q
    for a,b,p in(('clavicle','shoulder01','chest'),('upperarm_twist','upperarm01','clavicle'),('upperarm','upperarm02','clavicle'),('lowerarm','lowerarm01','upperarm'),('lowerarm_twist','lowerarm02','lowerarm'),('hand','wrist','lowerarm'),('thigh_twist','upperleg01','hips'),('thigh','upperleg02','hips'),('shin','lowerleg01','thigh'),('foot','foot','shin'),('toe','toe','foot')): E_[a+u]=b+e; PA[a+u]=p if p in('hips','chest') else p+u
    for k,f in enumerate(('thumb','index','middle','ring','pinky')):
        for j in(1,2,3): E_[f'{f}_0{j}{u}']=f'finger{k+1}-{j}{e}'; PA[f'{f}_0{j}{u}']='hand'+u if j==1 else f'{f}_0{j-1}{u}'
JP={n:'upperarm01'+E_[n][-2:] if n.startswith('upperarm') else 'lowerarm01'+E_[n][-2:] if n.startswith('lowerarm') else 'upperleg01'+E_[n][-2:] if n.startswith('thigh') else 'jaw' if n=='jaw' else E_[n] for n in BN}; J=np.array([EJ[JP[n]] for n in BN])
def rlog(R): c=np.clip((np.trace(R,axis1=-2,axis2=-1)-1)/2,-1,1); a=np.arccos(c); v=np.stack([R[...,2,1]-R[...,1,2],R[...,0,2]-R[...,2,0],R[...,1,0]-R[...,0,1]],-1); return v*np.where(a<1e-6,.5,a/np.maximum(2*np.sin(a),1e-9))[...,None]
def rexp(v): a=np.linalg.norm(v,axis=-1)[...,None,None]; k=v/np.maximum(np.linalg.norm(v,axis=-1,keepdims=True),1e-12); K=np.zeros(v.shape[:-1]+(3,3)); K[...,0,1]=-k[...,2];K[...,0,2]=k[...,1];K[...,1,0]=k[...,2];K[...,1,2]=-k[...,0];K[...,2,0]=-k[...,1];K[...,2,1]=k[...,0]; return np.eye(3)+np.sin(a)*K+(1-np.cos(a))*K@K
chin=int(np.argmin(np.linalg.norm(X0-np.load(f'o2/{who}_marks.npz')['chin'],axis=1)))
def bones(l):
    d=CL[l]; ix={n:i for i,n in enumerate(en)}; D=d['D'].astype(float); P=d['P'].astype(float); o=np.zeros((len(D),len(BN),3,3)); T=np.zeros((len(D),len(BN),3)); al=lambda a,ta,b,tb,t:rexp(rlog(D[:,ix[b]]@D[:,ix[a]].swapaxes(1,2))*(t-ta)/(tb-ta))@D[:,ix[a]]
    for k,n in enumerate(BN):
        e=E_[n][-2:]; T[:,k]=P[:,ix[JP[n]]]
        if n.startswith('upperarm_twist'): o[:,k]=al('upperarm01'+e,.45,'upperarm02'+e,1.,0)
        elif n.startswith('lowerarm_twist'): o[:,k]=al('lowerarm01'+e,.22,'lowerarm02'+e,.68,1)
        elif n.startswith('lowerarm'): o[:,k]=al('lowerarm01'+e,.22,'lowerarm02'+e,.68,0)
        elif n.startswith('thigh_twist'): o[:,k]=al('upperleg01'+e,.5,'upperleg02'+e,1.,0)
        elif n=='jaw':
            H=D[:,ix['head']]; c=np.einsum('nji,nj->ni',H,d['X'][:,chin]-P[:,ix['head']])+EJ['head']; r0=X0[chin]-EJ['jaw']; r=c-EJ['jaw']; a=np.arctan2(r[:,2],r[:,1])-np.arctan2(r0[2],r0[1]); a=(a+np.pi)%(2*np.pi)-np.pi; o[:,k]=H@rexp(np.c_[a,0*a,0*a])
        else: o[:,k]=D[:,ix[E_[n]]]
    return o,T
BD={l:bones(l) for l in LIFTS}
def top4(w): c=-np.partition(-w,4,1)[:,4:5]; w=np.where(w>c,w,0); return w/w.sum(1,keepdims=True)
def unpose(X,w,R,T):
    """posed points back to rest through their blended bones"""
    A=np.einsum('vb,bij->vij',w,R); t=w@(T-np.einsum('bij,bj->bi',R,J)); return np.linalg.solve(A,(X-t)[...,None])[...,0]
def morphs(name,fr,w,rest,k,wt=None):
    """fr: function(lift, frame)->posed points. Fits k shared shapes to what the bones cannot do"""
    idx=[(l,f) for l in LIFTS for f in range(0,len(BD[l][0]),4)]; Y=np.array([(unpose(fr(l,f),w,BD[l][0][f],BD[l][1][f])-rest).astype(np.float32) for l,f in idx]); s=np.ones(len(rest)) if wt is None else wt; A=(Y*s[None,:,None]).reshape(len(Y),-1); C=A@A.T; e,U=np.linalg.eigh(C); U=U[:,::-1][:,:k]; Bz=U.T@Y.reshape(len(Y),-1); Bs=U.T@A; n2=(Bs**2).sum(1); w_=A@Bs.T/n2; err=np.linalg.norm(Y-(w_@Bz).reshape(Y.shape),axis=2)*1e3; m=np.abs(Bz).max(1)/.95; print(f'  {name}: residual {np.linalg.norm(Y,axis=2).max()*1e3:.0f} mm -> after {k} shapes mean {err.mean():.2f} p99 {np.percentile(err,99):.2f} max {err.max():.1f} mm',flush=True)
    # weights for every frame, solved on the kept frames and interpolated between them
    tr={}; q=0
    for l in LIFTS: n=len(BD[l][0]); fs=[f for a,f in idx if a==l]; v=w_[q:q+len(fs)]*m; q+=len(fs); fs2=np.r_[fs,n]; v=np.r_[v,v[:1]]; from scipy.interpolate import CubicSpline as CS; tr[l]=CS(fs2,v,bc_type='periodic')(np.arange(n+1)).astype(np.float32)
    return (Bz/m[:,None]).reshape(k,-1,3),tr
w4=top4(W); SUB=S1; wS=top4(np.asarray(SUB@W)); XS=SUB@X0; TS=tri(Q1); NS=vn(XS,TS)
# --------------------------------------------- skin: one set of shapes for head and body, so the neck never opens
hv=np.zeros(NB,bool); hv[np.unique(Q[HEAD])]=True; vis=G0['vis']; wt=np.where(hv&(vis>.1),2.4,1.)*np.where(vis<.03,.2,1.); KS=22; Mc,TRs=morphs('skin',lambda l,f:CL[l]['X'][f].astype(float),W,X0,KS,wt); MS=np.array([SUB@m for m in Mc])
def mnorm(rest,T,M,w): n0=vn(rest,T); e=np.array([.02/max(1e-9,np.abs(m).max()) for m in M])*.5; return np.array([(vn(rest+m*q,T)-n0)/q for m,q in zip(M,e)])
MN=mnorm(XS,TS,MS,None)
c=cuts(who,XS,EJ); cov=np.maximum.reduce([np.where(np.abs(XS[:,0])<9,c['top'],-1),c['bottom'],np.where(XS[:,1]<EJ['foot.L'][1]+.3,c['sock'],-1)]); arm=(np.abs(XS[:,0])>.24)&(XS[:,1]>.8)
hid=((cov>.010)&~arm)|(XS[:,1]<EJ['foot.L'][1]+.02); hid[XS[:,1]>EJ['neck01'][1]+.06]=False
# the garment only hides what it truly covers
for g in(wear['G']['top'],): d_,_=cKDTree(g.C@XS).query(XS); hid&=~((c['top']>.010)&(c['bottom']<=.010)&(c['sock']<=.010)&(d_>.012)&(c['top']<=.020))
def reduce(p,k,boost=None):
    """the same motion in fewer shapes, refitted to just these points"""
    A=np.concatenate([p['tr'][l] for l in LIFTS]); M=p['M'].reshape(len(p['M']),-1); s=np.ones(M.shape[1]) if boost is None else np.repeat(boost,3); C=(M*s*s)@M.T; L_=np.linalg.cholesky(C+1e-12*np.trace(C)*np.eye(len(C))); U,S_,_=np.linalg.svd(A@L_,full_matrices=False); B=(U[:,:k].T@A); m=np.abs(B@M).max(1)/.95; R=(A@M*1e3).reshape(len(A),-1,3)[::9]-((U[:,:k]@B@M)*1e3).reshape(len(A),-1,3)[::9]; print('     ',p['name'],k,'shapes, extra error p99',round(float(np.percentile(np.linalg.norm(R,axis=2),99)),2),'mm'); p['M']=(B@M/m[:,None]).reshape(k,-1,3)
    if p.get('MN') is not None: p['MN']=(B@p['MN'].reshape(len(M),-1)/m[:,None]).reshape(k,-1,3)
    t=U[:,:k]*m; q=0; tr={}
    for l in LIFTS: n=len(p['tr'][l]); tr[l]=t[q:q+n].astype(np.float32); q+=n
    p['tr']=tr
prims=[]   # dict(name,V,N,T,UV,w,M,MN,mat,tr)
def split(Q_,U_,keep):
    """points split where the texture is cut"""
    q=Q_[keep]; u=U_[keep]; key=np.c_[q.ravel(),np.round(u.reshape(-1,2)*65535)].astype(np.int64); uq,inv=np.unique(key,axis=0,return_inverse=True); I=inv.reshape(-1,4); src=uq[:,0]; uv=uq[:,1:]/65535; T=np.concatenate([I[:,[0,1,2]],I[:,[0,2,3]]]); return src,uv,T
def mode(uv,T): return np.stack([uv[...,0],1-uv[...,1]],-1)
fk=~hid[Q1].all(1); mouth=np.zeros(len(Q1),bool)
for nm,sel,UV_ in(('head',HEAD1&fk,HUV),('body',~HEAD1&fk,QU1)):
    s_,uv,T=split(Q1,UV_,sel); prims.append(dict(name=nm,V=XS[s_],N=NS[s_],T=T,UV=mode(uv,T),w=wS[s_],M=MS[:,s_],MN=MN[:,s_],mat='skin_'+nm,tr=TRs)); print('  ',nm,len(s_),'points'); seam=np.isin(s_,np.intersect1d(np.unique(Q1[HEAD1]),np.unique(Q1[~HEAD1]))); reduce(prims[-1],13 if nm=='head' else 15,1+5.*seam)
# --------------------------------------------- strands take the motion of the skin point they grow from
kt=cKDTree(XS); 
def strands(nm,sets,mat,k=0,thin=None):
    Vs=[];o=0;acc=dict(V=[],F=[],N=[],T=[],UV=[],C=[],R=[])
    for g in sets:
        if thin is not None: r=np.random.default_rng(0).random(len(g['P']))<thin; g={a:(b[r] if len(b)==len(r) else b) for a,b in g.items()}
        V,F_,N,Tt,uv,cv=ribbon(g); acc['V'].append(V); acc['F'].append(F_+o); acc['N'].append(N); acc['T'].append(Tt); acc['UV'].append(uv); acc['C'].append(cv); acc['R'].append(np.repeat(g['P'][:,0],2*g['P'].shape[1],0)); o+=len(V)
    a={k_:np.concatenate(v) for k_,v in acc.items()}; d_,i=kt.query(a['R'],k=3); q=1/(d_+1e-5); q/=q.sum(1,keepdims=True); p=dict(name=nm,V=a['V'],N=a['N'],T=a['F'],UV=a['UV'],tan=a['T'],shade=a['C'],mat=mat)
    if k: p['M']=np.einsum('vk,mvkc->mvc',q,MS[:,i]); p['MN']=None; p['w']=top4(np.einsum('vk,vkb->vb',q,wS[i])); p['tr']=TRs; p['name']=nm; reduce(p,6)
    else: p['w']=np.eye(len(BN))[np.full(len(a['V']),bi['head'])]
    prims.append(p); print('  ',nm,len(a['V']),'points'); return p
strands('brows',[gr['brow']],'hair_fine',1); strands('lashes',[gr['lash']],'lash',1)
if man: strands('hair',[gr['hair']],'hair'); strands('fade',[gr['fade'],gr['fuzz']],'hair_fine'); strands('beard',[gr['beard']],'hair_fine',1)
else: strands('hair',[gr['hair']],'hair'); strands('hair_fine',[gr['fuzz']],'hair_fine'); tl=strands('ponytail',[gr['tail']],'hair')
# ponytail bones along its centre line
if not man:
    ctr=gr['tail_ctr']; NT=6; js=np.linspace(0,len(ctr)-1,NT+1); TJ=np.array([[np.interp(s_,range(len(ctr)),ctr[:,k]) for k in range(3)] for s_ in js]); d_,i=cKDTree(ctr).query(tl['V']); u=np.clip(i/(len(ctr)-1)*NT-.5,0,NT-1-1e-6); a=u.astype(int); f=u-a; w=np.zeros((len(tl['V']),len(BN)+NT)); w[np.arange(len(w)),len(BN)+a]=1-f; w[np.arange(len(w)),len(BN)+np.minimum(a+1,NT-1)]+=f; tl['w']=w
    # hair tie: a small wrapped band
    t,n_=gr['tie']; e1=nr(np.cross(n_,[0,1,0])); e2=np.cross(n_,e1); th=np.linspace(0,2*np.pi,33)[:-1]; ph=np.linspace(0,2*np.pi,11)[:-1]; V=np.array([t+n_*(-.002+.0062*np.sin(p_))+(e1*np.cos(a_)+e2*np.sin(a_))*(.0088+.0042*np.cos(p_)) for a_ in th for p_ in ph]); F_=np.array([(i*10+j,((i+1)%32)*10+j,((i+1)%32)*10+(j+1)%10) for i in range(32) for j in range(10)]+[(i*10+j,((i+1)%32)*10+(j+1)%10,i*10+(j+1)%10) for i in range(32) for j in range(10)]); prims.append(dict(name='hair_tie',V=V,N=vn(V,F_),T=F_,w=np.eye(len(BN))[np.full(len(V),bi['head'])],mat='tie'))
# --------------------------------------------- eyes
er=float(R0['er'])
def ball(c,rs,cap=None,n=40,m=48,z0=-1.):
    th=np.linspace(0,np.pi*.62,n); ph=np.linspace(0,2*np.pi,m+1); P=np.array([[np.sin(a)*np.cos(b),np.sin(a)*np.sin(b),np.cos(a)] for a in th for b in ph]); r=np.full(len(P),rs); an=np.repeat(th,m+1); lim=.49; bul=np.clip((lim-an)/lim,0,1); 
    r=r*(1+(cap or 0)*np.sin(bul*np.pi/2)**1.5); V=c+P*r[:,None]; i=np.arange(n-1)[:,None]*(m+1)+np.arange(m); i=i.ravel(); T=np.concatenate([np.c_[i,i+m+1,i+m+2],np.c_[i,i+m+2,i+1]]); T=T[np.linalg.norm(np.cross(V[T[:,1]]-V[T[:,0]],V[T[:,2]]-V[T[:,0]]),axis=1)>1e-13]; rr=an/(np.pi*.62)*.5; return V,vn(V,T),T,np.c_[.5+rr*P[:,0]/np.maximum(np.hypot(P[:,0],P[:,1]),1e-9),.5-rr*P[:,1]/np.maximum(np.hypot(P[:,0],P[:,1]),1e-9)]
def eyetex(f,iris,n=1024):
    y,x=np.mgrid[0:n,0:n]; x=(x+.5)/n-.5; y=(y+.5)/n-.5; r=np.hypot(x,y)*2*np.pi*.62; a=np.arctan2(y,x); rng=np.random.default_rng(5); fib=np.zeros(n*8)
    for k in range(1,220): fib+=rng.normal()*np.cos(k*np.linspace(0,2*np.pi,n*8)+rng.uniform(0,6.28))/k**.35
    fib/=np.abs(fib).max(); F1=np.interp((a+np.pi)/(2*np.pi)*(n*8),np.arange(n*8),fib); F2=np.interp(((a*1.0+.35*np.sin(r*22)+np.pi)/(2*np.pi)%1)*(n*8),np.arange(n*8),np.roll(fib,777)); ri=.455; rp=.165; t=np.clip((r-rp)/(ri-rp),0,1); I=np.array(iris)[None,None]*(1.0+.75*F1+.35*F2)[...,None]*(.75+.75*np.exp(-((t-.32)/.25)**2))[...,None]; I=I*(1-.55*ss((t-.72)/.28))[...,None]+np.array([.10,.045,.012])*(np.exp(-((t-.10)/.14)**2)*.8)[...,None]; pu=ss((r-rp+.012)/.024+.0)[...,None]; I=I*pu+.004*(1-pu)
    sc=np.array([.60,.535,.49])[None,None]*np.ones((n,n,1)); v=np.zeros((n,n)); 
    for k in range(46):
        a0=rng.uniform(-np.pi,np.pi); hor=np.abs(np.cos(a0))**1.5; rr=np.linspace(rng.uniform(.75,1.15),1.95,140); aa=a0+np.cumsum(rng.normal(size=140))*.010; ix=((.5+rr/(2*np.pi*.62)*np.cos(aa))*n).astype(int); iy=((.5+rr/(2*np.pi*.62)*np.sin(aa))*n).astype(int); ok=(ix>1)&(ix<n-2)&(iy>1)&(iy<n-2); np.maximum.at(v,(iy[ok],ix[ok]),np.linspace(.1,.9,140)[ok]*(.25+.75*hor))
    from scipy.ndimage import gaussian_filter as gf; v=np.clip(gf(v,1.0)*2.4+gf(v,3)*1.5,0,1); sc=sc*(1-v[...,None]*np.array([.12,.62,.62])*.6)*(1-.28*ss((r-.9)/.9))[...,None]*np.array([1,.97,.95]); m=ss((r-ri+.035)/.07)[...,None]; C=I*(1-m)+sc*m; C=np.clip(C,0,1); C=np.where(C<.0031308,C*12.92,1.055*C**(1/2.4)-.055); Image.fromarray((C*255).astype(np.uint8)).save(f,quality=92)
os.makedirs(SITE,exist_ok=True); eyetex(f'o2/{who}_eye.webp',(.050,.075,.078) if man else (.050,.022,.009))
Ve=[ball(R0['e'+q],er*.985) for q in 'LR']; Vc=[ball(R0['e'+q],er,.055) for q in 'LR']
for nm,B_,mt in(('eyes',Ve,'eye'),('cornea',Vc,'cornea')): n=len(B_[0][0]); prims.append(dict(name=nm,V=np.r_[B_[0][0],B_[1][0]],N=np.r_[B_[0][1],B_[1][1]],T=np.r_[B_[0][2],B_[1][2]+n],UV=np.r_[B_[0][3],B_[1][3]],w=np.eye(len(BN))[np.r_[np.full(n,bi['eye_L']),np.full(n,bi['eye_R'])]],mat=mt))
# --------------------------------------------- teeth and tongue
def obj(f):
    V,U,F,FU=[],[],[],[]
    for l in open(f):
        a=l.split()
        if not a: continue
        if a[0]=='v': V.append([float(x)*.1 for x in a[1:4]])
        elif a[0]=='vt': U.append([float(x) for x in a[1:3]])
        elif a[0]=='f': q=[x.split('/') for x in a[1:]]; [(F.append([int(q[0][0])-1,int(q[k][0])-1,int(q[k+1][0])-1]),FU.append([int(q[0][1])-1,int(q[k][1])-1,int(q[k+1][1])-1])) for k in range(1,len(q)-1)]
    V,U,F,FU=np.array(V),np.array(U),np.array(F),np.array(FU); key=np.c_[F.ravel(),FU.ravel()]; u,inv=np.unique(key,axis=0,return_inverse=True); return V[u[:,0]],U[u[:,1]],inv.reshape(-1,3),u[:,0]
mk=np.load(f'o2/{who}_marks.npz'); lipc=mk['lipc']; TV,TU,TF,ts=obj('dl/sys/teeth/teeth_base/teeth_base.obj'); GV,GU,GF,_=obj('dl/sys/tongue/tongue01/tongue01.obj'); n_=int(ts.max())+1; lab=connected_components(coo_matrix((np.ones(2*len(TF)),(np.r_[ts[TF[:,0]],ts[TF[:,1]]],np.r_[ts[TF[:,1]],ts[TF[:,2]]])),(n_,n_)),False)[1][ts]; my=TV[:,1].mean(); up=np.array([TV[lab==lab[i],1].mean()>my for i in range(len(TV))]); fr=TV[:,2]>TV[:,2].max()-.012; edge=TV[up&fr][:,1].min(); ctr=np.array([0,edge,TV[:,2].max()]); sc=.98 if man else .93; put=lambda V:(V-ctr)*sc+[0,lipc[1]+.0012,lipc[2]-.0115]
print('   teeth parts',len(np.unique(lab)),'upper share',round(up.mean(),2),'width mm',round(np.ptp(TV[:,0])*sc*1e3)); V=put(TV); wj=np.eye(len(BN))[np.where(up,bi['head'],bi['jaw'])]; prims.append(dict(name='teeth',V=V,N=vn(V,TF),T=TF,UV=np.c_[TU[:,0],1-TU[:,1]],w=wj,mat='teeth')); V=(put(GV)-put(GV).mean(0))*[.85,.6,.8]+put(GV).mean(0)+[0,.002,-.006]; prims.append(dict(name='tongue',V=V,N=vn(V,GF),T=GF,UV=np.c_[GU[:,0],1-GU[:,1]],w=np.eye(len(BN))[np.full(len(V),bi['jaw'])],mat='tongue'))
# --------------------------------------------- clothes
SIM={}
if man:
    for l in LIFTS:
        z=np.load(f'cache/man_cloth_{l}.npz'); [SIM.setdefault(k,{}).__setitem__(l,z[k]) for k in z]
def drape(g,Y):
    """firm sports fabric: spans dips and ridges under about 3 cm instead of printing them (smoothed by distance, not by mesh density)"""
    if not hasattr(g,'K'):
        r=Y; n=vn(r,g.T); a=np.zeros(len(r)); ar=np.linalg.norm(np.cross(r[g.T[:,1]]-r[g.T[:,0]],r[g.T[:,2]]-r[g.T[:,0]]),axis=1); np.add.at(a,g.T.ravel(),np.repeat(ar,3)); D=cKDTree(r).sparse_distance_matrix(cKDTree(r),.040,output_type='coo_matrix'); w_=np.exp(-(D.data/.016)**2)*a[D.col]*np.clip((n[D.row]*n[D.col]).sum(1),0,1); import scipy.sparse as sp_; K_=sp_.csr_matrix((w_,(D.row,D.col)),(len(r),)*2); K_=K_+sp_.diags(a+1e-12); g.K=sp_.diags(1/np.asarray(K_.sum(1)).ravel())@K_; g.e=ss((g.f-.004)/.022)[:,None]
    n=nr(g.K@(g.K@vn(Y,g.T))); Z=g.K@(g.K@Y); lost=((Y-Z)*n).sum(1); lost=g.K@(g.K@(g.K@np.maximum(lost,-.001))); Z=Z+n*(lost+.0015)[:,None]; return Y+g.e*(Z-Y)
def nfit(rest,T,M,tr,N,w,fr):
    """surface directions of the shapes: chosen so that, once the bones have turned them, they match the real cloth"""
    A,Y,C=[],[],[]
    for l in LIFTS:
        for f in range(0,len(BD[l][0]),6): B=np.einsum('vb,bij->vij',w,BD[l][0][f][:len(BN)]); n=np.linalg.solve(B+1e-4*np.eye(3),vn(fr(l,f),T)[...,None])[...,0]; A.append(tr[l][f]); Y.append(nr(n)-N); C.append(B)
    A=np.array(A,float); Y=np.stack(Y); D=np.linalg.solve(A.T@A+1e-6*np.trace(A.T@A)/len(M)*np.eye(len(M)),A.T@Y.reshape(len(A),-1)).reshape(M.shape); d=(nr(N+np.einsum('fm,mvc->fvc',A,D))*nr(Y+N)).sum(-1); print('      cloth directions: off by more than 30 degrees',f'{(d<.866).mean()*100:.2f}% of points'); return D
def garment(nm,g,k,mat,hw,hh):
    if nm=='top' and not man: g0=g; g=type('D',(),dict(T=g0.T,C=g0.C,L=g0.L,f=g0.f,bd=g0.bd,__call__=lambda s,X:drape(g0,g0(X))))()
    rest=g(XS); w=np.asarray(g.C@wS)
    if nm=='top':   # a shirt hangs from the trunk, not from the arms
        ar=[i for i,b in enumerate(BN) if b.startswith(('upperarm','lowerarm'))]; ca=w[:,ar].sum(1); w[:,ar]=0; w[:,bi['chest']]+=ca
    for _ in range(14 if not man else 40): w=.5*w+.5*(g.L@w)
    w=top4(w); fr=(lambda l,f:SIM[nm][l][f].astype(float)) if nm in SIM else (lambda l,f:g(SUB@CL[l]['X'][f].astype(float))); M,tr=morphs(nm,fr,w,rest,k); N=vn(rest,g.T); MN=nfit(rest,g.T,M,tr,N,w,fr); edge=np.clip(g.f,0,.2); prims.append(dict(name=nm,V=rest,N=N,T=g.T,w=w,M=M,MN=MN,mat=mat,tr=tr,edge=edge)); HV,HT,HS,o=[],[],[],0
    for lp in loops(g.T):
        if man and nm=='bottom' and rest[lp][:,1].mean()>EJ['upperleg01.L'][1]: continue
        if nm.startswith('sock') and rest[lp][:,1].mean()<EJ['foot.L'][1]+.01: continue
        inn=rest[lp].mean(0)*0+(np.array([0,EJ['spine03'][1],0]) if nm=='top' else rest.mean(0)); v,t,s_=hem(rest,N,lp,hw,hh,inn); HV.append(v); HT.append(t+o); HS.append(s_); o+=len(v)
    v,t,s_=np.concatenate(HV),np.concatenate(HT),np.concatenate(HS); ks=cKDTree(rest); d_,i=ks.query(v,k=4); q=1/(d_+.002); q/=q.sum(1,keepdims=True); prims.append(dict(name=nm+'_hem',V=v,N=vn(v,t),T=t,w=top4(np.einsum('vk,vkb->vb',q,w[i])),M=np.einsum('vk,mvkc->mvc',q,M[:,i]),MN=None,mat=mat+'_hem',tr=tr))
garment('top',wear['G']['top'],18 if man else 12,'top',.0065,.0016); garment('bottom',wear['G']['bottom'],18 if man else 14,'bottom',.0050,.0014)
for q in 'LR': garment('sock'+q,wear['G']['sock'+q],4,'sock',.0045,.0014)
L,Wd,y0,fz,fx,ax,lat=wear['foot']; LP,_=lap(wear['shoe']['upper'][1],len(wear['shoe']['upper'][0]))
for nm,(V,T) in wear['shoe'].items():
    if nm in('upper','sole','lace') and (np.cross(V[T[:,0]],V[T[:,1]])*V[T[:,2]]).sum()<0: T=T[:,::-1]
    if nm=='tongue' and vn(V,T)[:,1].mean()<0: T=T[:,::-1]
    A=[]
    for q,sg in(('L',1),('R',-1)): r=(V[:,2:3]+fz)*ax+(V[:,0:1]+fx)*lat+np.c_[0*V[:,0],V[:,1]+y0,0*V[:,0]]; r=r*[sg,1,1]; ws=ss((V[:,2]/L-.60)/.17); w=np.zeros((len(V),len(BN))); w[:,bi['foot_'+q]]=1-ws; w[:,bi['toe_'+q]]=ws; t=T if sg>0 else T[:,::-1]; A.append((r,t,w))
    n=len(V); v=np.r_[A[0][0],A[1][0]]; t=np.r_[A[0][1],A[1][1]+n]; prims.append(dict(name='shoe_'+nm,V=v,N=vn(v,t),T=t,w=np.r_[A[0][2],A[1][2]],UV=np.tile(V[:,[2,1]]*4,(2,1)),mat='shoe_'+nm))
for p in prims:   # everything faces outward?
    a,b,c_=[p['V'][p['T'][:,k]] for k in range(3)]
pickle.dump(dict(prims=prims,J=J,BN=BN,PA=PA,BD=BD,TJ=None if man else TJ,CL={l:dict(bar=CL[l]['bar'],effort=CL[l]['effort'],out=CL[l]['out'],breath=CL[l]['breath']) for l in LIFTS}),open(f'cache/{who}_pack.pkl','wb')); print(who,'points',sum(len(p['V']) for p in prims),'triangles',sum(len(p['T']) for p in prims))
