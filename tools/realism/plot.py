import json, numpy as np, matplotlib; matplotlib.use('Agg'); import matplotlib.pyplot as plt
SH = json.load(open('real/sheets.json')); C = json.load(open('real/compare.json'))
names = {'P400': 'Portra 400', 'VELVIA': 'Velvia 50', '250D': 'Vision3 250D', '500T': 'Vision3 500T', '200T': 'Vision3 200T', 'X400': 'Superia 400'}
col = {'R': '#e0453a', 'G': '#3aa857', 'B': '#3a6fe0', 'N': '#222222'}
stops = np.arange(-6, 3.01, 0.125); logE = stops * np.log10(2)
score = lambda r: max(0, min(10, 10 - (r - 0.02) * 50))
fig, ax = plt.subplots(2, 3, figsize=(15, 9.5), dpi=110)
for a, k in zip(ax.flat, names):
    c = C[k]; sh = SH[k]
    for ch in c['app']:
        e = np.array(sh[ch]['e']); d = np.array(sh[ch]['d']); o = np.argsort(e)
        a.plot(e[o], d[o], color=col[ch], lw=3, alpha=0.35)
        m = np.array(c['mask'][ch]); a.plot((logE + c['shift'])[m], np.array(c['app'][ch])[m], color=col[ch], lw=1.6, ls='--')
    sc = score(c['rms'])
    a.set_title('%s   %.1f / 10' % (names[k], sc), fontsize=15, fontweight='bold', loc='left')
    a.text(0.02, 0.97, 'average gap %.2f density' % c['rms'] + ('' if c['cross'] is None else '\ncolour balance drift %.2f' % c['cross']),
           transform=a.transAxes, va='top', fontsize=11, color='#444')
    a.set_xlabel('more light  →  (log exposure)', fontsize=10); a.set_ylabel('density (darker on film)', fontsize=10)
    a.grid(alpha=0.25)
fig.suptitle('How real are the films?  Thick faded line = the maker\'s data sheet.  Dashed line = Reel 8.', fontsize=16, x=0.02, ha='left')
fig.text(0.02, 0.01, 'Negatives read as Status M (the makers\' densitometer; app dyes converted, approximate). Velvia as a slide (Status A). '
         'Score: 10 at a gap of 0.02 density or less, one point off per 0.02 more. Checks the film itself, not the print, grain or colour of single hues.', fontsize=9.5, color='#555')
plt.tight_layout(rect=(0, 0.03, 1, 0.95)); plt.savefig('/mnt/user-data/outputs/Film realism check.png')
for k in names: print(k, round(score(C[k]['rms']), 1))
