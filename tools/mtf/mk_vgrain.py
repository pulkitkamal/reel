"""(15 Dec) Velvia 50's grain. Fuji publishes one figure: diffuse rms granularity 9 (48-micrometre aperture, at density 1.0).
Fuji gives no curve, so how the grain changes with density, and between the three colours, is borrowed from Kodak's
Ektachrome 100D sheet (another E-6 slide film; H1-7294t page 3), scaled so its green at density 1.0 reads 9. On a slide the
picture is the film itself, so the table is indexed by the slide's density above its base, 0 to 3.5."""
import json, numpy as np, cv2
K = json.load(open('kodak_grain.json'))['7294_100D']; A48 = np.pi * 24 ** 2; DMAX = 3.5
d = np.arange(256) / 255 * DMAX; sv = np.zeros((256, 3))
for i, c in enumerate('RGB'):
    dd = np.array(K[c]['d']); sg = np.array(K[c]['sigma48']); o = np.argsort(dd)
    sv[:, i] = np.interp(d, dd[o], sg[o])
g1 = np.interp(1.0 - 0.10, np.sort(np.array(K['G']['d'])), np.array(K['G']['sigma48'])[np.argsort(K['G']['d'])])  # density 1.0 total, base 0.10
sv *= 0.009 / g1 * np.sqrt(A48)
scale = float(np.ceil(sv.max() * 1.05 * 1000) / 1000)
q = np.clip(np.round(sv / scale * 65535), 0, 65535).astype(np.uint16)[None]
cv2.imwrite('/home/claude/reel/ios/Reel8/Reel8/sf_s16gk_VELVIA.png', q[..., ::-1].copy())
for D in (0.2, 0.5, 1, 2, 3): print('density %.1f grain x1000 R G B' % D, (sv[int(round(D / DMAX * 255))] / np.sqrt(A48) * 1000).round(1))
print('scale', scale, 'dmax', DMAX)
