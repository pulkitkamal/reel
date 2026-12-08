"""Fit Pulkit's before/after picture (top: clean, bottom: the look) as a 33-step colour table, in the layout the app's
look grades use (1089 x 33: 33 slices of blue, x = red, y = green). Grain and glow are blurred out first, so the table
holds only the colour; grain and halation come from the app's own sliders."""
import numpy as np
from PIL import Image
from scipy import ndimage as nd

im = np.asarray(Image.open('/mnt/user-data/uploads/5a427d00-image.png').convert('RGB')).astype(np.float64) / 255
top = im[0:797]; bot = im[799:1596]
dy = 44
H = min(top.shape[0] - dy, bot.shape[0])
a = top[dy:dy + H]; b = bot[:H]
m = 40
a = a[m:-m, m:-m]; b = b[m:-m, m:-m]
blur = lambda x: np.stack([nd.gaussian_filter(x[..., c], 4) for c in range(3)], -1)
A = blur(a)[::3, ::3].reshape(-1, 3); B = blur(b)[::3, ::3].reshape(-1, 3)
# drop pixels on strong edges (misregistration) using local variance of the clean picture
yl = a @ [0.2126, 0.7152, 0.0722]
var = nd.uniform_filter((yl - nd.uniform_filter(yl, 7)) ** 2, 7)[::3, ::3].ravel()
keep = var < np.percentile(var, 70)
A, B = A[keep], B[keep]
print('pairs', len(A))

def feats(x):
    r, g, bb = x[:, 0], x[:, 1], x[:, 2]
    cols = [np.ones_like(r), r, g, bb, r*r, g*g, bb*bb, r*g, r*bb, g*bb, r**3, g**3, bb**3, r*g*bb, r*r*g, r*r*bb, g*g*r, g*g*bb, bb*bb*r, bb*bb*g]
    return np.stack(cols, -1)
F = feats(A)
lam = 1e-3
W = np.linalg.solve(F.T @ F + lam * np.eye(F.shape[1]), F.T @ B)
pred = F @ W
err = np.abs(pred - B).mean(0) * 255
print('mean error per channel (levels of 255):', err.round(2))
# grey must stay sensible: check
n = 33
g = np.linspace(0, 1, n)
R, G, Bv = np.meshgrid(g, g, g, indexing='ij')      # R[r][g][b]
grid = np.stack([R.ravel(), G.ravel(), Bv.ravel()], -1)
out = np.clip(feats(grid) @ W, 0, 1).reshape(n, n, n, 3)    # [r][g][b]
# outside the colours the picture had, lean back toward the input so odd colours are not invented
from scipy.spatial import cKDTree
tree = cKDTree(A)
d, _ = tree.query(grid, k=1)
# (8 Dec, Pulkit: "not fit for real life"; on a colour chart pale skin went sage green, reds went orange-brown) the fit
# is only trusted close to colours the picture really had; further out the look's tone with the colour kept
w = np.clip(1 - (d - 0.03) / 0.07, 0, 1).reshape(n, n, n, 1)
# away from data: keep the fit's tone (on grey) but colour comes back toward the input
greyfit = np.clip(feats(np.stack([g, g, g], -1)) @ W, 0, 1)        # [n,3]
lum_in = grid.reshape(n, n, n, 3) @ [0.2126, 0.7152, 0.0722]
idx = np.clip((lum_in * (n - 1)).round().astype(int), 0, n - 1)
fallback = grid.reshape(n, n, n, 3) - lum_in[..., None] + greyfit[idx]
out = w * out + (1 - w) * np.clip(fallback, 0, 1)
# skin and reds are never in the picture: whatever the fit says there, they keep their own hue (tone from the look,
# a touch warmer), so faces stay faces
gin = grid.reshape(n, n, n, 3)
mx = gin.max(-1); mn = gin.min(-1); sat = (mx - mn) / np.maximum(mx, 1e-4)
import matplotlib.colors as mc
hue = mc.rgb_to_hsv(gin.reshape(-1, 3))[:, 0].reshape(n, n, n)
dskin = np.minimum(np.abs(hue - 0.05), 1 - np.abs(hue - 0.05))
skinw = (np.exp(-(dskin / 0.07) ** 2) * np.clip(sat / 0.15, 0, 1))[..., None]
warm = np.clip(fallback * np.array([1.02, 1.0, 0.96]), 0, 1)
out = (1 - skinw) * out + skinw * warm
# above the brightest the picture had (0.91), go smoothly to a cream white instead of the fit's guess (it ran green)
w2 = np.clip((lum_in - 0.86) / 0.14, 0, 1)[..., None]
cream = np.array([0.95, 0.92, 0.80]) * (0.85 + 0.15 * lum_in[..., None])
out = (1 - w2) * out + w2 * np.maximum(out * 0 + cream, 0)
tab = np.zeros((n, n * n, 3))
for bi in range(n):
    tab[:, bi * n:(bi + 1) * n, :] = np.transpose(out[:, :, bi, :], (1, 0, 2))   # pixel (x = b*33 + r, y = g)
Image.fromarray((tab * 255 + 0.5).astype(np.uint8)).save('grade_duluth.png')
print('grey ramp ->', [tuple((greyfit[i] * 255).round().astype(int)) for i in (0, 8, 16, 24, 32)])
