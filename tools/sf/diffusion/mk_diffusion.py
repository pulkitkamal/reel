"""Diffusion (mist) filters for Reel 8, from spektrafilm's model (model/diffusion.py), 14 Dec.

A diffusion filter in front of the lens moves a share p_s of the light (set by its strength in filter stops) into a wide,
per-colour PSF (core + halo + bloom, each a sum of 2D exponentials, spektrafilm's per-family numbers); nothing is added.
spektrafilm gives the PSF in micrometres on its 35 mm frame. The spread is an angle, and a smaller gauge frames the same
view with a shorter lens, so the glow covers the same share of the picture on any gauge: sizes are kept as a fraction of
the frame's long side (r_um / 35000).

The app spreads light with a ladder of Gaussians (each twice the last, made by blurring at falling sizes); this fits each
family's halo + bloom, per colour, with non-negative weights on that ladder (energy matched: the fit is on encircled
energy). The core (10-20 um, under a thousandth of the frame, about one dot on the live picture) is left in place.
Writes sf_diffusion.json: ladder, per family p_s by strength and the per-colour ladder weights (each row sums to 1 - core).
"""
import json, numpy as np
from scipy.optimize import nnls
from spektrafilm.model import diffusion as D

REF = 35000.0
SIG0, K = 0.0012, 9
sig = SIG0 * 2.0 ** np.arange(K)                      # Gaussian sigmas, fraction of the long side
r = np.concatenate([np.linspace(0, 0.004, 200, endpoint=False), np.geomspace(0.004, 1.5, 600)])   # fraction of the long side

def ee_gauss(s):  return 1 - np.exp(-r ** 2 / (2 * s ** 2))
def ee_exp(l):    return 1 - (1 + r / l) * np.exp(-r / l)

out = {'sigma_frac': sig.tolist(), 'families': {}}
for fam in D.DIFFUSION_FILTER_FAMILIES:
    cfg = D._resolve_family_cfg(fam)
    warm = float(cfg.get('halo_warmth_base', 0.0))
    hl, hw = D._expand_group(cfg['halo'], kind='halo'); hpc = D._halo_channel_weights(hw, warm)
    bl, bw = D._expand_group(cfg['bloom'], kind='bloom')
    A = np.stack([ee_gauss(s) for s in sig], 1)
    rows, errs = [], []
    for c in range(3):
        target = cfg['w_h'] * sum(w * ee_exp(l / REF) for w, l in zip(hpc[c], hl)) + cfg['w_b'] * sum(w * ee_exp(l / REF) for w, l in zip(bw, bl))
        tot = cfg['w_h'] + cfg['w_b']
        wts = 1 / (0.02 + target / tot)               # tighter where little energy is enclosed yet (near the light)
        x, _ = nnls(A * wts[:, None], target * wts)
        x *= tot / x.sum()                            # energy kept exactly
        rows.append(x.tolist()); errs.append(float(np.max(np.abs(A @ x - target))))
    strengths = [0.125, 0.25, 0.5, 1.0, 2.0]
    out['families'][fam] = {'core': cfg['w_c'], 'weights_rgb': rows, 'fit_max_ee_error': errs,
                            'strengths': strengths, 'p_s': [D._strength_to_scatter(s, fam) for s in strengths]}
    print(fam, 'core', cfg['w_c'], 'max encircled-energy error', ['%.4f' % e for e in errs], 'p_s', ['%.3f' % p for p in out['families'][fam]['p_s']])
json.dump(out, open('/home/claude/reel/tools/sf/diffusion/sf_diffusion.json', 'w'), indent=1)
