# Kodachrome 64 rebuilt (13 Dec 2026): spektrafilm's profile, with (1) its characteristic curves replaced by the ones in
# Kodak's own data sheet E-55 / E-88 (F002_0490AC, traced), solved so the profile's dyes read Kodak's Status A densities,
# and (2) its dye spectra continued below 420 nm and above 700 nm (Kodak's chart stops there; spektrafilm treats the
# missing part as opaque, which takes violet out of every highlight).
import json, sys, numpy as np
from scipy.optimize import least_squares
from scipy.stats import norm
sys.path.insert(0, '.')
from sa import sa_products
SRC = '/home/claude/sfrepo/src/spektrafilm/data/profiles/kodak_kodachrome_64.json'
P = json.load(open(SRC)); D = P['data']
wl = np.array(D['wavelengths'], float); cd = np.array(D['channel_density'], float)
le = np.array(D['log_exposure'], float); dc = np.array(D['density_curves'], float); L = np.array(D['density_curves_layers'], float)
fits = np.load('kodak_k64_fit.npy', allow_pickle=True).item()
def kod(k, e):
    p = fits[k]; a = p[0::3]; c = p[1::3]; s = np.abs(p[2::3]) + 1e-3
    return sum(a[i] * norm.sf(e, c[i], s[i]) for i in range(3))
rep = {}
# ---- 1. dye spectra: carry each dye on past the chart's ends with its own slope there (never below 0)
new_cd = cd.copy()
ok = np.isfinite(cd).all(1); lo, hi = wl[ok].min(), wl[ok].max()
for i in range(3):
    j0 = np.where(wl == lo)[0][0]; j1 = np.where(wl == hi)[0][0]
    s_lo = (cd[j0 + 3, i] - cd[j0, i]) / (wl[j0 + 3] - wl[j0])
    s_hi = (cd[j1, i] - cd[j1 - 3, i]) / (wl[j1] - wl[j1 - 3])
    for j in range(len(wl)):
        if wl[j] < lo: new_cd[j, i] = max(0.0, cd[j0, i] + s_lo * (wl[j] - lo))
        if wl[j] > hi: new_cd[j, i] = max(0.0, cd[j1, i] + s_hi * (wl[j] - hi))
rep['dye range was'] = (float(lo), float(hi))
# ---- 2. curves: amounts whose Status A reading is Kodak's curve
Pp = sa_products(wl); cdn = new_cd
def stA(a):
    T = 10 ** -(a @ cdn.T); return -np.log10((T @ Pp) / Pp.sum(0))
dcn = np.nan_to_num(dc)
old_sa = np.array([stA(dcn[j]) for j in range(len(le))])
# align: Kodak's green at net 1.0 falls where the profile's own green reads 1.0 (the profile's speed is kept)
e_old = np.interp(-1.0, -old_sa[:, 1], le); ek = np.linspace(-4, 2, 6001); e_kod = np.interp(-1.0, -kod('G', ek), ek)
off = e_kod - e_old; rep['logE offset'] = round(float(off), 3)
DELTA = [float(x) for x in (sys.argv[2].split(',') if len(sys.argv) > 2 else '0,0,0'.split(','))]   # per-layer speed balance (log E)
rep['layer balance'] = DELTA
SCALE = [float(x) for x in (sys.argv[3].split(',') if len(sys.argv) > 3 else '1,1,1'.split(','))]  # per-layer contrast (fitted to Kodak's measured Kodachrome IT8 grey scale, Q60K3)
rep['layer contrast'] = SCALE
e_mid = e_kod
target = np.stack([kod(k, e_mid + (le + off + DELTA[i] - e_mid) * SCALE[i]) for i, k in enumerate('RGB')], 1)
new_dc = np.zeros_like(dcn); a = dcn[0].copy()
for j in range(len(le)):
    r = least_squares(lambda x: stA(x) - target[j], np.maximum(a, 0), bounds=(0, 10)); a = r.x; new_dc[j] = a
rep['solve max err'] = round(float(np.abs(np.array([stA(new_dc[j]) for j in range(len(le))]) - target).max()), 4)
# layers: each layer keeps its share of the channel at every exposure
new_L = L.copy()
for i in range(3):
    tot = np.nan_to_num(L[:, :, i]).sum(1)
    share = np.where(tot[:, None] > 1e-4, np.nan_to_num(L[:, :, i]) / np.maximum(tot[:, None], 1e-9), np.nan)
    for l in range(L.shape[1]):
        s = share[:, l]; good = np.isfinite(s)
        s = np.interp(le, le[good], s[good]); new_L[:, l, i] = s * new_dc[:, i]
# base + stain: the data sheet's three curves meet at 0.19 (Status A), so the clear film reads the same in all three
new_base = np.full(len(wl), 0.19); rep['base was (440/550/650)'] = [round(float(np.array(D['base_density'],float)[np.argmin(abs(wl-w))]),3) for w in (440,550,650)]
D['base_density'] = new_base.tolist()
D['channel_density'] = new_cd.tolist(); D['density_curves'] = new_dc.tolist(); D['density_curves_layers'] = new_L.tolist()
P['metadata']['datasource'] = P['metadata'].get('datasource', '') + ' | Reel 8 (13 Dec 2026): characteristic curves replaced by the Kodak E-55/E-88 KODACHROME 64 curves (traced, Status A), dye spectra extended past 420/700 nm by their end slopes, clear base set to the sheet 0.19 in all three, layer speeds balanced so daylight greys stay grey. Modifications noted as CC BY-SA 4.0 requires.'
P['info']['stock'] = 'kodak_kodachrome_64_r8'; P['info']['name'] = 'Kodak Kodachrome 64 (Reel 8: Kodak curves)'
out = sys.argv[1] if len(sys.argv) > 1 else '/home/claude/sfrepo/src/spektrafilm/data/profiles/kodak_kodachrome_64_r8.json'
json.dump(P, open(out, 'w')); print(rep)
