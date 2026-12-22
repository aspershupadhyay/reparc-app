"""Sunset skyline outside the window, out of focus. Own drawing."""
import numpy as np; from PIL import Image,ImageDraw,ImageFilter
W,H=2048,1024; r=np.random.default_rng(12); y=np.linspace(1,0,H)[:,None,None]; st=[(0,(.10,.06,.08)),(.30,(.42,.19,.16)),(.385,(1.0,.50,.24)),(.47,(1.0,.47,.32)),(.62,(.72,.36,.42)),(.82,(.34,.28,.48)),(1,(.13,.17,.36))]
a=np.concatenate([np.interp(y[...,0],[s[0] for s in st],[s[1][k] for s in st])[...,None] for k in range(3)],-1)*np.ones((1,W,1)); x=np.linspace(0,1,W)[None]; sun=np.exp(-(((x-.60)*2)**2+((y[...,0]-.40))**2)/.012); a+=sun[...,None]*np.array([1.6,1.0,.45])
c=np.zeros((H,W)); 
for k in range(5): 
    n=np.asarray(Image.fromarray((r.random((3*2**k+2,2*2**k+2))*255).astype(np.uint8)).resize((W,H),Image.BICUBIC))/255.; c+=n*.5**k
c=np.clip((c/1.94-.52)*5,0,1)*np.clip((y[...,0]-.42)/.12,0,1)*np.clip((1-y[...,0])/.3,0,1); a=a*(1-.55*c[...,None])+.55*c[...,None]*np.array([1.0,.52,.42])
s=np.clip(a,0,1)**(1/2.2); im=Image.fromarray((s*255).astype(np.uint8))
def layer(col,h0,h1,n,base,blur,lights):
    global im
    L=im.copy(); d=ImageDraw.Draw(L); x0=-20
    while x0<W:
        w=int(r.uniform(34,110)); h=int(r.uniform(h0,h1)); top=base-h; d.rectangle([x0,top,x0+w,H],fill=col)
        if r.random()<.3: d.rectangle([x0+w*.3,top-r.uniform(8,30),x0+w*.6,top],fill=col)
        for _ in range(int(w*h*lights)): lx,ly=r.uniform(x0+4,x0+w-4),r.uniform(top+6,base+60); q=r.uniform(1.6,3.2); d.ellipse([lx-q,ly-q,lx+q,ly+q],fill=tuple(int(v) for v in np.array([255,196,120])*r.uniform(.7,1)))
        x0+=w+int(r.uniform(-6,26))
    im=L.filter(ImageFilter.GaussianBlur(blur))
layer((150,82,84),20,120,0,690,5,.0); layer((86,50,66),50,210,0,720,4,.0016); layer((40,28,44),20,130,0,800,3.5,.0024)
d=ImageDraw.Draw(im)
def palm(px,py,h,lean,sc):
    pts=[(px+lean*(t**2)*h,py-h*t) for t in np.linspace(0,1,20)]; [d.line([pts[i],pts[i+1]],fill=(20,14,24),width=int(sc*(10-4*i/19))) for i in range(19)]; tx,ty=pts[-1]
    for a_ in np.linspace(-2.9,-.2,11):
        q=[(tx+np.cos(a_)*l*sc*80,ty+np.sin(a_)*l*sc*52+(l**2.2)*sc*62) for l in np.linspace(0,1,14)]
        for i in range(13):
            d.line([q[i],q[i+1]],fill=(20,14,24),width=int(3*sc)); [d.line([q[i],(q[i][0]+e*sc*6,q[i][1]+sc*24*np.sin(np.pi*(i+1)/14.5))],fill=(20,14,24),width=max(1,int(2.4*sc))) for e in(-1,0,1)]

im.filter(ImageFilter.GaussianBlur(7)).save('viewer/sky.webp',quality=86); im.resize((1024,512)).save('sky.png')
