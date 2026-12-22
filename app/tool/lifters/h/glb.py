"""cache/<who>_pack.pkl -> <who>.glb: ambient shading, ponytail physics, five lifts, grips"""
import sys,json,struct,pickle; sys.path.insert(0,'h'); import numpy as np,bpy; from scipy.spatial import cKDTree
who,OUT=sys.argv[1],sys.argv[2]; man=who=='man'; K=pickle.load(open(f'cache/{who}_pack.pkl','rb')); prims,J,BN,PA,BD,TJ=[K[k] for k in('prims','J','BN','PA','BD','TJ')]; FPS=30; LIFTS=list(BD); nr=lambda v:v/np.maximum(np.linalg.norm(v,axis=-1,keepdims=True),1e-12); R0=np.load(f'cache/{who}_rest.npz')
# ------------- ambient occlusion per point
bpy.ops.wm.read_factory_settings(use_empty=True); sc=bpy.context.scene; sc.render.engine='CYCLES'; sc.cycles.samples=40; sc.world=bpy.data.worlds.new('w'); sc.world.light_settings.distance=.11; obs={}
for p in prims:
    if p['mat'] in('hair','hair_fine','lash','cornea'): continue
    m=bpy.data.meshes.new(p['name']); V=p['V'] if p['name']!='head' else p['V']; m.vertices.add(len(V)); m.vertices.foreach_set('co',V.astype(np.float32).ravel()); T=p['T']; m.loops.add(T.size); m.loops.foreach_set('vertex_index',T.ravel().astype(np.int32)); m.polygons.add(len(T)); m.polygons.foreach_set('loop_start',np.arange(0,T.size,3,dtype=np.int32)); m.update(calc_edges=True); m.polygons.foreach_set('use_smooth',np.ones(len(T),bool)); o=bpy.data.objects.new(p['name'],m); sc.collection.objects.link(o); m.materials.append(bpy.data.materials.new('m')); obs[p['name']]=(o,p)
for n,(o,p) in obs.items():
    ca=o.data.color_attributes.new('Color','FLOAT_COLOR','POINT'); o.data.color_attributes.active_color=ca; bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active=o; bpy.ops.object.bake(type='AO',target='VERTEX_COLORS'); c=np.zeros(len(p['V'])*4,np.float32); ca.data.foreach_get('color',c); a=np.clip(c.reshape(-1,4)[:,0],0,1); p['ao']=np.clip(a*(1.6 if n=='eyes' else 1.12),.12,1)
    if n.startswith(('top','bottom')):   # cloth moves off the pose this was measured in: keep only the broad shade
        import scipy.sparse as sp_; T_=p['T']; i_,j_=np.r_[T_[:,0],T_[:,1],T_[:,2]],np.r_[T_[:,1],T_[:,2],T_[:,0]]; L_=sp_.csr_matrix((np.ones(2*len(i_)),(np.r_[i_,j_],np.r_[j_,i_])),(len(p['V']),)*2); L_=sp_.diags(1/np.maximum(np.asarray(L_.sum(1)).ravel(),1))@L_; b_=np.maximum(p['ao'],.62 if man else .80)
        for _ in range(40 if man else 90): b_=np.maximum(.5*b_+.5*(L_@b_),0)
        p['ao']=b_
