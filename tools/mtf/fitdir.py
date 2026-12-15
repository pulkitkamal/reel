"""(15 Dec, rebuild 4) the DIR couplers' spread across the picture, from Kodak's own sharpness curves: above 100% at low
detail is the developer's edge effect. Each colour's measured curve = the film's light spread (rebuild 2) x (1 + m (1 - H(f))),
H a Gaussian of the inhibitor's reach. Fitted per film: one reach, per colour m."""
import numpy as np, json
from scipy.optimize import least_squares
raw = np.load('mtf_raw.npy', allow_pickle=True).item(); fit = np.load('fit.npy', allow_pickle=True).item()
def gm(s, f): return np.exp(-2 * np.pi ** 2 * (s * 1e-3) ** 2 * f ** 2)
gam = {'5219_500T': [0.464, 0.397, 0.508], '5213_200T': [0.457, 0.418, 0.493]}
out = {}
for film in ['5219_500T', '5213_200T', '5207_250D', '5203_50D', 'portra400']:
    o = fit[film]; data = {}
    for c, a in raw[film].items():
        a = np.array(a); a = a[(a[:, 0] >= 2) & (a[:, 0] <= 75)]
        w1, w2 = o['w'][c]; opt = (1 - w1 - w2) + w1 * gm(o['s1'], a[:, 0]) + w2 * gm(o['s2'], a[:, 0])
        data[c] = (a[:, 0], a[:, 1] / 100.0, opt)
    def model(p, c, f, opt): i = 'RGB'.index(c); return opt * (1 + p[1 + i] * (1 - gm(p[0], f)))
    def res(p): return np.concatenate([model(p, c, f, op) - m for c, (f, m, op) in data.items()])
    r = least_squares(res, [40, .1, .1, .1], bounds=([5, 0, 0, 0], [300, 1, 1, 1]))
    p = r.x; rms = np.sqrt(np.mean(r.fun ** 2))
    out[film] = {'reach_um': p[0], 'm': dict(zip('RGB', p[1:]))}
    print(f"{film}: inhibitor reach {p[0]:.0f} um, edge gain R {p[1]:.3f} G {p[2]:.3f} B {p[3]:.3f}; fit error {rms*100:.1f}%")
np.save('fitdir.npy', out, allow_pickle=True)
