"""Every shown real film as a split film (14 Dec, task #54; Pulkit: "keep it as real as possible").

For each film, normal and pushed one stop (where its push table ships), on every print it ships with:
  film side (per film and push):  s16f_<F>[p1] film table, s16d_<F>[p1] d0 table, s16g_<F>[p1] grain, s16k_<F>[p1] slope
  print side (per film, push and print): s16p<tag>_<F>[p1]  (tag "" = the film's own print, as sf_r16_<F>)
and sf_split.json with each film's numbers (dmax, grain scale, coupler matrix, slope scale) for the app.
Recipes as the shipped tables (checked 14 Dec: every negative film's one-step table remade within 1 level of 255):
sRGB light in, no auto exposure, the 10.26 mm frame, levels bo/wo set from the normal print's grey (without glare, so the
print's glare shows). Push 1: camera -1 EV, curves steepened by Kodak's Portra 800 push data (push/mkpush.py GAM), each
print timed back to its normal 18% grey (push/mkall.py). DIR couplers' spread off in the tables (done in the app).
Print glare on (steady part). Each result is checked: the two tables in a row against spektrafilm itself.

    python3 mk_rollout.py <out dir> [film ...]
"""
import sys, os, json, time, numpy as np, dataclasses as dc, cv2
from PIL import Image
from scipy.optimize import minimize
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk_r16 import grid, light, N
from spektrafilm import init_params
from spektrafilm.runtime.params_builder import digest_params
from spektrafilm.runtime.pipeline import SimulationPipeline
from spektrafilm.runtime.topology import Tap
from spektrafilm.model.couplers import compute_dir_couplers_matrix, compute_density_curves_before_dir_couplers
from spektrafilm.model.density_curves import interpolate_exposure_to_density
import mk_grain

R = '/home/claude/reel/ios/Reel8/Reel8/'
GAM = {0: (1.0, 1.0, 1.0), 1: (1.269, 1.195, 1.258)}
PAP = {'c': 'kodak_2383', 'cp': 'kodak_2393', 'sp': 'kodak_portra_endura', 'bp': 'fujifilm_crystal_archive_typeii', 'ue': 'kodak_ultra_endura'}
FILMS = {   # name: film profile, its own print, levels
    '500T': ('kodak_vision3_500t', 'kodak_2383', 4, 242),
    '250D': ('kodak_vision3_250d', 'kodak_2383', 4, 242),
    '200T': ('kodak_vision3_200t', 'kodak_2383', 4, 242),
    'P400': ('kodak_portra_400', 'kodak_portra_endura', 10, 245),
    'X400': ('fujifilm_xtra_400', 'fujifilm_crystal_archive_typeii', 10, 245),
    # (14 Dec, Pulkit: "yes", Velvia rebuilt as pure spektrafilm) a slide film: no print, the slide itself is scanned
    # (spektrafilm io.scan_film). Its old table carried hand tweaks (+0.9 EV, chroma x1.2); none here. Levels as before.
    'VELVIA': ('fujifilm_velvia_100', 'kodak_portra_endura', 2, 245),
}
SCAN = {'fujifilm_velvia_100'}      # slide films: scanned, not printed


def params(film, prt, push=0, pe=None, y=None, m=None, glare=False):
    p = init_params(film_profile=film, print_profile=prt)
    p.camera.auto_exposure = False; p.camera.exposure_compensation_ev = -float(push)
    p.io.input_color_space = 'sRGB'; p.io.input_cctf_decoding = False
    p.io.output_color_space = 'sRGB'; p.io.output_cctf_encoding = True
    fr = p.film_render
    fr.grain.active = False; fr.halation.active = False; fr.glare.active = False
    fr.density_curve_gamma = GAM[push]
    fr.dir_couplers.diffusion_size_um = 0.0; fr.dir_couplers.diffusion_tail_weight = 0.0
    p.print_render.glare = dc.replace(p.print_render.glare, active=glare, roughness=0.0, blur=0.0)
    if pe is not None: p.enlarger.print_exposure = pe
    if y is not None: p.enlarger.y_filter_shift = y; p.enlarger.m_filter_shift = m
    p.scanner.unsharp_mask = (0.0, 0.0); p.scanner.lens_blur = 0.0; p.camera.lens_blur_um = 0.0; p.enlarger.lens_blur = 0.0
    p.camera.film_format_mm = 10.26; p.io.scan_film = film in SCAN
    return digest_params(p)


def grey18(p):
    img = np.zeros((1, 8, 3)); img[0] = 0.18
    return np.asarray(SimulationPipeline(p).process(img))[0, 4, :3] * 255


