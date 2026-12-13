import numpy as np, cv2, json, sys, dataclasses as dc
from spektrafilm import init_params, simulate
from scipy.ndimage import map_coordinates
def s2l(c): return np.where(c<=0.04045,c/12.92,((c+0.055)/1.055)**2.4)
M=cv2.imread('/home/claude/v50fix/phone_mosaic.png')[...,::-1].astype(float)/255
H,W=M.shape[:2]
GL=np.array([0,0.005,0.01,0.02,0.04,0.08,0.18,0.35,0.6,1.0,1.6,8.0])
def build_input():
    lin=s2l(M); strip=np.zeros((12,W,3)); w=W//len(GL)
    for i,g in enumerate(GL): strip[:,i*w:(i+1)*w]=g
    return np.concatenate([lin,strip],0), w
INP,GW=build_input()
def sim(film, ev, inter=1.0, same=1.0, offs=None):
    p=init_params(film_profile=film, print_profile='kodak_portra_endura')
    p.camera.auto_exposure=False; p.camera.exposure_compensation_ev=ev
    p.io.input_color_space='sRGB'; p.io.input_cctf_decoding=False; p.io.output_color_space='sRGB'; p.io.output_cctf_encoding=True
    fr=p.film_render; fr.grain.active=False; fr.halation.active=False; fr.glare.active=False
    fr.dir_couplers.inhibition_interlayer=inter; fr.dir_couplers.inhibition_samelayer=same
    p.print_render.glare=dc.replace(p.print_render.glare, active=False)
    p.scanner.unsharp_mask=(0.0,0.0); p.scanner.lens_blur=0.0; p.camera.lens_blur_um=0.0; p.enlarger.lens_blur=0.0
    p.camera.film_format_mm=10.26; p.io.scan_film=True
    o=np.clip(np.asarray(simulate(INP,p))[...,:3],0,1)*255
    greys=np.array([o[H+6,i*GW+GW//2] for i in range(len(GL))])
    b_in=greys[0].mean(); w_in=greys[-1].mean()
    o=np.clip(2+(o-b_in)*(243)/(w_in-b_in),0,255)
    return o[:H], np.clip(2+(greys-b_in)*243/(w_in-b_in),0,255)
def lut_apply(png):
    N=33; a=np.asarray(cv2.imread(png)[...,::-1]).astype(float)
    l=np.zeros((N,N,N,3))
    for b in range(N): l[:,:,b]=a[:,b*N:(b+1)*N].transpose(1,0,2)
    u=0.875*(np.clip(INP,0,2)/2)**(1/3)*32
    o=np.stack([map_coordinates(l[...,k],[u[...,0],u[...,1],u[...,2]],order=1) for k in range(3)],-1)
    greys=np.array([o[H+6,i*GW+GW//2] for i in range(len(GL))])
    return o[:H], greys
def metrics(o):
    a=o/255; r,g,b=a[...,0],a[...,1],a[...,2]; L=.2126*r+.7152*g+.0722*b; mx=a.max(-1); mn=a.min(-1)
    m=(L>.08)&(L<.9); sat=(mx-mn)[m].mean()
    hsv=cv2.cvtColor(a.astype(np.float32),cv2.COLOR_RGB2HSV); h=hsv[...,0]; s=hsv[...,1]; v=hsv[...,2]
    gm=(h>40)&(h<170)&(s>0.25)&(v>0.12)&(v<0.95)
    sk=(h>185)&(h<250)&(s>0.12)&(v>0.4)
    q=np.quantile(L,[.5,.98])
    return dict(med=q[0],p98=q[1],sat=sat,green_h=np.median(h[gm]) if gm.sum()>50 else np.nan,green_s=np.median(s[gm]),sky_h=np.median(h[sk]) if sk.sum()>50 else np.nan,sky_s=np.median(s[sk]),skyfrac=sk.mean())
def fmt(d): return ' '.join(f"{k} {v:.3f}" if isinstance(v,float) else f"{k} {v}" for k,v in d.items())
def greyfmt(gr): return ' '.join(f"{int(x[0])}/{int(x[1]-x[0]):+d}/{int(x[2]-x[0]):+d}" for x in gr[1:-1])
if __name__=='__main__':
    ph=metrics(M*255); print('PHONE   ',fmt(ph))
    o,gr=lut_apply('/tmp/old_v.png'); print('OLD8/10 ',fmt(metrics(o))); print('   greys',greyfmt(gr))
    cv2.imwrite('old.png',o[...,::-1].astype(np.uint8))
