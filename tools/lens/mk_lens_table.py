"""Lens table for the app (14 Dec): 48 real rays per spot, the same 48 points of the entrance pupil (a sunflower pattern) at
every place in the frame, so the app can blend between neighbouring heights and the spot changes shape smoothly, as it
does in the glass. For each image height (33 rows, 0 to 21.63 mm, the 35mm frame's corner) and each colour, where each
ray lands against the ideal image point (along the radius, across it, um) and whether it got through (iris and rims:
the cat-eye at the edges). cos^4 falloff is in the json. Writes sf_lens_<name>_{r,g,b}.png (48 x 33, 16 bit) + json."""
import json, sys, numpy as np, cv2
from trace import load, trace, paraxial
name, recipe = sys.argv[1], sys.argv[2]
L, S = load(recipe); st = dict(L['stop']); st['radius'] = L['stop']['radius_mm']
for k, v in L.get('rims_min', {}).items(): S[int(k) - 1]['h'] = max(S[int(k) - 1]['h'], v)
efl, bfd, zl = paraxial(S, 0); epr = L['entrance_pupil_radius']
zf = zl + bfd + L.get('focus_shift_mm', 0.0)
N = 48; ga = np.pi * (3 - np.sqrt(5)); k = np.arange(N) + 0.5
pr = np.sqrt(k / N); pa = k * ga
PX, PY = pr * np.cos(pa), pr * np.sin(pa)            # unit pupil
H = np.linspace(0, 21.63, 33)
z0 = -30.0
def iris_y(o, d, w):
    S5 = S[:st['after_surface']]; p, dd, a, _ = trace(S5, o, d, w, None, clip=False)
    zs = sum(s['t'] for s in S5) + st['distance_mm'] - sum(s['t'] for s in S5[-1:]) * 0
    zs = sum(s['t'] for s in S[:st['after_surface'] - 1]) + st['distance_mm']
    t = (zs - p[:, 2]) / dd[:, 2]; return p[:, 1] + dd[:, 1] * t
out = np.zeros((3, len(H), N, 3)); cos4 = []; dense = []
for i, h in enumerate(H):
    th = np.arctan(h / efl); d0 = np.array([0, np.sin(th), np.cos(th)])
    # chief ray: the start height whose ray crosses the iris centre (green)
    f = lambda y: iris_y(np.array([[0, y, z0]]), d0[None], 0)[0]
    # (14 Dec, first phone test: a black ring near the centre) the old halving lost the root at one small angle and every ray
    # of that row was blocked; solved with Brent's method on a bracket checked to hold the root
    from scipy.optimize import brentq
    yc = 0.0 if th == 0 else brentq(f, -25.0, 25.0, xtol=1e-9)
    # the pupil seen from this angle: the ray's footprint across the beam is the entrance pupil projected (radius epr x 1.12
    # so the rims, not our sampling, decide what is cut), its points spaced as the 32 pupil points
    o = np.stack([PX * epr * 1.12, yc + PY * epr * 1.12 / np.cos(th), np.full(N, z0)], 1)
    for w in range(3):
        p, dd, a, zlast = trace(S, o, np.tile(d0, (N, 1)), w, st)
        t = (zf - p[:, 2]) / dd[:, 2]; q = p + dd * t[:, None]
        ideal = efl * np.tan(th)
        out[w, i, :, 0] = (q[:, 1] - ideal) * 1000; out[w, i, :, 1] = q[:, 0] * 1000; out[w, i, :, 2] = a
    cos4.append(np.cos(th) ** 4)
    # the light that gets through, from a dense trace (161 x 161 rays over the same footprint): 48 rays alone step in 2-3%
    # jumps from row to row, which showed as faint rings
    gx = np.linspace(-1, 1, 161) * epr * 1.12; GX, GY = np.meshgrid(gx, gx); m = GX ** 2 + GY ** 2 <= (epr * 1.12) ** 2
    od = np.stack([GX[m], yc + GY[m] / np.cos(th), np.full(m.sum(), z0)], 1)
    dense.append(trace(S, od, np.tile(d0, (len(od), 1)), 0, st)[2].mean())
# axis: how many of the 32 get through there (the norm: 100% light in the centre)
n0 = out[1, 0, :, 2].sum()
lim = float(np.ceil(np.abs(out[..., :2][out[..., 2:3].repeat(2, -1) > 0]).max() / 10) * 10)
vig = np.array(dense) / dense[0] * np.array(cos4)          # light at each height against the centre: iris, rims and cos^4
for w, c in enumerate('rgb'):
    img = np.zeros((len(H), N, 4)); img[..., 3] = vig[:, None]
    img[..., 0] = 0.5 + out[[0, 1, 2][w], ..., 0] / (2 * lim); img[..., 1] = 0.5 + out[w, ..., 1] / (2 * lim); img[..., 2] = out[w, ..., 2]
    img = np.clip(img, 0, 1)
    cv2.imwrite(f'/home/claude/reel/ios/Reel8/Reel8/sf_lens_{name}_{c}.png', np.round(img * 65535).astype(np.uint16)[..., [2, 1, 0, 3]])
J = {'name': L['name'], 'efl_mm': efl, 'h_max_mm': 21.63, 'rows': len(H), 'taps': N, 'offset_um': lim, 'n_axis': float(n0),
     'cos4': np.round(cos4, 5).tolist(), 'light': np.round(vig, 4).tolist(), 'source': L['source']}
json.dump(J, open(f'/home/claude/reel/ios/Reel8/Reel8/sf_lens_{name}.json', 'w'), indent=1)
bad = [i for i in range(len(H)) if out[1, i, :, 2].sum() < 10]
assert not bad, f'rows with almost no light through: {bad}'
for i in (0, 8, 16, 24, 32):
    g = out[1, i]; a = g[:, 2] > 0
    print(f'h {H[i]:5.2f} mm  rays through {a.sum():2d}/{N}  green spread {g[a,0].std():5.1f} x {g[a,1].std():5.1f} um  mean shift {g[a,0].mean():+6.1f}')
print('offset range +-', lim, 'um')
