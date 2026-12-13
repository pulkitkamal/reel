import sys,numpy as np, dataclasses as dc
from spektrafilm import init_params, simulate
def ramp(film, ev=0.0, prof=None):
    p=init_params(film_profile=film, print_profile='kodak_2383')
    p.camera.auto_exposure=False; p.camera.exposure_compensation_ev=ev
    p.io.input_color_space='sRGB'; p.io.input_cctf_decoding=False; p.io.output_color_space='sRGB'; p.io.output_cctf_encoding=False
    fr=p.film_render; fr.grain.active=False; fr.halation.active=False; fr.glare.active=False
    p.print_render.glare=dc.replace(p.print_render.glare, active=False)
    p.scanner.unsharp_mask=(0.0,0.0); p.scanner.lens_blur=0.0; p.camera.lens_blur_um=0.0; p.enlarger.lens_blur=0.0
    p.io.scan_film=True
    L=2.0**np.arange(-8,3.01,0.25); img=np.repeat(np.repeat(L[None,:,None],3,2),4,0)
    o=np.asarray(simulate(img,p))[0,:,:3]
    return L,o
for f,ev in [('kodak_kodachrome_64',-0.75),('kodak_kodachrome_64_r8',-0.75),('kodak_kodachrome_64_r8',0.0),('fujifilm_velvia_100',-0.5)]:
    L,o=ramp(f,ev); lo=np.log10(np.clip(o,1e-5,None)); ll=np.log10(L)
    g=np.gradient(lo[:,1],ll)
    i18=np.argmin(abs(L-0.18))
    print(f'{f:24s} mid-grey out G {o[i18,1]:.3f}  gamma@0.18 {g[i18]:.2f}  max gamma {g.max():.2f}  white(1.0) {o[np.argmin(abs(L-1))].round(3)}  black(1/256) {o[0].round(4)}  dyn-range %.2f'%(lo[:,1].max()-lo[:,1].min()))
