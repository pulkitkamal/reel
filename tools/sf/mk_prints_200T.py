import sys, numpy as np
sys.path.insert(0,'/home/claude/reel/tools/sf')
from mk_r16 import make
from PIL import Image
papers={'cp':'kodak_2393','sp':'kodak_portra_endura','bp':'fujifilm_crystal_archive_typeii','ue':'kodak_ultra_endura'}
for tag,paper in papers.items():
    t=make('kodak_vision3_200t',paper,space='sRGB').astype(float)
    g=np.array([t[i,i*33+i] for i in range(33)]); b=g[0].mean(); w=g[32].mean()
    o=4+(t-b)*(242-4)/(w-b); Image.fromarray(np.clip(o+0.5,0,255).astype(np.uint8)).save(f'/tmp/ns/fix200/sf_r16{tag}_200T.png'); print(tag,'black %.1f white %.1f'%(b,w),flush=True)
