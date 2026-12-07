"""Look bench (7 Dec): runs Reel 8's film colour math (web_film.msl, the per-picture part) on a colour chart, a grey
ramp, a lamp and a lit wall, for every film, and measures what each one does. Spatial effects (glow, halation spread,
grain, leaks, vignette) are left out: this checks colour and tone only. Run from the repo root:
    python3 tools/lookbench.py            -> table of numbers + pass/fail
"""
import re, sys, json, os
import numpy as np
from PIL import Image

APP = os.path.join(os.path.dirname(__file__), '..', 'ios', 'Reel8', 'Reel8')

def swift_dict(src, name):
    i = src.index(f'static let {name}:'); j = src.index('[', src.index('=', i)); depth = 0
    for k in range(j, len(src)):
        if src[k] == '[': depth += 1
        elif src[k] == ']':
            depth -= 1
            if depth == 0: return src[j:k+1]
def to_py(t):
    t = re.sub(r'//[^\n]*', '', t)
    t = t.replace('nil', 'None').replace('false', 'False').replace('true', 'True')
    t = re.sub(r'(\w+)\(', r'_mk("\1",', t)                  # WebStock( -> _mk("WebStock",
    t = re.sub(r'(\w+):\s', r'\1=', t)                       # labels
    t = t.replace('[', '{', 1)[::-1].replace(']', '}', 1)[::-1]   # outer dict
    t = re.sub(r'"(\w+)"=', r'"\1":', t)                     # keys
    return t
def load():
    wd = open(os.path.join(APP, 'WebData.swift')).read(); pf = open(os.path.join(APP, 'PhoneFilms.swift')).read()
    env = {}
    def _mk(kind, *a, **k):
        if kind == 'like':
            b = dict(env['stocks'][a[0]]); b.update({x: y for x, y in k.items() if x in ('lut', 'sf', 'grain', 'hal', 'bloom', 'black', 'white') and y is not None})
            if k.get('k2') is not None: b['k'] = k['k2']
            return b
        return dict(k)
    env["_mk"] = _mk; env["plain"] = dict(m0=[1,0,0], m1=[0,1,0], m2=[0,0,1], shT=[0,0,0], hiT=[0,0,0], ch=[1,1,0.5])
    stocks = eval(to_py(swift_dict(wd, 'stocks')), env); env['stocks'] = stocks
    char = eval(to_py(swift_dict(wd, 'char')), env)
    stocks.update(eval(to_py(swift_dict(pf, 'stocks')), env)); char.update(eval(to_py(swift_dict(pf, 'char')), env))
    return stocks, char

def lut_tex(key):
    p = os.path.join(APP, f'sf_{key}.png')
    if not os.path.exists(p): return None
    return np.asarray(Image.open(p).convert('RGB')).astype(np.float32) / 255
def lut3(c, L):
    c = np.clip(c, 0, 1); n = 33
    r, g, b = c[..., 0] * 32, c[..., 1] * 32, c[..., 2] * 32
    def at(ri, gi, bi): return L[gi, ri + 33 * bi]
    # trilinear-ish (the shader: bilinear in r,g by the sampler, linear in b)
    r0 = np.floor(r).astype(int); g0 = np.floor(g).astype(int); b0 = np.floor(b).astype(int)
    r1 = np.minimum(r0 + 1, 32); g1 = np.minimum(g0 + 1, 32); b1 = np.minimum(b0 + 1, 32)
    fr, fg, fb = (r - r0)[..., None], (g - g0)[..., None], (b - b0)[..., None]
    def bil(bi):
        return ((at(r0, g0, bi) * (1 - fr) + at(r1, g0, bi) * fr) * (1 - fg) + (at(r0, g1, bi) * (1 - fr) + at(r1, g1, bi) * fr) * fg)
    return bil(b0) * (1 - fb) + bil(b1) * fb

def sig(x, k):
    a = 1 / (1 + np.exp(k * 0.5)); b = 1 / (1 + np.exp(-k * 0.5))
    return (1 / (1 + np.exp(-k * (x - 0.5))) - a) / (b - a)
