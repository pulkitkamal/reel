import json, numpy as np, subprocess, sys
PF='/home/claude/sfrepo/src/spektrafilm/data/profiles/fujifilm_velvia_50.json'
base=json.load(open(PF)); ls0=np.array(base['data']['log_sensitivity'],float)
def run(off, ev):
    P=json.loads(json.dumps(base)); P['data']['log_sensitivity']=(ls0+np.array(off)[None,:]).tolist()
    json.dump(P,open(PF,'w'))
    out=subprocess.run([sys.executable,'greytune.py','fujifilm_velvia_50',str(ev)],capture_output=True,text=True).stdout
    rows=[l for l in out.splitlines() if l.strip().startswith('[')]
    vals=np.array([[float(x) for x in l.replace('[','').replace(']','').split()[:3]] for l in rows])
    return vals
off=np.zeros(3); ev=0.8
for it in range(6):
    v=run(off,ev); g=v[1]
    print(it, off.round(3), v.round(3).tolist())
    # density slope ~ out change; adjust in log exposure: small step proportional to log ratio
    off[1]+=0.8*np.log10(g[0]/g[1]); off[2]+=0.8*np.log10(g[0]/g[2])
np.save('ls_off.npy',off)
