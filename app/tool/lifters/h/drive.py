"""Drives the scan body with the motion engine: engine pose -> MHR joints (with pose correctives), face, breath, muscle tension -> skin."""
import sys; sys.path[:0]=['h','src']; from person import *; from scipy.spatial.transform import Rotation as Ro
import motion, lifts
from motion import S as SD, rotlog, rotexp, lag, noise, FPS
CT=M.character_torch; PRE=Ro.from_quat(B['character_torch.skeleton.joint_prerotations']).as_matrix(); PAR=B['character_torch.skeleton.joint_parents'].astype(int); OFF=B['character_torch.skeleton.joint_translation_offsets']; JI={n:i for i,n in enumerate(JN)}
FN={2:'index',3:'middle',4:'ring',5:'pinky'}
class Body(motion.Body):
    def __init__(s,p):
        L=p.joints(); J,tail,par={}, {}, {}
        def a(n,pos,pr,tl=None): J[n]=np.array(pos,float); par[n]=pr; tail[n]=J[n]+[0,.03,0] if tl is None else np.array(tl,float)
        a('root',L['root'],None); a('spine05',L['c_spine0'],'root'); a('spine04',L['c_spine1'],'spine05'); a('spine03',L['c_spine2'],'spine04'); a('spine02',L['c_spine2'],'spine03'); a('spine01',L['c_spine3'],'spine02')
        for k,q in(('neck01','spine01'),('neck02','neck01'),('neck03','neck02')): a(k,L['c_neck'],q)
        a('head',L['c_head'],'neck03',L['c_head_null']); a('jaw',L['c_jaw'],'head')
        for i in SD:
            q=i.lower()+'_'; e='.'+i; a('eye'+e,p.ec[i],'head'); a('pelvis'+e,L['root'],'root'); a('upperleg01'+e,L[q+'upleg'],'pelvis'+e); a('upperleg02'+e,(L[q+'upleg']+L[q+'lowleg'])/2,'upperleg01'+e); a('lowerleg01'+e,L[q+'lowleg'],'upperleg02'+e); a('lowerleg02'+e,(L[q+'foot']+L[q+'lowleg'])/2,'lowerleg01'+e); a('foot'+e,L[q+'foot'],'lowerleg02'+e); a('toe'+e,L[q+'ball'],'foot'+e)
            a('clavicle'+e,L[q+'clavicle'],'spine01'); a('shoulder01'+e,L[q+'clavicle'],'clavicle'+e); a('upperarm01'+e,L[q+'uparm'],'shoulder01'+e); a('upperarm02'+e,(L[q+'uparm']+L[q+'lowarm'])/2,'upperarm01'+e); a('lowerarm01'+e,L[q+'lowarm'],'upperarm02'+e); a('lowerarm02'+e,(L[q+'lowarm']+L[q+'wrist'])/2,'lowerarm01'+e); a('wrist'+e,L[q+'wrist'],'lowerarm02'+e)
            for k in(1,2,3,4,5):
                nm=[f'{q}thumb{j}' for j in(1,2,3)]+[q+'thumb_null'] if k==1 else [f'{q}{FN[k]}{j}' for j in(1,2,3)]+[f'{q}{FN[k]}_null']
                for j in(1,2,3): a(f'finger{k}-{j}{e}',L[nm[j-1]],'wrist'+e if j==1 else f'finger{k}-{j-1}{e}',L[nm[j]])
        s.names=list(J); s.J=J; s.tail=tail; s.par=par; s.order=[]
        def add(n): s.order.append(n); [add(k) for k in s.names if par[k]==n]
        add('root'); n_=motion.nrm
        s.lt={i:np.linalg.norm(J[f'lowerleg01.{i}']-J[f'upperleg01.{i}']) for i in SD}; s.ls={i:np.linalg.norm(J[f'foot.{i}']-J[f'lowerleg01.{i}']) for i in SD}; s.lu={i:np.linalg.norm(J[f'lowerarm01.{i}']-J[f'upperarm01.{i}']) for i in SD}; s.lf={i:np.linalg.norm(J[f'wrist.{i}']-J[f'lowerarm01.{i}']) for i in SD}
        s.V=p.rest; s.stature=np.ptp(p.rest[:,1]); s.hinge={}; s.footfwd={}
        for i in SD:
            u=J[f'lowerarm01.{i}']-J[f'upperarm01.{i}']; f=J[f'wrist.{i}']-J[f'lowerarm01.{i}']; s.hinge['arm'+i]=n_(np.cross(u,f)); toe=J[f'toe.{i}']-J[f'foot.{i}']; toe=toe*[1,0,1]; s.hinge['leg'+i]=n_(np.cross([0,1,0],n_(toe))); s.footfwd[i]=n_(toe)
        s.hands={i:motion.Hand(s,i) for i in SD}