def ss(e0, e1, x): t = np.clip((x - e0) / (e1 - e0), 0, 1); return t * t * (3 - 2 * t)
Y6 = np.array([0.299, 0.587, 0.114]); Y7 = np.array([0.2126, 0.7152, 0.0722])

EV_BASE = -0.5; LOOK_SHOULDER = 1.0; LOOK_LIFT = 0.05

def film(src, st, ch, opts):
    """src: camera picture (0..1, as the camera gives it). Follows web_film.msl from 'c = pow(c, 2.2)' on."""
    c = np.power(np.clip(src, 0, 1), 2.2)
    srcL = c @ Y7
    m = src.max(-1); hhx = ss(0.93, 0.995, m); hhy = src @ np.array([0.3, 0.5, 0.2]); hh = (hhx, hhy, hhx)
    f = np.array([1.0, 1.0, 1.0])
    c = c * (2 ** (opts.get('ev', 0) + EV_BASE))
    c = c * np.array(st['wb']) * f
    cl = c.copy()
    l = c @ Y7
    c = l[..., None] + (c - l[..., None]) * st['sat']
    bw = st['bw']
    c = c * (1 - 0.14 * np.clip(np.linalg.norm(c - l[..., None], axis=-1) / (l + 0.05), 0, 1) * (1 - bw))[..., None]
    g = np.power(np.clip(c, 0, 8), 1 / 2.2)
    g = g * st['gain']; xo = g - st['off']
    g = (xo + np.sqrt(xo * xo + 0.0025)) * 0.5 / (1 - st['off'])
    g = np.power(np.maximum(g, 1e-5), np.array(st['gam']))
    g = g / np.power(1 + np.power(g * st['sh'], 4), 0.25)
    g = np.minimum(g, 1.2)
    kc = np.array(st['kc']) * st['k']
    gs = np.stack([sig(g[..., i], kc[i]) for i in range(3)], -1)
    if opts.get('lum'):   # (7 Dec) contrast on brightness, colours scaled together: hue and saturation hold; a share of each colour's own curve keeps the film's character
        y = np.maximum(g @ Y6, 1e-4); ky = float(kc @ Y6)
        t = sig(y, ky); gl = g * (t / y)[..., None]
        gl = np.where(gl.max(-1, keepdims=True) > 1.0, gl + (t[..., None] - gl) * np.clip((gl.max(-1, keepdims=True) - 1.0) / 0.25, 0, 1), gl)
        g = gl + (gs - gl) * opts.get('keep', 0.25)
    else:
        g = gs
    le = g @ Y6
    g = g + (le[..., None] - g) * (ss(0.72, 1.05, le) * st['hd'])[..., None]
    g = np.array(st['black']) + g * (np.array(st['white']) - np.array(st['black']))
    L = lut_tex(st.get('lut') or '') if st.get('sf') else None
    if L is not None:
        t = lut3(np.power(np.clip(cl, 0, 1), 1 / 2.2), L)
        if opts.get('reset'):          # brightness-only lift: every colour scaled together, so hue holds
            y = t @ Y6; g = t * ((1 + 0.18 * y ** 3))[..., None]
        else:
            g = t + 0.18 * t ** 3
        le = g @ Y6
    if bw < 0.5:
        M = np.array([ch['m0'], ch['m1'], ch['m2']])
        g = np.clip(g @ M.T, 0, 1.2)
        y = g @ Y6; g = y[..., None] + (g - y[..., None]) * ch['ch'][1]
        g = np.clip(ch['ch'][2] + (g - ch['ch'][2]) * ch['ch'][0], 0, 1.2)
        y = np.clip(g @ Y6, 0, 1)
        g = g + np.array(ch['shT']) * (1 - ss(0, 0.55, y))[..., None] + np.array(ch['hiT']) * ss(0.45, 1, y)[..., None]
        g = np.clip(g, 0, 1.2); le = g @ Y6
    if LOOK_SHOULDER > 0:
        W1 = np.array([1.0, 0.99, 0.975]) if opts.get('reset') else np.array([1.0, 0.972, 0.925]); kn = 0.8
        o = kn + (W1 - kn) * (1 - np.exp(-np.maximum(g - kn, 0) / (W1 - kn)))
        g = np.where(g >= kn, g + (o - g) * LOOK_SHOULDER, g)
        dm = ss(0.55, 0.95, hh[1])
        hot = ss(0.55, 0.85, g @ Y6) * ss(0.3, 0.5, hh[1]) * ss(0.15, 0.5, hh[2])
        g = g + (g * (np.array([0.98, 0.95, 0.9]) * (1 - dm[..., None]) + dm[..., None]) - g) * (hot * LOOK_SHOULDER * (1 - bw * 0.6))[..., None]
        hk = ss(0.35, 0.85, hh[2]) * ss(0.25, 0.7, hh[1]) * LOOK_SHOULDER
        mx = cl.max(-1); mn = cl.min(-1)
        hk = hk * (1 - ss(0.35, 0.7, (mx - mn) / np.maximum(mx, 1e-4))) * ss(0.86, 0.97, mn)
        tint = np.array([1.04, 1.0, 0.92]) * (1 - bw) + bw
        g = g + (tint * (g @ Y6)[..., None] - g) * (hk * 0.8)[..., None]
        g = g + (np.maximum(g, np.array([0.985, 0.95, 0.88]) * (1 - bw) + 0.96 * bw) - g) * hk[..., None]
        le = g @ Y6
    hMx = cl.max(-1); hMn = cl.min(-1)
    hw = ss(0.88, 0.98, hMn) * ss(0.94, 0.995, hMx)
    paper = (np.array([1.0, 0.99, 0.975]) if opts.get('reset') else np.array([1.0, 0.965, 0.9])) * (1 - bw) + 0.97 * bw
    g = g + (paper * (g @ Y6)[..., None] - g) * (hw * 0.6)[..., None]
    # halation, flat-field: a big bright area is inside its own glow (uHal, uHalE = 1, hm ~ 1)
    hal = st['hal'] / 3 * opts.get('hal', 1.0)
    hp = (1 - np.exp(-hh[0] * hal * 0.013)) * (1 - 0.85 * ss(0.55, 0.95, hh[1]))
    red = np.array([1.0, 0.05, 0.0]) * (1 - bw) + 0.85 * bw
    g = 1 - (1 - g) * (1 - red * hp[..., None])
    g = np.clip(0.46 + (g - 0.46) * (1 + opts.get('con', 0) * 0.55), 0, 1)
    lift = LOOK_LIFT * (0.6 if bw > 0 else 1)
    g = lift + g * (1 - lift)
    if bw > 0.5: g = (g @ Y6)[..., None] * np.array(st['tone'])
    if opts.get('burn', True):      # (7 Dec) light sources burn through
        hot = ss(0.86, 0.985, srcL) * 0.92
        burn = (np.array([1.0, 0.995, 0.985]) if opts.get('reset') else np.array([1.0, 0.975, 0.93])) * (1 - bw) + bw
        g = g + (np.maximum(g, burn) - g) * hot[..., None]
    return np.clip(g, 0, 1)

