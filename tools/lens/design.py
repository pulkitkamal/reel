"""House lens design (14 Dec, Pulkit: "we can't replicate helios ... we can build the glass ourselves for our need").
A lens is a list of real spherical surfaces and real glasses (Schott catalogue nd, vd; dispersion by Cauchy through d, F, C),
traced with trace.py. Designed at f = 26 mm on the 35mm still frame (half diagonal 21.63 mm, about +-40 degrees: the
phone's own view), so the same lens, scaled, fits every frame: spots are kept as a share of the frame's half diagonal."""
import numpy as np, json
from trace import trace
LAM = [0.5893, 0.43405, 0.65628]
GLASS = {   # Schott: nd, vd
    'N-BK7': (1.51680, 64.17), 'N-SK16': (1.62041, 60.32), 'N-SK4': (1.61272, 58.63), 'N-F2': (1.62004, 36.37),
    'N-SF5': (1.67270, 32.25), 'N-LAK9': (1.69100, 54.71), 'N-BAF10': (1.67003, 47.11), 'N-SF2': (1.64769, 33.82),
    'N-K5': (1.52249, 59.48), 'LLF1': (1.54814, 45.75)}
def nidx(g):
    nd, vd = GLASS[g]; dnFC = (nd - 1) / vd
    B = dnFC / (1 / 0.4861 ** 2 - 1 / 0.65627 ** 2); A = nd - B / 0.5876 ** 2
    return [A + B / l ** 2 for l in LAM]
def build(rows, stop_after, stop_dist, stop_r):
    """rows: (r, t, h, glass or 'air') after each surface"""
    S = [{'r': r, 't': t, 'h': h, 'glass': g, **({'n': nidx(g)} if g != 'air' else {})} for r, t, h, g in rows]
    return S, {'after_surface': stop_after, 'distance_mm': stop_dist, 'radius': stop_r}
def paraxial(S, w=0):
    y, u, n = 1.0, 0.0, 1.0
    for i, s in enumerate(S):
        n2 = s['n'][w] if s['glass'] != 'air' else 1.0; c = 1 / s['r'] if s['r'] else 0
        u = (n * u - y * c * (n2 - n)) / n2; n = n2
        if i < len(S) - 1: y += u * s['t']
    return -1 / u, -y / u
def scale(S, st, k):
    S2 = [dict(s, r=s['r'] * k, t=s['t'] * k, h=s['h'] * k) for s in S]
    return S2, dict(st, distance_mm=st['distance_mm'] * k, radius=st['radius'] * k)
def zlen(S): return sum(s['t'] for s in S[:-1])
def chief_y(S, st, th, z0=-3.0):
    """the start height of the ray through the iris centre: all candidate heights traced at once, then refined"""
    if th == 0: return 0.0
    d0 = np.array([0, np.sin(th), np.cos(th)])
    zs = sum(s['t'] for s in S[:st['after_surface'] - 1]) + st['distance_mm']
    def f(ys):
        ys = np.atleast_1d(ys); o = np.stack([np.zeros_like(ys), ys, np.full_like(ys, z0)], 1)
        p, dd, a, _ = trace(S[:st['after_surface']], o, np.tile(d0, (len(ys), 1)), 0, None, clip=False)
        t = (zs - p[:, 2]) / dd[:, 2]; v = p[:, 1] + dd[:, 1] * t
        return np.where(a, v, np.nan)
    ys = np.linspace(-25, 25, 501); fs = f(ys)
    ok = np.isfinite(fs[:-1]) & np.isfinite(fs[1:]) & (np.sign(fs[:-1]) != np.sign(fs[1:])) & (np.abs(fs[:-1] - fs[1:]) < 5)
    idx = np.where(ok)[0]
    if len(idx) == 0: return 0.0
    i = idx[np.argmin(np.abs(ys[idx]))]; lo, hi = ys[i], ys[i + 1]
    for _ in range(40):
        mid = (lo + hi) / 2
        if np.sign(f(mid)[0]) == np.sign(f(lo)[0]): lo = mid
        else: hi = mid
    return (lo + hi) / 2
def spots(S, st, epr, fields, w=0, n=41, focus=None, z0=-3.0):
    """per field (image height share 0..1 of 21.63 mm): landing points (rad, tan) in units of the half diagonal, light through"""
    efl, bfd = paraxial(S); H = 21.63
    zl = zlen(S); zf = zl + bfd if focus is None else focus
    out = []
    g = np.linspace(-1, 1, n); X, Y = np.meshgrid(g, g); m = X ** 2 + Y ** 2 <= 1; X = X[m]; Y = Y[m]
    for fr in fields:
        th = np.arctan(fr * H / efl); yc = chief_y(S, st, th, z0)
        d0 = np.array([0, np.sin(th), np.cos(th)])
        o = np.stack([X * epr * 1.15, yc + Y * epr * 1.15 / np.cos(th), np.full(len(X), z0)], 1)
        p, dd, a, _ = trace(S, o, np.tile(d0, (len(X), 1)), w, st)
        t = (zf - p[:, 2]) / dd[:, 2]; q = p + dd * t[:, None]
        rad = (q[:, 1] - efl * np.tan(th)) / H; tan = q[:, 0] / H
        out.append((rad[a], tan[a], a.mean()))
    return out
def report(name, S, st, epr):
    efl, bfd = paraxial(S); F = [0, 0.25, 0.5, 0.75, 1.0]
    # focus: least spread over the middle third of the frame (a lens is focused where you look)
    zl = zlen(S)
    def cost(z):
        sp = spots(S, st, epr, [0, 0.15, 0.3], n=21, focus=z); return np.mean([np.hypot(r.std(), t.std()) for r, t, _ in sp])
    zs = np.linspace(zl + bfd - 1.0, zl + bfd + 1.0, 41); zb = zs[np.argmin([cost(z) for z in zs])]
    sp = spots(S, st, epr, F, focus=zb); a0 = sp[0][2]
    print(f'{name}: f {efl:.2f} mm, f/{efl / (2 * epr):.2f}, focus {zb - zl - bfd:+.3f} mm from paraxial')
    for fr, (r, t, a) in zip(F, sp):
        print(f'  field {fr:4.2f}  spread along radius {r.std() * 1000:6.2f}  across {t.std() * 1000:6.2f}  (thousandths of the half diagonal)  light {a / a0 * np.cos(np.arctan(fr * 21.63 / efl)) ** 4:4.2f}  shift {r.mean() * 1000:+6.2f}')
    return zb
