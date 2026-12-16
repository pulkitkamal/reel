"""(16 Dec) real Portra 400 lab scans vs Reel 8's Portra 400 photos: black point, white point, clipped highlights, colour
strength, and the colour of near-grey things in shadows, mid tones and highlights (Lab, D65)."""
import cv2, numpy as np, glob, json, sys
def stats(path, crop=None):
    im = cv2.imread(path)
    if crop: im = im[crop[0]:crop[1], crop[2]:crop[3]]
    h, w = im.shape[:2]; f = 1200 / max(h, w); im = cv2.resize(im, (int(w * f), int(h * f)), interpolation=cv2.INTER_AREA)
    m = 0.04; im = im[int(im.shape[0] * m):int(im.shape[0] * (1 - m)), int(im.shape[1] * m):int(im.shape[1] * (1 - m))]   # frame edges off
    lab = cv2.cvtColor(im.astype(np.float32) / 255, cv2.COLOR_BGR2Lab).reshape(-1, 3); L, a, b = lab.T; C = np.hypot(a, b)
    out = {'black L*': np.percentile(L, 0.5), 'white L*': np.percentile(L, 99.5), 'clipped %': 100 * np.mean(im.reshape(-1, 3).min(1) >= 250),
           'colour strength': np.median(C[(C > 8) & (L > 25) & (L < 85)]) if np.sum((C > 8) & (L > 25) & (L < 85)) > 500 else np.nan}
    for nm, lo, hi in [('shadow', 10, 35), ('mid', 35, 70), ('high', 70, 95)]:
        s = (L >= lo) & (L < hi) & (C < 15)
        out[nm + ' cast a*,b*'] = (np.mean(a[s]), np.mean(b[s])) if s.sum() > 300 else (np.nan, np.nan)
    return out
