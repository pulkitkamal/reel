"""Lens table for the app from a traced lens (psf.py): per image height (mm from the centre), the light that gets through
(iris and rims, times cos^4), each colour's mean shift along the radius (bend + colour edges, um), and the green spot as
24 weighted taps (k-means of its traced rays; along the radius, across it, um), with blue and red spots as the green
scaled by their own spread."""
import json, numpy as np
from scipy.cluster.vq import kmeans2
F = json.load(open('helios_field.json')); spots = np.load('helios_spots.npy', allow_pickle=True)
rows = []
rng = np.random.default_rng(3)
for f, sp in zip(F['fields_deg'], spots):
    sp = np.asarray(sp, float) * 1000.0                 # um
    sp = sp - sp.mean(0)
    cen, lab = kmeans2(sp, 24, seed=3, minit='++')
    w = np.bincount(lab, minlength=24).astype(float); w /= w.sum()
    g, b, r = f['g'], f['b'], f['r']
    rows.append({'h_mm': f['image_mm'], 'pass': g['pass'] * np.cos(np.radians(f['deg'])) ** 4,
                 'shift_um': [r['shift_um'], g['shift_um'], b['shift_um']],
                 'scale': [ (r['rms_rad_um'] + r['rms_tan_um']) / (g['rms_rad_um'] + g['rms_tan_um']), 1.0,
                            (b['rms_rad_um'] + b['rms_tan_um']) / (g['rms_rad_um'] + g['rms_tan_um'])],
                 'taps': np.round(cen, 2).tolist(), 'w': np.round(w, 4).tolist()})
json.dump({'name': 'Helios-44', 'efl_mm': F['efl'], 'rows': rows}, open('/home/claude/reel/ios/Reel8/Reel8/sf_lens_helios44.json', 'w'), indent=0)
print('rows', len(rows), 'corner taps spread', np.std(rows[-1]['taps'], 0))
