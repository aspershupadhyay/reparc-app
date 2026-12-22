"""Cloth for loose clothes: position-based solver, collides with the moving body, seamless loop. usage: cloth.py man squat,curl"""
import sys,pickle,time; sys.path.insert(0,'h'); from wear import *; import numba as nb
@nb.njit(cache=True,fastmath=True)
def solve(x,v,E,L,B,BL,kb,a,t0,t1,bi,p0,p1,n1,thick,steps,its,dt,g,damp,fr,ta,tl,md):
    n=len(x); xo=np.empty_like(x)
    for s in range(steps):
        u=(s+1)/steps; ub=s/steps
        for i in range(n):
            for c in range(3): xo[i,c]=x[i,c]; x[i,c]+=v[i,c]*dt
            x[i,1]+=g*dt*dt
        for it in range(its):
            for e in range(len(E)):
                i,j=E[e,0],E[e,1]; dx=x[j,0]-x[i,0]; dy=x[j,1]-x[i,1]; dz=x[j,2]-x[i,2]; l=(dx*dx+dy*dy+dz*dz)**.5+1e-9; k=.5*(l-L[e])/l*(.95 if l>L[e] else .35); x[i,0]+=k*dx; x[i,1]+=k*dy; x[i,2]+=k*dz; x[j,0]-=k*dx; x[j,1]-=k*dy; x[j,2]-=k*dz
            for e in range(len(B)):
                i,j=B[e,0],B[e,1]; dx=x[j,0]-x[i,0]; dy=x[j,1]-x[i,1]; dz=x[j,2]-x[i,2]; l=(dx*dx+dy*dy+dz*dz)**.5+1e-9; k=.5*kb*(l-BL[e])/l; x[i,0]+=k*dx; x[i,1]+=k*dy; x[i,2]+=k*dz; x[j,0]-=k*dx; x[j,1]-=k*dy; x[j,2]-=k*dz
            for i in range(n):
                j=ta[i]
                if j>=0:
                    dx=x[j,0]-x[i,0]; dy=x[j,1]-x[i,1]; dz=x[j,2]-x[i,2]; l=(dx*dx+dy*dy+dz*dz)**.5+1e-9
                    if l>tl[i]: k=.6*(l-tl[i])/l; x[i,0]+=k*dx; x[i,1]+=k*dy; x[i,2]+=k*dz
                if a[i]>0:
                    for c in range(3): x[i,c]+=a[i]*(t0[i,c]*(1-u)+t1[i,c]*u-x[i,c])
                q=0.
                for c in range(3): q+=(x[i,c]-(t0[i,c]*(1-u)+t1[i,c]*u))**2
                q=q**.5
                if q>md[i]:
                    for c in range(3): y=t0[i,c]*(1-u)+t1[i,c]*u; x[i,c]=y+(x[i,c]-y)*md[i]/q
                b=bi[i]; d=0.
                for c in range(3): d+=(x[i,c]-(p0[b,c]*(1-u)+p1[b,c]*u))*n1[b,c]
                if d<thick:
                    q=thick-d
                    if q>.02: q=.02
                    for c in range(3): x[i,c]+=q*n1[b,c]
        for i in range(n):
            b=bi[i]; d=0.; m=0.
            for c in range(3): d+=(x[i,c]-(p0[b,c]*(1-u)+p1[b,c]*u))*n1[b,c]
            if d<thick*1.25:
                w=0.; r0=x[i,0]-xo[i,0]-(p1[b,0]-p0[b,0])/steps; r1=x[i,1]-xo[i,1]-(p1[b,1]-p0[b,1])/steps; r2=x[i,2]-xo[i,2]-(p1[b,2]-p0[b,2])/steps; w=r0*n1[b,0]+r1*n1[b,1]+r2*n1[b,2]; x[i,0]-=fr*(r0-w*n1[b,0]); x[i,1]-=fr*(r1-w*n1[b,1]); x[i,2]-=fr*(r2-w*n1[b,2])
            for c in range(3): m+=(x[i,c]-xo[i,c])**2
            m=m**.5/dt; q=damp if m<3. else damp*3./m
            for c in range(3): v[i,c]=(x[i,c]-xo[i,c])/dt*q
def bends(T):
    o={}
    for t in T:
        for k in range(3): o.setdefault((min(t[k],t[(k+1)%3]),max(t[k],t[(k+1)%3])),[]).append(t[(k+2)%3])
    return np.array([v for v in o.values() if len(v)==2])
