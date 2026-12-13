import subprocess,sys,numpy as np
sys.path.insert(0,'/tmp/kc')
from gam import ramp
OUT='/home/claude/sfrepo/src/spektrafilm/data/profiles/kodak_kodachrome_64_r8.json'
d=np.array([0.0,0.0,0.0])
for it in range(6):
    subprocess.run(['python3','-I','build_k64.py',OUT,','.join('%.4f'%x for x in d)],check=True,capture_output=True)
    L,o=ramp('kodak_kodachrome_64_r8',0.0)
    sel=[np.argmin(abs(L-v)) for v in [0.09,0.18,0.35]]
    lo=np.log10(o[sel]); e=(lo-lo[:,1:2]).mean(0)   # log ratio to green
    i18=np.argmin(abs(L-0.18))
    print(it,'delta',d.round(4),'r/g b/g at 0.18: %.3f %.3f'%(o[i18,0]/o[i18,1],o[i18,2]/o[i18,1]),flush=True)
    # positive curve: more exposure -> less density -> more light. Output log ratio too low -> give that layer more exposure (shift curve: target uses le+off+delta => larger delta = layer more exposed)
    d[0]-=e[0]/1.4; d[2]-=e[2]/1.4
np.save('balance.npy',d)
