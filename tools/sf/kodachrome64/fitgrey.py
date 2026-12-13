# fit the layers' contrast so the film's grey scale crosses over as real Kodachrome does (Kodak Q60-K3 data, 1999:10)
import subprocess, sys, numpy as np, json
sys.path.insert(0, '/tmp/kc'); sys.path.insert(0, '/home/claude/reel/tools/sf'); sys.path.insert(0, '/tmp/ns')
from gam import ramp
from mk_r16 import make
import greylab as G
from scipy.optimize import minimize
from PIL import Image
OUT = '/home/claude/sfrepo/src/spektrafilm/data/profiles/kodak_kodachrome_64_r8.json'
gsK = G.gsK
def lev(t, bo, wo):
    g = np.array([t[i, i * 33 + i] for i in range(33)]); b = g[0].mean(); w = g[32].mean(); return np.clip(bo + (t - b) * (wo - bo) / (w - b) + 0.5, 0, 255).astype(np.uint8)
def build(scale):
    d = np.array([0.0, 0.0, 0.0])
    for it in range(4):
        subprocess.run(['python3', '-I', 'build_k64.py', OUT, ','.join('%.4f' % x for x in d), ','.join('%.4f' % x for x in scale)], check=True, capture_output=True)
        L, o = ramp('kodak_kodachrome_64_r8', 0.0)
        sel = [np.argmin(abs(L - v)) for v in [0.09, 0.18, 0.35]]
        lo = np.log10(o[sel]); e = (lo - lo[:, 1:2]).mean(0)
        if np.abs(e).max() < 0.004: break
        d[0] -= e[0] / 1.4; d[2] -= e[2] / 1.4
    return d
def evaluate(scale, ev=-0.625, save=None):
    d = build(scale)
    t = lev(make('kodak_kodachrome_64_r8', 'kodak_2383', space='sRGB', scan=True, ev=ev).astype(float), 2, 245)
    p = save or '/tmp/ns/fit_tmp.png'; Image.fromarray(t).save(p)
    s = G.grey_lab(p); err = []
    for Lq in [80, 70, 60, 50, 40, 30, 20, 12]:
        k = G.at(gsK, Lq); v = G.at(s, Lq); err += [k[0] - v[0], k[1] - v[1]]
    return float(np.sqrt(np.mean(np.square(err)))), d
log = []
def f(x):
    scale = [x[0], 1.0, x[1]]
    e, d = evaluate(scale); log.append((list(map(float, x)), e, d.tolist())); print('scale R %.3f B %.3f  rms ab err %.2f  balance %s' % (x[0], x[1], e, d.round(3)), flush=True); return e
r = minimize(f, [1.0, 1.0], method='Nelder-Mead', options={'xatol': 0.01, 'fatol': 0.05, 'maxfev': 24})
print('best', r.x, r.fun)
json.dump({'best': list(map(float, r.x)), 'log': log}, open('fitgrey.json', 'w'))
