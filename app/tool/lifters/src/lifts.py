from motion import *
rad=np.radians; lerp=lambda a,b,t:a+(b-a)*t
ss=lambda x:np.clip(x,0,1)**2*(3-2*np.clip(x,0,1))
SOLE=dict(man=.041,woman=.037)
R_BAR,R_DB=.0142,.0165
class Lift:
    def __init__(s,b,who,n,seed):
        s.b,s.who,s.n=b,who,n; s.t=np.arange(n)/FPS; s.seed=seed; s.k=b.stature/1.78; s.sole=SOLE[who]
        s.gbar={i:b.hands[i].grip(R_BAR) for i in S} if not hasattr(b,'gbar') else b.gbar; b.gbar=s.gbar
        s.gdb={i:b.hands[i].grip(R_DB) for i in S} if not hasattr(b,'gdb') else b.gdb; b.gdb=s.gdb
        s.hy=(b.J['upperleg01.L'][1]); s.ay=b.J['foot.L'][1]+s.sole; s.hx=b.J['upperleg01.L'][0]
        s.armlen=b.lu['L']+b.lf['L']; s.swayx=noise(n,seed,3,.004); s.swayz=noise(n,seed+1,4,.004); s.hn=[noise(n,seed+2+i,5,rad(a)) for i,a in enumerate((1.4,2.2,1.0))]
        s.brk=blinks(n,seed)
    def foot(s,i,x,z,out,pitch=0.,lift=0.):
        """flat foot at ankle (x,z), toes turned out; pitch raises the heel about the ball of the foot"""
        b=s.b; sg=1 if i=='L' else -1; f=b.footfwd[i]; yaw=np.arctan2(f[0],f[2]); Y=ry(sg*out-yaw); J=b.J
        r=J[f'foot.{i}']-J[f'toe.{i}']; ball=np.array([x,0,z])-Y@(r*[1,0,1]); ball[1]=J[f'toe.{i}'][1]+s.sole+lift
        ax=Y@rot(Y_,yaw)@X_; D=rot(ax,pitch)@Y; return ball+D@r,D,Y,nrm(Y@f)
    def feet(s,p,F):
        for i in S:
            a,D,Dt,fwd=F[i][:4]; pole=F[i][4] if len(F[i])>4 else fwd; p.leg(i,a,D,pole); p.bone(f'toe.{i}',Dt)
    def face(s,p,f,look,jaw=0):
        b=s.b; H=p.D['head']; blink=s.brk[f]
        for i in S:
            e=p.P['head']+H@(b.J['eye.'+i]-b.J['head']); d=H.T@nrm(look-e); y=np.clip(np.arctan2(d[0],d[2]),-.45,.45); x=np.clip(-np.arcsin(d[1]),-.35,.35)
            p.bone('eye.'+i,H@ry(y)@rx(x)); p.bone('orbicularis03.'+i,H@rx(np.clip(x,-.2,.3)*.6+rad(3.5)+blink*rad(21))); p.bone('orbicularis04.'+i,H@rx(np.clip(x,-.2,.2)*.3-blink*rad(4)))
        p.bone('jaw',H@rx(jaw))
    def neckD(s,pitch,f,k=1.): return ry(s.hn[1][f]*k)@rx(pitch+s.hn[0][f]*k)@rz(s.hn[2][f]*k)
def smin(a,b,k=140.): return -np.logaddexp(-k*a,-k*b)/k
def fitlegs(L,p,ft,cap=.9925):
    """how far the hips must drop so both legs reach their feet without locking"""
    b=L.b; d=0
    for i in S:
        h=p.P['pelvis.'+i]+p.D['pelvis.'+i]@(b.J['upperleg01.'+i]-b.J['pelvis.'+i]); a=ft[i][0]; m=(b.lt[i]+b.ls[i])*cap; top=a[1]+np.sqrt(m*m-(h[0]-a[0])**2-(h[2]-a[2])**2); d=min(d,smin(h[1],top)-h[1])
    return d