def timing(film, prt):
    """push 1's print timed back to the normal print's 18% grey (push/mkall.py)"""
    target = grey18(params(film, prt, 0))
    p0 = params(film, prt, 0); y0, m0 = p0.enlarger.y_filter_shift, p0.enlarger.m_filter_shift
    err = lambda v: np.sum((grey18(params(film, prt, 1, np.exp(v[0]), v[1] * 10, v[2] * 10)) - target) ** 2)
    r = minimize(err, [np.log(0.78), (y0 + 5.5) / 10, (m0 - 2.2) / 10], method='Nelder-Mead', options=dict(xatol=1e-4, fatol=0.01, maxiter=600))
    return float(np.exp(r.x[0])), float(r.x[1] * 10), float(r.x[2] * 10), float(np.sqrt(r.fun / 3))


def dgrid(dmax):
    d = np.arange(N) / (N - 1) * dmax
    img = np.zeros((N, N * N, 3))
    for b in range(N):
        for g in range(N):
            for r in range(N):
                img[g, b * N + r] = (d[r], d[g], d[b])
    return img


def w16(path, a01):
    cv2.imwrite(path, np.clip(np.round(a01 * 65535), 0, 65535).astype(np.uint16)[..., ::-1].copy())


def tri(T, q):
    q = np.clip(q.reshape(-1, 3), 0, N - 1 - 1e-9); i = np.floor(q).astype(int); f = q - i; out = 0
    for dr in (0, 1):
        for dg in (0, 1):
            for db in (0, 1):
                w = (f[:, 0] if dr else 1 - f[:, 0]) * (f[:, 1] if dg else 1 - f[:, 1]) * (f[:, 2] if db else 1 - f[:, 2])
                out = out + w[:, None] * T[i[:, 1] + dg, (i[:, 2] + db) * N + i[:, 0] + dr]
    return out


def film_side(name, push, out):
    film, own, bo, wo = FILMS[name]
    pipe = SimulationPipeline(params(film, own, push))
    cmy = np.asarray(pipe.process(grid(), collect=Tap.CMY_FILM))[..., :3]
    dmax = float(np.ceil((np.nanmax(cmy) + 0.3) * 10) / 10)
    sfx = 'p1' if push else ''
    w16(f'{out}/sf_s16f_{name}{sfx}.png', np.clip(cmy, 0, dmax) / dmax)
    # DIR couplers (mk_dir.py), push's steeper curves included as spektrafilm applies them
    f = pipe._filming_stage; data = f._film.data; dcp = f._film_render.dir_couplers; g = np.array(GAM[push])
    le = np.asarray(data.log_exposure); dc_ = np.asarray(data.density_curves); D = dc_ - np.nanmin(dc_, axis=0)
    M = compute_dir_couplers_matrix(dcp) * dcp.amount
    D0 = compute_density_curves_before_dir_couplers(D, le, M, positive=f._film.info.type == 'positive')
    lr = np.asarray(pipe.process(grid(), collect=Tap.LOG_E_FILM))[..., :3]
    d0 = interpolate_exposure_to_density(lr, D, le, g)
    w16(f'{out}/sf_s16d_{name}{sfx}.png', np.clip(d0, 0, dmax) / dmax)
    dd = np.arange(256) / 255 * dmax; S = np.zeros((256, 3))
    pos = f._film.info.type == 'positive'
    for c in range(3):
        ok = ~np.isnan(D0[:, c]); x = le[ok] / g[c]; yv = D0[ok, c]; gr = np.gradient(yv, x); o = np.argsort(yv)
        # (14 Dec) a slide film's density falls as light rises: its slope is stored as a size, the app takes the sign (positive)
        S[:, c] = np.maximum(np.interp(dd, yv[o], np.abs(gr[o]) if pos else gr[o]), 0)
    ss = float(np.ceil(S.max() * 1.02 * 100) / 100)
    w16(f'{out}/sf_s16k_{name}{sfx}.png', (S / ss)[None])
    # grain (mk_grain.py): its curves are the film's own, unpushed, as spektrafilm's grain step reads them
    _, V, gp = mk_grain.grain_v(film, dmax)
    sd = np.sqrt(np.maximum(V, 0)); gs = float(np.ceil(sd.max() * 1.05 * 1000) / 1000)
    w16(f'{out}/sf_s16g_{name}{sfx}.png', (sd / gs)[None])
    real = digest_params(init_params(film_profile=film, print_profile=own)).film_render.dir_couplers
    return cmy, dmax, {'dmax': dmax, 'grain_scale': gs, 'dir_M': M.round(5).tolist(), 'dir_sigma_um': real.diffusion_size_um,
                       'dir_tail_um': real.diffusion_tail_um, 'dir_tail_w': real.diffusion_tail_weight, 'slope_scale': ss,
                       # (14 Dec) slide film: its couplers come from the silver of the first developer, top density less the dye
                       'positive': bool(pos), 'dmax_c': np.nanmax(D, axis=0).round(4).tolist()}


