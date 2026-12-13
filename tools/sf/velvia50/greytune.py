import sys, json, numpy as np, time
sys.path.insert(0,'/home/claude/reel/tools/sf')
from spektrafilm import init_params, simulate
import mk_r16
def grey_out(film, ev, levels=(0.05,0.18,0.5)):
    p=init_params(film_profile=film, print_profile='kodak_portra_endura')
    p.camera.auto_exposure=False; p.camera.exposure_compensation_ev=ev
    p.io.input_color_space='sRGB'; p.io.input_cctf_decoding=False; p.io.output_color_space='sRGB'; p.io.output_cctf_encoding=True
    fr=p.film_render; fr.grain.active=False; fr.halation.active=False; fr.glare.active=False
    import dataclasses as dc
    p.print_render.glare=dc.replace(p.print_render.glare, active=False)
    p.scanner.unsharp_mask=(0.0,0.0); p.scanner.lens_blur=0.0; p.camera.lens_blur_um=0.0; p.enlarger.lens_blur=0.0
    p.camera.film_format_mm=10.26; p.io.scan_film=True
    img=np.zeros((len(levels),8,3)); 
    for i,l in enumerate(levels): img[i,:,:]=l
    o=np.asarray(simulate(img,p))[...,:3]
    return o[:,4,:]
if __name__=='__main__':
    t=time.time(); print(grey_out(sys.argv[1], float(sys.argv[2])).round(3), round(time.time()-t,1),'s')
