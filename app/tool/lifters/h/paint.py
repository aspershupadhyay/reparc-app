"""Fine hairs drawn into the head colour map: stubble, the faded sides, the soft edge of the hairline."""
import sys,pickle; import numpy as np; from PIL import Image,ImageDraw; from scipy.spatial import cKDTree
who=sys.argv[1]; g=pickle.load(open(f'o2/{who}_groom.pkl','rb')); PM=np.load(f'o2/{who}_headpos.npy').astype(np.float32); n=PM.shape[0]; ok=(np.abs(PM).sum(-1)>0)&(PM[...,1]>.5); yy,xx=np.where(ok); kt=cKDTree(PM[ok]); im=np.asarray(Image.open(f'o2/{who}_head_c0.webp').convert('RGB'))/255.; lin=np.where(im<=.04045,im/12.92,((im+.055)/1.055)**2.4); S=4096; rng=np.random.default_rng(2)
for st in g['paint']:
    P=st['P']; m,k=P.shape[:2]; d,i=kt.query(P.reshape(-1,3),k=4,workers=2); w=1/(d+1e-5)**2; w/=w.sum(1,keepdims=True); X=np.stack([(xx[i]*w).sum(1),(yy[i]*w).sum(1)],-1).reshape(m,k,2)*(S/n)+S/n/2; jump=np.abs(np.diff(X,axis=1)).max((1,2))>S*.03; A=Image.new('L',(S,S)); D=ImageDraw.Draw(A)
    for q in np.where(~jump)[0]:
        for j in range(k-1): D.line([*X[q,j],*X[q,j+1]],fill=int(255*st['a']*(1-.55*(j/(k-1))**2)*rng.uniform(.55,1)),width=int(st['px'] if j<k-2 else max(1,st['px']-1)))
    a=np.asarray(A.resize((im.shape[1],im.shape[0]),Image.BOX))[...,None]/255.; lin=lin*(1-a)+a*np.array(st['c']); print(who,st['name'],m,'hairs')
o=np.where(lin<.0031308,lin*12.92,1.055*lin**(1/2.4)-.055); Image.fromarray((np.clip(o,0,1)*255+.5).astype(np.uint8)).save(f'o2/{who}_head_c.webp',quality=90,method=5)