CHART = {  # the 24-patch colour chart, sRGB (published values), and test patches
 'dark skin': (115, 82, 68), 'light skin': (194, 150, 130), 'blue sky': (98, 122, 157), 'foliage': (87, 108, 67),
 'blue flower': (133, 128, 177), 'bluish green': (103, 189, 170), 'orange': (214, 126, 44), 'purplish blue': (80, 91, 166),
 'moderate red': (193, 90, 99), 'purple': (94, 60, 108), 'yellow green': (157, 188, 64), 'orange yellow': (224, 163, 46),
 'blue': (56, 61, 150), 'green': (70, 148, 73), 'red': (175, 54, 60), 'yellow': (231, 199, 31), 'magenta': (187, 86, 149),
 'cyan': (8, 133, 161), 'white': (243, 243, 242), 'grey 8': (200, 200, 200), 'grey 6.5': (160, 160, 160), 'grey 5': (122, 122, 121),
 'grey 3.5': (85, 85, 85), 'black': (52, 52, 52), 'deep shadow': (20, 20, 20), 'bright wall': (235, 228, 215), 'lamp': (255, 255, 255),
}
COLOURS = [k for k in list(CHART)[:18]]
GREYS = ['white', 'grey 8', 'grey 6.5', 'grey 5', 'grey 3.5', 'black']

