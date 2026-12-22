"""Grooms: ribbons of a few hairs each, grown from the skin. Output per set: points, side vectors, widths, root binding, uv column."""
import sys; sys.path.insert(0,'h'); from topo import *; from person import *; from line import hairline as HL_, notear as NE_; from scipy.ndimage import gaussian_filter1d as g1
def groom(who,p):
    man=who=='man'; rng=np.random.default_rng(3); X=p.rest; T=p.T; mk=np.load(f'o2/{who}_marks.npz'); eL,eR,lipc,chin,nose_=[mk[k] for k in('eL','eR','lipc','chin','nose')]; N=vnorm(X,T); em=(eL+eR)/2
    fc=np.zeros(NB,bool); fc[np.unique(Q[HEAD])]=True; ht=np.where(fc[T].all(1)&(X[T][:,:,1].min(1)>chin[1]-.09)&(p.W.vis[T].min(1)>.12))[0]; S=Surf(X,T,np.isin(np.arange(len(T)),ht)); out={}
    A,B_,C=[X[T[ht][:,k]] for k in range(3)]; ar=np.linalg.norm(np.cross(B_-A,C-A),axis=1)
    def sample(n):
        f=rng.choice(len(ht),n,p=ar/ar.sum()); a,b=np.sqrt(rng.random(n)),rng.random(n); w=np.stack([1-a,a*(1-b),a*b],1); return (w[...,None]*np.stack([A[f],B_[f],C[f]],1)).sum(1),(w[...,None]*N[T[ht[f]]]).sum(1)
    def snap(P,h=0):  # onto the skin, at height h
        j,b,q,_=S.near(P,k=12); n=nr((b[...,None]*N[S.T[j]]).sum(1)); return q+n*np.reshape(h,(-1,1)),n
    ss=lambda a,b,x:np.clip((x-a)/(b-a),0,1)**2*(3-2*np.clip((x-a)/(b-a),0,1))
    def add(name,P,n,w,u=None,taper=True,shade=None):
        k=P.shape[1]; t=np.gradient(P,axis=1); t=nr(t); n=np.broadcast_to(n[:,None] if n.ndim==2 else n,P.shape); side=nr(np.cross(t,n)); prof=(1-np.linspace(0,1,k)**3*.75) if taper else np.ones(k); m=len(P)
        out[name]=dict(P=P,t=t,s=side,n=nr(np.cross(side,t)),w=np.reshape(w,(-1,1))*prof,u=rng.integers(0,8,m) if u is None else u,c=rng.normal(size=m) if shade is None else shade)
    # hairline: forehead arc, temples, round the ear, nape
    ax=lambda P:np.abs(P[:,0]); earx=.070; ez=S.V[S.T].reshape(-1,3); earz=em[2]-.095
    hairline=lambda P:HL_(P,em,man); out['paint']=[]
    def stroke(name,P,n,d,L_,a,px,c,K=5): s=np.linspace(0,1,K); out['paint'].append(dict(name=name,P=np.stack([snap(P+d*(L_*q)[:,None])[0] for q in s],1),a=a,px=px,c=c))
    notear=lambda P:NE_(P,em,man)
    P,n=sample(60000); hl=hairline(P); ok=(hl>0)&notear(P)&(P[:,2]<em[2]+.03); P,n,hl=P[ok],n[ok],hl[ok]
    cl=lambda P,f,seed:np.stack([np.sin(P@np.random.default_rng(seed+k).normal(size=3)*f+k)+.6*np.sin(P@np.random.default_rng(seed+9+k).normal(size=3)*f*1.9+2*k) for k in range(3)],-1)
    if man:
        up=ss(em[1]+.020,em[1]+.072,P[:,1]); len_=.004+.031*up**1.2; len_*=np.clip(ss(0,.012,hl),.35,1)*rng.uniform(.75,1.15,len(P)); dens=np.where(up>.35,.62,.12)*np.clip(hl/.012,.06,1); k=rng.random(len(P))<dens; P,n,up,len_,hl=P[k],n[k],up[k],len_[k],hl[k]
        fr=ss(em[2]-.075,em[2]-.005,P[:,2]); len_=len_*(1+.30*fr*up); flow=np.stack([.38+.55*P[:,0]/.07,0*fr+.12,-(.35+.75*fr)],-1); d=np.where(up[:,None]>.45,flow-n*(n*flow).sum(1)[:,None],np.array([0,-1,-.35])-n*(n@np.array([0,-1,-.35]))[:,None]); cm=cl(P,70,5); d=nr(nr(d)+.20*cm*up[:,None]+.055*rng.normal(size=P.shape)); lift=.16+.34*up+.26*fr*up; K=6; s=np.linspace(0,1,K); pts=[]
        for q in s: bend=np.clip(lift*(1-.62*q),0,.95); pts.append(P+n*(.0004+len_*q*bend)[:,None]+d*(len_*q*np.sqrt(1-bend**2))[:,None]+cm*q**1.5*(len_*.07)[:,None]-np.array([0,1.,0])*(len_*.10*q*q)[:,None])
        PP=np.stack(pts,1); 
        # clumps: tips pull together into locks
        tip=PP[:,-1]; long=up>.4; from scipy.cluster.vq import kmeans2
        if long.sum()>50:
            cc_,lb=kmeans2(tip[long],330,seed=1,minit='++'); pull=(cc_[lb]-tip[long]); w_=(np.linspace(0,1,K)**1.6)[None,:,None]*.36; PP[long]+=pull[:,None]*w_
        side=up<=.4; add('hair',PP[~side],n[~side],rng.uniform(.0030,.0046,(~side).sum())); add('fade',PP[side],n[side],rng.uniform(.0005,.0009,side.sum()))
        Q_,m_=sample(70000); h_=hairline(Q_); u_=ss(em[1]+.020,em[1]+.072,Q_[:,1]); k=notear(Q_)&(h_>-.002)&((u_<.75)|(h_<.014))&(rng.random(len(Q_))<np.clip((h_+.002)/.010,.12,1)*.75); Q_,m_=Q_[k],m_[k]; d=np.array([0,-1,-.45])+.28*rng.normal(size=Q_.shape); d=nr(d-m_*(d*m_).sum(1)[:,None]); stroke('sides',Q_,m_,d,rng.uniform(.0028,.0052,len(Q_)),.62,3,(.030,.019,.013))
        Q_,m_=sample(90000); h_=hairline(Q_); k=notear(Q_)&(np.abs(h_)<.005)&(Q_[:,2]>em[2]-.09)&(rng.random(len(Q_))<.5); Q_,m_=Q_[k],m_[k]; d=np.array([.25,.35,-1.])+.45*rng.normal(size=Q_.shape); d=nr(d-m_*(d*m_).sum(1)[:,None]); L_=rng.uniform(.006,.016,len(Q_)); s=np.linspace(0,1,5); add('fuzz',np.stack([Q_+m_*(.0003+L_*q*.40)[:,None]+d*(L_*q)[:,None] for q in s],1),m_,rng.uniform(.00020,.0003,len(Q_)),u=np.full(len(Q_),8))
        # beard
        uv=np.load(f'o2/{who}_uvpos.npy').reshape(-1,6)[:,:3]; z=np.load('o2/beard_zone.npy')[::2,::2].reshape(-1); kt=cKDTree(uv); P,n=sample(90000); jaw=lambda P:ss(em[2]-.082,em[2]-.056,P[:,2]); z=z[kt.query(P)[1]]*jaw(P)
        Q_,m_=sample(120000); zq=np.load('o2/beard_zone.npy')[::2,::2].reshape(-1)[kt.query(Q_)[1]]*jaw(Q_); k=(zq>.05)&(rng.random(len(Q_))<zq**1.25*.62); Q_,m_,zq=Q_[k],m_[k],zq[k]; mu=(Q_[:,1]>lipc[1]+.003)&(ax(Q_)<.034); d=np.where(mu[:,None],np.stack([np.sign(Q_[:,0])*.8,-.9+0*Q_[:,0],0*Q_[:,0]],-1),np.stack([-.2*np.sign(Q_[:,0]),-1+0*Q_[:,0],.1+0*Q_[:,0]],-1))+.30*rng.normal(size=Q_.shape)+.25*cl(Q_,160,33); d=nr(d-m_*(d*m_).sum(1)[:,None]); stroke('beard',Q_,m_,d,rng.uniform(.0022,.0046,len(Q_)),.60,3,(.036,.022,.015))
        k=(z>.06)&(rng.random(len(P))<z**1.6*.075); P,n,z=P[k],n[k],z[k]
        must=(P[:,1]>lipc[1]+.003)&(ax(P)<.034); dn=np.array([0,-1.,.10]); d=np.where(must[:,None],np.stack([np.sign(P[:,0])*1.,-.75+0*P[:,0],0*P[:,0]],-1),dn+np.stack([-.25*np.sign(P[:,0]),0*P[:,0],0*P[:,0]],-1)); d=nr(nr(d-n*(d*n).sum(1)[:,None])+.22*rng.normal(size=P.shape)+.25*cl(P,160,33)); ch=np.exp(-(np.linalg.norm(P-chin,axis=1)/.030)**2); L_=(.0042+.0046*ch+.0012*must)*np.clip(z*1.3,.4,1)*rng.uniform(.7,1.2,len(P)); s=np.linspace(0,1,4); add('beard',np.stack([P+n*(.0002+L_*q*(.42-.25*q))[:,None]+d*(L_*q*.93)[:,None] for q in s],1),n,rng.uniform(.00016,.00026,len(P)),u=np.full(len(P),8))
    else:
        tie=snap(np.array([[0,em[1]+.098,em[2]-.145]]))[0][0]; tn=nr(np.array([0,.55,-1.])); tie=tie+tn*.010
        k=rng.random(len(P))<np.where(hl<.012,.95*np.clip(hl/.013,.05,1)**1.3,.21); P,n,hl=P[k],n[k],hl[k]; K=10; Pt=[P.copy()]; cur=P.copy(); lay=rng.random(len(P))
        dist0=np.linalg.norm(tie-P,axis=1)
        for i in range(1,K):
            q=i/(K-1); step=(tie-cur)/(K-i); g=cur+step; h=.0012+.0065*lay*np.sin(np.pi*min(q*1.05,1))**.7+.009*q**4; g2,nn=snap(g,h); cur=g2 if i<K-1 else tie+rng.normal(size=P.shape)*.0042; Pt.append(cur.copy())
        PP=np.stack(Pt,1); PP[:,1:-1]=.25*PP[:,:-2]+.5*PP[:,1:-1]+.25*PP[:,2:]; nn=np.stack([snap(PP[:,i])[1] for i in range(K)],1); PP+=nn*(.0011*np.sin(np.linspace(0,1,K)*17+rng.uniform(0,6,(len(P),1)))[...,None])*np.linspace(0,1,K)[None,:,None]
        add('hair',PP,nn,np.where(hl<.010,.0024,.0076)*rng.uniform(.8,1.2,len(P)))
        # ponytail: leaves the tie, arcs over and falls in loose waves
        m=820; a=rng.uniform(0,2*np.pi,m); r=np.sqrt(rng.random(m)); K=20; s=np.linspace(0,1,K); e1=np.array([1.,0,0]); e2=nr(np.cross(tn,e1)); Ln=.345*rng.uniform(.72,1.05,m); ctr=[]; vel=nr(tn+np.array([0,.35,0])); c=tie.copy(); ctr.append(c.copy())
        for i in range(1,K): vel=nr(vel+np.array([0,-.42,.045])*(1.0 if i<9 else .25)); c=c+vel*.345/(K-1); ctr.append(c.copy())
        ctr=np.array(ctr); tg=nr(np.gradient(ctr,axis=0)); f1=np.tile(e1,(K,1)); f2=nr(np.cross(tg,f1)); rad=np.interp(s,[0,.07,.3,.62,1],[.0075,.020,.034,.031,.013]); ph=np.repeat(rng.uniform(0,6.28,41),20)[:m]+rng.normal(size=m)*.25; amp=.0062*np.interp(s,[0,.15,1],[0,.7,1.4])
        off=(r*np.cos(a))[:,None,None]*rad[None,:,None]*f1[None]+(r*np.sin(a)*.82)[:,None,None]*rad[None,:,None]*f2[None]; wav=np.sin(s*15+ph[:,None])[...,None]*amp[None,:,None]*f1[None]+np.cos(s*13+ph[:,None]*1.3)[...,None]*amp[None,:,None]*.8*f2[None]
        full=ctr[None]+off+wav; tt=s[None]*(Ln/.345)[:,None]; PP=np.stack([np.stack([np.interp(tt[i],s,full[i,:,k]) for k in range(3)],-1) for i in range(m)]); nn=nr(off+1e-5); add('tail',PP,nn,rng.uniform(.0070,.0115,m)); out['tail_ctr']=ctr; out['tie']=np.array([tie,tn])
        Q_,m_=sample(110000); h_=hairline(Q_); k=notear(Q_)&(h_>-.0045)&(h_<.035)&(rng.random(len(Q_))<np.clip((h_+.0045)/.012,.05,1)*.55); Q_,m_=Q_[k],m_[k]; d=(tie-Q_); d=d-m_*(d*m_).sum(1)[:,None]; d=nr(nr(d)+.12*rng.normal(size=Q_.shape)); stroke('edge',Q_,m_,d,rng.uniform(.008,.018,len(Q_)),.55,3,(.046,.024,.014),7)
        # fine baby hairs at the hairline and two loose wisps
        P,n=sample(50000); hl=hairline(P); k=(np.abs(hl)<.0045)&notear(P)&(P[:,2]>em[2]-.10)&(rng.random(len(P))<.40); P,n=P[k],n[k]; d=(tie-P); d=nr(d-n*(d*n).sum(1)[:,None]); d=nr(d+.55*rng.normal(size=P.shape)+np.array([0,0,.15])); L_=rng.uniform(.010,.024,len(P)); s=np.linspace(0,1,5); add('fuzz',np.stack([P+n*(.0003+L_*q*.22)[:,None]+d*(L_*q)[:,None] for q in s],1),n,rng.uniform(.00022,.0003,len(P)),u=np.full(len(P),8))
        w=[]; 
        for sg in(1,-1):
            for j in range(12): r0=snap(np.array([[sg*(.060+rng.uniform(-.002,.002)),em[1]+.035+rng.uniform(-.006,.006),em[2]-.045]]))[0][0]; s=np.linspace(0,1,14); l=rng.uniform(.075,.115); w.append(r0+np.stack([sg*(.004+.010*np.sin(s*2.6+j*.1)+.004*np.sin(s*9+j*.2)),-l*s+.004*np.sin(s*3),.012*np.sin(s*3.4+j*.12)-.004*s],-1))
        w=np.array(w); ww=w; k5=np.linspace(0,13,14); add('wisp',ww,nr(ww-em*[0,1,1]-[0,0,-.05]),np.full(len(w),.0005),u=np.full(len(w),8))
    # brows from the detected landmarks, carried by the scan body
    L=np.load('h/lm.npz'); lm=lambda i:(lambda t,b:(b[:,None]*p.V0[t]).sum(0)*p.k)(F[L['mhri'][i]],closest(L['mhr'][i][None],*[ev_V[F[L['mhri'][i]]][k][None] for k in range(3)])[0])
    ev_V=ev()[0][0]; bp=[];bd=[];bn=[];bl=[]
    for sg,hi,lo in((-1,(107,66,105,63,70),(55,65,52,53,46)),(1,(336,296,334,293,300),(285,295,282,283,276))):
        U_=np.array([lm(i) for i in hi]); D_=np.array([lm(i) for i in lo]); m=560 if man else 430; t=rng.beta(1.15,1.15,m)*1.0; v=rng.random(m); th=np.interp(t,[0,.12,.55,1],[.55,.85,.75,.22] if man else [.40,.62,.52,.12]); f=lambda A_:np.stack([np.interp(t*4,range(5),A_[:,k]) for k in range(3)],-1); mid=(f(U_)+f(D_))/2; w_=(f(U_)-f(D_)); w_=nr(w_)*(.0098 if man else .0082); q,n=snap(mid+w_*((v-.5)*th)[:,None]+[0,.0008,0]); al=nr(np.gradient(f(D_),axis=0)*0+np.stack([np.interp(t*4,range(4),np.diff((U_+D_)/2,axis=0)[:,k]) for k in range(3)],-1)); upv=nr(w_); mix=np.interp(t,[0,.18,.5,1],[1.7,.75,.30,-.15])*(1.15-v*1.0)+.1*rng.normal(size=m); d=nr(al+upv*mix[:,None]); d=nr(d-n*(d*n).sum(1)[:,None]); bp.append(q);bd.append(d);bn.append(n);bl.append(np.interp(t,[0,.2,1],[.0062,.0080,.0060])*rng.uniform(.75,1.15,m)*(1 if man else .88))
    P,d,n,L_=[np.concatenate(a) for a in(bp,bd,bn,bl)]; dn=np.array([0,-1.,0]); s=np.linspace(0,1,4); add('brow',np.stack([P+n*(.0002+L_*q*(.26-.18*q))[:,None]+d*(L_*q)[:,None]+dn*(L_*.10*q*q)[:,None] for q in s],1),n,rng.uniform(.00022,.00034,len(P)),u=np.full(len(P),8))
    # lashes: along the lid rims, fanned and curled
    P,D1,D2,LL=[],[],[],[]
    for S_,q in p.rim.items():
        c=p.ec[S_]; R=X[q]; sg=1 if S_=='L' else -1; ctr_=R.mean(0); x=(R[:,0]-ctr_[0])*sg; o=x.argsort(); a,b=R[o[0]],R[o[-1]]; line=a[1]+(b[1]-a[1])*(x-x.min())/(np.ptp(x)); isup=R[:,1]>line
        for up,num,l0 in((True,120,.0098 if not man else .0076),(False,62,.0050 if not man else .0038)):
            k=isup==up; xs,ys,zs=x[k],R[k,1],R[k,2]; o=xs.argsort(); xs,ys,zs=xs[o],ys[o],zs[o]; bins=np.linspace(x.min()+.001,x.max()-.0004,18); yb=np.array([(ys[np.abs(xs-b_)<.0018].min() if up else ys[np.abs(xs-b_)<.0018].max()) if (np.abs(xs-b_)<.0018).any() else np.nan for b_ in bins]); g=~np.isnan(yb); yb=g1(np.interp(bins,bins[g],yb[g]),1.1); t=rng.uniform(.06 if up else .25,1,num); xq=x.min()+.001+t*(np.ptp(x)-.0014); y=np.interp(xq,bins,yb); z=c[2]+np.sqrt(np.maximum((p.er+.0011)**2-(xq*sg+ctr_[0]-c[0])**2-(y-c[1])**2,1e-8)); r0=np.stack([xq*sg+ctr_[0],y,z],-1); fan=(t-.42)*1.05
            P.append(r0); D1.append(nr(np.stack([fan*sg*.8,np.full(num,-.10 if up else -.25),np.ones(num)],-1)+.06*rng.normal(size=(num,3)))); D2.append(np.tile([0,1. if up else -.8,0],(num,1))); LL.append(l0*(.62+.5*np.sin(np.pi*np.clip(t*.85+.12,0,1)))*rng.uniform(.8,1.1,num))
    P,D1,D2,L_=[np.concatenate(a) for a in(P,D1,D2,LL)]; s=np.linspace(0,1,6); add('lash',np.stack([P+D1*(L_*q*(1-.25*q))[:,None]+D2*(L_*.62*q**1.8)[:,None] for q in s],1),nr(D2+.01),np.full(len(P),.00019),u=np.full(len(P),8))
    for k,v in out.items():
        if isinstance(v,dict): print(who,k,v['P'].shape)
    return out
