"""Skin maps from the CC0 photo skins, with relief at true scale: pores, micro lines, lip creases, veins, sweat, stubble."""
import sys; sys.path.insert(0,'h'); from line import *; import sys; sys.path.insert(0,'h'); from topo import *; from person import *; from PIL import Image; from scipy.ndimage import gaussian_filter as gf, zoom, distance_transform_edt, map_coordinates
who=sys.argv[1]; man=who=='man'; p=Person(who); X=S1@p.rest; rng=np.random.default_rng(4 if man else 9)
T1=np.concatenate([Q1[:,[0,1,2]],Q1[:,[0,2,3]]]); T1=T1[(T1[:,0]!=T1[:,1])&(T1[:,1]!=T1[:,2])&(T1[:,0]!=T1[:,2])]; N1=vnorm(X,T1); L=p.joints()
SRC=dict(man='dl/pk/skins02_cc0/skins/onlytheghosts_old_eurasian_male/old_eurasian_male_diffuse.png',woman='dl/pk/skins01_cc0/skins/cutoff3d_indian_female_skin')[who]
if os.path.isdir(SRC): import glob; SRC=sorted([f for f in glob.glob(SRC+'/*.png')+glob.glob(SRC+'/*.jpg')],key=os.path.getsize)[-1]
print(SRC); src=np.asarray(Image.open(SRC).convert('RGB')).astype(np.float32)/255; src=np.where(src<.04045,src/12.92,((src+.055)/1.055)**2.4)
def raster(Q,U,A,n):
    """interpolate per-point attributes A over the UV layout; bilinear quads as two triangles"""
    img=np.zeros((n,n,A.shape[1]),np.float32); hit=np.zeros((n,n),bool); P2=U*n; 
    for ids in((0,1,2),(0,2,3)):
        for q,u in zip(Q[:,ids],P2[:,ids]):
            x0,y0=np.floor(u.min(0)-.5).astype(int); x1,y1=np.ceil(u.max(0)+.5).astype(int); x0,y0=max(x0,0),max(y0,0); x1,y1=min(x1,n),min(y1,n)
            d=(u[1,0]-u[0,0])*(u[2,1]-u[0,1])-(u[2,0]-u[0,0])*(u[1,1]-u[0,1])
            if x1<=x0 or y1<=y0 or abs(d)<1e-9: continue
            xs=np.arange(x0,x1)+.5; ys=np.arange(y0,y1)[:,None]+.5; b=((xs-u[0,0])*(u[2,1]-u[0,1])-(u[2,0]-u[0,0])*(ys-u[0,1]))/d; c=((u[1,0]-u[0,0])*(ys-u[0,1])-(xs-u[0,0])*(u[1,1]-u[0,1]))/d; m=(b>=-.002)&(c>=-.002)&(b+c<=1.002)
            if m.any(): img[y0:y1,x0:x1][m]=((1-b-c)[...,None]*A[q[0]]+b[...,None]*A[q[1]]+c[...,None]*A[q[2]])[m]; hit[y0:y1,x0:x1]|=m
    i=distance_transform_edt(~hit,return_distances=False,return_indices=True); return img[i[0],i[1]],hit
def noise(P,f,seed,o=4):
    """3D value noise"""
    r=np.random.default_rng(seed); G=r.normal(size=(64,64,64)).astype(np.float32); out=0; a=1.
    for k in range(o): out=out+a*map_coordinates(G,((P*f*2**k+17.3*k)%64).reshape(-1,3).T,order=1,mode='wrap').reshape(P.shape[:-1]); a*=.5
    return out/1.3