def blinks(n,seed):
    r=np.random.default_rng(seed+99); y=np.zeros(n); t=r.uniform(10,40)
    while t<n-12:
        for j,v in enumerate((.45,1,1,.75,.4,.12)): y[int(t)+j]=max(y[int(t)+j],v)
        t+=r.uniform(55,130)
    return y
def wristhold(p,i,g,w,axis,back,pole):
    h=p.b.hands[i]; c,a,F=g; Dh=frame(axis,back)@frame(a,-h.n).T; p.arm(i,w,Dh,pole)
    for k,R in F.items(): p.bone(k,Dh@R)
def backpoint(b,y,x=.05):
    m=(np.abs(np.abs(b.V[:,0])-x)<.02)&(np.abs(b.V[:,1]-y)<.012); return b.V[m][:,2].min()
# ------------------------------------------------------------------ back squat
def squat(b,who):
    L=Lift(b,who,int(8.4*FPS),11); n=L.n; k=L.k; J=b.J; m=who=='man'
    d=curve([(0,0),(.45,0),(.75,.05),(1.5,.55),(2.1,.93),(2.35,1),(2.5,.985),(2.85,.70),(3.2,.40),(3.5,.21),(3.85,.03),(4.05,-.012),(4.3,0),
             (4.75,0),(5.05,.05),(5.8,.56),(6.4,.94),(6.62,1),(6.8,.985),(7.2,.72),(7.62,.44),(7.95,.24),(8.2,.03),(8.4,0)],n,.045)
    v=np.gradient(d)*FPS; up=np.clip(-v,0,1.2)
    br=curve([(0,.55),(.4,1),(2.4,.95),(3.2,.7),(3.8,.12),(4.15,.05),(4.65,1),(6.7,.95),(7.6,.7),(8.2,.15),(8.4,.55)],n,.08)
    sx=.185*k*(1 if m else .95); out=rad(24); mid=.055*k; yb=J['neck01'][1]-.052*k; anc=np.array([0,yb,backpoint(b,yb)-R_BAR-.007])
    ky=b.ls['L']*np.cos(rad(26))+L.ay; H0=np.sqrt((b.lt['L']+b.ls['L'])**2*.9965**2-(sx-L.hx)**2)+L.ay-.004; Hb=ky-.012; F=[]
    ft={i:L.foot(i,(1 if i=='L' else -1)*sx,0,out) for i in S}; P=[]
    for f in range(n):
        q=d[f]; lean=rad(3+34*ss(q*1.02)**.85+4.5*up[f]*q*(1-q)*2)          # the chest dips a little as the hips drive up
        wink=rad(5)*ss((q-.8)/.2); p=Pose(b); Dp=rx(lean+rad(5)*(1-q)-wink)@ry(L.hn[1][f]*.25)@rz(L.hn[2][f]*.35); lo=rx(lean-rad(1)); upb=rx(lean-rad(6)-rad(1.6)*br[f])@ry(-L.hn[1][f]*.2)
        head=L.neckD(lean*.45+rad(2)*q,f,.5); H=lerp(H0,Hb,q)
        pel=np.array([L.swayx[f]*(.4+q),H,0.]); 
        for _ in range(2):
            p=Pose(b); p.torso(pel,Dp,lo,upb,head); bar=p.P['spine01']+p.D['spine01']@(anc-J['spine01']); pel[2]+=mid+L.swayz[f]*.8-bar[2]; pel[1]+=fitlegs(L,p,ft)
        p=Pose(b); p.torso(pel,Dp,lo,upb,head); bar=p.P['spine01']+p.D['spine01']@(anc-J['spine01'])
        ft2={i:(*ft[i][:4],ry((1 if i=='L' else -1)*(-rad(5)*up[f]*q*(1-q)*2+rad(3)*q))@ft[i][3]) for i in S}; L.feet(p,ft2)
        tilt=rz(L.hn[2][f]*.35)
        for i in S:
            sg=1 if i=='L' else -1; p.shoulder(i,.13+.02*br[f],-.24); at=bar+tilt@np.array([sg*(J['upperarm01.L'][0]+.175*k),0,0])
            p.hold(i,L.gbar[i],at,tilt@(-sg*X_),p.D['spine01']@nrm(np.array([sg*.10,-.62,-1])),p.D['spine01']@np.array([sg*.12,-1,-.30]))
        L.face(p,f,np.array([0,1.45*k-.35*q*k,4.]),rad(2+5*(1-br[f])*min(1,up[f]*2))); p.finish(); p.bar=bar; P.append(p)
    fl=.30+.0*d; return dict(P=P,breath=br,flexL=fl,flexR=fl,grip='bar',phase=d)