def print_side(name, push, tag, dmax, cmy, out, tim):
    film, own, bo, wo = FILMS[name]
    prt = own if tag == '' else PAP[tag]
    pe, y, m = (None, None, None) if not push else tim
    pg = SimulationPipeline(params(film, prt, push, pe, y, m, glare=True))
    o = np.asarray(pg.process(dgrid(dmax), inject=Tap.CMY_FILM))[..., :3] * 255
    ref = SimulationPipeline(params(film, prt, 0))          # levels from the normal print, without glare
    gd = np.array([np.asarray(ref.process(np.array([[[light(i / 32)] * 3]])))[0, 0, :3] for i in (0, 32)]) * 255
    b_in, w_in = gd[0].mean(), gd[1].mean()
    lv = lambda t: np.clip(bo + (t - b_in) * (wo - bo) / (w_in - b_in), 0, 255)
    o8 = np.clip(np.round(lv(o)), 0, 255).astype(np.uint8)
    sfx = 'p1' if push else ''
    Image.fromarray(o8).save(f'{out}/sf_s16p{tag}_{name}{sfx}.png')
    # check: the two tables in a row against spektrafilm itself, at 3000 random lights
    rng = np.random.default_rng(0); u = rng.uniform(0, 0.9, (3000, 3)); u[:800] = np.clip(rng.uniform(0, 0.9, (800, 1)) + rng.normal(0, 0.03, (800, 3)), 0, 0.95)
    direct = lv(np.asarray(pg.process(light(u).reshape(1, -1, 3)))[0, :, :3] * 255)
    ft = cv2.imread(f'{out}/sf_s16f_{name}{sfx}.png', cv2.IMREAD_UNCHANGED)[..., ::-1].astype(float) / 65535
    two = tri(o8.astype(float), tri(ft, u * 32) * 32)
    e = np.abs(two - direct)
    # and how far the new tables sit from today's shipped one-step table (couplers no longer blended, glare): greys
    shipped = R + f'sf_r16{tag}{sfx}_{name}.png'
    moved = None
    if os.path.exists(shipped):
        S = np.asarray(Image.open(shipped).convert('RGB')).astype(float)
        gq = np.arange(N) / (N - 1)
        newg = tri(o8.astype(float), tri(ft, np.stack([gq] * 3, -1) * 32) * 32)
        oldg = np.array([S[i, i * N + i] for i in range(N)])
        moved = float(np.abs(newg - oldg).mean())
    return {'check_mean': float(e.mean()), 'check_95': float(np.percentile(e, 95)), 'grey_moved_vs_shipped': moved}


if __name__ == '__main__':
    out = sys.argv[1]; os.makedirs(out, exist_ok=True)
    names = sys.argv[2:] or list(FILMS)
    J = json.load(open(f'{out}/sf_split.json')) if os.path.exists(f'{out}/sf_split.json') else {}
    for name in names:
        tags = [t for t in [''] + list(PAP) if os.path.exists(R + f'sf_r16{t}_{name}.png')]
        for push in (0, 1):
            ptags = [t for t in tags if os.path.exists(R + f'sf_r16{t}p1_{name}.png')] if push else tags
            if not ptags: continue
            t0 = time.time()
            cmy, dmax, info = film_side(name, push, out)
            key = name + ('p1' if push else '')
            info['prints'] = {}
            for tag in ptags:
                film, own, _, _ = FILMS[name]
                tim = timing(film, own if tag == '' else PAP[tag]) if push else None
                r = print_side(name, push, tag, dmax, cmy, out, tim[:3] if tim else None)
                if tim: r['timing'] = {'pe': tim[0], 'y': tim[1], 'm': tim[2], 'grey_rms': tim[3]}
                info['prints'][tag or 'own'] = r
                print(key, tag or 'own', {k: (round(v, 2) if isinstance(v, float) else v) for k, v in r.items()}, flush=True)
            J[key] = info
            json.dump(J, open(f'{out}/sf_split.json', 'w'), indent=1)
            print(key, 'done in %.0fs' % (time.time() - t0), flush=True)