# where each MHR joint takes its rotation from: (engine bone) or a point t along a twist chain
def rots(D):
    """engine world deltas -> world delta for every MHR joint"""
    o={}; along=lambda a,ta,b,tb,t:rotexp(rotlog(D[b]@D[a].T)*(t-ta)/(tb-ta))@D[a]
    for n in JN: o[n]=None
    o['body_world']=np.eye(3); o['root']=D['root']; o['c_spine0']=D['spine05']; o['c_spine1']=D['spine04']; o['c_spine2']=D['spine02']; o['c_spine3']=D['spine01']; o['c_neck']=o['c_neck_twist1_proc']=o['c_neck_twist0_proc']=D['neck03']
    for n in JN:
        if n.startswith(('c_head','c_jaw','c_teeth','c_tongue')): o[n]=D['head']
    for i in SD:
        q=i.lower()+'_'; e='.'+i; o[q+'clavicle']=D['shoulder01'+e]; o[q+'uparm']=D['upperarm02'+e]; o[q+'eye']=o[q+'eye_null']=D.get('eye'+e,D['head']); o[q+'upleg']=D['upperleg02'+e]; o[q+'lowleg']=D['lowerleg01'+e]
        for k in range(5): o[f'{q}uparm_twist{k}_proc']=along('upperarm01'+e,.45,'upperarm02'+e,1.,k/4); o[f'{q}upleg_twist{k}_proc']=along('upperleg01'+e,.5,'upperleg02'+e,1.,k/4)
        o[q+'lowarm']=along('lowerarm01'+e,.22,'lowerarm02'+e,.68,0); o[q+'wrist_twist']=along('lowerarm01'+e,.22,'lowerarm02'+e,.68,1.)
        for k in range(1,5): o[f'{q}lowarm_twist{k}_proc']=along('lowerarm01'+e,.22,'lowerarm02'+e,.68,k/5); o[f'{q}lowleg_twist{k}_proc']=D['lowerleg01'+e]
        for n in('foot','talocrural','subtalar','transversetarsal'): o[q+n]=D['foot'+e]
        o[q+'ball']=D['toe'+e]; o[q+'wrist']=o[q+'pinky0']=o[q+'thumb0']=D['wrist'+e]
        for k in(1,2,3,4,5):
            f='thumb' if k==1 else FN[k]
            for j in(1,2,3): o[f'{q}{f}{j}']=D[f'finger{k}-{j}{e}']
            o[f'{q}{f}_null']=D[f'finger{k}-3{e}']
    return np.array([o[n] for n in JN])