def limb(p,bar,k):
    """gap between the bar and the front of the shin and thigh, at the bar's own height (metres; 9 = the bar is not beside that limb)"""
    o=[]
    for a,c,r in(('foot.L','lowerleg01.L',.047),('lowerleg01.L','upperleg01.L',.068)):
        A,C=p.P[a],p.P[c]; t=(bar[1]-A[1])/(C[1]-A[1]) if abs(C[1]-A[1])>1e-3 else -1
        o.append((bar[2]-(A[2]+t*(C[2]-A[2])))*abs(C[1]-A[1])/np.hypot(C[1]-A[1],C[2]-A[2])-r*k-R_BAR if 0<=t<=1 else 9)
    return o
# ------------------------------------------------------------------ deadlift
def deadlift(b,who):
    TH=PchipInterpolator([0,.2,.42,.65,.85,1],[1,1.0,.93,.52,.13,0]); HF=PchipInterpolator([0,.2,.40,.65,.85,1],[0,.46,.86,.955,.99,1]); DZ=PchipInterpolator([0,.35,.62,.85,1],[.030,.042,.005,-.075,-.105]); KO=lambda q:rad(1)*(1-ss(q/.5))
    L=Lift(b,who,int(8.8*FPS),23); n=L.n; k=L.k; J=b.J; m=who=='man'
    s_=curve([(0,0),(.55,0),(.75,.012),(1.05,.16),(1.35,.36),(1.65,.60),(1.95,.86),(2.2,.985),(2.35,1.0),(2.75,1),(3.0,.955),(3.4,.66),(3.75,.33),(4.05,.06),(4.17,0),
               (4.75,0),(4.95,.012),(5.28,.15),(5.62,.34),(5.98,.57),(6.32,.84),(6.6,.985),(6.78,1),(7.2,1),(7.45,.955),(7.85,.66),(8.2,.33),(8.5,.06),(8.63,0),(8.8,0)],n,.035)
    v=np.gradient(s_)*FPS; upv=np.clip(v,0,1.2)
    br=curve([(0,.7),(.4,1),(1.9,.92),(2.4,.3),(2.8,.75),(4.1,.6),(4.3,.1),(4.65,1),(6.3,.92),(6.9,.25),(7.2,.75),(8.5,.6),(8.8,.7)],n,.08)
    sx=(.135 if m else .115)*k; out=rad(13 if m else 9); zb=.114*k; gx=J['upperarm01.L'][0]*(1.46 if m else 1.66)+.012; rp=.225
    H0=np.sqrt((b.lt['L']+b.ls['L'])**2*.9972**2-(sx-L.hx)**2)+L.ay-.003; ft={i:L.foot(i,(1 if i=='L' else -1)*sx,0,out) for i in S}
    th0=rad(62 if m else 61); P=[]; g=L.gbar; hc=(J['upperleg01.L']+J['upperleg01.R'])/2
    ext=np.zeros(n)
    def pose(q,f,H,rise=0.):
        lean=th0*float(TH(q))-rad(1.5)*ss((q-.85)/.15); prot=.22*(1-ss((q-.55)/.4)); dz=float(DZ(q))*k+ext[f]
        Dp=rx(lean-rad(2)*(1-q))@rz(L.hn[2][f]*.2*q); lo=rx(lean-rad(3)*(1-q)); up_=rx(lean-rad(5)-rad(1.5)*br[f]); head=L.neckD(lean*.62,f,.5)
        pel=np.array([L.swayx[f]*q,H,0.])
        for _ in range(2):
            p=Pose(b); p.torso(pel,Dp,lo,up_,head); [p.shoulder(i,-.05,prot*.8-.10) for i in S]; sh=(p.P['upperarm01.L']+p.P['upperarm01.R'])/2; pel[2]+=zb+dz-sh[2]
        p=Pose(b); p.torso(pel,Dp,lo,up_,head); [p.shoulder(i,-.05,prot*.8-.10) for i in S]; sh=(p.P['upperarm01.L']+p.P['upperarm01.R'])/2
        c=g['L'][0]-J['wrist.L']; hand=c@b.hands['L'].d; dh=np.sqrt(max((L.armlen*.9955+hand-.0112)**2-(gx-p.P['upperarm01.L'][0])**2-(sh[2]-zb)**2,0)); return p,np.array([L.swayx[f]*q*.5,sh[1]-dh,zb])
    lo_,hi_=.3,.9                                                   # hip height that puts the plates on the floor
    for _ in range(40):
        mid=(lo_+hi_)/2; lo_,hi_=(mid,hi_) if pose(0,0,mid)[1][1]<rp else (lo_,mid)
    Hs=lo_; clr=[]; arm_=[]
    for f in range(0,n,2):
        for _ in range(10):
            q=np.clip(s_[f],0,1); H=lerp(Hs,H0,float(HF(q))); p,bar=pose(q,f,H); p,bar=pose(q,f,H+fitlegs(L,p,ft)); bar[1]=max(bar[1],rp); L.feet(p,{i:(*ft[i][:4],ry((1 if i=='L' else -1)*KO(q))@ft[i][3]) for i in S}); c=min(limb(p,bar,k))
            if c>.002: break
            ext[f]-=(.004-c)*.8
        if f+1<n: ext[f+1]=ext[f]
    from scipy.ndimage import minimum_filter1d; ext[:]=gaussian_filter1d(minimum_filter1d(ext,7,mode='wrap'),4,mode='wrap')
    import os; fx=f'cache/{who}_dl.npy'
    if os.path.exists(fx): ext+=np.load(fx)                          # what the real skin still needs (h/barfix.py)
    lo_,hi_=.3,.9                                                   # the hips moved back for the bar: settle the start height again
    for _ in range(40):
        mid=(lo_+hi_)/2; lo_,hi_=(mid,hi_) if pose(0,0,mid)[1][1]<rp else (lo_,mid)
    Hs=lo_
    for f in range(n):
        q=s_[f]; q=np.clip(q,0,1); H=lerp(Hs,H0,float(HF(q))); p,bar=pose(q,f,H); p,bar=pose(q,f,H+fitlegs(L,p,ft)); bar[1]=max(bar[1],rp); L.feet(p,{i:(*ft[i][:4],ry((1 if i=='L' else -1)*KO(q))@ft[i][3]) for i in S})
        for i in S:
            sg=1 if i=='L' else -1; p.hold(i,g[i],bar+np.array([sg*gx,0,0]),-sg*X_,nrm(np.array([0,.12,1.])),np.array([sg*.55,0,-1]))
        clr.append(limb(p,bar,k)); W_,E_,K_=p.P['wrist.L'],p.P['lowerarm01.L'],p.P['lowerleg01.L']; t_=np.clip((K_-W_)@(E_-W_)/((E_-W_)@(E_-W_)),0,1); arm_.append(np.linalg.norm(K_-W_-t_*(E_-W_)))
        L.face(p,f,np.array([0,lerp(.25,1.5*k,ss(q)),lerp(2.4,4.,q)]),rad(1.5+4*(1-br[f])*(upv[f]>.1))); p.finish(); p.bar=bar; P.append(p)
    CL=np.array(clr); print('   clearance by frame (shin, thigh) cm',[(i,*np.round(np.where(CL[i]>1,np.nan,CL[i])*100,1)) for i in range(0,75,6)]); print('   forearm to knee centre, min cm',round(min(arm_)*100,1)); print(who,'deadlift hip start',round(Hs,3),'stand',round(H0,3),'knee-bar clearance',np.round(np.min(clr,0),3),'bar top',round(max(p.bar[1] for p in P),3))
    fl=np.full(n,.22); return dict(P=P,breath=br,flexL=fl,flexR=fl,grip='bar',phase=s_)