ss=lambda a,b,x:np.clip((x-a)/(b-a),0,1)**2*(3-2*np.clip((x-a)/(b-a),0,1))
def srgb(x): x=np.clip(x,0,1); return np.where(x<.0031308,x*12.92,1.055*x**(1/2.4)-.055)
def save(a,f,q=92): Image.fromarray((np.clip(a,0,1)*255+.5).astype(np.uint8)).save(f,quality=q,method=6)
dist=lambda P,c:np.linalg.norm(P-c,axis=-1)
lips=np.zeros(NB); lips[p.W.lips&(p.W.vis>.02)]=1; lipc=p.rest[p.W.lips].mean(0); eL,eR=p.ec['L'],p.ec['R']; nose_=p.rest[nose]; chin=p.rest[(p.rest[:,1]<lipc[1]-.02)&(np.abs(p.rest[:,0])<.01)&(p.rest[:,1]>lipc[1]-.06)]; chin=chin[chin[:,2].argmax()]
scalp=np.zeros(NB); g=d['G_scalp']; scalp[g[g<NB]]=1
from wear import cuts
_r=np.load(f'cache/{who}_rest.npz'); COV=(lambda c:np.maximum(c['top'],c['bottom']))(cuts(who,X,dict(zip([str(a) for a in _r['names']],_r['J']))))
def bake(kind,n):
    m=HEAD1 if kind=='head' else ~HEAD1; U=(HUV if kind=='head' else QU1)[m]; q=Q1[m]; UU=U.copy(); UU[...,1]=1-UU[...,1]; I,hit=raster(q,UU,np.c_[X,N1,S1@lips,S1@scalp,np.clip(COV,-1,1)],n); P,N=I[...,:3],I[...,3:6]; lip=np.clip(gf(I[...,6],2)*1.2-.1,0,1); sc=I[...,7]
    if kind=='head':
        em=(eL+eR)/2; hl_=hairline(P,em,man)+.0035*noise(P,260,77,2); sc=np.clip(hl_/.020,0,1)**.8*notear(P,em,man)*hit; np.save(f'o2/{who}_headpos.npy',np.where(hit[...,None],P,0)[::2,::2].astype(np.float32))
    # colour from the photo skin
    v,u=np.mgrid[0:n,0:n]; u=(u+.5)/n; v=1-(v+.5)/n
    if kind=='head': u=LO[0]+u*(HI-LO)[0]; v=LO[1]+v*(HI-LO)[1]
    h=src.shape[0]; C=np.stack([map_coordinates(src[...,k],[(1-v)*h-.5,u*h-.5],order=1 if kind!='head' else 3,mode='nearest') for k in range(3)],-1); C=np.clip(C,0,1)
    fore=(dist(P,(eL+eR)/2+[0,.045,.02])<.03)&hit if kind=='head' else None
    global REF
    if kind=='head': REF=C[fore].mean(0)
    want=np.array([.355,.218,.155]) if man else np.array([.405,.255,.186]); C=C*(want/REF)*1.0; C=np.where(C>.0,C,0)
    if kind=='body':
        cv=ss(.006,.022,I[...,8]); open_=hit&(cv<=0); tone=np.median(C[open_],0); C=C*(1-cv[...,None])+cv[...,None]*tone
        front=(np.abs(P[...,0])<.17)&(P[...,1]>L['l_uplg' if 0 else 'l_upleg'][1]-.16)&(P[...,1]<L['c_spine3'][1]+.02); tone=np.median(C[hit&~front],0); w_=gf(front.astype(np.float32),18)[...,None]; C=C*(1-w_)+w_*tone
    # living colour: blotches, redness where blood shows, sun on the top planes, freckles
    b1=noise(P,22,1); b2=noise(P,90,2,3); C*=1+.05*b1[...,None]*[.6,1,1.1]+.035*b2[...,None]
    tan=ss(.1,.9,N[...,1])*.10; C*=1-tan[...,None]*[.6,1,1.1]
    H=np.zeros((n,n),np.float32); rough=np.full((n,n),.52,np.float32); sweat=np.zeros((n,n),np.float32)
    if kind=='head':
        ch=lambda c,r:np.exp(-(dist(P,c)/r)**2); red=ch(nose_,.016)*.8+sum(ch(np.array([s_*.047,(eL[1]+lipc[1])/2,eL[2]-.004]),.024) for s_ in(1,-1))*.55+ch(chin,.018)*.3; ear=ss(.062,.075,np.abs(P[...,0]))*(np.abs(P[...,1]-eL[1]+.01)<.04); red=red+ear*.5
        C*=1+red[...,None]*np.array([.05,-.15,-.12])
        und=sum(np.exp(-((P[...,0]-s_*eL[0])/.017)**2-((P[...,1]-eL[1]+.013)/.007)**2) for s_ in(1,-1)); C*=1-und[...,None]*np.array([.10,.13,.08])
        lc=np.array([.30,.105,.085]) if man else np.array([.40,.125,.105]); k=(lip*(.55 if man else .72))[...,None]; C=C*(1-k)+k*lc*(.85+.15*noise(P,300,5,2))[...,None]
        pts=X[np.unique(q)]; tri=np.concatenate([q[:,[0,1,2]],q[:,[0,2,3]]]); ar=np.linalg.norm(np.cross(X[tri[:,1]]-X[tri[:,0]],X[tri[:,2]]-X[tri[:,0]]),axis=1); cnt=170000; f=rng.choice(len(tri),cnt,p=ar/ar.sum()); r1,r2=np.sqrt(rng.random(cnt)),rng.random(cnt); por=(1-r1)[:,None]*X[tri[f,0]]+(r1*(1-r2))[:,None]*X[tri[f,1]]+(r1*r2)[:,None]*X[tri[f,2]]
        big=np.clip(sum(np.exp(-(dist(por,np.array([s_*.028,nose_[1]+.002,nose_[2]-.028]))/.022)**2) for s_ in(1,-1))+np.exp(-(dist(por,nose_)/.02)**2)+.5*np.exp(-(dist(por,(eL+eR)/2+[0,.045,.02])/.04)**2),0,1.2)
        t=cKDTree(por); dd,ii=t.query(P.reshape(-1,3),k=2,workers=4); d1=dd[:,0].reshape(n,n); d2=dd[:,1].reshape(n,n); B_=big[ii[:,0]].reshape(n,n)
        pr=.00016+.00012*B_; por_h=-np.exp(-(d1/pr)**2)*(.000022+.000050*B_); cell=np.clip((d2-d1)/.0005,0,1); H+=por_h*1.15*(1-lip)+(cell**.5-.7)*.000016*(1-lip)
        C*=1-(np.exp(-(d1/(pr*1.1))**2)*(.05+.13*B_)*(1-lip))[...,None]*[.7,1,1]
        an=np.arctan2(P[...,0],P[...,2]-lipc[2]+.035); H+=lip*(noise(np.stack([an*.06,P[...,1]*.06,0*an],-1),1500,8,2))*.00005
        H+=noise(np.stack([P[...,0]*.12,P[...,1]*1.0,P[...,2]*.12],-1),260,11,2)*.000022*np.exp(-(dist(P,(eL+eR)/2+[0,.05,.02])/.045)**2)
        mole=rng.choice(cnt,26 if man else 34,replace=False); mole=por[mole][np.linalg.norm(por[mole]-nose_,axis=1)<.16]; dm,_=cKDTree(mole).query(P.reshape(-1,3)); dm=dm.reshape(n,n); C*=1-(np.exp(-(dm/.0007)**2)*.42)[...,None]*[.8,1,1]
        fr=por[rng.choice(cnt,900 if man else 1600,replace=False)]; fr=fr[np.exp(-((fr[:,1]-nose_[1]-.006)/.028)**2)*(fr[:,2]>nose_[2]-.085)>rng.random(len(fr))]; dm,_=cKDTree(fr).query(P.reshape(-1,3)); C*=1-(np.exp(-(dm.reshape(n,n)/.0006)**2)*.16)[...,None]*[.8,1,1]
        oil=np.clip(np.exp(-(dist(P,nose_)/.022)**2)+.9*np.exp(-(((P[...,0])/.05)**2+((P[...,1]-eL[1]-.045)/.03)**2))+.6*sum(ch(np.array([s_*.04,eL[1]-.028,eL[2]+.002]),.017) for s_ in(1,-1)),0,1)*(N[...,2]>-.2); rough=.565-.12*oil-.12*lip+.05*b2*.5; rough+=np.exp(-(d1/pr)**2)*.12
        sweat=np.clip(ss(eL[1]+.02,eL[1]+.055,P[...,1])*(1-sc)*(N[...,2]>.0)+.7*np.exp(-(((np.abs(P[...,0])-.062)/.018)**2+((P[...,1]-eL[1]-.01)/.035)**2))+.75*ss(chin[1]-.01,chin[1]-.04,P[...,1])+.5*np.exp(-((P[...,1]-lipc[1]-.012)/.006)**2-(P[...,0]/.02)**2),0,1)
        if man:
            up=ss(lipc[1]-.0,lipc[1]+.006,P[...,1]); jaw=ss(chin[1]-.042,chin[1]-.024,P[...,1]); side=ss(.030,.040,np.abs(P[...,0])+(P[...,1]<lipc[1]+.004)*.06); line=eL[1]-.043+.028*ss(.040,.066,np.abs(P[...,0]))+.05*ss(.060,.068,np.abs(P[...,0])); bz=jaw*ss(line+.004,line-.006,P[...,1])*np.where(P[...,1]>lipc[1]+.004,np.maximum(side,ss(nose_[1]-.012,nose_[1]-.018,P[...,1])),1)*ss(-.03,-.01,P[...,2]-eL[2]+.105)*(1-lip); sm=X[np.intersect1d(np.unique(Q1[HEAD1]),np.unique(Q1[~HEAD1]))]; sm=sm[sm[:,1]<lipc[1]+.03]; ds=cKDTree(sm).query(P.reshape(-1,3))[0].reshape(n,n); bz=gf(bz.astype(np.float32),6)*ss(.001,.024,ds)*ss(eL[2]-.084,eL[2]-.050,P[...,2]); np.save('o2/beard_zone.npy',bz[::4,::4]); C*=1-(bz*(.42+.10*b2))[...,None]*[.95,.85,.72]
        np.save(f'o2/{who}_uvpos.npy',np.concatenate([P,N],-1)[::8,::8])
        hair=gf(sc.astype(np.float32),4); fade=ss(eL[1]-.03,eL[1]+.055,P[...,1]) if man else 1.; k_=(np.clip(hair*1.15,0,1)*(.30+.62*fade if man else .86)*(ss(.001,.02,ds) if man else 1))[...,None]; hc=np.array([.034,.022,.015]) if man else np.array([.040,.020,.012]); C=C*(1-k_)+k_*hc*(.7+.6*np.clip(noise(P,1400,21,2)*.5+.5,0,1))[...,None]; rough+=.2*hair; sweat*=1-.8*hair
    else:
        H+=(noise(P,420,3,3))*.00004; rough=.575+.05*b2; up_=lambda S_:(L[S_+'_uparm'],L[S_+'_lowarm'],L[S_+'_wrist'])
        for S_ in 'lr':
            a,e_,w=up_(S_)
            for s0,s1,num,amp in((e_,w,7 if man else 4,1.),(a,e_,3 if man else 1,.8)):
                ax=nr(s1-s0); ln=np.linalg.norm(s1-s0); t=((P-s0)@ax)/ln; ref=nr(np.array([0,0,1.])-ax*ax[2]); o_=np.cross(ax,ref); rv=(P-s0)-(t*ln)[...,None]*ax; th=np.arctan2(rv@o_,rv@ref); rad=np.linalg.norm(rv,axis=-1); near=(t>-.02)&(t<1.04)&(rad<.09)
                for j in range(num):
                    r=np.random.default_rng(100+j+(7 if S_=='l' else 0)); t0=r.uniform(-3,3); xs=np.linspace(-.1,1.1,40); path=t0+np.cumsum(r.normal(size=40))*.10; c0=np.interp(t,xs,path); dv=np.abs((th-c0+np.pi)%(2*np.pi)-np.pi)*rad; wv=r.uniform(.0011,.0019); on=near*ss(r.uniform(-.1,.3),r.uniform(.3,.5),t)*ss(1.05,.9,t); g_=np.exp(-(dv/wv)**2)*on*amp; H+=g_*(.00042 if man else .00014); C*=1-(g_*(.10 if man else .06))[...,None]*[1.2,.5,.2]
            k=np.exp(-(dist(P,e_)/.035)**2); C*=1-k[...,None]*[.04,.12,.12]
            for kn in(L[S_+'_lowleg'],): k=np.exp(-(dist(P,kn+[0,0,.05])/.04)**2); C*=1-k[...,None]*[.02,.12,.12]; H+=k*noise(np.stack([P[...,0]*.2,P[...,1],P[...,2]*.2],-1),300,5,2)*.00010
        kn_=sum(np.exp(-(dist(P,L[f'{S_}_{f}{j}'])/.009)**2) for S_ in 'lr' for f in('index','middle','ring','pinky') for j in(1,2)); C*=1-np.clip(kn_,0,1)[...,None]*[.05,.16,.15]; H+=np.clip(kn_,0,1)*noise(P,900,9,2)*.00007
        col=np.exp(-(((P[...,1]-L['c_neck'][1]+.03)/.07)**2+(P[...,0]/.14)**2))*(P[...,2]>0); C*=1-col[...,None]*[.0,.09,.08]
        sweat=np.clip(np.exp(-(((P[...,1]-L['c_neck'][1]+.05)/.10)**2))*(np.abs(P[...,0])<.2)+.7*np.exp(-(dist(np.abs(P)*[1,1,1],L['l_uparm']+[.02,.02,0])/.09)**2)+.35*(np.abs(P[...,0])>.2),0,1); rough-=.05*sweat
    # beads and runs of sweat: raised and mirror smooth
    if kind=='head':
        k=4200; sel=rng.choice(len(por),60000,replace=False); cand=por[sel]; 
        w_=np.clip(np.exp(-((cand[:,1]-eL[1]-.05)/.024)**2)*(cand[:,2]>eL[2]-.06)+.8*np.exp(-((np.abs(cand[:,0])-.064)/.012)**2-((cand[:,1]-eL[1]-.008)/.03)**2)+.55*(cand[:,1]<chin[1]-.015)+.5*np.exp(-((cand[:,1]-lipc[1]-.012)/.005)**2-(cand[:,0]/.018)**2),0,1); cand=cand[rng.random(len(cand))<w_*.035*(1.3 if man else .7)]; rb=rng.gamma(3.,.00009,len(cand))+.00016; dq,iq=cKDTree(cand).query(P.reshape(-1,3)); x_=np.clip(1-(dq/rb[iq])**2,0,1).reshape(n,n); H+=np.sqrt(x_)*rb[iq].reshape(n,n)*.42; bead=(x_>0).astype(np.float32); rough=np.where(x_>.02,.05,rough); print('beads',len(cand))
    # relief to tangent-space normals at true scale
    du=np.gradient(P,axis=1); dv=np.gradient(P,axis=0); su=np.maximum(np.linalg.norm(du,axis=-1),2e-5); sv=np.maximum(np.linalg.norm(dv,axis=-1),2e-5); hx=np.gradient(H,axis=1)/su; hy=np.gradient(H,axis=0)/sv; K=1.6; nm=nr(np.stack([-hx*K,hy*K,np.ones_like(hx)],-1)); nm[~hit]=[0,0,1]
    save(srgb(C),f'o2/{who}_{kind}_c{0 if kind=="head" else ""}.webp',94 if kind=='head' else 90); save(nm*.5+.5,f'o2/{who}_{kind}_n.webp',90); save(np.stack([np.ones_like(rough)*.5,np.clip(rough,.04,1),sweat],-1),f'o2/{who}_{kind}_r.webp',86)
bake('head',2048); print('head done'); bake('body',2048)
np.savez(f'o2/{who}_marks.npz',lipc=lipc,chin=chin,nose=nose_,eL=eL,eR=eR,er=p.er)
