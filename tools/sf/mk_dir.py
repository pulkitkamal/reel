"""DIR couplers across the picture, for a split film (14 Dec, task #44).

spektrafilm (model/couplers.py): where a layer develops, it releases inhibitor that holds back development nearby, in
its own layer (local contrast, sharper edges) and in the other layers (colour separation). Per pixel:
    d0 = D(le)                      the film's curves, no couplers (le: the film's log exposure, per colour)
    C  = d0 . M                     inhibitor, per receiving layer (M: the film's coupler matrix)
    Cb = spread(C)                  Gaussian 20 um, plus 6% of an exponential 200 um tail
    d  = D0(le - Cb)                D0: the curves before couplers (so a plain grey still reads the film's curves)
The split film's film table already holds the result for C not spread (d_loc = D0(le - C)). The app adds the spread as
    d = d_loc - s(d_loc) * (Cb - C)  with s = D0's slope, density per log exposure, at that density
which is exact to first order (Cb - C is small: the inhibitor's difference between here and the surroundings).

Writes, next to mk_split.py's tables:
    <prefix>_d0.png    33x33x33, 16 bit: d0 / dmax for each light (as the film table)
    <prefix>_slope.png 256 x 1, 16 bit: s(d) per colour at d = i / 255 * dmax, over slope_scale
and adds to <prefix>.json: M (rows: giving layer, columns: receiving), sizes in um, tail weight, slope_scale.

    python3 mk_dir.py <film profile> <print profile> <prefix>
"""
import sys, json, numpy as np, cv2
from spektrafilm.runtime.pipeline import SimulationPipeline
from spektrafilm.runtime.topology import Tap
from spektrafilm.model.couplers import compute_dir_couplers_matrix, compute_density_curves_before_dir_couplers
from spektrafilm.model.density_curves import interpolate_exposure_to_density
import mk_split as MS
from mk_r16 import grid, N


def curves(pipe):
    f = pipe._filming_stage
    data = f._film.data; dcp = f._film_render.dir_couplers
    le = np.asarray(data.log_exposure); dc = np.asarray(data.density_curves)
    D = dc - np.nanmin(dc, axis=0)
    M = compute_dir_couplers_matrix(dcp) * dcp.amount
    D0 = compute_density_curves_before_dir_couplers(D, le, M, positive=f._film.info.type == 'positive')
    return le, D, D0, M, dcp


def slope_table(le, D0, dmax, n=256):
    d = np.arange(n) / (n - 1) * dmax
    S = np.zeros((n, 3))
    for c in range(3):
        ok = ~np.isnan(D0[:, c]); x = le[ok]; y = D0[ok, c]
        g = np.gradient(y, x)
        # D0 rises with exposure: read the slope at each density (densities past the curve's ends take the end's slope)
        order = np.argsort(y); S[:, c] = np.interp(d, y[order], g[order])
    return np.maximum(S, 0)


if __name__ == '__main__':
    film, prt, pre = sys.argv[1], sys.argv[2], sys.argv[3]
    J = json.load(open(pre + '.json')); dmax = J['dmax']
    pipe = SimulationPipeline(MS.params(film, prt))
    le, D, D0, M, dcp = curves(pipe)
    lr = np.asarray(pipe.process(grid(), collect=Tap.LOG_E_FILM))[..., :3]
    d0 = interpolate_exposure_to_density(lr, D, le, 1.0)
    q = np.clip(np.round(np.clip(d0, 0, dmax) / dmax * 65535), 0, 65535).astype(np.uint16)
    cv2.imwrite(pre + '_d0.png', q[..., ::-1].copy())
    S = slope_table(le, D0, dmax)
    ss = float(np.ceil(S.max() * 1.02 * 100) / 100)
    cv2.imwrite(pre + '_slope.png', np.clip(np.round(S / ss * 65535), 0, 65535).astype(np.uint16)[None, :, ::-1].copy())
    # the spread's sizes as spektrafilm sets them for this film (the tables themselves are made with it off)
    from spektrafilm import init_params
    from spektrafilm.runtime.params_builder import digest_params
    real = digest_params(init_params(film_profile=film, print_profile=prt)).film_render.dir_couplers
    dcp = real
    J.update({'dir_M': M.round(5).tolist(), 'dir_sigma_um': real.diffusion_size_um, 'dir_tail_um': real.diffusion_tail_um,
              'dir_tail_w': real.diffusion_tail_weight, 'slope_scale': ss})
    json.dump(J, open(pre + '.json', 'w'))
    print('M', M.round(3).tolist(), 'sizes', dcp.diffusion_size_um, dcp.diffusion_tail_um, dcp.diffusion_tail_weight, 'slope max', S.max(0).round(3))
