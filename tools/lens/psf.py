"""Spot diagrams of a traced lens across the frame, wide open, focused at infinity for the sharpest centre (green)."""
import json, numpy as np
from trace import load, trace, paraxial
from scipy.optimize import brentq
L, S = load('helios44.json'); st = dict(L['stop'])
efl, bfd, zl = paraxial(S, 0)
# iris: the plane 4.7 mm after surface 5 (OPAL), sized so the image-side aperture is sin 0.25 (f/2): 9.61 mm traced.
# OPAL's clear heights of surfaces 3 and 5 (13.20, 9.75) sit just inside that f/2 axial beam (13.56, 10.32 needed), so
# as given they would make the lens f/2.07 on axis; the catalogue states no vignetting on axis, so each rim is taken as
# at least what the axial f/2 beam needs and the table's height otherwise (the field's vignetting then comes out at the
# catalogue's own figure, see below).
need = {3: 13.56, 5: 10.33}
for k, v in need.items(): S[k - 1]['h'] = max(S[k - 1]['h'], v)
hi = 9.61; epr = efl / 4
st['radius'] = hi; print('iris radius %.3f mm for f/2' % hi)
def bundle(theta_deg, w, n=161):
    th = np.radians(theta_deg); g = np.linspace(-1, 1, n) * 1.6 * epr
    X, Y = np.meshgrid(g, g); X = X.ravel(); Y = Y.ravel()
    o = np.stack([X, Y - 30 * np.tan(th), np.full_like(X, -30.0)], 1)
    d = np.tile([0, np.sin(th), np.cos(th)], (len(X), 1))
    p, dd, a, zlast = trace(S, o, d, w, st)
    return p[a], dd[a], a.mean(), zlast
# best focus: the plane of least spread on axis, green
p, dd, _, zlast = bundle(0, 0)
def rms(z):
    t = (z - p[:, 2]) / dd[:, 2]; q = p + dd * t[:, None]; return np.sqrt((q[:, 0] ** 2 + q[:, 1] ** 2).mean())
zs = np.linspace(zlast + bfd - 0.4, zlast + bfd + 0.2, 121); zb = zs[np.argmin([rms(z) for z in zs])]
print('best focus %.3f mm behind the paraxial focus; centre spot rms %.1f um' % (zb - zlast - bfd, rms(zb) * 1000))
out = {'efl': efl, 'iris_radius': st['radius'], 'focus_z': zb, 'fields_deg': [], 'spots': []}
p0, _, a0, _ = bundle(0, 0)
for th in [0, 2, 4, 6, 8, 10, 12, 14, 16, 18, 20]:
    row = {'deg': th, 'image_mm': efl * np.tan(np.radians(th))}
    for w, nm in enumerate(['g', 'b', 'r']):     # green (589), blue (434), red (656)
        p, dd, frac, _ = bundle(th, w)
        t = (zb - p[:, 2]) / dd[:, 2]; q = p + dd * t[:, None]
        ideal = efl * np.tan(np.radians(th))
        rad = q[:, 1] - ideal; tan = q[:, 0]                     # along the radius, and across it
        row[nm] = {'pass': float(frac / a0), 'shift_um': float(rad.mean() * 1000),
                   'rms_rad_um': float(rad.std() * 1000), 'rms_tan_um': float(tan.std() * 1000), 'n': int(len(q))}
        if w == 0: row['spot_g'] = np.stack([rad, tan], 1)
    out['fields_deg'].append(row)
    g = row['g']; b = row['b']; r = row['r']
    print(f"{th:2d} deg  image {row['image_mm']:5.2f} mm | light through {g['pass']*np.cos(np.radians(th))**4:4.2f} (iris+cos4) | "
          f"spread green {g['rms_rad_um']:5.1f} x {g['rms_tan_um']:5.1f} um | colour shift blue {b['shift_um']-g['shift_um']:+5.1f} red {r['shift_um']-g['shift_um']:+5.1f} um | bend {g['shift_um']:+6.1f} um")
np.save('helios_spots.npy', np.array([f.pop('spot_g') for f in out['fields_deg']], dtype=object), allow_pickle=True)
json.dump(out, open('helios_field.json', 'w'), indent=1)
