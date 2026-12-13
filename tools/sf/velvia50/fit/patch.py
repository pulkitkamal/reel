import sys, numpy as np, time, dataclasses as dc
from spektrafilm import init_params, simulate
def lin(c): c=np.array(c)/255; return np.where(c<=0.04045,c/12.92,((c+0.055)/1.055)**2.4)
PATCH={'g05':[60]*3,'g18':[118]*3,'g40':[170]*3,'g70':[218]*3,'g90':[243]*3,
 'sky':[120,150,200],'hazesky':[180,198,210],'leaf':[60,90,40],'leaf2':[90,130,60],'beige':[177,162,142],'skin':[200,150,120],'red':[180,40,40]}
def run(film, ev):
    p=init_params(film_profile=film, print_profile='kodak_portra_endura')
    p.camera.auto_exposure=False; p.camera.exposure_compensation_ev=ev
    p.io.input_color_space='sRGB'; p.io.input_cctf_decoding=False; p.io.output_color_space='sRGB'; p.io.output_cctf_encoding=True
    fr=p.film_render; fr.grain.active=False; fr.halation.active=False; fr.glare.active=False
    p.print_render.glare=dc.replace(p.print_render.glare, active=False)
    p.scanner.unsharp_mask=(0.0,0.0); p.scanner.lens_blur=0.0; p.camera.lens_blur_um=0.0; p.enlarger.lens_blur=0.0
    p.camera.film_format_mm=10.26; p.io.scan_film=True
    img=np.zeros((len(PATCH),8,3))
    for i,v in enumerate(PATCH.values()): img[i]=lin(v)
    o=np.asarray(simulate(img,p))[...,:3][:,4,:]
    return o
if __name__=='__main__':
    film=sys.argv[1]; ev=float(sys.argv[2]); o=run(film,ev)
    print(film,ev)
    for k,v in zip(PATCH,o): print(f"  {k:8s} {np.round(np.clip(v,0,1)*255).astype(int)}")
