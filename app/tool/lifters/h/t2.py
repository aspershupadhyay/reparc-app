import sys; sys.path.insert(0,'h'); from mhr import *; from clay import *
mode=sys.argv[1] if __name__=='__main__' else None
def light(s,z=1.3,x=0):
    for o in list(bpy.data.objects):
        if o.type=='LIGHT': bpy.data.objects.remove(o)
    for r,e,c in((( 55,0,35),2.6,(1,.94,.86)),((60,0,-60),.6,(.8,.9,1)),((-60,0,20),1.6,(.8,.9,1))):
        l=bpy.data.lights.new('s','SUN'); l.energy=e; l.angle=.2; l.color=c; o=bpy.data.objects.new('s',l); o.rotation_euler=[math.radians(a) for a in r]; s.collection.objects.link(o)
if mode=='body':
    s=scene(1900,1000,12); light(s); V=[]
    for k in range(20):
        for sg in(2.2,-2.2): i=np.zeros(45); i[k]=sg; V.append(ev(i)[0][0])
    pose=None
    for n,v in enumerate(V): r,c=divmod(n,20); mesh(v+np.array([0,-(r)*1.85,0]),F,x=(c-9.5)*.9,sub=0)
    c=cam((0,-30,.0),(0,0,0),58); c.data.type='ORTHO'; c.data.ortho_scale=18.2; shot('t_body.png')
elif mode=='head':
    s=scene(1900,1000,12); light(s); keep=np.where(ev()[0][0][:,1]>1.44)[0]; m=np.zeros(18439,bool); m[keep]=1; F2=F[m[F].all(1)]
    for k in range(20):
        for q,sg in enumerate((2.5,-2.5)):
            i=np.zeros(45); i[20+k]=sg; v=ev(i)[0][0]; r=(k//10)*2+q; c=k%10; a=math.radians(-28); R=np.array([[np.cos(a),0,np.sin(a)],[0,1,0],[-np.sin(a),0,np.cos(a)]]); mesh((v-[0,1.6,0])@R.T+np.array([0,-r*.29,0]),F2,x=(c-4.5)*.235,sub=0)
    c=cam((0,-10,-.435),(0,0,-.435),58); c.data.type='ORTHO'; c.data.ortho_scale=2.4; shot('t_head.png')
