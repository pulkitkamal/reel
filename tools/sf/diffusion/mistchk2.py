import numpy as np, json, cv2
from types import SimpleNamespace
from spektrafilm.model import diffusion as D
J=json.load(open('/home/claude/reel/tools/sf/diffusion/sf_diffusion.json'))
H=W=801; L=576; px=35000.0/L
img=np.zeros((H,W,3)); img[400,400]=1.0
fam='pro_mist'; F=J['families'][fam]
ref=D.apply_diffusion_filter_um(img,SimpleNamespace(active=True,strength=1.0,spatial_scale=1.0,filter_family=fam,halo_warmth=0.0,core_intensity=1,halo_intensity=1,bloom_intensity=1,core_size=1,halo_size=1,bloom_size=1),px)
p=F['p_s'][3]
sp=F['core']*img.copy()
for k,s in enumerate(J['sigma_frac']):
    g=cv2.GaussianBlur(img,(0,0),max(s*L,0.3),borderType=cv2.BORDER_CONSTANT)
    sp+=np.array([F['weights_rgb'][c][k] for c in range(3)])*g
ours=(1-p)*img+p*sp
yy,xx=np.mgrid[:H,:W]; r=np.hypot(yy-400,xx-400)
for R in (2,5,10,20,40,80,160,300):
    m=(r>=R*0.9)&(r<R*1.1)
    print(R, 'ref %.3e ours %.3e'%(ref[m,1].mean(),ours[m,1].mean()))
print('sum ref',ref[...,1].sum(),'ours',ours[...,1].sum())
print('--- against the analytic profile (no pixel sampling)')
for R in (2,5,10,20,40,80,160):
    prof=D.diffusion_filter_radial_profile(np.array([R*px]),family=fam)['total_per_channel'][1][0]*px*px
    m=(r>=R*0.97)&(r<R*1.03)
    print(R,'analytic %.3e ours %.3e ratio %.2f'%(p*prof, ours[m,1].mean(), ours[m,1].mean()/(p*prof)))
