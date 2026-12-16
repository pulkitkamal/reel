"""(16 Dec, Pulkit: "yes" to a lab scan finish for Portra) the negative read by a lab scanner instead of printed.
A lab scanner (Frontier, Noritsu) shines light through the negative and reads three colour bands; it then turns each
band's density back into the light that made it, one band at a time, sets grey from the film's own grey card, and puts the
result through its display curve. Built here from:
  - the film's dyes (their spectra, from the film's profile data) read through three narrow bands (Status M peaks, 650/530/445 nm)
  - each band's own contrast at grey, measured on the app's own film table (so the inversion undoes this film, not a guess)
  - the display curve's black and white set so a grey scale lands where real unedited Portra 400 lab scans sit
    (16 scans, A. Gibson: darkest tone L* about 8, brightest about 92; tools/realism/scan)
Output: sf_s16psc_<film>.png, the same layout as the print tables (negative density / dmax -> sRGB, 33x33x33).
    python3 mk_scan.py P400 [black_L] [white_L]"""
import json, sys, numpy as np, cv2
sys.path.insert(0, '/home/claude/mtf/real'); from applut import lut, enc
from spektrafilm import init_params
k = sys.argv[1]; bL = float(sys.argv[2]) if len(sys.argv) > 2 else 8.0; wL = float(sys.argv[3]) if len(sys.argv) > 3 else 95.0
APP = '/home/claude/reel/ios/Reel8/Reel8/'; S = json.load(open('/home/claude/reel/tools/sf/sf_split.json')); dmax = S[k]['dmax']
prof = {'P400': 'kodak_portra_400', '500T': 'kodak_vision3_500t', '200T': 'kodak_vision3_200t', '250D': 'kodak_vision3_250d', 'X400': 'fujifilm_xtra_400'}[k]
dd = init_params(film_profile=prof, print_profile='kodak_2383').film.data
wl = np.asarray(dd.wavelengths); eps = np.nan_to_num(np.asarray(dd.channel_density)); base = np.nan_to_num(np.asarray(dd.base_density))
SB = np.stack([np.exp(-0.5 * ((wl - q) / (30 / 2.355)) ** 2) for q in (650, 530, 445)], 1)
def scanD(c):          # c: (..., 3) layer densities -> the scanner's three band densities
    T = 10 ** -(c @ eps.T + base)
    return -np.log10((T[..., None] * SB).sum(-2) / SB.sum(0))
# the film's grey card and each band's contrast there, from the app's own film table
F = cv2.imread(APP + 'sf_s16f_%s.png' % k, cv2.IMREAD_UNCHANGED)[..., ::-1].astype(float) / 65535 * dmax
st = np.arange(-1, 1.01, 0.25)
ramp = np.array([scanD(lut(F, [enc(0.18 * 2 ** s)] * 3)) for s in st])
g0 = scanD(lut(F, [enc(0.18)] * 3)); gam = np.polyfit(st * np.log10(2), ramp, 1)[0]
print(k, 'scanner grey card density', g0.round(3), 'band contrast', gam.round(3))
def invert(c):         # layer densities -> the scene light each band says made them (grey card = 0.18)
    return 0.18 * 10 ** ((scanD(c) - g0) / gam)       # a negative: more density = more light
# display curve: the scanner's tone curve in log light, a smooth S between a lifted black and a soft white,
# grey card at sRGB middle grey. Black and white set from the real scans (L* of the darkest and brightest tones).
def Lstar_to_Y(L): return np.where(L > 8, ((L + 16) / 116) ** 3, L / 903.3)
yb, yw = Lstar_to_Y(bL), Lstar_to_Y(wL)
# the scan does not change the exposure: the grey card comes out as bright as on this film's Original print
F0 = cv2.imread(APP + 'sf_s16f_%s.png' % k, cv2.IMREAD_UNCHANGED)[..., ::-1]; P0 = cv2.imread(APP + 'sf_s16p_%s.png' % k)[..., ::-1]
v0 = lut(P0, list(lut(F0, [enc(0.18)] * 3) / 65535)).mean() / 255
GREY = v0 / 12.92 if v0 <= 0.04045 else ((v0 + 0.055) / 1.055) ** 2.4
print('grey card on the Original print', round(v0 * 255), '-> light', round(GREY, 3))
def curve(E):
    x = np.log2(np.maximum(E, 1e-6) / 0.18)            # stops from grey
    t = 1 / (1 + np.exp(-x / 1.9))                     # S in stops; 0.5 at grey
    t0 = 1 / (1 + np.exp(7 / 1.9)); t1 = 1 / (1 + np.exp(-3 / 1.9))     # 7 stops under, 3 over: the scanner's range
    u = np.clip((t - t0) / (t1 - t0), 0, 1)
    u05 = (0.5 - t0) / (t1 - t0)
    g = np.log((GREY - yb) / (yw - yb)) / np.log(u05)  # bend so the grey card lands where this film's Original print puts it
    return yb + (yw - yb) * u ** g
def srgb(y): y = np.clip(y, 0, 1); return np.where(y <= 0.0031308, 12.92 * y, 1.055 * y ** (1 / 2.4) - 0.055)
N = 33; d = np.arange(N) / (N - 1) * dmax
grid = np.zeros((N, N * N, 3))
for b in range(N):
    for g in range(N):
        for r in range(N): grid[g, b * N + r] = (d[r], d[g], d[b])
out = srgb(curve(invert(grid)))
cv2.imwrite(APP + 'sf_s16psc_%s.png' % k, np.round(out * 255).astype(np.uint8)[..., ::-1].copy())
# check: a grey scale through film + scan, as Lab
P = cv2.imread(APP + 'sf_s16psc_%s.png' % k)[..., ::-1]
print(' stops   sRGB          L*    a*    b*')
for s in [-6, -5, -4, -3, -2, -1, 0, 1, 2, 3]:
    q = lut(F, [enc(0.18 * 2 ** s)] * 3) / dmax
    v = lut(P, list(q)) / 255
    lab = cv2.cvtColor(np.array([[v[::-1]]], np.float32), cv2.COLOR_BGR2Lab)[0, 0]
    print('%+3d   %s   %5.1f %5.1f %5.1f' % (s, (v * 255).round().astype(int), *lab))
