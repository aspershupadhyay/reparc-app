"""Bind the wrapped skin mesh to MHR: any MHR vertices in, our 13,380-point face-ready mesh out."""
import sys; sys.path.insert(0,'h'); import numpy as np, os
from reg import *
class Wrap:
    def __init__(s,V1=None,X=None):
        r=np.load('h/reg.npz'); s.X=r['X']; s.T=r['T']; s.vis=r['vis']; nb=len(s.X); V=ev()[0][0]; S=Surf(V,F); N=vnorm(s.X,s.T)
        # upper and lower lip / lid never share a patch: label the scan by how each part moves
        jd=B['face_expressions_model.shape_vectors'][EX.index('jawDrop')]/100; lab=jd[:,1]; lab=lab/lab.min()
        j,b,q,dist=S.near(s.X,N); s.lab=(b*lab[F[j]]).sum(1)
        mh=np.load('h/mh.npz'); lips=np.zeros(nb,bool); L=mh['G_lips']; lips[L[L<nb]]=True; s.lips=lips
        jo=np.zeros((19158,3)); 
        for l in open('dl/pk/faceunits01/targets/faceunits/jawOpen.target'):
            if l.strip() and l[0]!='#': a=l.split(); jo[int(a[0])]=[float(x) for x in a[1:4]]
        jo=jo[:nb]; s.low=(jo[:,1]/jo[:,1].min()); near=np.linalg.norm(s.X-s.X[lips].mean(0),axis=1)<.055
        for side in(0,1):
            m=near&((s.low>.5)==bool(side))&(s.vis>.02); sel=(lab[F].min(1)>.55) if side else (lab[F].max(1)<.45); S2=Surf(V,F,sel); j2,b2,q2,d2=S2.near(s.X[m],N[m],w=.004); j[m]=S2.id[j2]; b[m]=b2; q[m]=q2; dist[m]=d2
        s.j,s.b=j,b; f=s.frames(V); s.off=np.einsum('nji,nj->ni',f,s.X-(b[...,None]*V[F[j]]).sum(1))
        s.w=np.clip((s.vis-.03)/.10,0,1)*(dist<.012); s.w[r['ears']]=np.maximum(s.w[r['ears']],.0)
        # hidden parts (mouth, sockets, nostrils) follow the skin around them
        E=np.unique(np.sort(np.concatenate([s.T[:,[0,1]],s.T[:,[1,2]],s.T[:,[2,0]]]),1),axis=0); s.E=E; n=len(E); D=sp.csr_matrix((np.r_[np.ones(n),-np.ones(n)],(np.r_[:n,:n],np.r_[E[:,0],E[:,1]])),(n,nb)); wl=1/np.maximum(np.linalg.norm(s.X[E[:,0]]-s.X[E[:,1]],axis=1),.0008)*.004; s.Lp=(D.T@sp.diags(wl)@D).tocsr(); s.Wd=sp.diags(np.where(s.w>.5,1e3,s.w*2+1e-6)); s.lu=sl.splu((s.Lp+s.Wd).tocsc())
    def frames(s,V):
        t=F[s.j]; e=nr(V[t[:,1]]-V[t[:,0]]); n=nr(np.cross(e,V[t[:,2]]-V[t[:,0]])); return np.stack([e,np.cross(n,e),n],2)
    def __call__(s,V,ref=None,Xref=None):
        """V: MHR vertices. ref/Xref: a known pair to carry offsets from (default: the mean body)"""
        p=(s.b[...,None]*V[F[s.j]]).sum(1)+np.einsum('nij,nj->ni',s.frames(V),s.off); d=p-s.X; return s.X+s.lu.solve(s.Wd@d)
if __name__=='__main__':
    from clay import *
    W=Wrap(); EZ=float(os.environ.get('EZ','0')); print('hidden',(W.w<.5).sum(),'lips',W.lips.sum()); sc=scene(1800,620,24); s_=ev()[1]; JN=list(M.character_torch.skeleton.joint_names); th=np.linspace(0,np.pi,13); ph=np.linspace(0,2*np.pi,25); Sp=np.array([[np.sin(a)*np.cos(b),np.cos(a),np.sin(a)*np.sin(b)] for a in th for b in ph]); SF=np.array([[i*25+j,i*25+j+1,(i+1)*25+j+1] for i in range(12) for j in range(24)]+[[i*25+j,(i+1)*25+j+1,(i+1)*25+j] for i in range(12) for j in range(24)])
    es=[{},dict(browLowerer=.9,cheekRaiser=.7,lidTightener=.7,noseWrinkler=.5,nasolabialFurrow=.6,lipCornerPuller=.3,upperLipRaiser=.5,lowerLipDepressor=.6,lipStretcher=.6,nostrilDilator=.8,jawDrop=.12),dict(jawDrop=.35,lipFunneler=.5,innerBrowRaiser=.4,cheekPuff=.3),dict(eyesClosed=1,browLowerer=1,lipPressor=.8,cheekRaiser=.9,lipTightener=.6)]
    for r_,e in enumerate(es): mesh(W(ev(None,None,face(**e))[0][0]),W.T,x=(r_-1.5)*.29,sub=1)
    [mesh(Sp*.0122+s_[0,JN.index(e),:3]/100+np.array([0,0,EZ]),SF,x=(r_-1.5)*.29) for r_ in range(4) for e in('l_eye','r_eye')]; cam((0,-2.6,1.62),(0,0,1.6),80); shot('t_wr.png')
