import json,numpy as np,sys
from fit import *
PR='/home/claude/sfrepo/src/spektrafilm/data/profiles/'
src,dst,ev=sys.argv[1],sys.argv[2],float(sys.argv[3])
B=json.load(open(PR+src+'.json')); ls0=np.array(B['data']['log_sensitivity'],float)
off=np.zeros(3)
for it in range(8):
    P=json.loads(json.dumps(B)); P['data']['log_sensitivity']=(ls0+off[None]).tolist(); P['info']['stock']=dst
    json.dump(P,open(PR+dst+'.json','w'))
    o,gr=sim(dst,ev)
    mid=gr[5:9].astype(float)  # 0.08..0.6
    lr=np.log10(np.maximum(mid,1)); e=(lr-lr[:,:1]).mean(0)
    print(it,off.round(3),greyfmt(gr),flush=True)
    off[1]-=e[1]*0.9; off[2]-=e[2]*0.9
print('final',off.round(3)); print(fmt(metrics(o)))
cv2.imwrite(f'o_{dst}.png',o[...,::-1].astype(np.uint8))
