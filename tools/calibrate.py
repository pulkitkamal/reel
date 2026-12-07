"""Neutral calibration (7 Dec): for each film, find the smallest change to its white balance (wb) that turns grey grey,
then re-measure. Uses tools/lookbench.py's copy of the film's colour math."""
import sys, json, os
sys.path.insert(0, os.path.dirname(__file__))
import numpy as np, lookbench as lb
from scipy.optimize import minimize
stocks, char = lb.load()
greys = np.array([lb.CHART[k] for k in ['grey 8', 'grey 6.5', 'grey 5', 'grey 3.5', 'white']], float) / 255
def cast(st, ch):
    o = lb.film(greys, st, ch, {'reset': 1}); return float(np.sum((o - o.mean(-1, keepdims=True)) ** 2))
out = {}
for fid in stocks:
    if fid not in char or stocks[fid]['bw'] > 0.5: continue
    st0 = stocks[fid]
    def f(x):
        st = dict(st0); st['wb'] = [st0['wb'][0] * np.exp(x[0]), st0['wb'][1], st0['wb'][2] * np.exp(x[1])]
        return cast(st, char[fid]) + 0.002 * (x[0] ** 2 + x[1] ** 2)
    r = minimize(f, [0, 0], method='Nelder-Mead', options={'xatol': 1e-4, 'fatol': 1e-7})
    out[fid] = [round(float(np.exp(r.x[0])), 3), round(float(np.exp(r.x[1])), 3)]
json.dump(out, open('/tmp/wbfix.json', 'w'), indent=0)
print(out)
