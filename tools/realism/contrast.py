"""(16 Dec) the robust part of the realism check: each layer's contrast (slope of its straight part), app vs data sheet.
No lining up of the two curves is needed. App: Status M slope around a grey card (+-1.5 stops, from compare.py's reading).
Sheet: median slope where the layer is on its straight part (0.4 above its lowest, 0.4 below its highest)."""
import json, numpy as np, sys, cv2
sys.path.insert(0, 'real'); from applut import lut, enc
from spektrafilm import init_params
SH = json.load(open('real/sheets.json')); S = json.load(open('/home/claude/reel/tools/sf/sf_split.json'))
APP = '/home/claude/reel/ios/Reel8/Reel8/'
prof = {'500T': 'kodak_vision3_500t', '200T': 'kodak_vision3_200t', '250D': 'kodak_vision3_250d', 'P400': 'kodak_portra_400', 'X400': 'fujifilm_xtra_400'}
st = np.arange(-1.5, 1.51, 0.125); lx = st * np.log10(2); out = {}
def sheet_slope(e, d):
    o = np.argsort(e); e, d = e[o], d[o]; ee = np.linspace(e[0], e[-1], 300); dd = np.interp(ee, e, d)
    g = np.gradient(dd, ee); m = (dd > dd.min() + 0.4) & (dd < dd.max() - 0.4)
    return float(np.median(g[m]))
for k, p in prof.items():
    dd = init_params(film_profile=p, print_profile='kodak_2383').film.data
    wl = np.asarray(dd.wavelengths); eps = np.nan_to_num(np.asarray(dd.channel_density)); base = np.nan_to_num(np.asarray(dd.base_density))
    SM = np.stack([np.exp(-0.5 * ((wl - q) / (30 / 2.355)) ** 2) for q in (650, 530, 445)], 1)
    F = cv2.imread(APP + 'sf_s16f_%s.png' % k, cv2.IMREAD_UNCHANGED)[..., ::-1]
    cmy = np.array([lut(F, [enc(0.18 * 2 ** s)] * 3) / 65535 * S[k]['dmax'] for s in st])
    dm = np.array([-np.log10((SM * (10 ** -(eps @ c + base))[:, None]).sum(0) / SM.sum(0)) for c in cmy])
    a = np.polyfit(lx, dm, 1)[0]
    sh = [sheet_slope(np.array(SH[k][c]['e']), np.array(SH[k][c]['d'])) for c in 'RGB']
    out[k] = {'app': a.tolist(), 'sheet': sh}
# Velvia: the slide's own picture (its density from the shown light) against the sheet, on its straight part
T = cv2.imread(APP + 'sf_r16_VELVIA.png')[..., ::-1]
v = np.array([lut(T, [enc(0.18 * 2 ** s)] * 3) / 255 for s in st]).mean(1)
lin = np.where(v <= 0.04045, v / 12.92, ((v + 0.055) / 1.055) ** 2.4); dv = -np.log10(np.maximum(lin, 1e-4))
out['VELVIA'] = {'app': [float(np.polyfit(lx, dv, 1)[0])], 'sheet': [sheet_slope(np.array(SH['VELVIA']['N']['e']), np.array(SH['VELVIA']['N']['d']))]}
for k, v in out.items(): print(k, 'app', np.round(v['app'], 2), 'sheet', np.round(v['sheet'], 2), 'ratio', np.round(np.array(v['app']) / np.array(v['sheet']), 2))
json.dump(out, open('real/contrast.json', 'w'))
