"""Motion engine: turns a lift (feet, hips, trunk, bar path) into joint rotations with IK,
then layers what makes a person look alive: breathing, sway, gaze, blinks, timing."""
import numpy as np
from scipy.interpolate import PchipInterpolator
from scipy.ndimage import gaussian_filter1d
from scipy.optimize import least_squares
FPS=30
nrm=lambda v:v/np.linalg.norm(v)
def rot(ax,a):
    ax=nrm(np.asarray(ax,float)); K=np.array([[0,-ax[2],ax[1]],[ax[2],0,-ax[0]],[-ax[1],ax[0],0]]); return np.eye(3)+np.sin(a)*K+(1-np.cos(a))*K@K
X_,Y_,Z_=np.eye(3)
def rx(a):return rot(X_,a)
def ry(a):return rot(Y_,a)
def rz(a):return rot(Z_,a)
def swing(a,b):
    a,b=nrm(a),nrm(b); c=np.cross(a,b); s=np.linalg.norm(c); d=a@b
    if s<1e-9: return np.eye(3)
    return rot(c,np.arctan2(s,d))
def frame(d,h):
    d=nrm(d); h=nrm(h-d*(h@d)); return np.stack([d,h,np.cross(d,h)],1)
def twist_angle(R,ax):
    """rotation of R about ax (swing-twist)"""
    v=np.array([R[2,1]-R[1,2],R[0,2]-R[2,0],R[1,0]-R[0,1]]); w=np.sqrt(max(0,1+np.trace(R)))/2
    if w<1e-6: return np.pi
    return 2*np.arctan2((v/(4*w))@ax,w)
def rotlog(R):
    c=np.clip((np.trace(R)-1)/2,-1,1); a=np.arccos(c)
    if a<1e-7: return np.zeros(3)
    return a/(2*np.sin(a))*np.array([R[2,1]-R[1,2],R[0,2]-R[2,0],R[1,0]-R[0,1]])
def rotexp(v):
    a=np.linalg.norm(v); return np.eye(3) if a<1e-9 else rot(v,a)
S=('L','R')
class Body:
    """rest skeleton in glTF axes: +x = the lifter's left, +y up, +z forward"""
    def __init__(s,npz):
        d=np.load(npz); c=lambda v:np.stack([v[...,0],v[...,2],-v[...,1]],-1)
        s.names=[str(n) for n in d['names']]; s.J=dict(zip(s.names,c(d['J']))); s.tail=dict(zip(s.names,c(d['tails']))); s.par={n:(s.names[p] if p>=0 else None) for n,p in zip(s.names,d['parent'])}
        s.order=[]; 
        def add(n): s.order.append(n); [add(k) for k in s.names if s.par[k]==n]
        [add(n) for n in s.names if s.par[n] is None]
        J=s.J; s.lt={i:np.linalg.norm(J[f'lowerleg01.{i}']-J[f'upperleg01.{i}']) for i in S}; s.ls={i:np.linalg.norm(J[f'foot.{i}']-J[f'lowerleg01.{i}']) for i in S}
        s.lu={i:np.linalg.norm(J[f'lowerarm01.{i}']-J[f'upperarm01.{i}']) for i in S}; s.lf={i:np.linalg.norm(J[f'wrist.{i}']-J[f'lowerarm01.{i}']) for i in S}
        s.V=c(d['V']); s.W=d['W']; s.stature=s.V[:,1].max()
        s.hinge={}
        for i in S:
            u=J[f'lowerarm01.{i}']-J[f'upperarm01.{i}']; f=J[f'wrist.{i}']-J[f'lowerarm01.{i}']; s.hinge['arm'+i]=nrm(np.cross(u,f))      # flexion = + about this axis
            t=J[f'lowerleg01.{i}']-J[f'upperleg01.{i}']; h=J[f'foot.{i}']-J[f'lowerleg01.{i}']
            toe=J[f'toe.{i}']-J[f'foot.{i}']; toe[1]=0; s.hinge['leg'+i]=nrm(np.cross(Y_,nrm(toe))); s.footfwd=s.__dict__.get('footfwd',{}); s.footfwd[i]=nrm(toe)
        s.hands={i:Hand(s,i) for i in S}
