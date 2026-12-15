import numpy as np, json
from svgp import paths
X0, XU = 66.96, 37.31            # exposure 0 and points per log-exposure unit (500T page, measured on the raster)
Y0, DU, GU = 344.6, 61.2, 57.6   # density 0 / granularity 0.001 line; points per density unit; per decade of granularity
A48 = np.pi * 24**2              # Kodak's 48-micrometre round aperture, square micrometres
films = {'5219_500T': ('dash', 'line_thin'), '5203_50D': ('thick', 'thin'), '5213_200T': ('thick', 'thin')}
out = {}
for f, kind in films.items():
    P = [(d, sw, p) for d, sw, p in paths('p4_%s.svg' % f) if len(p) > 15 and p[:, 0].min() < 80 and p[:, 0].max() < 260]
    if kind[0] == 'dash': grain = [p for d, sw, p in P if d]; dens = [p for d, sw, p in P if not d]
    else: grain = [p for d, sw, p in P if sw > 1.5]; dens = [p for d, sw, p in P if sw < 1.5]
    # dashed curves may come in pieces: join pieces that share no x range into one curve by their height
    grain = sorted(grain, key=lambda p: p[:, 1].mean()); dens = sorted(dens, key=lambda p: p[:, 1].mean())
    assert len(dens) == 3, (f, len(dens), len(grain))
    if len(grain) > 3: print(f, 'grain pieces', len(grain))
    grain = grain[:3]
    names = 'BGR'                # top to bottom: blue highest density and highest grain
    ex = np.linspace(0.05, 4.9, 60)
    res = {}
    for c, gp, dp in zip(names, grain, dens):
        gp = gp[np.argsort(gp[:, 0])]; dp = dp[np.argsort(dp[:, 0])]
        e_g = (gp[:, 0] - X0) / XU; e_d = (dp[:, 0] - X0) / XU
        sig = 0.001 * 10 ** ((Y0 - np.interp(ex, e_g, gp[:, 1])) / GU)
        D = (Y0 - np.interp(ex, e_d, dp[:, 1])) / DU
        d = D - D.min()          # the app's negative density: above the film's own base and mask
        res[c] = (d, sig)
        print(f, c, 'base %.2f top %.2f' % (D.min(), D.max()), 'grain x1000 at d 0, 0.5, 1.0, 1.5:',
              ' '.join('%.1f' % (1000 * np.interp(q, d, sig)) for q in (0, 0.5, 1.0, 1.5)))
    out[f] = {c: {'d': r[0].tolist(), 'sigma48': r[1].tolist()} for c, r in res.items()}
json.dump(out, open('kodak_grain.json', 'w'))
