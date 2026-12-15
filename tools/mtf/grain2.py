import numpy as np, json
from svgp import paths
K = json.load(open('kodak_grain.json')); A48 = np.pi * 24 ** 2
# 250D, 2009 sheet page 4 (measured on the raster): exposure 0 at 67.5 pt, 36.5 pt a unit; density 0 at 554 pt, 61.7 a unit;
# granularity 0.001 at 554 pt, 58.5 pt a decade
X0, XU, Y0, DU, GU = 67.5, 36.5, 554.0, 61.7, 58.5
P = [(d, sw, p) for d, sw, p in paths('q250_4.svg') if len(p) > 15 and p[:, 0].min() < 80 and p[:, 1].min() > 300]
grain = sorted([p for d, sw, p in P if d], key=lambda p: p[:, 1].mean())
dens = sorted([p for d, sw, p in P if not d], key=lambda p: p[:, 1].mean())
assert len(grain) == 3 and len(dens) == 3
ex = np.linspace(0.05, 4.9, 60); res = {}
for c, gp, dp in zip('BGR', grain, dens):
    gp = gp[np.argsort(gp[:, 0])]; dp = dp[np.argsort(dp[:, 0])]
    sig = 0.001 * 10 ** ((Y0 - np.interp(ex, (gp[:, 0] - X0) / XU, gp[:, 1])) / GU)
    D = (Y0 - np.interp(ex, (dp[:, 0] - X0) / XU, dp[:, 1])) / DU; d = D - D.min()
    res[c] = {'d': d.tolist(), 'sigma48': sig.tolist()}
    print('250D', c, 'base %.2f top %.2f' % (D.min(), D.max()), 'grain x1000 at d 0, .5, 1, 1.5:', ' '.join('%.1f' % (1000 * np.interp(q, d, sig)) for q in (0, .5, 1, 1.5)))
K['5207_250D'] = res
json.dump(K, open('kodak_grain.json', 'w'))
