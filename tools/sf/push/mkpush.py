# Vision3 200T push tables (13 Dec). Push = rated N stops faster (camera under N stops) and developed longer.
# Development: each colour's curve steepened about log exposure 0 by Kodak's measured Portra 800 push data
# (spektrafilm kodak_portra_800 vs _push1/_push2, fitted: push1 R x1.269 G x1.195 B x1.258; push2 R x1.396 G x1.309 B x1.385)
# - the only measured push data in the film data. The lab prints to normal density (print exposure compensation on).
import sys, numpy as np, dataclasses as dc
sys.path.insert(0,'/home/claude/reel/tools/sf')
from mk_r16 import grid
from spektrafilm import init_params, simulate
from PIL import Image
GAM={0:(1,1,1),1:(1.269,1.195,1.258),2:(1.396,1.309,1.385)}
def make(film,prt,push,flash=0.0):
    p=init_params(film_profile=film, print_profile=prt)
    p.camera.auto_exposure=False; p.camera.exposure_compensation_ev=-float(push)
    p.io.input_color_space='sRGB'; p.io.input_cctf_decoding=False; p.io.output_color_space='sRGB'; p.io.output_cctf_encoding=True
    fr=p.film_render; fr.grain.active=False; fr.halation.active=False; fr.glare.active=False
    fr.density_curve_gamma=GAM[push]
    p.print_render.glare=dc.replace(p.print_render.glare, active=False)
    p.scanner.unsharp_mask=(0.0,0.0); p.scanner.lens_blur=0.0; p.camera.lens_blur_um=0.0; p.enlarger.lens_blur=0.0
    p.camera.film_format_mm=10.26; p.io.scan_film=False
    g=grid()+flash*0.18
    out=np.clip(np.asarray(simulate(g,p))[...,:3]*255,0,255)
    return out
if __name__=='__main__':
    film,tag=sys.argv[1],sys.argv[2]
    base=None
    for push in (0,1,2):
        t=make(film,'kodak_2383',push)
        gd=np.array([t[i,i*33+i] for i in range(33)])
        if push==0: b_in=gd[0].mean(); w_in=gd[32].mean()
        o=4+(t-b_in)*238/(w_in-b_in)      # the same scanner levels as the normal table, so a push shows its own blacks and whites
        name=f'/tmp/sf_r16{"" if push==0 else "p%d"%push}_{tag}.png'
        Image.fromarray(np.clip(o+0.5,0,255).astype(np.uint8)).save(name)
        print(push,name,'grey ramp',[int(v) for v in gd[::4].mean(1)],flush=True)