# ------------- ponytail: a chain hung from the tie
if TJ is not None:
    NT=len(TJ)-1; hb=BN.index('head'); BN+= [f'tail_{k+1}' for k in range(NT)]; [PA.__setitem__(f'tail_{k+1}','head' if k==0 else f'tail_{k}') for k in range(NT)]; seg=np.linalg.norm(np.diff(TJ,axis=0),axis=1); J1=np.r_[J,TJ[:-1]]
    def swing(a,b): a,b=nr(a),nr(b); v=np.cross(a,b); c=a@b; K_=np.array([[0,-v[2],v[1]],[v[2],0,-v[0]],[-v[1],v[0],0]]); return np.eye(3)+K_+K_@K_/(1+c+1e-9)
    from topo import Q,HEAD; T0=np.concatenate([Q[:,[0,1,2]],Q[:,[0,2,3]]])
    for l in LIFTS:
        R,P=BD[l]; X=np.load(f'cache/{who}_{l}.npz')['X']; n=len(R); back=np.where((R0['X'][:,2]<.02)&(R0['X'][:,1]>1.0)&(np.abs(R0['X'][:,0])<.16))[0]; H=R[:,hb]; hp=P[:,hb]; w=lambda f,q:(q-J[hb])@H[f].T+hp[f]; x=w(0,TJ); v=np.zeros_like(x); SUBS=8; dt=1/FPS/SUBS; out=np.zeros((n,NT+1,3)); stiff=np.array([1,1,.30,.16,.09,.06,.045])
        fn=np.zeros((13380,3))
        for rep in range(2):
            for f in range(n):
                Xb=X[f].astype(float); cen=Xb[back]; tr=cKDTree(cen); ax=np.interp(cen[:,1],[P[f,BN.index('spine_02'),1],P[f,BN.index('chest'),1]],[0,1]); core=P[f,BN.index('spine_02')]+ax[:,None]*(P[f,BN.index('neck')]-P[f,BN.index('spine_02')])+[0,0,.03]
                for s in range(SUBS):
                    u=(s+1)/SUBS; f0=(f-1)%n; g=w(f0,TJ)*(1-u)+w(f,TJ)*u; v[2:]+=np.array([0,-9.0,0])*dt; v*=np.exp(-4.5*dt); xo=x.copy(); x=x+v*dt; x[2:]+=(g[2:]-x[2:])*stiff[2:,None]*(dt*60); x[:2]=g[:2]
                    d_,i=tr.query(x[2:]); o_=nr(cen[i]-core[i]); c0=cen[i]; near=(d_<.12)[:,None]
                    for _ in range(4):
                        for k in range(1,NT): d=x[k+1]-x[k]; L=np.linalg.norm(d); x[k+1]=x[k]+d/L*seg[k]
                        pen=.026-((x[2:]-c0)*o_).sum(1); q_=o_*np.clip(pen,0,.004)[:,None]*near; x[2:]+=q_; xo[2:]+=q_   # pushed out without a bounce
                    v=(x-xo)/dt; v=np.clip(v,-2.5,2.5)
                out[f]=x
        TR=np.zeros((n,NT,3,3))
        for f in range(n):
            D=H[f]
            for k in range(NT): D=swing(D@(TJ[k+1]-TJ[k]),out[f,k+1]-out[f,k])@D; TR[f,k]=D
        BD[l]=(np.concatenate([R,TR],1),np.concatenate([P,out[:,:-1]],1)); print('  tail',l,'swing cm',np.round(np.ptp(np.einsum('fji,fj->fi',H,out[:,-1]-hp),axis=0)*100,1))
    J=J1
# ------------- file
bi={n:i for i,n in enumerate(BN)}; blob=bytearray(); bv=[]; acc=[]; N=[]; meshes=[]; mats=[]; images=[]; tex=[]
def add(a,ct,ty,norm=False,mm=False,stride=None,target=None):
    while len(blob)%4: blob.append(0)
    d=a.tobytes(); x=dict(buffer=0,byteOffset=len(blob),byteLength=len(d)); 
    if stride: x['byteStride']=stride
    if target: x['target']=target
    bv.append(x); blob.extend(d); q=dict(bufferView=len(bv)-1,componentType=ct,count=len(a) if ty!='SCALAR' else a.size,type=ty)
    if norm: q['normalized']=True
    if mm: q['min']=[float(v) for v in np.atleast_1d(a.min(0))]; q['max']=[float(v) for v in np.atleast_1d(a.max(0))]
    acc.append(q); return len(acc)-1
i8=lambda v:add(np.c_[np.round(np.clip(v,-1,1)*127),np.zeros(len(v))].astype(np.int8),5120,'VEC3',True,stride=4,target=34962)
def image(f):
    while len(blob)%4: blob.append(0)
    d=open(f,'rb').read(); bv.append(dict(buffer=0,byteOffset=len(blob),byteLength=len(d))); blob.extend(d); images.append(dict(bufferView=len(bv)-1,mimeType='image/webp' if f.endswith('webp') else 'image/png',name=f.split('/')[-1])); tex.append(dict(extensions=dict(EXT_texture_webp=dict(source=len(images)-1))) if f.endswith('webp') else dict(source=len(images)-1)); return dict(index=len(tex)-1)
