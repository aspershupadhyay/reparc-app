import numpy as np,sys; sys.path.insert(0,'h'); from wear import *; import pickle
W=pickle.load(open('cache/man_wear.pkl','rb'))['G']
for l in('squat','deadlift','curl','press','lunge'):
    c=np.load(f'cache/man_cloth_{l}.npz'); d=np.load(f'cache/man_{l}.npz')
    for n in('bottom','top'):
        X=c[n]; fr=range(0,len(X),6); D=np.array([np.linalg.norm(X[f]-W[n](S1@d['X'][f].astype(float)),axis=1) for f in fr]); m=D.max(1); f=int(m.argmax()); i=int(D[f].argmax()); print(l,n,'max gap to body-following cloth mm',round(m.max()*1e3),'at frame',f*6,'height',np.round(X[f*6][i],2),'median worst',round(np.median(m)*1e3), 'p99',round(np.percentile(D,99)*1e3))
