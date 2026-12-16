"""(16 Dec) the app's film tables (what ships) against the makers' curves (sheets.json). A grey card lit from 6 stops under to
3 stops over: the negative's density per layer (film tables sf_s16f_*, the light placed as tools/mtf/gam.py does), or for
Velvia the slide's density from its picture (r16 table). Each matched to its sheet with one exposure shift for all layers and
one density shift per layer (the sheet's base and mask are not in the app's density), then: how far apart (rms, density),
contrast (slope app / sheet), and the colour balance's drift from shadow to highlight (crossover)."""
import numpy as np, json, cv2
from scipy.optimize import minimize_scalar
APP = '/home/claude/reel/ios/Reel8/Reel8/'
S = json.load(open('/home/claude/reel/tools/sf/sf_split.json')); SH = json.load(open('real/sheets.json'))
def lut(im, q):
    n = 33; b = q[2] * (n - 1); b0 = int(np.floor(b)); b1 = min(b0 + 1, n - 1); f = b - b0
    def at(bb):
        x = bb * n + q[0] * (n - 1); y = q[1] * (n - 1); x0 = min(int(x), bb * n + 31); y0 = min(int(y), 31); fx = x - x0; fy = y - y0
        v = lambda yy, xx: im[yy, xx].astype(float)
        return (1-fx)*(1-fy)*v(y0,x0) + fx*(1-fy)*v(y0,x0+1) + (1-fx)*fy*v(y0+1,x0) + fx*fy*v(y0+1,x0+1)
    return (1 - f) * at(b0) + f * at(b1)
def enc(L):
    lt = L * 1.41421356
    return 0.875 * (lt * 0.5) ** (1 / 3) if lt <= 2 else min(1.0, 0.875 + 0.125 * np.log(lt / 2) / np.log(4))
stops = np.arange(-6, 3.01, 0.125); logE = stops * np.log10(2)
from spektrafilm import init_params
PROF = {k: init_params(film_profile=p, print_profile='kodak_2383').film.data for k, p in
        {'500T': 'kodak_vision3_500t', '200T': 'kodak_vision3_200t', '250D': 'kodak_vision3_250d', 'P400': 'kodak_portra_400', 'X400': 'fujifilm_xtra_400'}.items()}
import sys
FREE = 'free' in sys.argv
res = {}
for k in ['500T', '200T', '250D', 'P400', 'X400', 'VELVIA']:
    sh = SH[k]
    if k == 'VELVIA':
        T = cv2.imread(APP + 'sf_r16_VELVIA.png')[..., ::-1]
        v = np.array([lut(T, [enc(0.18 * 2 ** s)] * 3) / 255 for s in stops]).mean(1)
        lin = np.where(v <= 0.04045, v / 12.92, ((v + 0.055) / 1.055) ** 2.4)
        app = {'N': -np.log10(np.maximum(lin, 1e-4))}
    else:
        F = cv2.imread(APP + 'sf_s16f_%s.png' % k, cv2.IMREAD_UNCHANGED)[..., ::-1]
        d = np.array([lut(F, [enc(0.18 * 2 ** s)] * 3) / 65535 * S[k]['dmax'] for s in stops])
        # the table holds each dye layer's own amount; a data sheet reads the developed film through Status M filters, where
        # each dye also darkens the other colours a little. Read the app's film the same way: its dyes' spectra (the profile
        # the table came from) through Status M (ISO 5-3 peaks 650/530/445 nm, here as 30 nm wide bells: an approximation)
        dd = PROF[k]; wl = np.asarray(dd.wavelengths); eps = np.nan_to_num(np.asarray(dd.channel_density)); base = np.nan_to_num(np.asarray(dd.base_density))
        SM = np.stack([np.exp(-0.5 * ((wl - p) / (30 / 2.355)) ** 2) for p in (650, 530, 445)], 1)
        d = np.array([-np.log10((SM * (10 ** -(eps @ c + base))[:, None]).sum(0) / SM.sum(0)) for c in d])
        app = {'R': d[:, 0], 'G': d[:, 1], 'B': d[:, 2]}
    ch = list(app)
    def fit(shift, final=False):
        err, offs = [], {}
        for c in ch:
            e = np.array(sh[c]['e']); dd = np.array(sh[c]['d']); o = np.argsort(e); e, dd = e[o], dd[o]
            x = logE + shift; m = (x > e[0]) & (x < e[-1]) & (app[c] < (3.3 if k == 'VELVIA' else 9))
            if m.sum() < 20: return 1e9 if not final else None
            ref = np.interp(x[m], e, dd); off = np.mean(ref - app[c][m]) if (FREE or k == 'VELVIA') else 0.0; offs[c] = (m, ref, off)
            err.append(ref - app[c][m] - off)
        r = np.sqrt(np.mean(np.concatenate(err) ** 2))
        return (r, offs) if final else r
    grid = np.arange(-5, 7, 0.02); vals = [fit(g) for g in grid]; g0 = grid[int(np.argmin(vals))]
    best = minimize_scalar(fit, bounds=(g0 - 0.05, g0 + 0.05), method='bounded', options={'xatol': 1e-4})
    r, offs = fit(best.x, True)
    gam = {}
    for c in ch:
        m, ref, off = offs[c]; s0 = stops[m]; sel = (s0 >= -1.5) & (s0 <= 1.5)
        if k == 'VELVIA': sel = (ref > 0.6) & (ref < 2.4)      # a slide's straight part, by its own density
        if sel.sum() < 6: n = len(s0); sel = np.zeros(n, bool); sel[n // 4: 3 * n // 4] = True
        ga = np.polyfit(logE[m][sel], app[c][m][sel] + off, 1)[0]; gs = np.polyfit(logE[m][sel], ref[sel], 1)[0]
        gam[c] = (ga, gs)
    cross = None
    if k != 'VELVIA':        # how much R-G and B-G move from 3 stops under to 2 stops over, app vs sheet
        cs = []
        for a, b in [('R', 'G'), ('B', 'G')]:
            ma, mb = offs[a][0], offs[b][0]; mm = ma & mb & (stops >= -3) & (stops <= 2)
            ia = np.interp(stops[mm], stops[ma], offs[a][1]) - np.interp(stops[mm], stops[mb], offs[b][1])
            aa = (app[a] + offs[a][2] - app[b] - offs[b][2])[mm]
            cs.append(np.sqrt(np.mean(((aa - aa.mean()) - (ia - ia.mean())) ** 2)))
        cross = max(cs)
    res[k] = {'shift': best.x, 'rms': r, 'gamma': gam, 'cross': cross, 'app': {c: (app[c] + offs[c][2]).tolist() for c in ch},
              'mask': {c: offs[c][0].tolist() for c in ch}}
    print('%-6s rms %.3f  cross %s  contrast app/sheet %s' % (k, r, '-' if cross is None else '%.3f' % cross,
          ' '.join('%s %.2f/%.2f' % (c, *gam[c]) for c in ch)))
json.dump({k: {kk: vv for kk, vv in v.items()} for k, v in res.items()}, open('real/compare.json', 'w'), default=float)