C=dict(top=(.085,.092,.104) if man else (.030,.062,.060),bottom=(.016,.017,.019) if man else (.022,.047,.046),sock=(.62,.62,.60),shoe_upper=(.60,.585,.55) if man else (.58,.57,.55),shoe_sole=(.70,.685,.65),shoe_tongue=(.50,.49,.46) if man else (.50,.49,.47),shoe_lace=(.74,.73,.70),tie=(.02,.02,.022)); HC=(.036,.022,.014) if man else (.046,.022,.012)
def material(n):
    P=dict(metallicFactor=0,roughnessFactor=.7); m=dict(name=n,pbrMetallicRoughness=P)
    if n.startswith('skin_'): k=n[5:]; P['baseColorTexture']=image(f'o2/{who}_{k}_c.webp'); P['metallicRoughnessTexture']=image(f'o2/{who}_{k}_r.webp'); P['roughnessFactor']=1; m['normalTexture']=image(f'o2/{who}_{k}_n.webp')
    elif n=='eye': P['baseColorTexture']=image(f'o2/{who}_eye.webp'); P['roughnessFactor']=.35
    elif n=='teeth': P['baseColorTexture']=image('o2/teeth.webp'); P['roughnessFactor']=.25
    elif n=='tongue': P['baseColorFactor']=[.30,.09,.08,1]; P['roughnessFactor']=.4
    elif n=='cornea': P['baseColorFactor']=[1,1,1,.06]; P['roughnessFactor']=.02; m['alphaMode']='BLEND'
    elif n in('hair','hair_fine','lash'): P['baseColorTexture']=image('o2/hair.png') if 'hairtex' not in material.__dict__ else material.hairtex; material.hairtex=P['baseColorTexture']; P['baseColorFactor']=[*(HC if n!='lash' else (.006,.004,.003)),1]; P['roughnessFactor']=.45; m.update(alphaMode='MASK',alphaCutoff=.4,doubleSided=True)
    else: b=n.replace('_hem',''); c=np.array(C[b])*(.86 if n.endswith('_hem') else 1); P['baseColorFactor']=[*c.tolist(),1]; P['roughnessFactor']=.55 if 'sole' in n else .85; m['doubleSided']=n in('top','bottom','sock','shoe_tongue')
    return m
from PIL import Image; Image.open([f for f in __import__('glob').glob('dl/sys/teeth/teeth_base/*.png') if 'normal' not in f][0]).convert('RGB').resize((512,512),Image.LANCZOS).save('o2/teeth.webp',quality=88)
mi={}; mm=[]
for p in prims:
    if p['mat'] not in mi: mi[p['mat']]=len(mats); mats.append(material(p['mat']))
    w=p['w']; w=np.c_[w,np.zeros((len(w),len(BN)-w.shape[1]))]; o=np.argsort(-w,1)[:,:4]; q=np.take_along_axis(w,o,1); q=q/q.sum(1,keepdims=True); k=np.floor(q*255).astype(int); k[:,0]+=255-k.sum(1); o=np.where(k>0,o,0)
    A=dict(POSITION=add(p['V'].astype(np.float32),5126,'VEC3',mm=True,target=34962),NORMAL=i8(nr(p['N'])),JOINTS_0=add(o.astype(np.uint8),5121,'VEC4',target=34962),WEIGHTS_0=add(k.astype(np.uint8),5121,'VEC4',True,target=34962))
    if 'UV' in p: A['TEXCOORD_0']=add(np.round(np.clip(p['UV'],0,1)*65535).astype(np.uint16),5123,'VEC2',True,target=34962) if p['UV'].min()>=0 and p['UV'].max()<=1 else add(p['UV'].astype(np.float32),5126,'VEC2',target=34962)
    if 'edge' in p: A['TEXCOORD_1']=add(np.c_[np.clip(p['edge']/.2,0,1),0*p['edge']].astype(np.float32),5126,'VEC2',target=34962)
    if 'tan' in p: A['TANGENT']=add(np.c_[np.round(p['tan']*127),np.full(len(p['tan']),127)].astype(np.int8),5120,'VEC4',True,target=34962)
    sh=np.clip(.5+.16*p['shade'],0,1) if 'shade' in p else p.get('ao',np.ones(len(p['V']))); A['COLOR_0']=add(np.c_[np.round(np.repeat(sh[:,None],3,1)*255),np.full(len(sh),255)].astype(np.uint8),5121,'VEC4',True,target=34962)
    T=p['T']; T=T.astype(np.uint16 if len(p['V'])<65536 else np.uint32); pr=dict(attributes=A,indices=add(T.ravel(),5123 if T.dtype==np.uint16 else 5125,'SCALAR',target=34963),material=mi[p['mat']]); me=dict(name=p['name'],primitives=[pr])
    if p.get('M') is not None:
        ts=[]
        for a,Mk in enumerate(p['M']):
            z=np.round(np.clip(Mk,-1,1)*32767).astype(np.int16); t=dict(POSITION=add(np.c_[z,np.zeros(len(z),np.int16)],5122,'VEC3',True,stride=8,target=34962)); acc[-1]['min']=[float(v) for v in (z.min(0)/1).tolist()]; acc[-1]['max']=[float(v) for v in z.max(0).tolist()]
            if p.get('MN') is not None: s=max(1.,float(np.percentile(np.abs(p['MN'][a]),99.95))); t['NORMAL']=i8(np.clip(p['MN'][a]/s,-1,1)); me.setdefault('extras',{}).setdefault('ns',[]).append(round(s,3))
            ts.append(t)
        pr['targets']=ts; me['weights']=[0.]*len(ts)
    meshes.append(me)
