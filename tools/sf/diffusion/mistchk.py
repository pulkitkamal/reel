import numpy as np, json, cv2
from types import SimpleNamespace
from spektrafilm.model import diffusion as D
J=json.load(open('/home/claude/reel/tools/sf/diffusion/sf_diffusion.json'))
H,W=432,576
img=np.full((H,W,3),0.02); cv2.circle(img,(200,200),6,(30,30,30),-1); img[300:340,350:500]=0.6   # a lamp and a lit card in a dark room
L=max(H,W); px=35000.0/L
for fam in ['glimmerglass','black_pro_mist','pro_mist','cinebloom']:
    F=J['families'][fam]
    for st in (0.25,1.0):
        ref=D.apply_diffusion_filter_um(img,SimpleNamespace(active=True,strength=st,spatial_scale=1.0,filter_family=fam,halo_warmth=0.0,
              core_intensity=1,halo_intensity=1,bloom_intensity=1,core_size=1,halo_size=1,bloom_size=1),px)
        p=float(np.interp(np.log2(st),np.log2(F['strengths']),F['p_s']))
        sp=F['core']*img.copy()
        for k,s in enumerate(J['sigma_frac']):
            g=cv2.GaussianBlur(img,(0,0),max(s*L,0.3),borderType=cv2.BORDER_REFLECT)
            sp+=np.array([F['weights_rgb'][c][k] for c in range(3)])*g
        ours=(1-p)*img+p*sp
        def stops(x): return np.log2(np.maximum(x,1e-4))
        d=np.abs(stops(ours)-stops(ref))
        print(f'{fam:15s} {st:5} glow near lamp ref {ref[200,240].mean():.4f} ours {ours[200,240].mean():.4f} | far ref {ref[50,500].mean():.4f} ours {ours[50,500].mean():.4f} | max diff {d.max():.3f} stops, mean {d.mean():.4f}')
