"""(15 Dec, rebuild 3, the rest) grain tables for 250D (Kodak's own curve), Superia 400 (Fuji's one published figure, diffuse
rms granularity 4 at a 48-micrometre aperture, Fujifilm data sheet AF3-151E; its shape across density and its colours borrowed
from the Kodak curves) and Portra 400 (Kodak publishes no rms figure for it, only a print grain index on another scale: an
ESTIMATE, Vision3 500T's measured grain, the nearest speed Kodak measures)."""
import json, numpy as np, cv2
K = json.load(open('kodak_grain.json')); A48 = np.pi * 24 ** 2
S = json.load(open('/home/claude/reel/tools/sf/sf_split.json'))
def table(sheet, d):
    sv = np.zeros((256, 3))
    for i, c in enumerate('RGB'):
        k = K[sheet][c]; dd = np.array(k['d']); sg = np.array(k['sigma48']); o = np.argsort(dd)
        sv[:, i] = np.interp(d, dd[o], sg[o]) * np.sqrt(A48)
    return sv
out = {}
for app in ['250D', 'X400', 'P400']:
    dmax = S[app]['dmax']; d = np.arange(256) / 255 * dmax
    if app == '250D': sv = table('5207_250D', d)
    elif app == 'P400': sv = table('5219_500T', d)
    else:
        # Superia: the three Kodak negatives' shapes averaged, each scaled so its green at density 1.0 is 1, then set to Fuji's 4
        sh = []
        for sheet in ['5219_500T', '5213_200T', '5207_250D']:
            t = table(sheet, d); g1 = t[int(round(1.0 / dmax * 255)), 1]; sh.append(t / g1)
        sv = np.mean(sh, axis=0) * 0.004 * np.sqrt(A48)
    scale = float(np.ceil(sv.max() * 1.05 * 1000) / 1000)
    q = np.clip(np.round(sv / scale * 65535), 0, 65535).astype(np.uint16)[None, :, :]
    cv2.imwrite('/home/claude/reel/ios/Reel8/Reel8/sf_s16gk_%s.png' % app, q[..., ::-1].copy())
    out[app] = scale
    i1 = int(round(1.0 / dmax * 255)); print(app, 'scale', scale, 'grain x1000 at d=1 (R G B):', (sv[i1] / np.sqrt(A48) * 1000).round(1))
print(json.dumps(out))