class Hand:
    """where a closed hand holds a handle, and the finger angles that close it"""
    def __init__(h,b,i):
        J=b.J; h.i=i; h.b=b; w=J[f'wrist.{i}']; mcp=[J[f'finger{k}-1.{i}'] for k in(2,3,4,5)]; h.k=nrm(mcp[0]-mcp[3])      # toward the thumb side
        d=nrm(np.mean(mcp,0)-w); n=np.cross(d,h.k)*(1 if i=='L' else -1); h.d=nrm(d-h.k*(d@h.k)); h.n=nrm(n)
        thumb=J[f'finger1-3.{i}']-np.mean(mcp,0); 
        if thumb@h.n<0: h.n=-h.n                                      # palm side
        h.mcp=np.array(mcp)
    def grip(h,r):
        """handle radius r: axis through c along a (rest space), and finger deltas"""
        b,i=h.b,h.i; a=nrm(h.k*.97-h.d*.18)          # slightly oblique, as a bar lies in the hand
        c=h.mcp.mean(0)-h.d*.006+h.n*(r+.0145)
        D={}
        for k in(2,3,4,5):
            P=[b.J[f'finger{k}-{q}.{i}'] for q in(1,2,3)]+[b.tail[f'finger{k}-3.{i}']]; ax=nrm(a-h.d*(a@h.d)*.6); sg=np.sign(np.cross(ax,h.d)@h.n) or 1; ax=ax*sg
            t=r+(.0088 if k<5 else .0078)
            def pts(q):
                R=np.eye(3); p=P[0]; out=[p]; Rs=[]
                for j in range(3): R=rot(ax,q[j])@R; Rs.append(R); p=p+R@(P[j+1]-P[j]); out.append(p)
                return np.array(out),Rs
            def dist(p): v=p-c; return np.linalg.norm(v-a*(v@a))
            def cost(q):
                p,_=pts(q); e=[dist((p[j]+p[j+1])/2)-t for j in range(3)]; e+= [(dist(p[3])-t)*1.0]
                return np.r_[np.array(e)*100,(q-np.array([1.0,1.35,.85]))*.12]
            q=least_squares(cost,[.8,1.2,.8],bounds=([-.2,0,0],[1.65,1.95,1.45])).x; _,Rs=pts(q)
            for j in range(3): D[f'finger{k}-{j+1}.{i}']=Rs[j]
        P=[b.J[f'finger1-{q}.{i}'] for q in(1,2,3)]+[b.tail[f'finger1-3.{i}']]; t=r+.0098
        def tp(q):
            R=np.eye(3); p=P[0]; out=[p]; Rs=[]
            for j in range(3): R=rotexp(q[3*j:3*j+3]) @R; Rs.append(R); p=p+R@(P[j+1]-P[j]); out.append(p)
            return np.array(out),Rs
        goal=c+nrm(h.d*.80+h.n*.62)*(t+.008)+a*.012   # the thumb lies over the index and middle fingers
        def cost(q):
            p,_=tp(q); g=lambda x:np.linalg.norm((x-c)-a*((x-c)@a))
            return np.r_[(p[3]-goal)*60,(g((p[2]+p[3])/2)-t-.004)*60,(g(p[2])-t)*60,min(0,g((p[1]+p[2])/2)-t)*80,q*np.r_[[.35]*3,[.5]*3,[.5]*3]]
        q=least_squares(cost,np.zeros(9)).x; _,Rs=tp(q)
        for j in range(3): D[f'finger1-{j+1}.{i}']=Rs[j]
        return c,a,D
