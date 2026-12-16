# grain at a 48 um film aperture, in log-light of the finished picture, on the flattest tiles, by brightness band
import cv2, numpy as np, sys
def meas(path, um_px):
    im = cv2.imread(path).astype(np.float32) / 255
    g = im.mean(2); D = -np.log10(np.clip(g, 1/255, 1) ** 2.2)
    r = 24 / um_px; k = int(np.ceil(r)) * 2 + 1; yy, xx = np.mgrid[:k, :k] - k // 2
    disc = ((xx**2 + yy**2) <= r * r).astype(np.float32); disc /= disc.sum()
    a = cv2.filter2D(D, -1, disc); hp = a - cv2.GaussianBlur(a, (0, 0), 160 / um_px)
    t = int(round(480 / um_px)); out = []
    for y in range(t, D.shape[0] - 2 * t, t):
        for x in range(t, D.shape[1] - 2 * t, t):
            m = g[y:y+t, x:x+t].mean()
            if 0.25 < m < 0.85: out.append((m, hp[y:y+t, x:x+t].std()))
    return np.array(out)
res = {}
for band in [(0.25, 0.45), (0.45, 0.65), (0.65, 0.85)]: res[band] = []
for path, um in [(p.split('@')[0], float(p.split('@')[1])) for p in sys.argv[1:]]:
    o = meas(path, um)
    for b in res:
        s = o[(o[:, 0] >= b[0]) & (o[:, 0] < b[1]), 1]
        if len(s) >= 3: res[b].append(np.min(s))
for b, v in res.items(): print('brightness %.2f-%.2f' % b, 'grain x1000:', ' '.join('%.1f' % (1000 * x) for x in v), '| median %.1f' % (1000 * np.median(v)) if v else '')
