"""Split a real-film table into two (14 Dec, Pulkit: "no hacks", grain and DIR couplers need the negative).

film table  : light (same u placing as sf_r16*) -> the negative's density, cyan/magenta/yellow (16-bit PNG, d / DMAX)
print table : the negative's density (even steps, 0..DMAX) -> the finished picture (sRGB, 8-bit PNG)

Both 33x33x33, laid out as the old tables: x = r + 33 * b, y = g.
Same spektrafilm settings as mk_r16.py, except DIR couplers' diffusion is off: in a table every cell is a different
colour, so spreading the couplers across the table mixed unrelated colours (the coupler-blending flaw, task #46).
Their spread across the picture is done in the app, on the negative.

    python3 mk_split.py <film profile> <print profile> <out prefix>   ->  <prefix>_film.png, <prefix>_print.png, <prefix>.json
"""
import sys, json, dataclasses as dc, numpy as np
from PIL import Image
from spektrafilm import init_params
from spektrafilm.runtime.params_builder import digest_params
from spektrafilm.runtime.pipeline import SimulationPipeline
from spektrafilm.runtime.topology import Tap
from mk_r16 import grid, N

DMAX = 4.0          # set per film below: the negative's top density plus room for grain, in tenths


def params(film, prt, space='sRGB', fmt=10.26, scan=False, glare=False):   # as tools/sf/push/mkall.py (the shipped tables)
    p = init_params(film_profile=film, print_profile=prt)
    p.camera.auto_exposure = False
    p.camera.exposure_compensation_ev = 0.0
    p.io.input_color_space = space
    p.io.input_cctf_decoding = False
    p.io.output_color_space = 'sRGB'
    p.io.output_cctf_encoding = True
    fr = p.film_render
    fr.grain.active = False; fr.halation.active = False; fr.glare.active = False
    fr.dir_couplers.diffusion_size_um = 0.0; fr.dir_couplers.diffusion_tail_weight = 0.0
    # (14 Dec, task #52) print glare: light reflected off the print's surface lifts its deepest blacks (spektrafilm
    # model/glare.py, its own amount, 0.03% of the viewing light). Its random part (0.7 of that, from spot to spot) is under
    # one level of 255, far under the grain, so the table holds the steady part only.
    p.print_render.glare = dc.replace(p.print_render.glare, active=glare, roughness=0.0, blur=0.0)
    p.scanner.unsharp_mask = (0.0, 0.0); p.scanner.lens_blur = 0.0
    p.camera.lens_blur_um = 0.0; p.enlarger.lens_blur = 0.0
    p.camera.film_format_mm = fmt
    p.io.scan_film = scan
    return digest_params(p)


def density_grid(dmax):
    d = np.arange(N) / (N - 1) * dmax
    img = np.zeros((N, N * N, 3))
    for b in range(N):
        for g in range(N):
            for r in range(N):
                img[g, b * N + r] = (d[r], d[g], d[b])
    return img


def make(film, prt, scan=False, glare=True):
    pipe = SimulationPipeline(params(film, prt, scan=scan, glare=glare and not scan))
    cmy = np.asarray(pipe.process(grid(), collect=Tap.CMY_FILM))[..., :3]
    global DMAX
    DMAX = float(np.ceil((np.nanmax(cmy) + 0.3) * 10) / 10)
    out = np.asarray(pipe.process(density_grid(DMAX), inject=Tap.CMY_FILM))[..., :3]
    full = np.asarray(pipe.process(grid()))[..., :3]                      # the old one-step table, same settings
    # the levels are set from the print without glare, so the glare shows as the lift it is on a real print
    full0 = np.asarray(SimulationPipeline(params(film, prt, scan=scan)).process(grid()))[..., :3]
    return pipe, cmy, out, full, full0


def levels(full, out, bo, wo, ref=None):
    """the shipped tables' black and white (tools/sf/push/mkall.py lv): the grey axis's ends set to bo and wo of 255"""
    ref = full if ref is None else ref
    gd = np.array([ref[i, i * N + i] for i in range(N)]) * 255; b_in = gd[0].mean(); w_in = gd[N - 1].mean()
    f = lambda t: np.clip(bo + (t * 255 - b_in) * (wo - bo) / (w_in - b_in) + 0.5, 0, 255).astype(np.uint8)
    return f(full), f(out)


if __name__ == '__main__':
    film, prt, pre = sys.argv[1], sys.argv[2], sys.argv[3]
    bo, wo = (float(sys.argv[4]), float(sys.argv[5])) if len(sys.argv) > 5 else (4, 242)
    pipe, cmy, out, full, full0 = make(film, prt)
    print('negative density range per colour', np.nanmin(cmy, axis=(0, 1)).round(3), np.nanmax(cmy, axis=(0, 1)).round(3))
    assert np.nanmax(cmy) < DMAX and np.nanmin(cmy) > -0.05, 'density outside the table range'
    f16 = np.clip(np.round(np.clip(cmy, 0, DMAX) / DMAX * 65535), 0, 65535).astype(np.uint16)
    import cv2
    cv2.imwrite(pre + '_film.png', f16[..., ::-1].copy())          # 16-bit RGB PNG (cv2 writes BGR)
    full8, out8 = levels(full, out, bo, wo, ref=full0)
    Image.fromarray(out8).save(pre + '_print.png')
    Image.fromarray(full8).save(pre + '_full.png')
    json.dump({'film': film, 'print': prt, 'dmax': DMAX, 'n': N, 'levels': [bo, wo]}, open(pre + '.json', 'w'))