class Pose:
    def __init__(s,b): s.b=b; s.D={}; s.P={}
    def bone(s,n,D=None):
        b=s.b; p=b.par[n]
        if p: s.P[n]=s.P[p]+s.D[p]@(b.J[n]-b.J[p]); s.D[n]=s.D[p] if D is None else D
    def torso(s,pelvis,Dp,lower,upper,head):
        """pelvis: midpoint of the hip joints. Dp pelvis rotation, lower/upper: rotation of the lumbar and thoracic spine tops, head rotation (world)"""
        b=s.b; hc=(b.J['upperleg01.L']+b.J['upperleg01.R'])/2; s.D['root']=Dp; s.P['root']=pelvis+Dp@(b.J['root']-hc)
        a,bb,c=rotlog(Dp),rotlog(lower@Dp.T),rotlog(upper@lower.T)
        s.bone('spine05',rotexp(bb*.30)@Dp); s.bone('spine04',rotexp(bb*.65)@Dp); s.bone('spine03',lower); s.bone('spine02',rotexp(c*.5)@lower); s.bone('spine01',upper)
        h=rotlog(head@upper.T); s.bone('neck01',rotexp(h*.18)@upper); s.bone('neck02',rotexp(h*.40)@upper); s.bone('neck03',rotexp(h*.65)@upper); s.bone('head',head)
        for i in S: s.bone('pelvis.'+i)
    def shoulder(s,i,elev=0,prot=0):
        """collarbone and shoulder blade: elev raises, prot brings forward (radians)"""
        sg=1 if i=='L' else -1; U=s.D['spine01']; R=rz(sg*elev)@ry(-sg*prot); s.bone('clavicle.'+i,U@R); s.bone('shoulder01.'+i,U@rz(sg*elev*1.35)@ry(-sg*prot*1.3)); s.bone('upperarm01.'+i)
    def two(s,A,T,l1,l2,pole):
        """two-bone IK: returns the middle joint and the bend axis; never quite locks straight"""
        v=T-A; d=np.linalg.norm(v); m=(l1+l2)*.9985; d2=min(d,m); u=v/d; x=(l1*l1-l2*l2+d2*d2)/(2*d2); h=np.sqrt(max(l1*l1-x*x,0)); p=nrm(pole-u*(pole@u)); return A+u*x+p*h,A+u*d2,d-d2
    def leg(s,i,ankle,Df,pole):
        b=s.b; n=lambda k:f'{k}.{i}'; s.bone(n('upperleg01')); A=s.P[n('upperleg01')]; K,E,miss=s.two(A,ankle,b.lt[i],b.ls[i],pole); s.miss=max(getattr(s,'miss',0),miss)
        ax=nrm(np.cross(K-A,E-K)) if np.linalg.norm(np.cross(nrm(K-A),nrm(E-K)))>.02 else None
        # hinge points to the lifter's left for both legs: the knee bends the shin backward
        side=nrm(np.cross(Y_,nrm(pole*[1,0,1]))); h=side if ax is None else (ax if ax@side>0 else -ax)
        if ax is not None: w=min(1,np.linalg.norm(np.cross(nrm(K-A),nrm(E-K)))/.15); h=nrm(h*w+side*(1-w))
        rt=b.J[n('lowerleg01')]-b.J[n('upperleg01')]; rs=b.J[n('foot')]-b.J[n('lowerleg01')]; hr=b.hinge['leg'+i]
        Dt=frame(K-A,h)@frame(rt,hr).T; Ds=frame(E-K,h)@frame(rs,hr).T
        base=swing(s.D[n('pelvis')]@rt,K-A)@s.D[n('pelvis')]; u=nrm(K-A); tw=twist_angle(Dt@base.T,u)
        s.D[n('upperleg01')]=rot(u,tw*.5)@base; s.bone(n('upperleg02'),Dt); s.bone(n('lowerleg01'),Ds); s.P[n('lowerleg01')]=K
        s.bone(n('lowerleg02'),Ds); s.bone(n('foot'),Df); s.P[n('foot')]=E
        return K
    def arm(s,i,wrist,Dh,pole):
        b=s.b; n=lambda k:f'{k}.{i}'; A=s.P[n('upperarm01')]; Eb,E,miss=s.two(A,wrist,b.lu[i],b.lf[i],pole); s.miss=max(getattr(s,'miss',0),miss)
        c=np.cross(nrm(Eb-A),nrm(E-Eb)); ru=b.J[n('lowerarm01')]-b.J[n('upperarm01')]; rf=b.J[n('wrist')]-b.J[n('lowerarm01')]; hr=b.hinge['arm'+i]
        h=nrm(np.cross(Eb-A,-(pole-nrm(E-A)*(pole@nrm(E-A))))); w=min(1,np.linalg.norm(c)/.15); h=nrm((nrm(c) if np.linalg.norm(c)>1e-5 else h)*w+h*(1-w))
        Du=frame(Eb-A,h)@frame(ru,hr).T; Df=frame(E-Eb,h)@frame(rf,hr).T
        base=swing(s.D[n('shoulder01')]@ru,Eb-A)@s.D[n('shoulder01')]; u=nrm(Eb-A); tw=twist_angle(Du@base.T,u); s.tw=tw
        s.D[n('upperarm01')]=rot(u,tw*.45)@base; s.bone(n('upperarm02'),Du); f=nrm(E-Eb); tf=twist_angle(Dh@Df.T,f)
        s.bone(n('lowerarm01'),rot(f,tf*.22)@Df); s.P[n('lowerarm01')]=Eb; s.bone(n('lowerarm02'),rot(f,tf*.68)@Df); s.bone(n('wrist'),Dh); s.P[n('wrist')]=E
        s.elbow=np.arccos(np.clip(nrm(A-Eb)@nrm(E-Eb),-1,1)); return Eb
    def hold(s,i,g,at,axis,back,pole):
        """put the hand so its handle axis lies on `axis` through `at`; `back` = where the back of the hand looks"""
        h=s.b.hands[i]; c,a,F=g; R0=frame(a,-h.n); R1=frame(axis,back); Dh=R1@R0.T; w=at-Dh@(c-s.b.J['wrist.'+i]); s.arm(i,w,Dh,pole)
        for k,R in F.items(): s.bone(k,Dh@R)
    def finish(s):
        for n in s.b.order:
            if n not in s.D: s.bone(n)
def noise(n,seed,cyc,amp=1.):
    """smooth noise that repeats over the loop: a few low harmonics"""
    r=np.random.default_rng(seed); t=np.arange(n)/n*2*np.pi; o=sum(r.normal()*np.cos(k*t+r.uniform(0,6.28))/(1+.5*abs(k-cyc)) for k in range(max(1,cyc-2),cyc+3)); return amp*o/np.abs(o).max()
def curve(keys,n,sm=.05,loop=True):
    """keys: (time s, value). Monotone between keys, then softened the way muscle softens a start"""
    T=n/FPS; k=[a for a in sorted(keys) if a[0]<T-1e-6]; t=[a for a,_ in k]; v=[b for _,b in k]
    if loop: t=[a-T for a in t]+t+[a+T for a in t]; v=v*3
    y=PchipInterpolator(t,v)(np.arange(n)/FPS); return gaussian_filter1d(y,sm*FPS,mode='wrap')
def lag(x,tau):
    """first-order lag, looped: the part follows the drive a little late"""
    a=1-np.exp(-1/(tau*FPS)); y=np.array(x,float); s=y[-1]*1.0
    for _ in range(3):
        for i in range(len(y)): s=s+a*(x[i]-s); y[i]=s
    return y