for n in BN: N.append(dict(name=n,translation=(J[bi[n]]-(J[bi[PA[n]]] if PA[n] else 0)).tolist()))
for n in BN:
    if PA[n]: N[bi[PA[n]]].setdefault('children',[]).append(bi[n])
def quat(R):
    from scipy.spatial.transform import Rotation as Ro; return Ro.from_matrix(R).as_quat()
for g in('bar_L','bar_R','db_L','db_R'): h=bi['hand_'+g[-1]]; M=R0[g]; N.append(dict(name='grip_'+g,translation=(M[:,3]-J[h]).tolist(),rotation=quat(M[:,:3]).tolist())); N[h].setdefault('children',[]).append(len(N)-1)
ib=np.tile(np.eye(4,dtype=np.float32),(len(BN),1,1)); ib[:,3,:3]=-J; skin=dict(joints=list(range(len(BN))),skeleton=0,inverseBindMatrices=add(ib.reshape(-1,16),5126,'MAT4')); first=len(N)
for i,p in enumerate(prims): N.append(dict(name=p['name'],mesh=i,skin=0))
anims=[]
for l in LIFTS:
    R,P=BD[l]; n=len(R); ti=add(np.arange(n+1,dtype=np.float32)/FPS,5126,'SCALAR',mm=True); acc[-1]['min']=[0.]; acc[-1]['max']=[n/FPS]; sm,ch=[],[]
    def track(node,path,o): sm.append(dict(input=ti,output=o,interpolation='LINEAR')); ch.append(dict(sampler=len(sm)-1,target=dict(node=node,path=path)))
    for k,b in enumerate(BN):
        r=R[:,k] if not PA[b] else np.einsum('fji,fjk->fik',R[:,bi[PA[b]]],R[:,k]); q=quat(r); s=np.sign((q[1:]*q[:-1]).sum(1)); s[s==0]=1; q[1:]*=np.cumprod(s)[:,None]; q=np.r_[q,q[:1]*(1 if q[0]@q[-1]>=0 else -1)]; track(k,'rotation',add(np.round(q*32767).astype(np.int16),5122,'VEC4',True))
    track(0,'translation',add(np.r_[P[:,0],P[:1,0]].astype(np.float32),5126,'VEC3'))
    for i,p in enumerate(prims):
        if p.get('M') is not None: track(first+i,'weights',add(p['tr'][l].astype(np.float32).ravel(),5126,'SCALAR'))
    anims.append(dict(name=l,samplers=sm,channels=ch))
g=dict(asset=dict(version='2.0',generator='reparc lifters',copyright='Body: Meta MHR (Apache-2.0). Face mesh, base skins, teeth: MakeHuman community (CC0). Hair, clothes, shoes, motion: Reparc.'),extensionsUsed=['EXT_texture_webp','KHR_mesh_quantization'],extensionsRequired=['EXT_texture_webp','KHR_mesh_quantization'],scene=0,scenes=[dict(nodes=[0]+list(range(first,len(N))))],nodes=N,meshes=meshes,skins=[skin],materials=mats,textures=tex,images=images,accessors=acc,bufferViews=bv,buffers=[dict(byteLength=0)],animations=anims,extras=dict(normalMorphScale=64,effort={l:np.round(K['CL'][l]['effort'],2).tolist() for l in LIFTS}))
while len(blob)%4: blob.append(0)
g['buffers'][0]['byteLength']=len(blob); j=json.dumps(g,separators=(',',':')).encode(); j+=b' '*(-len(j)%4); open(f'{OUT}/{who}.glb','wb').write(struct.pack('<4sII',b'glTF',2,28+len(j)+len(blob))+struct.pack('<I4s',len(j),b'JSON')+j+struct.pack('<I4s',len(blob),b'BIN\0')+bytes(blob)); print(who,'glb',round(len(blob)/1e6,1),'MB',len(BN),'bones',len(prims),'parts')