# ------------------------------------------------------------------ alternating curl
def curl(b,who):
    L=Lift(b,who,int(8.0*FPS),37); n=L.n; k=L.k; J=b.J; m=who=='man'
    one=lambda t0,e=0:[(t0,0),(t0+.12,.01),(t0+.42,.30),(t0+.72,.66),(t0+.98+e,.93),(t0+1.2+e,1),(t0+1.38+e,.995),(t0+1.75+e,.80),(t0+2.2+e,.46),(t0+2.6+e,.16),(t0+2.95+e,.012),(t0+3.15+e,0)]
    cu=dict(L=curve(one(.25),n,.05)+curve(one(4.25,.08),n,.05),R=curve(one(2.3),n,.05)+np.roll(curve(one(2.3,.05),n,.05),4*FPS))
    cu={i:np.clip(c,-.01,1.0) for i,c in cu.items()}; vel={i:np.gradient(cu[i])*FPS for i in S}
    br=.45+.4*np.sin(2*np.pi*(L.t/4.0-.30))+.12*np.sin(2*np.pi*L.t/2.0); sx=.13*k; out=rad(10); ft={i:L.foot(i,(1 if i=='L' else -1)*sx,(.01 if i=='L' else -.01),out) for i in S}
    H0=np.sqrt((b.lt['L']+b.ls['L'])**2*.9962**2-(sx-L.hx)**2)+L.ay-.004; P=[]; el={}
    bal=lag(cu['L']-cu['R'],.12)
    for f in range(n):
        work=np.clip(vel['L'][f],0,1)+np.clip(vel['R'][f],0,1); back=rad(1.2+2.2*lagv(work)); p=Pose(b); w=bal[f]
        Dp=rx(rad(4)-back*.4)@rz(w*rad(1.0))@ry(-w*rad(1.4)); lo=rx(-back*.3)@rz(w*rad(-.4))@ry(-w*rad(1.0)); up_=rx(-back-rad(1.5)*br[f])@rz(-w*rad(1.6))@ry(w*rad(2.6))
        glance=w*rad(7)*0+L.hn[1][f]; head=ry(glance)@rx(rad(4)+L.hn[0][f])@rz(L.hn[2][f]); pel=np.array([L.swayx[f]*1.3-w*.010,H0-abs(w)*.001,-.004+L.swayz[f]*1.3+back*.12]); p.torso(pel,Dp,lo,up_,head); L.feet(p,ft)
        for i in S:
            sg=1 if i=='L' else -1; q=cu[i][f]; p.shoulder(i,-.03+.05*q+.02*br[f],-.12+.06*q); A=p.P['upperarm01.'+i]
            sw=lag_cache(L,'sw'+i,lambda:lag(cu[i],.10))[f]; ab=rad(12-4*q) ; fx=rad(-2+15*ss(sw)**1.5+3.5*np.clip(-vel[i][f],0,1)*0); u=ry(-sg*rad(8))@rz(sg*ab)@rx(-fx)@(-Y_); E=A+u*b.lu[i]
            phi=rad(11+124*q); sup=rad(4+90*ss(q/.55)); f0=rz(sg*rad(5+3*q))@rx(-(phi+fx*.5)); fd=f0@(-Y_)
            T=f0@rot(-Y_,-sg*sup*1.0); ax=T@Z_; bk=T@(sg*X_); cock=rad(6-10*q); r=rot(np.cross(fd,bk) if 1 else X_,-cock); wristhold(p,i,L.gdb[i],E+fd*b.lf[i],r@ax,r@bk,np.array([sg*.12,-.25,-1]))
            el.setdefault(i,[]).append(p.elbow)
        L.face(p,f,np.array([0,1.42*k,4.]),rad(1.5+4*max(0,work-.4))); p.finish(); P.append(p)
    fl={i:ss((np.pi-np.array(el[i])-.3)/1.8)*1.0+.1 for i in S}; return dict(cu=cu,P=P,breath=br,flexL=fl['L'],flexR=fl['R'],grip='db',phase=cu['L'])
