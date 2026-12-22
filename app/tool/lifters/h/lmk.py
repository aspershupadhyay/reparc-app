import sys; sys.path.insert(0,'h'); import numpy as np
from mhr import *; from clay import *
from mathutils import Vector; from mathutils.bvhtree import BVHTree
import mediapipe as mp
from mediapipe.tasks.python import vision,BaseOptions
det=vision.FaceLandmarker.create_from_options(vision.FaceLandmarkerOptions(base_options=BaseOptions(model_asset_path='dl/face_landmarker.task'),num_faces=1,min_face_detection_confidence=.1,min_face_presence_confidence=.1))
def lmk(V,F,eyes=None,tag='x',yaw=0.):
    """478 face points on the surface: render, detect, shoot rays back"""
    s=scene(800,800,12); V=V.copy(); mesh(V,F,sub=1)
    if eyes is not None:
        m=bpy.data.materials.new('e'); m.use_nodes=True; m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value=(.8,.8,.8,1); mesh(*eyes,sub=1,mat=m)
    top=V[:,1].max(); hd=V[V[:,1]>top-.22]; c=np.array([0,top-.125,np.median(hd[:,2])]); d=1.6; px=np.array([d*np.sin(yaw),0,d*np.cos(yaw)])+c
    B=lambda p:(p[0],-p[2],p[1]); o=cam(B(px),B(c),185); shot(f'lm_{tag}.png')
    r=det.detect(mp.Image.create_from_file(f'lm_{tag}.png')); assert r.face_landmarks,'no face '+tag
    L=np.array([[p.x,p.y,p.z] for p in r.face_landmarks[0]]); t=BVHTree.FromPolygons([Vector(B(p)) for p in V],F.tolist())
    half=18/185; M=o.matrix_world; out=np.full((len(L),3),np.nan); idx=np.full(len(L),-1); O=Vector(B(px))
    for i,(x,y,_) in enumerate(L):
        q=M@Vector(((x-.5)*2*half,(.5-y)*2*half,-1)); h=t.ray_cast(O,(q-O).normalized())
        if h[0] is not None: out[i]=(h[0].x,h[0].z,-h[0].y); idx[i]=h[2]
    return out,idx,L
if __name__=='__main__':
    d=np.load('h/mh.npz'); T=np.concatenate([d['Q'][:,[0,1,2]],d['Q'][:,[0,2,3]]]); T=T[(T[:,0]!=T[:,1])&(T[:,1]!=T[:,2])&(T[:,0]!=T[:,2])]
    print([k for k in d.files if k.startswith('G_')][:60])
    V=d['V']; J=dict(zip(d['names'],d['J'])); th=np.linspace(0,np.pi,13); ph=np.linspace(0,2*np.pi,25)
    S=np.array([[np.sin(a)*np.cos(b),np.cos(a),np.sin(a)*np.sin(b)] for a in th for b in ph]); SF=np.array([[i*25+j,i*25+j+1,(i+1)*25+j+1] for i in range(12) for j in range(24)]+[[i*25+j,(i+1)*25+j+1,(i+1)*25+j] for i in range(12) for j in range(24)])
    E=np.concatenate([J[k]+S*.0118 for k in('eye.L','eye.R')]); a=lmk(V,T,(E,np.r_[SF,SF+len(S)]),'mh')
    b=lmk(ev()[0][0],F,None,'mhr'); np.savez('h/lm.npz',mh=a[0],mhr=b[0],mhi=a[1],mhri=b[1],La=a[2],Lb=b[2])
    from PIL import Image,ImageDraw
    im=Image.new('RGB',(1600,800))
    for k,(t_,L) in enumerate((('mh',a[2]),('mhr',b[2]))):
        x=Image.open(f'lm_{t_}.png').convert('RGB'); g=ImageDraw.Draw(x); [g.ellipse([p[0]*800-1.5,p[1]*800-1.5,p[0]*800+1.5,p[1]*800+1.5],fill=(0,255,120)) for p in L]; im.paste(x,(k*800,0))
    im.save('lm.png'); print(np.isnan(a[0]).sum(),np.isnan(b[0]).sum())
