import mkpush, numpy as np, dataclasses as dc
from spektrafilm import init_params, simulate
from scipy.optimize import minimize
def params(film,push,pe,y,m):
    p=init_params(film_profile=film, print_profile='kodak_2383')
    p.camera.auto_exposure=False; p.camera.exposure_compensation_ev=-float(push)
    p.io.input_color_space='sRGB'; p.io.input_cctf_decoding=False; p.io.output_color_space='sRGB'; p.io.output_cctf_encoding=True
    fr=p.film_render; fr.grain.active=False; fr.halation.active=False; fr.glare.active=False; fr.density_curve_gamma=mkpush.GAM[push]
    p.print_render.glare=dc.replace(p.print_render.glare, active=False)
    p.enlarger.print_exposure=pe; p.enlarger.y_filter_shift=y; p.enlarger.m_filter_shift=m
    p.scanner.unsharp_mask=(0.0,0.0); p.scanner.lens_blur=0.0; p.camera.lens_blur_um=0.0; p.enlarger.lens_blur=0.0
    p.camera.film_format_mm=10.26
    return p
def grey(p):
    img=np.zeros((1,8,3)); img[0]=0.18
    return np.asarray(simulate(img,p))[...,:3][0,4,:]*255
def solve(film,push):
    target=grey(params(film,0,1.0,0,0))
    def err(v):
        pe,y,m=v; o=grey(params(film,push,np.exp(pe),y*10,m*10)); return np.sum((o-target)**2)
    r=minimize(err,[0,0,0],method='Nelder-Mead',options=dict(xatol=1e-3,fatol=0.05,maxiter=300))
    pe,y,m=r.x; y*=10; m*=10; return np.exp(pe),y,m,target,grey(params(film,push,np.exp(pe),y,m))
if __name__=='__main__':
    import sys
    for push in (1,2):
        pe,y,m,t,o=solve(sys.argv[1],push); print(push,'pe %.3f y %.2f m %.2f'%(pe,y,m),'target',t.round(),'got',o.round(),flush=True)
