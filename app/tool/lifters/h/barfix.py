"""Deadlift: how far the bar cuts into the real skin, frame by frame; writes the extra hip travel the next run needs. barfix.py <who> [measure]"""
import sys,os; import numpy as np; from scipy.ndimage import gaussian_filter1d,maximum_filter1d
who=sys.argv[1]; d=np.load(f'cache/{who}_deadlift.npz'); w=np.load(f'cache/{who}_rigw.npz'); B=[str(b) for b in w['bones']]; arm=w['W'][:,[i for i,b in enumerate(B) if b.startswith(('upperarm','lowerarm','hand','thumb','index','middle','ring','pinky'))]].sum(1); k=arm<.15; X=d['X'][:,k].astype(float); bar=d['bar']; bar=bar if bar.ndim==2 else bar.reshape(len(bar),-1)[:,:3]; R=.0145
pen=[]
for x,b in zip(X,bar): m=(np.abs(x[:,1]-b[1])<.030)&(np.abs(x[:,0]-b[0])<.40); dy=x[m,1]-b[1]; pen.append((x[m,2]+np.sqrt(np.maximum((R+.002)**2-np.clip(np.abs(dy)-.012,0,R)**2,0))-b[2]).max() if m.any() else -1)
pen=np.array(pen); print(who,'bar into skin, worst mm',round(pen.max()*1e3,1),'frames touching',int((pen>0).sum()),'of',len(pen),'| closest gap mm at lockout',round(-pen[len(pen)//4]*1e3,1))
if len(sys.argv)<3: f=f'cache/{who}_dl.npy'; o=np.load(f) if os.path.exists(f) else np.zeros(len(pen)); np.save(f,o-gaussian_filter1d(maximum_filter1d(np.maximum(pen+.002,0),9,mode='wrap'),4,mode='wrap'))
