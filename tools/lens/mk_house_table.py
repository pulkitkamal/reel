"""App table for a house lens (house_<name>.json): as mk_lens_table.py, but its field is the picture's own: row 0..32 is the
share 0..1 of the picture's half diagonal (the 1.5x view), on the 35mm still frame (21.63 mm) the lens was designed on."""
import json, sys, numpy as np, cv2
import design as D
from trace import trace
name = sys.argv[1]; L = json.load(open(f'house_{name}.json'))
S = L['surfaces']; st = L['stop']; epr = L['epr']; zf = L['focus_z']
efl, _ = D.paraxial(S); Hm = 21.63
N = 48; ga = np.pi * (3 - np.sqrt(5)); k = np.arange(N) + 0.5; pr = np.sqrt(k / N); pa = k * ga
PX, PY = pr * np.cos(pa), pr * np.sin(pa)
R = np.linspace(0, 1, 33); z0 = -3.0
out = np.zeros((3, len(R), N, 4)); vig = []
from scipy.cluster.vq import kmeans2
g81 = np.linspace(-1, 1, 81); GX, GY = np.meshgrid(g81, g81); mk = GX ** 2 + GY ** 2 <= 1; GX = GX[mk]; GY = GY[mk]
ZONE = np.argmin((GX[:, None] - PX[None]) ** 2 + (GY[:, None] - PY[None]) ** 2, 1)   # each traced ray's pupil zone
for i, fr in enumerate(R):
    th = np.arctan(fr * Hm / efl); yc = D.chief_y(S, st, th, z0); d0 = np.array([0, np.sin(th), np.cos(th)])
    # (14 Dec) each spot from ~5000 traced rays, grouped into 48 taps weighted by how many rays each holds: the corners keep
    # 48 taps however few rays get through, so a few stray rays stay a faint spread and never a ghost copy
    o = np.stack([GX * epr * 1.12, yc + GY * epr * 1.12 / np.cos(th), np.full(len(GX), z0)], 1)
    for w in range(3):
        p, dd, a, _ = trace(S, o, np.tile(d0, (len(GX), 1)), w, st)
        t = (zf - p[:, 2]) / dd[:, 2]; q = p + dd * t[:, None]
        pts = np.stack([(q[a, 1] - efl * np.tan(th)) * 1000, q[a, 0] * 1000], 1)
        if len(pts) < N: raise SystemExit(f'row {i}: only {len(pts)} rays')
        # (14 Dec, fix) taps are pupil zones: every ray belongs to the nearest of 48 fixed spots on the entrance pupil, so tap k
        # is the same bundle of glass paths in every row and rows blend into each other smoothly (picture-side grouping gave each
        # row unrelated groups, and blending them drew beaded copies along lines)
        lab = ZONE[a]
        wts = np.bincount(lab, minlength=N).astype(float)
        cen = np.zeros((N, 2))
        for j in range(N):
            if wts[j] > 0: cen[j] = pts[lab == j].mean(0)
        # a zone no ray gets through keeps its neighbour row's place but no weight
        if i > 0: cen[wts == 0] = out[w, i - 1, wts == 0, :2]
        out[w, i, :, 0] = cen[:, 0]; out[w, i, :, 1] = cen[:, 1]; out[w, i, :, 2] = wts / wts.max()
        # each group's own size: the rms distance of its rays from its centre (um)
        out[w, i, :, 3] = [np.sqrt(((pts[lab == j] - cen[j]) ** 2).sum(1).mean()) if (lab == j).any() else 0 for j in range(N)]
        if w == 0: vig.append(a.mean() * np.cos(th) ** 4)
vig = np.array(vig) / vig[0]
bad = [i for i in range(len(R)) if out[1, i, :, 2].sum() <= 0]
assert not bad, f'rows with no light: {bad}'
lim = float(np.ceil(np.abs(out[..., :2][out[..., 2:3].repeat(2, -1) > 0]).max() / 10) * 10)
sz = float(np.ceil(out[..., 3].max()))
for w, c in enumerate('rgb'):
    img = np.zeros((len(R), N, 4)); img[..., 0] = 0.5 + out[w, ..., 0] / (2 * lim); img[..., 1] = 0.5 + out[w, ..., 1] / (2 * lim)
    img[..., 2] = out[w, ..., 2]; img[..., 3] = vig[:, None] if c == 'r' else out[w, ..., 3] / sz
    cv2.imwrite(f'/home/claude/reel/ios/Reel8/Reel8/sf_lens_{name}_{c}.png', np.round(np.clip(img, 0, 1) * 65535).astype(np.uint16)[..., [2, 1, 0, 3]])
J = {'name': name, 'efl_mm': efl, 'h_max_mm': Hm, 'rows': len(R), 'taps': N, 'offset_um': lim, 'field': 'picture', 'zoom': 1.5, 'group_um': sz,
     'light': np.round(vig, 4).tolist(), 'fno': L['fno']}
json.dump(J, open(f'/home/claude/reel/ios/Reel8/Reel8/sf_lens_{name}.json', 'w'), indent=1)
print(name, 'offset range', lim, 'um; light at corner', round(vig[-1], 3), '; rays through per row', [round(v, 2) for v in vig[::8]])
