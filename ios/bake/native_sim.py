# Runs the iPhone colour path (as written in Shaders.metal) in Python on the web's input picture,
# and compares it with the web render of the same film. Usage: native_sim.py STOCK [cyan magenta yellow]
import sys, numpy as np
from PIL import Image
st=sys.argv[1]; cmy=np.array([float(v) for v in sys.argv[2:5]]) if len(sys.argv)>4 else np.zeros(3)
src=np.asarray(Image.open('/tmp/chk_src.png').convert('RGB')).astype(np.float32)/255
web=np.asarray(Image.open('/tmp/chk_web_%s.png'%st).convert('RGB')).astype(np.float32)/255
H,W=web.shape[:2]; ys,xs=np.mgrid[0:H,0:W]
px=((xs+.5)/W-.5)*.97+.5; py=((ys+.5)/H-.5)*.97+.5
inp=src[np.clip((py*src.shape[0]).astype(int),0,src.shape[0]-1),np.clip((px*src.shape[1]).astype(int),0,src.shape[1]-1)]
name='BW' if st=='B&W' else st
lut=np.frombuffer(open('/home/claude/ios/bake/web_%s.bin'%name,'rb').read(),np.uint8).reshape(33,33,33,4)[...,:3].astype(np.float32)/255
def apply(c):
    f=np.clip(c,0,1)*32; i0=np.floor(f).astype(int).clip(0,31); t=f-i0
    r0,g0,b0=i0[...,0],i0[...,1],i0[...,2]; tr,tg,tb=t[...,0:1],t[...,1:2],t[...,2:3]
    L=lambda b,g,r: lut[b,g,r]
    c0=(L(b0,g0,r0)*(1-tr)+L(b0,g0,r0+1)*tr)*(1-tg)+(L(b0,g0+1,r0)*(1-tr)+L(b0,g0+1,r0+1)*tr)*tg
    c1=(L(b0+1,g0,r0)*(1-tr)+L(b0+1,g0,r0+1)*tr)*(1-tg)+(L(b0+1,g0+1,r0)*(1-tr)+L(b0+1,g0+1,r0+1)*tr)*tg
    return c0*(1-tb)+c1*tb
c=inp**2.2                                   # BT.709 camera path: pow(rgb, 2.2)
c=c*np.exp2(-0.5*cmy)                         # colour head
pass  # SDR: no shoulder
g=np.clip(c,0,1)**(1/2.2)
out=apply(g)
from PIL import ImageFilter
a=Image.fromarray((out*255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(3)); b=Image.fromarray((web*255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(3))
d=np.abs(np.asarray(a,float)-np.asarray(b,float))[60:-60,60:-60]
print('%s colour diff mean %.2f 95th %.1f'%(st,d.mean(),np.percentile(d,95)))
Image.fromarray(np.concatenate([(web*255).astype(np.uint8),(out*255).astype(np.uint8)],1)).resize((960,360)).save('/tmp/sim_%s.png'%name)
