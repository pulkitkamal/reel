import sys, numpy as np, cv2, json, dataclasses as dc
sys.path.insert(0,'/home/claude/reel/tools/sf')
import mk_rollout as MR
from mk_r16 import light
from spektrafilm.runtime.pipeline import SimulationPipeline
from spektrafilm.runtime.topology import Tap
from spektrafilm import init_params
from spektrafilm.runtime.params_builder import digest_params
film='fujifilm_velvia_100'; T='/home/claude/reel/ios/Reel8/Reel8/'
info=json.load(open(T+'sf_split.json'))['VELVIA']; dmax=info['dmax']
# spektrafilm with the couplers' spread on, at 10 um pixels: a bright disc on a dark ground and a coloured edge
H=W=160; px=10.0
img=np.full((H,W,3),0.03); cv2.circle(img,(80,80),30,(0.6,0.6,0.6),-1); img[:,120:]=(0.5,0.08,0.05)
def P(spread):
    p=init_params(film_profile=film,print_profile='kodak_portra_endura')
    p.camera.auto_exposure=False; p.camera.exposure_compensation_ev=0.0
    p.io.input_color_space='sRGB'; p.io.input_cctf_decoding=False; p.io.output_color_space='sRGB'; p.io.output_cctf_encoding=True; p.io.scan_film=True
    fr=p.film_render; fr.grain.active=False; fr.halation.active=False; fr.glare.active=False
    if not spread: fr.dir_couplers.diffusion_size_um=0.0; fr.dir_couplers.diffusion_tail_weight=0.0
    p.scanner.unsharp_mask=(0.0,0.0); p.scanner.lens_blur=0.0; p.camera.lens_blur_um=0.0; p.enlarger.lens_blur=0.0
    p.camera.film_format_mm=W*px/1000; p.debug.deactivate_spatial_effects=False if hasattr(p,'debug') else None
    return SimulationPipeline(digest_params(p))
lin=light(img)  # sRGB light as the app feeds
ref=np.asarray(P(True).process(lin,collect=Tap.CMY_FILM))[...,:3]
loc=np.asarray(P(False).process(lin,collect=Tap.CMY_FILM))[...,:3]
# ours: C from d0 (silver form), spread, then d = loc - sign*s(loc)*(Cb-C)
pipe=P(False); f=pipe._filming_stage; data=f._film.data; dcp=f._film_render.dir_couplers
from spektrafilm.model.couplers import compute_dir_couplers_matrix, compute_density_curves_before_dir_couplers
from spektrafilm.model.density_curves import interpolate_exposure_to_density
le=np.asarray(data.log_exposure); D=np.asarray(data.density_curves); D=D-np.nanmin(D,axis=0)
M=compute_dir_couplers_matrix(dcp)*dcp.amount
D0=compute_density_curves_before_dir_couplers(D,le,M,positive=True)
lr=np.asarray(pipe.process(lin,collect=Tap.LOG_E_FILM))[...,:3]
d0=interpolate_exposure_to_density(lr,D,le,1.0)
sil=np.nanmax(D,axis=0)-d0
C=sil@M
s=20/px; G=cv2.GaussianBlur(C,(0,0),s)
lam=200/px; tail=0.6235*cv2.GaussianBlur(C,(0,0),0.9401*lam)+0.3765*cv2.GaussianBlur(C,(0,0),2.5177*lam)
Cb=0.94*G+0.06*tail
sk=cv2.imread(T+'sf_s16k_VELVIA.png',cv2.IMREAD_UNCHANGED)[0,:,::-1]/65535*info['slope_scale']
idx=np.clip(loc/dmax*255,0,255); slope=np.stack([np.interp(idx[...,k],np.arange(256),sk[:,k]) for k in range(3)],-1)
ours=np.maximum(loc+slope*(Cb-C),0)
print('effect size (ref-loc) max %.3f mean %.4f'%(np.abs(ref-loc).max(),np.abs(ref-loc).mean()))
print('ours vs ref        max %.3f mean %.4f'%(np.abs(ours-ref).max(),np.abs(ours-ref).mean()))
print('wrong sign vs ref  max %.3f'%np.abs(np.maximum(loc-slope*(Cb-C),0)-ref).max())
