"""Shape a three-element lens (crown, flint, crown; iris at the middle glass) toward a character: how much each point
spreads from the centre to the corner, which way (along the circle: swirl; along the radius), and how much light the
corners keep. Everything is traced; only the curves and gaps are chosen."""
import numpy as np, design as D, json, sys
from scipy.optimize import minimize
G = ('N-SK16', 'N-F2', 'N-SK16')
# (14 Dec, Pulkit picked "a") a house lens shows a 1.5x view of the phone's: 39 mm on the 35mm still frame (+-29 degrees),
# a view classic glass covers into the corners; the app zooms the phone to 1.5x with it
EFL = 39.0
TK = EFL / 50.0      # the textbook triplet's thicknesses and gaps, scaled
def make(x, fno):
    """a real lens of EFL mm: curves (1/mm) and air gaps chosen; glass 1.70 / 0.52 / 1.54 mm thick (the textbook Cooke triplet's, scaled); each rim the f-number's axial beam
    there plus a share (rho) chosen for the front and the back glass, which is what shades the corners into a cat-eye"""
    c1, c2, c3, c4, c5, c6, g1, g2, rf, rr = x
    g1, g2 = max(abs(g1), 0.3), max(abs(g2), 0.3)
    rows = [(1 / c1, 3.25896 * TK, 50, G[0]), (1 / c2, g1, 50, 'air'), (1 / c3, 0.99997 * TK, 50, G[1]), (1 / c4, g2, 50, 'air'),
            (1 / c5, 2.95208 * TK, 50, G[2]), (1 / c6, 0.0, 50, 'air')]
    S, st = D.build(rows, 4, g2 * 0.35, 1.0)
    efl, _ = D.paraxial(S)
    if not np.isfinite(efl) or efl <= 5: return None
    epr = efl / fno / 2
    # the axial beam's height at each surface and at the iris (paraxial marginal ray)
    y, u, n = epr, 0.0, 1.0; hs = []
    for i, s in enumerate(S):
        hs.append(abs(y))
        n2 = s['n'][0] if s['glass'] != 'air' else 1.0; c = 1 / s['r']; u = (n * u - y * c * (n2 - n)) / n2; n = n2
        if i == 3: yi = y + u * st['distance_mm']
        if i < len(S) - 1: y += u * s['t']
    st['radius'] = abs(yi)
    for i in (0, 1): S[i]['h'] = hs[i] * (1 + abs(rf))
    for i in (2, 3): S[i]['h'] = hs[i] * 1.6
    for i in (4, 5): S[i]['h'] = hs[i] * (1 + abs(rr))
    return S, st, epr
F = [0.0, 0.25, 0.5, 0.75, 1.0]
def measure(m):
    S, st, epr = m
    efl, bfd = D.paraxial(S); zl = D.zlen(S)
    best = None
    for dz in np.linspace(-0.4, 0.4, 9):
        sp = D.spots(S, st, epr, [0, 0.3], n=15, focus=zl + bfd + dz)
        sp = [x for x in sp if len(x[0]) >= 5]
        if not sp: continue
        c = np.mean([np.hypot(r.std(), t.std()) for r, t, a in sp])
        if best is None or c < best[0]: best = (c, zl + bfd + dz)
    if best is None: return None
    sp = D.spots(S, st, epr, F, n=17, focus=best[1])
    a0 = sp[0][2]
    res = []
    for fr, (r, t, a) in zip(F, sp):
        if len(r) < 5: res.append((20.0, 20.0, 0.0)); continue      # no light there: as bad as can be, so the search moves away
        res.append((r.std() * 1000, t.std() * 1000, a / a0 * np.cos(np.arctan(fr * 21.63 / efl)) ** 4))
    return res, best[1]
def cost(x, target, fno):
    m = make(x, fno)
    if m is None: return 1e6
    r = measure(m)
    if r is None: return 1e6
    res, _ = r; c = 4 * ((D.paraxial(m[0])[0] - EFL) / EFL * 10) ** 2
    for (rad, tan, light), (trad, ttan, tl) in zip(res, target):
        c += ((rad - trad) / (0.5 + trad)) ** 2 + ((tan - ttan) / (0.5 + ttan)) ** 2 + 10 * (light - tl) ** 2
    return c
if __name__ == '__main__':
    name = sys.argv[1]; fno = float(sys.argv[2])
    target = json.loads(sys.argv[3])          # per field: [along radius, across, light]
    # start: the textbook Cooke triplet (f 50, f/5, +-20 deg; SK16 / F2 / SK16), scaled to EFL
    k = 50.0 / EFL
    x0 = np.array([k / 22.01359, k / -435.76044, k / -22.21328, k / 20.29192, k / 79.68360, k / -18.39533, 6.00755 / k, 4.75041 / k, 0.3, 0.3])
    best = (cost(x0, target, fno), x0)
    for it in range(3):
        r = minimize(cost, best[1], args=(target, fno), method='Nelder-Mead', options=dict(maxiter=700, xatol=1e-6, fatol=1e-4, adaptive=True))
        if r.fun < best[0]: best = (r.fun, r.x)
        print('round', it, 'cost', round(best[0], 3), flush=True)
    x = best[1]; m = make(x, fno); res, zf = measure(m)
    print(name, 'f/%.1f' % fno)
    for fr, (rad, tan, l), t in zip(F, res, target):
        print(f'  field {fr:4.2f}: along radius {rad:5.2f} (want {t[0]}), across {tan:5.2f} (want {t[1]}), light {l:4.2f} (want {t[2]})')
    S, st, epr = m
    json.dump({'name': name, 'fno': fno, 'x': x.tolist(), 'surfaces': S, 'stop': st, 'epr': epr, 'focus_z': zf, 'result': res},
              open(f'house_{name}.json', 'w'), indent=1)
