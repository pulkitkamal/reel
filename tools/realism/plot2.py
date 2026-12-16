import json, numpy as np, matplotlib; matplotlib.use('Agg'); import matplotlib.pyplot as plt
C = json.load(open('real/contrast.json'))
names = [('P400', 'Portra 400'), ('250D', 'Vision3 250D'), ('500T', 'Vision3 500T'), ('200T', 'Vision3 200T'), ('X400', 'Superia 400'), ('VELVIA', 'Velvia 50')]
col = ['#e0453a', '#3aa857', '#3a6fe0']
fig, ax = plt.subplots(figsize=(13, 6.2), dpi=120)
ax.axhspan(95, 105, color='#3aa857', alpha=0.10); ax.axhline(100, color='#222', lw=1.5)
ax.text(5.55, 100, '  the real film', va='center', fontsize=11)
x = np.arange(len(names))
for i, (k, n) in enumerate(names):
    r = np.array(C[k]['app']) / np.array(C[k]['sheet']) * 100
    if len(r) == 3:
        for j in range(3):
            ax.bar(i + (j - 1) * 0.24, r[j], 0.22, color=col[j]); ax.text(i + (j - 1) * 0.24, r[j] + 1, '%d' % round(r[j]), ha='center', fontsize=10)
    else:
        ax.bar(i, r[0], 0.5, color='#555'); ax.text(i, r[0] + 1, '%d' % round(r[0]), ha='center', fontsize=10)
ax.set_xticks(x); ax.set_xticklabels([n for _, n in names], fontsize=13)
ax.set_ylim(60, 135); ax.set_ylabel('Reel 8 contrast, % of the real film', fontsize=12)
for s in ('top', 'right'): ax.spines[s].set_visible(False)
ax.bar(0, 0, color=col[0], label='red layer'); ax.bar(0, 0, color=col[1], label='green layer'); ax.bar(0, 0, color=col[2], label='blue layer'); ax.bar(0, 0, color='#555', label='slide (all three)')
ax.legend(loc='upper left', ncol=4, frameon=False, fontsize=11)
fig.suptitle('How real is each film\'s contrast?  Reel 8 vs the maker\'s data sheet (100 = exact, green band = within 5%)', fontsize=14, x=0.02, ha='left')
fig.text(0.02, 0.015, 'Measured on a grey card from 1.5 stops under to 1.5 over. Negatives read with Status M filters (approximated), Velvia as a slide. '
         'Film only: the print, grain and single colours are not in this check.', fontsize=9.5, color='#555')
plt.tight_layout(rect=(0, 0.04, 1, 0.94)); plt.savefig('/mnt/user-data/outputs/Film realism check.png')