def run(who,lifts):
    W=pickle.load(open(f'cache/{who}_wear.pkl','rb'))['G']; R0=np.load(f'cache/{who}_rest.npz'); G0=np.load(f'cache/{who}_rigw.npz'); J=dict(zip(R0['names'],R0['J'])); XS=S1@R0['X']; BN=[str(b) for b in G0['bones']]; w=np.asarray(S1@G0['W'].astype(float)); arm=w[:,[i for i,n in enumerate(BN) if n.startswith(('upperarm','lowerarm','hand','thumb','index','middle','ring','pinky'))]].sum(1); TB=tri(Q1); body=(arm<.55)&(XS[:,1]>.25)&(XS[:,1]<J['neck01'][1]+.03); ids=np.where(body)[0]
    P={}
    for nm in('bottom','top'):
        g=W[nm]; r=g(XS); E,_=edges(g.T); B=bends(g.T); ease=1.035 if nm=='bottom' else 1.012; y=r[:,1]
        if nm=='bottom': a=ss((y-(J['upperleg01.L'][1]+.040))/.03); thick=.0045
        else: a=.8*ss((y-(J['neck01'][1]-.050))/.035); thick=.0050
        from scipy.sparse.csgraph import dijkstra; D_=dijkstra(coo_matrix((np.linalg.norm(r[E[:,0]]-r[E[:,1]],axis=1),(E[:,0],E[:,1])),(len(r),)*2).tocsr(),directed=False,indices=np.where(a>.6)[0]); ta=np.where(a>.6)[0][D_.argmin(0)]; tl=D_.min(0)*1.02+.002; ta[a>.6]=-1
        hang=(y.max()-y)/(y.max()-y.min()); md=(.004+.030*ss(hang/.9)) if nm=='bottom' else (.004+.044*ss((hang-.12)/.75))
        rng=np.random.default_rng(1); o=rng.permutation(len(E)); E=E[o]; P[nm]=dict(g=g,E=E.astype(np.int64),L=np.linalg.norm(r[E[:,0]]-r[E[:,1]],axis=1)*ease,B=B.astype(np.int64),BL=np.linalg.norm(r[B[:,0]]-r[B[:,1]],axis=1)*ease,a=a,thick=thick,ta=ta.astype(np.int64),tl=tl,md=md,kb=.030 if nm=='bottom' else .020)
    for l in lifts:
        t=time.time(); X=np.load(f'cache/{who}_{l}.npz')['X'].astype(float); n=len(X); XB=np.array([S1@x for x in X]); LB,_=lap(TB,XB.shape[1]); XC=[]
        for x in XB:   # the shirt spans small hollows such as the navel
            y=x
            for _ in range(14): y=.5*y+.5*(LB@y)
            XC.append(y+vn(x,TB)*np.maximum(((x-y)*vn(x,TB)).sum(1),0)[:,None])
        XR=XB; XB=np.array(XC); NB_=np.array([vn(x,TB) for x in XB]); over=None; out={}
        for nm in('bottom','top'):
            p=P[nm]; g=p['g']; tg=np.array([g(x) for x in XR]); x=tg[0].copy(); v=np.zeros_like(x); O=np.zeros((n+24,)+x.shape); S_=[]
            pts=XB[:,ids]; nn=NB_[:,ids]
            if over is not None: ns=np.array([vn(z,P['bottom']['g'].T) for z in over]); sel=np.arange(over.shape[1]); pts=np.concatenate([pts,over[:,sel]],1); nn=np.concatenate([nn,ns[:,sel]],1)
            for k in range(-34,n+24):
                f=max(k,0)%n; f0=(f-1)%n if k>0 else f; bi=cKDTree(pts[f]).query(x+v/FPS_*.5)[1]; solve(x,v,p['E'],p['L'],p['B'],p['BL'],p['kb'],p['a'],tg[f0],tg[f],bi,pts[f0],pts[f],nn[f],p['thick'],10,3,1/300,-6.5,.993 if k>0 else .95,.30,p['ta'],p['tl'],p['md'])
                if k>=0: O[k]=x
            for k in range(24): u=ss(k/24); O[k]=O[n+k]*(1-u)+O[k]*u
            O=O[:n]; O=np.array([z+.5*(g.L@z-z) for z in O]); O=np.array([z+.5*(g.L@z-z) for z in O]); over=O if nm=='bottom' else over; st=np.linalg.norm(O[:,p['E'][:,0]]-O[:,p['E'][:,1]],axis=2)/p['L']; print(who,l,nm,'stretch p1/p99',np.round(np.percentile(st,[1,99]),2),'peak speed',round(np.linalg.norm(np.diff(O,axis=0),axis=2).max()*30,2),'m/s nan',bool(np.isnan(O).any()),round(time.time()-t,1),'s',flush=True); out[nm]=O.astype(np.float32)
        np.savez(f'cache/{who}_cloth_{l}.npz',**out)
FPS_=30
if __name__=='__main__': run(sys.argv[1],sys.argv[2].split(','))