def lagv(x): return min(1,x)
_c={}
def lag_cache(L,k,fn):
    key=(id(L),k); 
    if key not in _c: _c[key]=fn()
    return _c[key]
# ------------------------------------------------------------------ standing dumbbell press
def press(b,who):
    L=Lift(b,who,int(7.6*FPS),53); n=L.n; k=L.k; J=b.J; m=who=='man'
    q_=curve([(0,0),(.35,0),(.5,.02),(.78,.24),(1.05,.46),(1.4,.70),(1.7,.93),(1.95,1),(2.2,1),(2.45,.95),(2.95,.60),(3.4,.22),(3.72,.01),(3.85,-.012),(4.1,0),
             (4.25,.02),(4.55,.23),(4.88,.43),(5.32,.66),(5.68,.92),(5.95,1),(6.22,1),(6.48,.95),(7.0,.58),(7.4,.18),(7.6,0)],n,.045); v=np.gradient(q_)*FPS; upv=lag(np.clip(v,0,1),.08)
    br=curve([(0,.8),(.35,1),(1.2,.8),(1.9,.15),(2.4,.3),(3.8,.95),(4.15,1),(5.1,.8),(5.9,.1),(6.4,.3),(7.6,.8)],n,.08)
    sx=.15*k; ft={i:L.foot(i,(1 if i=='L' else -1)*sx,(.025 if i=='L' else -.025),rad(10)) for i in S}; H0=np.sqrt((b.lt['L']+b.ls['L'])**2*.9962**2-(sx-L.hx)**2-.025**2)+L.ay-.004; P=[]
    tr=noise(n,5,38,.0010); qi=dict(L=lag(q_,.012),R=lag(q_,.045)); T1=(b.lu['L']+b.lf['L'])
    for f in range(n):
        q=q_[f]; back=rad(2+4.0*upv[f]); dip=.0035*upv[f]; p=Pose(b); Dp=rx(rad(5)-back*.5)@rz(L.hn[2][f]*.3); lo=rx(-back*.4); up_=rx(-back-rad(1.5)*br[f]+rad(2)*q)@rz(L.hn[2][f]*.3)
        head=L.neckD(-back*.5-rad(3)*upv[f]+rad(2),f,.55); pel=np.array([L.swayx[f],H0-dip,.004+L.swayz[f]+back*.13]); p.torso(pel,Dp,lo,up_,head); L.feet(p,ft)
        for i in S:
            sg=1 if i=='L' else -1; q=qi[i][f]; e=ss(q); p.shoulder(i,.05+.36*e,-.16+.10*e); A0=p.P['spine01']+p.D['spine01']@(J['upperarm01.'+i]-J['spine01'])
            lo_=np.array([sg*(.135*k),.045*k,.085*k]); hi_=np.array([sg*(-.035*k),(T1*.985+.075*k)+.058*k,.005]); at=A0+lerp(lo_,hi_,q)+np.array([sg*.125*k*np.sin(np.pi*np.clip(q,0,1)**.85),0,-.012*np.sin(np.pi*np.clip(q,0,1))])+np.array([tr[f],-tr[f],0])*min(1,upv[f]*1.6)
            tw=rad(24)*(1-e); ax=ry(sg*tw)@rz(sg*rad(6)*(1-e)-sg*rad(3)*e)@(-sg*X_); bk=ry(sg*tw)@nrm(np.array([sg*.05,-.22+.12*e,-1]))
            p.hold(i,L.gdb[i],at,ax,bk,np.array([sg*lerp(.55,.9,e),-1.+.55*e,lerp(.30,-.05,e)]))
        L.face(p,f,np.array([0,1.5*k,4.]),rad(1.5+6*upv[f]*(1-br[f]))); p.finish(); P.append(p)
    fl=.35+.35*(1-ss(q_)); return dict(P=P,breath=br,flexL=fl,flexR=fl,grip='db',phase=q_)