def hsv(c):
    mx = c.max(-1); mn = c.min(-1); s = np.where(mx > 0, (mx - mn) / np.maximum(mx, 1e-6), 0)
    h = np.degrees(np.arctan2(np.sqrt(3) * (c[..., 1] - c[..., 2]), 2 * c[..., 0] - c[..., 1] - c[..., 2])) % 360
    return h, s
def measure(name, st, ch, opts):
    src = np.array([CHART[k] for k in CHART], float) / 255
    out = film(src, st, ch, opts); O = dict(zip(CHART, out)); S = dict(zip(CHART, src))
    hi, si = hsv(np.array([S[k] for k in COLOURS])); ho, so = hsv(np.array([O[k] for k in COLOURS]))
    dh = (ho - hi + 180) % 360 - 180
    sat = float(np.median(so / np.maximum(si, 1e-3)))
    skin = float(((hsv(O['light skin'])[0] - hsv(S['light skin'])[0] + 180) % 360) - 180)
    w = O['white']; wall = O['bright wall']
    r = dict(film=name,
             white=round(float(w.mean()), 2), white_tint=round(float(w.max() - w.min()), 3),
             wall_tint=round(float(wall.max() - wall.min()), 3),
             grey_tint=round(float(max(O[k].max() - O[k].min() for k in GREYS[1:])), 3),
             mid=round(float(O['grey 5'].mean()), 2), black=round(float(O['black'].mean()), 3), deep=round(float(O['deep shadow'].mean()), 3),
             sat=round(sat, 2), skin=round(skin, 1), hue_drift=round(float(np.mean(np.abs(dh))), 1),
             clipped=int(sum((O[k] >= 0.995).any() for k in CHART if k not in ('lamp',))), lamp=round(float(O['lamp'].min()), 2))
    fails = []
    if r['white_tint'] > 0.08: fails.append('white not white')
    if r['wall_tint'] > 0.12: fails.append('lit wall tinted')
    if r['grey_tint'] > 0.06: fails.append('grey has a cast')
    if r['sat'] > 1.3: fails.append('too saturated')
    if abs(r['skin']) > 8: fails.append('skin drifts')
    if r['clipped'] > 0: fails.append('clips before the lamp')
    if r['deep'] < 0.03: fails.append('shadows crushed')
    if r['white'] < 0.82: fails.append('whites dull')
    r['result'] = 'pass' if not fails else '; '.join(fails)
    return r, out

def main(opts):
    stocks, char = load()
    films = [l.split('"')[1] for l in open(os.path.join(APP, 'Films.swift')).read().split('Film(id: ')[1:]]
    films += [x for x in ['PEACH', 'NEON', 'SAGE', 'ZEST', 'P160', 'P800', 'C200', 'VERITA', 'PROVIA', 'GULAL'] if x not in films]
    rows = []
    for fid in films:
        if fid not in stocks or fid not in char: continue
        r, _ = measure(fid, stocks[fid], char[fid], opts); rows.append(r)
    return rows

if __name__ == '__main__':
    opts = json.loads(sys.argv[1]) if len(sys.argv) > 1 else {}
    rows = main(opts)
    keys = ['film', 'white', 'white_tint', 'wall_tint', 'grey_tint', 'mid', 'black', 'deep', 'sat', 'skin', 'hue_drift', 'clipped', 'lamp', 'result']
    print('\t'.join(keys))
    for r in rows: print('\t'.join(str(r[k]) for k in keys))
    print(f"\n{sum(r['result'] == 'pass' for r in rows)} of {len(rows)} pass")