class Drive:
    def __init__(s,who):
        s.who=who; s.p=p=Person(who); s.b=Body(p); f=lambda a:torch.tensor(np.atleast_2d(np.asarray(a,np.float32)))
        with torch.no_grad(): s.base=CT.blend_shape.forward(f(p.idn)); s.jp0=CT.model_parameters_to_joint_parameters(torch.cat([f(p.sk),torch.zeros(1,45)],1)).numpy()[0].reshape(127,7)
        s.R0=Ro.from_quat(p.st0[:,3:7]).as_matrix(); s.P0=p.st0[:,:3].copy()
        X=p.rest; N=s.N0=vnorm(X,p.T); J=s.b.J; ch=J['spine01']-[0,.045,0]; be=J['spine04']; y=X[:,1]; z=X[:,2]-J['spine03'][2]; arm=np.clip((np.abs(X[:,0])-J['upperarm01.L'][0]+.02)/.03,0,1)
        s.br=(np.exp(-((y-ch[1])/.12)**2)*np.clip(N[:,2]*.75+np.abs(N[:,0])*.5+.1*(N[:,2]<0),0,1)*.011+np.exp(-((y-be[1])/.085)**2)*np.clip(N[:,2],0,1)*.008)*(1-arm)
        s.mus=s.regions()
    def regions(s):
        """soft masks for the muscle groups that tense"""
        X=s.p.rest; J=s.b.J; o={}; g=lambda d,r:np.exp(-(d/r)**2)
        for i in SD:
            e='.'+i; seg=lambda a,b:(lambda t,q:(t,np.linalg.norm(X-q,axis=1)))(*(lambda t:(t,J[a]+np.clip(t,0,1)[:,None]*(J[b]-J[a])))(((X-J[a])@(J[b]-J[a]))/((J[b]-J[a])@(J[b]-J[a]))))
            t,d=seg('upperarm01'+e,'lowerarm01'+e); o['arm'+i]=g(np.clip(d-.045,0,1),.035)*np.clip((t+.05)/.15,0,1)*np.clip((1.02-t)/.1,0,1); t,d=seg('lowerarm01'+e,'wrist'+e); o['fore'+i]=g(np.clip(d-.04,0,1),.03)*np.clip((t+.02)/.1,0,1)*np.clip((.8-t)/.3,0,1)
            t,d=seg('upperleg01'+e,'lowerleg01'+e); o['leg'+i]=g(np.clip(d-.08,0,1),.05)*np.clip((t+.0)/.15,0,1)*np.clip((1.05-t)/.1,0,1); t,d=seg('lowerleg01'+e,'foot'+e); o['calf'+i]=g(np.clip(d-.06,0,1),.03)*np.clip(t/.1,0,1)*np.clip((.8-t)/.2,0,1); o['delt'+i]=g(np.linalg.norm(X-J['upperarm01'+e],axis=1),.095)
        o['trunk']=np.exp(-((X[:,1]-(J['spine03'][1]+.05))/.24)**2)*(np.abs(X[:,0])<J['upperarm01.L'][0]+.03); return o
    def jp(s,pose):
        D=rots(pose.D); R=np.einsum('nij,njk->nik',D,s.R0); q=s.jp0.copy(); E=np.einsum('nji,njk->nik',np.einsum('nij,njk->nik',np.where(PAR[:,None,None]>=0,R[PAR],np.eye(3)),PRE),R); q[:,3:6]=Ro.from_matrix(E).as_euler('xyz'); q[1,:3]=pose.P['root']/s.p.k*100-OFF[1]; return q
    def skin(s,poses,ex,gain=None,breath=None,corr=True):
        """poses -> posed skin (n,13380,3) and MHR joints"""
        q=torch.tensor(np.array([s.jp(p) for p in poses]).reshape(len(poses),-1).astype(np.float32)); e=torch.tensor(np.atleast_2d(np.asarray(ex,np.float32)))
        out,st=[],[]
        with torch.no_grad():
            for a in range(0,len(q),16):
                j=q[a:a+16]; k=CT.joint_parameters_to_skeleton_state(j); u=s.base+M.face_expressions_model(e[a:a+16]); u=u+M.pose_correctives_model(j) if corr else u; out.append(CT.skin_points(k,u).numpy()/100); st.append(k.numpy())
        V=np.concatenate(out); st=np.concatenate(st); hj=JI['c_head']; Hr=np.einsum('nij,kj->nik',Ro.from_quat(st[:,hj,3:7]).as_matrix(),s.R0[hj]); X=np.array([s.p.shape(V[f],None if gain is None else gain[f],(Hr[f],st[f,hj,:3]/100,s.P0[hj]/100)) for f in range(len(V))])
        if breath is not None:
            for f in range(len(X)): n=vnorm(X[f],s.p.T); X[f]+=n*(s.br*(breath[f]-.35))[:,None]
        return X,st
