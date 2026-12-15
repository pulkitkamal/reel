import numpy as np, json
from svgp import paths
# Kodak Ektachrome 100D 7294 sheet (H1-7294t, Sept 2018) page 3, axis label centres from pdftotext -bbox
lx = np.polyfit([82.15, 139.12, 200.65, 264.7], [-3, -2, -1, 0], 1)
ly = np.polyfit([282.6, 321.6, 360.6, 399.6, 438.6], [4, 3, 2, 1, 0], 1)
gy = np.polyfit([364.8, 377.5, 392.4, 403.9, 414.5, 428.1, 439.0], np.log10([.1, .05, .02, .01, .005, .002, .001]), 1)
print('x per unit %.1f  density per unit %.1f  decade %.1f' % (1/lx[0], -1/ly[0], -1/gy[0]))
P = [(d, sw, p) for d, sw, p in paths('p_7294_3.svg') if len(p) > 15 and 290 < p[:, 1].min() and p[:, 1].max() < 445 and p[:, 0].max() < 270]
for d, sw, p in P: print('dash' if d else 'line', sw, len(p), 'x %.0f-%.0f y %.0f-%.0f' % (p[:,0].min(), p[:,0].max(), p[:,1].min(), p[:,1].max()))
dens = {'R': P[0][2], 'G': P[1][2], 'B': P[2][2]}; grn = {'R': P[3][2], 'G': P[4][2], 'B': P[5][2]}
K = json.load(open('kodak_grain.json')); res = {}
for c in 'RGB':
    dp = dens[c][np.argsort(dens[c][:, 0])]; gp = grn[c][np.argsort(grn[c][:, 0])]
    x0 = max(dp[0, 0], gp[0, 0]); x1 = min(dp[-1, 0], gp[-1, 0]); xs = np.linspace(x0, x1, 60)
    D = np.polyval(ly, np.interp(xs, dp[:, 0], dp[:, 1])); sg = 10 ** np.polyval(gy, np.interp(xs, gp[:, 0], gp[:, 1]))
    d = D - D.min(); res[c] = {'d': d.tolist(), 'sigma48': sg.tolist()}
    o = np.argsort(d)
    print(c, 'Dmin %.2f Dmax %.2f' % (D.min(), D.max()), 'grain x1000 at density above base 0.2,0.5,1,1.5,2,2.5:', ' '.join('%.1f' % (1000*np.interp(q, d[o], sg[o])) for q in (.2,.5,1,1.5,2,2.5)))
K['7294_100D'] = res; json.dump(K, open('kodak_grain.json', 'w'))
