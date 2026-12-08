"""A look grade from Pulkit's four cinema stills (car under the bridge, window, hills, night street), measured: highlights
cream with a yellow-green lean (red 0.05-0.07 and blue 0.15 under green), whites held near 0.81, blacks 0.05-0.08,
mid-tones a touch green, warm skin and oranges kept rich, blues deep and teal. Written as a 33-step table (display in,
display out) in the app's grade layout. usage: make_grade_b.py out_table.png"""
import sys
import numpy as np
from PIL import Image
import matplotlib.colors as mc

def grade(a):
    lw = np.array([0.2126, 0.7152, 0.0722])
    y0 = a @ lw
    # tone: blacks to 0.05, a gentle toe, highlights rolled to 0.83, contrast in the middle kept
    x = 0.03 + 0.97 * y0
    x = 0.45 + (x - 0.45) * 1.12
    s = 0.62; top = 0.84
    x = np.where(x > s, s + (top - s) * (1 - np.exp(-(x - s) / (top - s) * 1.05)), x)
    b = np.clip(a * (x / np.maximum(y0, 1e-4))[..., None], 0, 1)
    sh = b.shape
    hsv = mc.rgb_to_hsv(b.reshape(-1, 3)); H, S, V = hsv[:, 0], hsv[:, 1], hsv[:, 2]
    def band(c, w):
        d = np.minimum(np.abs(H - c), 1 - np.abs(H - c)); return np.exp(-(d / w) ** 2)
    skin, yel, grn, blu = band(0.06, 0.05), band(0.14, 0.04), band(0.30, 0.08), band(0.60, 0.07)
    H = np.mod(H + (-0.006 * skin - 0.010 * yel - 0.030 * grn - 0.020 * blu), 1)   # greens toward yellow-green, blues toward teal
    S = np.clip(S * (1 + 0.12 * skin + 0.15 * yel - 0.20 * grn + 0.20 * blu - 0.06), 0, 1)
    c = mc.hsv_to_rgb(np.stack([H, S, V], -1)).reshape(sh)
    yy = c @ lw
    hl = np.clip((yy - 0.45) / 0.45, 0, 1)[..., None]
    md = np.exp(-((yy - 0.4) / 0.2) ** 2)[..., None]
    dk = np.clip(1 - yy / 0.25, 0, 1)[..., None]
    c = c + hl * np.array([-0.020, 0.018, -0.075]) + md * np.array([-0.045, 0.010, -0.010]) + dk * np.array([-0.004, 0.0, 0.012])
    return np.clip(c, 0, 1)

if __name__ == "__main__":
    n = 33; g = np.linspace(0, 1, n)
    R, G, B = np.meshgrid(g, g, g, indexing="ij")
    out = grade(np.stack([R, G, B], -1).reshape(-1, 3)).reshape(n, n, n, 3)   # [r][g][b]
    tab = np.zeros((n, n * n, 3))
    for bi in range(n):
        tab[:, bi * n:(bi + 1) * n, :] = np.transpose(out[:, :, bi, :], (1, 0, 2))
    Image.fromarray((tab * 255 + 0.5).astype(np.uint8)).save(sys.argv[1])
