import json, numpy as np, sys, os
os.chdir('/home/claude/reel/tools/sf/velvia50')
PR='/home/claude/sfrepo/src/spektrafilm/data/profiles/'
P100=json.load(open(PR+'fujifilm_velvia_100.json')); P50=json.load(open(PR+'fujifilm_velvia_50.json'))
off=np.load('ls_off.npy') if os.path.exists('ls_off.npy') else np.zeros(3)
print('ls_off',off)
for name,keys in {'vx_curves':['density_curves','density_curves_layers'],'vx_sens':['log_sensitivity'],'vx_dye':['channel_density']}.items():
    P=json.loads(json.dumps(P100))
    for k in keys: P['data'][k]=P50['data'][k]
    P['info']['stock']=name
    json.dump(P,open(PR+name+'.json','w'))
