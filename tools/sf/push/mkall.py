# 13 Dec night: push-1 tables for every real negative film shown, the 200T method (tools/sf/push), each on its Original print
import sys, time, numpy as np, dataclasses as dc
sys.path.insert(0,'/home/claude/reel/tools/sf'); sys.path.insert(0,'/home/claude/reel/tools/sf/push')
import mkpush, timing
from mk_r16 import grid
from spektrafilm import init_params, simulate
from PIL import Image
R='/home/claude/reel/ios/Reel8/Reel8/'
FILMS={'500T':('kodak_vision3_500t','kodak_2383',4,242),'250D':('kodak_vision3_250d','kodak_2383',4,242),
       'P400':('kodak_portra_400','kodak_portra_endura',10,245),'X400':('fujifilm_xtra_400','fujifilm_crystal_archive_typeii',10,245),
       '200T':('kodak_vision3_200t','kodak_2383',4,242)}
def params(film,prt,push,pe=1.0,y=None,m=None):
    p=init_params(film_profile=film, print_profile=prt)
    p.camera.auto_exposure=False; p.camera.exposure_compensation_ev=-float(push)
    p.io.input_color_space='sRGB'; p.io.input_cctf_decoding=False; p.io.output_color_space='sRGB'; p.io.output_cctf_encoding=True
    fr=p.film_render; fr.grain.active=False; fr.halation.active=False; fr.glare.active=False; fr.density_curve_gamma=mkpush.GAM[push]
    p.print_render.glare=dc.replace(p.print_render.glare, active=False)
    p.enlarger.print_exposure=pe
    if y is not None: p.enlarger.y_filter_shift=y; p.enlarger.m_filter_shift=m
    p.scanner.unsharp_mask=(0.0,0.0); p.scanner.lens_blur=0.0; p.camera.lens_blur_um=0.0; p.enlarger.lens_blur=0.0
    p.camera.film_format_mm=10.26; p.io.scan_film=False
    return p
def grey(p):
    img=np.zeros((1,8,3)); img[0]=0.18
    return np.asarray(simulate(img,p))[...,:3][0,4,:]*255
from scipy.optimize import minimize
def table(p): return np.clip(np.asarray(simulate(grid(),p))[...,:3]*255,0,255)
name=sys.argv[1]; film,prt,bo,wo=FILMS[name]
TAG=sys.argv[2] if len(sys.argv)>2 else ''
PAP={'c':'kodak_2383','cp':'kodak_2393','sp':'kodak_portra_endura','bp':'fujifilm_crystal_archive_typeii','ue':'kodak_ultra_endura'}
if TAG: prt=PAP[TAG]
t0=time.time()
base=table(params(film,prt,0))
gd=np.array([base[i,i*33+i] for i in range(33)]); b_in=gd[0].mean(); w_in=gd[32].mean()
lv=lambda t: np.clip(bo+(t-b_in)*(wo-bo)/(w_in-b_in)+0.5,0,255).astype(np.uint8)
ship=np.asarray(Image.open(R+f'sf_r16{TAG}_{name}.png').convert('RGB')).astype(float)
d=np.abs(lv(base).astype(float)-ship); print(name,'normal rebuilt vs shipped: mean %.2f max %.0f'%(d.mean(),d.max()),'%.0fs'%(time.time()-t0),flush=True)
target=grey(params(film,prt,0))
def err(v):
    pe,y,m=v; o=grey(params(film,prt,1,np.exp(pe),y*10,m*10)); return np.sum((o-target)**2)
p0=params(film,prt,0); y0,m0=p0.enlarger.y_filter_shift,p0.enlarger.m_filter_shift
print('default filters y %.2f m %.2f'%(y0,m0))
r=minimize(err,[np.log(0.78),(y0+5.5)/10,(m0-2.2)/10],method='Nelder-Mead',options=dict(xatol=1e-4,fatol=0.01,maxiter=600))
pe,y,m=np.exp(r.x[0]),r.x[1]*10,r.x[2]*10
ship1=None
print(name,'push1 timing pe %.3f y %+.2f m %+.2f'%(pe,y,m),'grey target',target.round(1),'got',grey(params(film,prt,1,pe,y,m)).round(1),flush=True)
pt=table(params(film,prt,1,pe,y,m))
Image.fromarray(lv(pt)).save(f'/tmp/push/sf_r16{TAG}p1_{name}.png')
g1=np.array([pt[i,i*33+i] for i in range(33)])
print(name,'grey ramp normal',[int(v) for v in lv(base)[0:1,0:1].ravel()][:0],[int(x) for x in lv(gd[None])[0][::4].mean(1)],'push1',[int(x) for x in lv(g1[None])[0][::4].mean(1)],'%.0fs'%(time.time()-t0),flush=True)

import os
if os.path.exists(R+f'sf_r16{TAG}p1_{name}.png'):
    sp=np.asarray(Image.open(R+f'sf_r16{TAG}p1_{name}.png').convert('RGB')).astype(float)
    print(name,'push1 vs shipped: mean %.2f max %.0f'%(np.abs(lv(pt).astype(float)-sp).mean(),np.abs(lv(pt).astype(float)-sp).max()))
