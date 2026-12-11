import sys, numpy as np
from PIL import Image
from spektrafilm import init_params, simulate

N = 33
def light(u):
    u = np.asarray(u, float)
    lo = 2 * (u / 0.875) ** 3
    hi = 2 * 4 ** ((u - 0.875) / 0.125)       # twice white at 0.875, doubles twice more by 1
    return np.where(u <= 0.875, lo, hi)

def grid():
    u = np.arange(N) / (N - 1)
    L = light(u)
    # layout: x = r index + 33 * b slice, y = g index
    img = np.zeros((N, N * N, 3))
    for b in range(N):
        for g in range(N):
            for r in range(N):
                img[g, b * N + r] = (L[r], L[g], L[b])
    return img

def make(film, prt, space='ProPhoto RGB', ev=0.0, couplers_diff=True, ae=False, gamut=True, fmt=10.26, glare=False, hal=False, scan=False):
    p = init_params(film_profile=film, print_profile=prt)
    p.camera.auto_exposure = ae
    p.camera.exposure_compensation_ev = ev
    p.io.input_color_space = space
    p.io.input_cctf_decoding = False
    p.io.output_color_space = 'sRGB'
    p.io.output_cctf_encoding = True
    import dataclasses
    if not gamut: p.io.input_gamut_compress = dataclasses.replace(p.io.input_gamut_compress, active=False)
    fr = p.film_render
    fr.grain.active = False; fr.halation.active = hal; fr.glare.active = glare
    if not couplers_diff:
        fr.dir_couplers.diffusion_size_um = 0.0; fr.dir_couplers.diffusion_tail_weight = 0.0
    import dataclasses as dc
    p.print_render.glare = dc.replace(p.print_render.glare, active=False)
    p.scanner.unsharp_mask = (0.0, 0.0); p.scanner.lens_blur = 0.0
    p.camera.lens_blur_um = 0.0; p.enlarger.lens_blur = 0.0
    p.camera.film_format_mm = fmt
    p.io.scan_film = scan
    out = simulate(grid(), p)
    return np.clip(np.round(np.asarray(out)[..., :3] * 255), 0, 255).astype(np.uint8)

if __name__ == '__main__':
    film, prt, dst = sys.argv[1], sys.argv[2], sys.argv[3]
    Image.fromarray(make(film, prt)).save(dst)