# ------------------------------------------------------------------ reverse lunge
def lunge(b,who):
    L=Lift(b,who,int(8.0*FPS),71); n=L.n; k=L.k; J=b.J; h=n//2; sx=.095*k; stp=.93*k*(1 if who=='man' else .97); P=[]
    per=lambda keys:curve(keys,h,.04)
    back=per([(0,0),(.30,0),(.45,.10),(.72,.62),(.95,.96),(1.08,1),(2.18,1),(2.32,.95),(2.62,.55),(2.9,.10),(3.05,0),(4,0)]); lift=per([(0,0),(.28,0),(.45,.5),(.68,1),(.92,.35),(1.06,0),(2.14,0),(2.32,.25),(2.62,1),(2.88,.45),(3.06,0),(4,0)])
    dep=per([(0,0),(.35,.01),(.8,.10),(1.08,.30),(1.45,.78),(1.70,.98),(1.80,1),(1.88,.985),(2.1,.72),(2.4,.32),(2.7,.10),(3.05,.01),(4,0)]); pit=per([(0,0),(.26,0),(.42,.42),(.7,.55),(1.05,.72),(1.45,.93),(1.8,1),(2.15,.85),(2.4,.70),(2.7,.28),(2.95,.04),(3.08,0),(4,0)])
    br_=per([(0,.5),(.35,.9),(1.7,1),(2.3,.55),(2.8,.1),(3.4,.45),(4,.5)]); lat=per([(0,0),(.3,.75),(.7,1),(1.3,.60),(2.1,.65),(2.6,1),(3.0,.55),(3.5,.05),(4,0)]); pz=per([(0,0),(.4,.03),(.8,.20),(1.1,.35),(1.7,.445),(2.0,.43),(2.4,.27),(2.8,.08),(3.1,.005),(4,0)])
    H0=np.sqrt((b.lt['L']+b.ls['L'])**2*.9960**2-(sx-L.hx)**2)+L.ay-.004; pelx,pelz,pely=np.zeros(n),np.zeros(n),np.zeros(n)
    kn=b.ls['L']+L.ay; Hb=H0-.452*k
    for f in range(n):
        g=f%h; sg=1 if f<h else -1; pelx[f]=sg*lat[g]*.052*k*-1; pelz[f]=-pz[g]*stp; pely[f]=lerp(H0,Hb,dep[g])
    armz=lag(pelz,.16); army=np.gradient(np.gradient(lag(pely,.05)))*FPS*FPS; armx=lag(pelx,.14); lagz=armz-pelz; lagx=armx-pelx
    for f in range(n):
        g=f%h; bk_='L' if f<h else 'R'; fr='R' if bk_=='L' else 'L'; sg=1 if bk_=='L' else -1; q=dep[g]; lean=rad(2+10*ss(q)+5*np.clip(np.gradient(back)[g]*FPS,-1,1)*.5); p=Pose(b)
        drop=sg*rad(3.2)*lat[g]*(1-q)*(lift[g]>.05)*lift[g]; Dp=ry(sg*rad(7)*pz[g]/.445)@rx(lean*.75+rad(4))@rz(-drop); lo=ry(sg*rad(3)*pz[g]/.445)@rx(lean*.9)@rz(-drop*.3); up_=ry(-sg*rad(2.5)*pz[g]/.445)@rx(lean-rad(3)-rad(1.5)*br_[g])@rz(drop*.35)
        head=L.neckD(lean*.35+rad(3)*q,f,.6); pel=np.array([pelx[f]+L.swayx[f]*.5,pely[f],pelz[f]+.004+L.swayz[f]*.5]); p.torso(pel,Dp,lo,up_,head)
        F={fr:L.foot(fr,-sg*sx,0,rad(6)),bk_:L.foot(bk_,sg*sx*(1+.14*pz[g]),-stp*back[g],rad(6)*(1-back[g])+rad(1),rad(60)*pit[g],.085*k*lift[g])}
        a,D,Dt,fw=F[bk_]; toeb=rot(np.cross(Y_,fw),rad(14)*lift[g])@Dt; F[bk_]=(a,D,toeb,fw,fw+np.array([sg*.02,-.0,0])); pel[1]+=fitlegs(L,p,F); p=Pose(b); p.torso(pel,Dp,lo,up_,head); L.feet(p,F)
        for i in S:
            s2=1 if i=='L' else -1; p.shoulder(i,-.07+.02*br_[g],-.10); A=p.P['upperarm01.'+i]; c=L.gdb[i][0]-J['wrist.'+i]; hang=(L.armlen*.985+c@b.hands[i].d)
            dv=nrm(np.array([s2*.135+np.clip(lagx[f]*1.2,-.1,.1),-1,.02+np.clip(lagz[f]*1.5,-.16,.16)])); at=A+dv*hang*(1-.004*np.clip(army[f],-2,2)*0); T=swing(-Y_,dv); yaw=ry(-s2*rad(10))
            p.hold(i,L.gdb[i],at,T@yaw@Z_,T@yaw@(s2*X_),np.array([s2*.35,0,-1]))
        L.face(p,f,np.array([0,1.45*k-.25*q*k,4.]),rad(1.5+4*(1-br_[g])*(np.gradient(dep)[g]<-.01))); p.finish(); p.knee=p.P[f'lowerleg01.{bk_}'][1]; P.append(p)
    print(who,'lunge lowest rear knee',round(min(p.knee for p in P),3)); fl=np.full(n,.22); return dict(P=P,breath=np.tile(br_,2),flexL=fl,flexR=fl,grip='db',phase=np.tile(dep,2))
LIFTS=dict(squat=squat,deadlift=deadlift,curl=curl,press=press,lunge=lunge)
if __name__=='__main__':
    import time
    for who in('man','woman'):
        b=Body(f'out/{who}_rest.npz'); print(who,'thigh',round(b.lt['L'],3),'shin',round(b.ls['L'],3),'arm',round(b.lu['L'],3),round(b.lf['L'],3))
        for k,fn in LIFTS.items():
            t=time.time(); r=fn(b,who); miss=max(p.miss for p in r['P']); W=np.array([[p.P[j] for j in('wrist.L','lowerarm01.L','lowerleg01.L','upperleg01.L','head')] for p in r['P']]); a=np.diff(np.vstack([W,W[:2]]),2,axis=0)*FPS*FPS
            print(f'  {k:9s} {len(r["P"])}f {time.time()-t:.1f}s reach miss {miss:.4f} peak accel',np.round(np.linalg.norm(a,axis=2).max(0),1))