# ------------------------------------------------------------------ acting
class Act:
    """effort, breath and gaze -> facial action per frame"""
    def __init__(s,lift,r,who,seed):
        n=len(r['P']); s.n=n; s.man=who=='man'; sg={'squat':-1,'lunge':-1}.get(lift,1); ph=np.asarray(r['phase'],float)
        if lift=='curl': v=sum(np.clip(np.gradient(r['cu'][i]),0,None) for i in SD)
        elif lift=='lunge': v=np.clip(-np.gradient(ph),0,None)
        else: v=np.clip(sg*np.gradient(ph),0,None)
        roll=lambda x,k:np.roll(x,k); g=lambda x,t:motion.gaussian_filter1d(x,t*FPS,mode='wrap')
        e=g(v,.10); e=np.clip(e/e.max(),0,1)**.75; s.effort=g(np.maximum(e,.5*roll(e,4)),.07); br=np.asarray(r['breath'],float); db=np.gradient(g(br,.04)); s.out=np.clip(g(np.clip(-db,0,None),.05)/max(1e-6,np.clip(-db,0,None).max())*1.15,0,1); s.inn=np.clip(g(np.clip(db,0,None),.05)/max(1e-6,db.max()),0,1); s.brace=np.clip((br-.7)/.3,0,1)*(1-s.out)
        s.seed=seed; s.asym=[noise(n,seed+60+k,4,1.) for k in range(4)]; s.amp=dict(squat=1.,deadlift=1.,press=.95,curl=.72,lunge=.62)[lift]; s.r=r
    def coef(s):
        o=np.zeros((s.n,72),np.float32); a=s.amp
        for f in range(s.n):
            e,x,i,b=s.effort[f]*a,s.out[f]*a,s.inn[f],s.brace[f]; L,R=1+.14*s.asym[0][f],1-.14*s.asym[0][f]; lk=s.r['P'][f].look; bl=s.r['P'][f].blink; c={}
            pair=lambda n,v,m=1.:(c.__setitem__(n+'_L',c.get(n+'_L',0)+v*(1+(L-1)*m)),c.__setitem__(n+'_R',c.get(n+'_R',0)+v*(1+(R-1)*m)))
            pair('browLowerer',.05+.62*e+.08*b+.22*x); pair('innerBrowRaiser',.08*e*x); pair('cheekRaiser',.62*e+.06); pair('lidTightener',.10+.55*e+.22*x); pair('noseWrinkler',.30*e**1.3); pair('nostrilDilator',.15+.45*i+.35*e+.2*x); pair('nasolabialFurrow',.10+.42*e); pair('upperLipRaiser',.12*e**1.4*(1-.6*x)); pair('lipCornerPuller',.20*(1-e)+.26*e); pair('lipStretcher',.42*e*(1-x)); pair('lipPressor',.28*b*(1-x)+.22*e*(1-x)); pair('lipTightener',.30*e*(1-x)); pair('lowerLipDepressor',.20*e*x); pair('cheekPuff',.30*x*(1-.5*e)); pair('dimpler',.10*e)
            c['jawDrop']=max(0,.004+.07*x+.05*i*(1-b)-.03*b); [c.__setitem__('lipsToward_'+q,.18*(1-x)*(1-.6*i)) for q in('LB','LT','RB','RT')]; c['chinRaiser_B']=.12*e*(1-x); 
            for q in('LB','LT','RB','RT'): c['lipFunneler_'+q]=.34*x
            pair('lipPucker',.26*x)
            y,p_=lk; c['eyesLookUp_L']=c['eyesLookUp_R']=np.clip(-p_/.45,0,1); c['eyesLookDown_L']=c['eyesLookDown_R']=np.clip(p_/.45,0,1); c['eyesLookLeft_L']=c['eyesLookLeft_R']=np.clip(y/.6,0,1); c['eyesLookRight_L']=c['eyesLookRight_R']=np.clip(-y/.6,0,1); pair('eyesClosed',max(bl*(1-.35*e),.07 if s.man else .13),.3); pass
            for n_,v in c.items(): o[f,EX.index(n_)]=max(0,v)
        return o+0*o
def look_face(L,p,f,look,jaw=0):
    b=L.b; H=p.D['head']; p.blink=L.brk[f]; m=(p.P['head']+H@((b.J['eye.L']+b.J['eye.R'])/2-b.J['head'])); d=H.T@motion.nrm(look-m); sac=getattr(L,'sac',None)
    if sac is None: L.sac=sac=saccade(L.n,L.seed)
    p.look=(np.clip(np.arctan2(d[0],d[2])+sac[f,0],-.45,.45),np.clip(-np.arcsin(d[1])+sac[f,1],-.35,.35))
    for i in SD: p.bone('eye.'+i,H@motion.ry(p.look[0]-(.006 if i=='L' else -.006))@motion.rx(p.look[1]))
def saccade(n,seed):
    r=np.random.default_rng(seed+7); o=np.zeros((n,2)); t=0
    while t<n: k=int(r.uniform(18,60)); o[t:t+k]=r.normal(size=2)*[.022,.012]; t+=k
    return o
lifts.Lift.face=look_face
SEED=dict(squat=11,deadlift=23,curl=37,press=53,lunge=71)
def tension(d,name,r,act):
    """per-point gain on muscle definition"""
    n=act.n; m=d.mus; e=act.effort; g=np.ones((n,13380)); amp=.55 if d.who=='man' else .38; add=lambda k,v:np.add(g,amp*np.outer(v,m[k]),out=g)
    el={i:np.array([np.arccos(np.clip(motion.nrm(p.P['upperarm01.'+i]-p.P['lowerarm01.'+i])@motion.nrm(p.P['wrist.'+i]-p.P['lowerarm01.'+i]),-1,1)) for p in r['P']]) for i in SD}
    for i in SD:
        fl=np.clip((np.pi-el[i]-.3)/1.9,0,1); add('arm'+i,.25+.9*fl*(1 if name=='curl' else .6)+.35*e*(name=='press')); add('fore'+i,np.full(n,.7)); add('delt'+i,.2+.8*e*(name=='press')+.3*(name in('curl','deadlift'))+0*e)
        add('leg'+i,(.25+.9*e)*(name in('squat','lunge','deadlift'))+0*e); add('calf'+i,.4+.3*e)
    add('trunk',.25+.45*act.brace+.35*e); return g
