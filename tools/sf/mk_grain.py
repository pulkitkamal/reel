"""The grain of a split film (14 Dec, task #49), worked out from spektrafilm's own grain model (model/grain.py,
apply_grain_to_density_layers), for the app to make per pixel on the negative.

spektrafilm: each colour layer has three sub-layers (fast, medium, slow emulsion). In each, a pixel holds n silver-halide
particles; a particle develops with chance p = d / dmax (the sub-layer's share of the density). The count of developed
particles is Poisson-binomial, so the density's spread in a pixel is, exactly:
    variance = d * dmax * (1 - u * d / dmax) / n          (u: the film's grain uniformity)
n is the pixel's area over the particle's area, so for one pixel of side s micrometres the variance is V(d) / s^2, with
    V(d) = sum over sub-layers of  d_sl * dmax_sl * (1 - u * d_sl / dmax_sl) * particle_area_sl / fraction_sl
The sub-layers' densities at a total density d come from the profile's own layer curves (interp_density_cmy_layers).
Then spektrafilm blurs the grain by 0.65 pixel (grain.blur); the app does the same.

Writes <prefix>_grain.png: 256 x 1, 16 bit, sqrt(V) per colour at density (i / 255) * dmax, divided by the scale in the json.

    python3 mk_grain.py <film profile> <prefix (as mk_split.py)>
"""
import sys, json, numpy as np, cv2
from spektrafilm import init_params
from spektrafilm.runtime.params_builder import digest_params
from spektrafilm.runtime.pipeline import SimulationPipeline


def grain_v(film, dmax, n=256):
    p = digest_params(init_params(film_profile=film, print_profile='kodak_2383'))
    g = p.film_render.grain
    pipe = SimulationPipeline(p)
    data = pipe._filming_stage._film.data
    dc = np.asarray(data.density_curves); dcl = np.asarray(data.density_curves_layers)      # [E, ch], [E, layer, ch]
    dmax_l = np.nanmax(dcl, axis=0)                                                         # [layer, ch]
    frac = dmax_l / np.sum(dmax_l, axis=0)[None, :]
    dmin_l = frac * np.array(g.density_min)[None, :]
    dmax_l = dmax_l + dmin_l
    area = g.particle_area_um2 * np.array(g.particle_scale)[None, :] * np.array(g.particle_scale_layers)[:, None]
    nper = frac / area                                                                      # particles per square micrometre
    d = np.arange(n) / (n - 1) * dmax
    V = np.zeros((n, 3))
    for ch in range(3):
        ok = ~np.isnan(dc[:, ch])
        for sl in range(3):
            # (14 Dec) a slide film's density falls as light rises: read the curves backwards, as spektrafilm does
            if pipe._filming_stage._film.info.type == 'positive': dl = np.interp(-d, -dc[ok, ch], dcl[ok, sl, ch]) + dmin_l[sl, ch]
            else: dl = np.interp(d, dc[ok, ch], dcl[ok, sl, ch]) + dmin_l[sl, ch]
            u = g.uniformity[ch]
            V[:, ch] += dl * dmax_l[sl, ch] * (1 - u * dl / dmax_l[sl, ch]) / nper[sl, ch]
    return d, V, g


if __name__ == '__main__':
    film, pre = sys.argv[1], sys.argv[2]
    J = json.load(open(pre + '.json'))
    d, V, g = grain_v(film, J['dmax'])
    sd = np.sqrt(np.maximum(V, 0))
    scale = float(np.ceil(sd.max() * 1.05 * 1000) / 1000)
    q = np.clip(np.round(sd / scale * 65535), 0, 65535).astype(np.uint16)[None, :, :]
    cv2.imwrite(pre + '_grain.png', q[..., ::-1].copy())
    J['grain_scale'] = scale; J['grain_blur_px'] = g.blur
    json.dump(J, open(pre + '.json', 'w'))
    print('grain: sqrt(V) at d = 0, mid, top:', sd[0].round(3), sd[128].round(3), sd[-1].round(3), 'scale', scale)
