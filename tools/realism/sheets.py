"""(16 Dec, Pulkit: "how real are our colors") the makers' characteristic curves, read from their datasheets:
density (Status M for negatives, Status A for Velvia) against log exposure, per colour layer. -> sheets.json"""
import numpy as np, json, cv2, sys
sys.path.insert(0, '/home/claude/mtf')
from svgp import paths
out = {}
def put(name, curves, src):                  # curves: {'R': (logE array, D array), ...}
    out[name] = {'src': src, **{c: {'e': np.asarray(e).tolist(), 'd': np.asarray(d).tolist()} for c, (e, d) in curves.items()}}
# Kodak motion sheets, page 4 (vector), calibration as tools/mtf/grain.py (500T page)
X0, XU, Y0, DU = 66.96, 37.31, 344.6, 61.2
for f, kind in {'500T': ('5219_500T', 'dash'), '200T': ('5213_200T', 'w'), }.items():
    P = [(d, sw, p) for d, sw, p in paths('p4_%s.svg' % kind[0]) if len(p) > 15 and p[:, 0].min() < 80 and p[:, 0].max() < 260]
    dens = [p for d, sw, p in P if not d] if kind[1] == 'dash' else [p for d, sw, p in P if sw < 1.5]
    dens = sorted(dens, key=lambda p: p[:, 1].mean()); assert len(dens) == 3
    put(f, {c: ((p[np.argsort(p[:, 0]), 0] - X0) / XU, (Y0 - p[np.argsort(p[:, 0]), 1]) / DU) for c, p in zip('BGR', dens)}, 'Kodak %s data sheet' % kind[0])
# 250D, 2009 sheet page 4 (tools/mtf/grain2.py)
X0, XU, Y0, DU = 67.5, 36.5, 554.0, 61.7
P = [(d, sw, p) for d, sw, p in paths('q250_4.svg') if len(p) > 15 and p[:, 0].min() < 80 and p[:, 1].min() > 300]
dens = sorted([p for d, sw, p in P if not d], key=lambda p: p[:, 1].mean())
put('250D', {c: ((p[np.argsort(p[:, 0]), 0] - X0) / XU, (Y0 - p[np.argsort(p[:, 0]), 1]) / DU) for c, p in zip('BGR', dens)}, 'Kodak 5207 data sheet (2009)')
# Portra 400 E-4050 page 4 (vector): axis labels from pdftotext -bbox
lx = np.polyfit([79.6, 115.2, 153.6, 191.4, 229.5, 266.0], [-4, -3, -2, -1, 0, 1], 1)
ly = np.polyfit([103.5, 149.7, 195.2, 241.4, 288.4], [4, 3, 2, 1, 0], 1)
dens = sorted([p for d, sw, p in paths('c_portra400_4.svg') if 30 < len(p) < 45 and p[:, 0].min() < 110], key=lambda p: p[:, 1].mean())
assert len(dens) == 3, len(dens)
put('P400', {c: (np.polyval(lx, p[np.argsort(p[:, 0]), 0]), np.polyval(ly, p[np.argsort(p[:, 0]), 1])) for c, p in zip('BGR', dens)}, 'Kodak E-4050 data sheet')
# Superia X-TRA 400 AF3-151E page 6 (raster, coloured lines), grid lines found at 200 dpi
im = cv2.imread('S-6.png').astype(int); s = 200 / 72
ex = lambda xpt: -4.0 + (xpt - 84.8) / 43.5
dn = lambda ypt: (291.2 - ypt) / 43.2
def trace(mask):
    E, D = [], []
    for xp in range(int(86 * s), int(279 * s)):
        ys = np.nonzero(mask[:, xp])[0]
        if len(ys): E.append(ex(xp / s)); D.append(dn(np.median(ys) / s))
    return np.array(E), np.array(D)
y0, y1 = int(105 * s), int(292 * s); sub = np.zeros(im.shape[:2], bool); sub[y0:y1] = True
sub[int(228 * s):int(282 * s), int(185 * s):int(230 * s)] = False     # the curves' own labels
B, G, R = im[..., 0], im[..., 1], im[..., 2]
put('X400', {'B': trace(sub & (B > 120) & (R < 90) & (G < 110)), 'G': trace(sub & (G > 120) & (R < 90) & (B < 120)),
             'R': trace(sub & (R > 170) & (G < 90) & (B < 90))}, 'Fujifilm AF3-151E data sheet')
# Velvia 50 AF3-0221E2 page 8 (raster, black lines nearly on top of each other): one neutral curve
im = cv2.imread('V-8.png'); g = im.mean(2)
ex = lambda xpt: -3.0 + (xpt - 86.6) / 44.07
dn = lambda ypt: (285.7 - ypt) / 44.08
hl = [int(v * s) for v in (88.9, 109.4, 197.3, 219.6)]; vl = [int(v * s) for v in (86.6, 108.4, 130.7, 152.3, 174.8, 196.6, 219.2, 241.2, 263.2, 284.9)]
E, D = [], []
for xp in range(int(95 * s), int(282 * s)):
    if min(abs(xp - v) for v in vl) < 3: continue
    ys = [y for y in np.nonzero(g[int(112 * s):int(283 * s), xp] < 110)[0] + int(112 * s) if min(abs(y - h) for h in hl) > 3]
    if ys: E.append(ex(xp / s)); D.append(dn(np.median(ys) / s))
put('VELVIA', {'N': (np.array(E), np.array(D))}, 'Fujifilm AF3-0221E2 data sheet (Status A, the three layers together)')
json.dump(out, open('real/sheets.json', 'w'))
for k, v in out.items():
    print(k, v['src'], {c: '%d pts, D %.2f..%.2f, logE %.2f..%.2f' % (len(v[c]['d']), min(v[c]['d']), max(v[c]['d']), min(v[c]['e']), max(v[c]['e'])) for c in v if c != 'src'})
