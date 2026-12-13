import sys,numpy as np
sys.path.insert(0,'/tmp/kc'); from gam import ramp
for f,ev in [('kodak_kodachrome_64_r8',0.0),('fujifilm_velvia_100',0.0),('kodak_ektachrome_100',0.0)]:
    L,o=ramp(f,ev)
    print(f)
    for lv in [0.01,0.04,0.09,0.18,0.35,0.6,1.0,1.6]:
        i=np.argmin(abs(L-lv)); r,g,b=o[i]; print('   light %.2f  out %.3f  r/g %.3f b/g %.3f'%(lv,g,r/g,b/g))
