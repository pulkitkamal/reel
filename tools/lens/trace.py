"""Real ray trace of a lens recipe (spherical surfaces, real glass indices per colour). 14 Dec, Pulkit: "no hacks, the lens
should behave exactly like a real lens: proper refraction indexes, how the glasses are stacked"."""
import json, numpy as np
def load(p):
    L = json.load(open(p)); S = L['surfaces']; return L, S
def trace(S, o, d, w, stop=None, clip=True):
    """o, d: (N,3) ray starts and unit directions in front of surface 1 (z along the axis, surface 1 vertex at z=0).
    w: colour index. Returns positions/directions after the last surface and an alive mask (blocked by any clear aperture)."""
    z0 = 0.0; n1 = np.ones(len(o)); alive = np.ones(len(o), bool); o = o.copy(); d = d.copy()
    for i, s in enumerate(S):
        r = s['r']; c = 1 / r if r != 0 else 0.0
        # intersect the sphere (vertex at z0, centre at z0 + r); the root near the vertex
        if c == 0:
            tpar = (z0 - o[:, 2]) / d[:, 2]
        else:
            Cc = np.array([0, 0, z0 + r]); oc = o - Cc
            bb = (d * oc).sum(1); cc = (oc ** 2).sum(1) - r * r; disc = bb * bb - cc
            alive &= disc >= 0
            tpar = -bb - np.sign(r) * np.sqrt(np.maximum(disc, 0))
        p = o + d * tpar[:, None]
        if clip: alive &= np.hypot(p[:, 0], p[:, 1]) <= s['h']
        if c == 0: nrm = np.tile([0, 0, 1.0], (len(p), 1))
        else: nrm = (p - np.array([0, 0, z0 + r])) / r
        n2 = s['n'][w] if s['glass'] != 'air' else 1.0
        mu = n1 / n2; ci = -(nrm * d).sum(1); nrm = np.where(ci[:, None] < 0, -nrm, nrm); ci = np.abs(ci)
        k = 1 - mu * mu * (1 - ci * ci); alive &= k >= 0
        d = mu[:, None] * d + (mu * ci - np.sqrt(np.maximum(k, 0)))[:, None] * nrm
        d /= np.linalg.norm(d, axis=1, keepdims=True)
        o = p; n1 = np.full(len(o), n2)
        if stop and i + 1 == stop['after_surface'] and clip:      # the iris, a plane in the air gap after this surface
            zs = z0 + stop['distance_mm']; ts = (zs - o[:, 2]) / d[:, 2]; ps = o + d * ts[:, None]
            alive &= np.hypot(ps[:, 0], ps[:, 1]) <= stop['radius']
        z0 += s['t']
    return o, d, alive, z0
def paraxial(S, w):
    """effective focal length and back focal distance from a near-axis ray"""
    o = np.array([[0, 1e-4, -10.0]]); d = np.array([[0, 0, 1.0]])
    p, dd, a, zl = trace(S, o, d, w, clip=False)
    efl = -1e-4 / (dd[0, 1] / dd[0, 2]); bfd = (0 - p[0, 1]) / (dd[0, 1] / dd[0, 2]) + p[0, 2] - zl
    return efl, bfd, zl
if __name__ == '__main__':
    L, S = load('helios44.json')
    for w, lam in enumerate(L['wavelengths_um']):
        efl, bfd, zl = paraxial(S, w); print(f'{lam*1000:.1f} nm  focal length {efl:.3f} mm  back focus {bfd:.3f} mm  (lens length {zl:.2f} mm)')
