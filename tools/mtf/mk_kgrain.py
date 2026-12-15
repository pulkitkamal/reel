"""(15 Dec, rebuild 3) each film's grain from Kodak's own measured granularity: the 'Diffuse rms Granularity Curves' of
its data sheet (sigma D read with a 48-micrometre round aperture, per colour, against density; read off the page's
drawing, grain.py). Selwyn's law: sigma^2 x area is the same at any area larger than the dye clouds, so the grain of a
dot of side s micrometres is sqrt(V)/s with sqrt(V) = sigma48 x sqrt(pi x 24^2). The app's table is that sqrt(V) per
colour at the negative's density (i / 255) x dmax (density above the film's base), as before."""
import json, numpy as np, cv2, sys
K = json.load(open('kodak_grain.json')); A48 = np.pi * 24 ** 2
films = {'500T': '5219_500T', '200T': '5213_200T'}
S = json.load(open('/home/claude/reel/tools/sf/sf_split.json'))
out = {}
for app, sheet in films.items():
    dmax = S[app]['dmax']; d = np.arange(256) / 255 * dmax
    sv = np.zeros((256, 3))
    for i, c in enumerate('RGB'):
        k = K[sheet][c]; dd = np.array(k['d']); sg = np.array(k['sigma48'])
        o = np.argsort(dd); sv[:, i] = np.interp(d, dd[o], sg[o]) * np.sqrt(A48)
    scale = float(np.ceil(sv.max() * 1.05 * 1000) / 1000)
    q = np.clip(np.round(sv / scale * 65535), 0, 65535).astype(np.uint16)[None, :, :]
    cv2.imwrite('/home/claude/reel/ios/Reel8/Reel8/sf_s16gk_%s.png' % app, q[..., ::-1].copy())
    out[app] = scale
    print(app, 'scale', scale, 'sqrtV R G B at d 0, 0.5, 1.0, 1.5, 2.0:', [sv[int(round(x / dmax * 255))].round(3).tolist() for x in (0, 0.5, 1.0, 1.5, 2.0)])
print(json.dumps(out))