def ribbon(g):
    """triangles, vertices, normals, tangents, uv for a groom set"""
    P,s,w,n,t=g['P'],g['s'],g['w'],g['n'],g['t']; m,k=P.shape[:2]; a=P-s*w[...,None]/2; b=P+s*w[...,None]/2; V=np.stack([a,b],2).reshape(-1,3); Nn=np.repeat(n.reshape(-1,3),2,0); Tt=np.repeat(t.reshape(-1,3),2,0); c=g['u'][:,None]/9.; uv=np.stack([np.stack([np.broadcast_to(c+.004,(m,k)),np.broadcast_to(np.linspace(0,1,k),(m,k))],-1),np.stack([np.broadcast_to(c+1/9-.004,(m,k)),np.broadcast_to(np.linspace(0,1,k),(m,k))],-1)],2).reshape(-1,2)
    i=np.arange(m)[:,None]*k*2+np.arange(k-1)*2; i=i.ravel(); F_=np.concatenate([np.c_[i,i+1,i+2],np.c_[i+1,i+3,i+2]]); return V,F_,Nn,Tt,uv,np.repeat(g['c'],2*k)
def atlas(f,n=(1152,512)):
    """nine columns: eight bundles of fine hairs, one single tapered hair"""
    from PIL import Image,ImageDraw; r=np.random.default_rng(1); W_,H_=n[0]*2,n[1]*2; A=np.zeros((H_,W_),np.float32); cw=W_//9
    for c in range(8):
        im=Image.new('L',(cw,H_)); g=ImageDraw.Draw(im); num=[34,30,26,36,28,24,32,20][c]
        for j in range(num):
            x0=cw*(.07+.86*(j+r.uniform(-.3,.3))/(num-1)); am=r.uniform(0,.05)*cw; ph=r.uniform(0,6); y1=r.uniform(.66,1.0)*H_; y0=r.uniform(-.05,.05)*H_; tone=int(r.uniform(150,255)); ys=np.linspace(y0,y1,40); xs=x0+am*np.sin(ys/H_*r.uniform(3,7)+ph)+(cw/2-x0)*.18*(ys/H_)**2; wd=r.uniform(9,17)
            for i in range(39): g.line([xs[i],ys[i],xs[i+1],ys[i+1]],fill=tone,width=max(1,int(round(wd*(1-.75*(i/39)**2)))))
        A[:,c*cw:(c+1)*cw]=np.asarray(im)/255
    x=(np.arange(cw)+.5)/cw*2-1; y=np.linspace(0,1,H_)[:,None]; wd=.80*(1-y**1.6)+.10; A[:,8*cw:9*cw]=np.clip((wd-np.abs(x))/.12,0,1)
    L=Image.fromarray((np.where(A>0,.55+.45*A,.75)*255).astype(np.uint8)).resize(n,Image.LANCZOS); al=Image.fromarray((np.clip(A*1.6,0,1)*255).astype(np.uint8)).resize(n,Image.LANCZOS); Image.merge('RGBA',(L,L,L,al)).save(f)
def soft(o):
    for k in('hair','tail','beard'):   # strands shade with the volume they lie on
        if k in o: o[k]['vol']=1
    return o
if __name__=='__main__':
    import pickle
    for w in sys.argv[1:]: pickle.dump(groom(w,Person(w)),open(f'o2/{w}_groom.pkl','wb'))
    atlas('o2/hair.png')
