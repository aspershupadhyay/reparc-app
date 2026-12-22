"""MHR (Meta, Apache 2.0) evaluated in numpy units of metres, y up, person faces +z."""
import torch,numpy as np,sys
import os; MHR_CODE=os.environ.get('MHR_CODE','dl/mhr_code'); sys.path.insert(0,MHR_CODE)
torch.set_num_threads(4)
M=torch.jit.load('dl/mhr/assets/mhr_model.pt')
B={n:b.numpy() for n,b in M.named_buffers()}; B.update({n:p.detach().numpy() for n,p in M.named_parameters()})
F=B['character_torch.mesh.faces'].astype(int); UV=B['character_torch.mesh.texcoords']; UF=B['character_torch.mesh.texcoord_faces'].astype(int)
import re; src=open(MHR_CODE+'/mhr/face_expression.py').read(); EX=re.findall(r'"(\w+)",',src)
def ev(idn=None,pose=None,ex=None):
    f=lambda a,n:torch.zeros(1,n) if a is None else torch.tensor(np.atleast_2d(np.asarray(a,np.float32)))
    a,b,c=f(idn,45),f(pose,204),f(ex,72); n=max(len(a),len(b),len(c)); a,b,c=[x.expand(n,-1) if len(x)==1 else x for x in(a,b,c)]
    with torch.no_grad(): v,s=M(a,b,c)
    return v.numpy()/100,s.numpy()
def face(**k):
    e=np.zeros(72,np.float32)
    for n,v in k.items():
        hit=[i for i,x in enumerate(EX) if x==n or x.rsplit('_',1)[0]==n]; assert hit,n
        for i in hit: e[i]=v
    return e
