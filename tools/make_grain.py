"""(8 Dec) The grain picture (grain_1024.png), made from a physical model of film grain instead of smooth noise.

Film grain is the clumping of microscopic silver (or dye) crystals. Following the published Boolean model of grain
(Newson, Delon, Galerne, "A stochastic film grain model for resolution-independent rendering", 2017): crystals are discs
dropped at random (a Poisson process), with sizes that vary (log-normal), and what the eye sees is how much of each small
area they cover, softened a little by the enlarger's lens. Written here from the paper's description; no code was copied.
Each of the three colour layers is its own independent field. The picture repeats seamlessly (discs wrap at the edges).
Each layer is scaled to the same average and spread as the picture it replaces, so the app's grain strength is unchanged:
only its shape is now clumpy, as film grain is.

    python3 -I tools/make_grain.py out.png
"""
import sys
import numpy as np
from PIL import Image
from scipy import ndimage

N, SS = 1024, 2                       # tile size; drawn at 2x and averaged down
R_MEAN, R_SPREAD = 0.7, 0.5          # disc radius in tile pixels (log-normal), as the old texture's grain size
COVER = 0.5                           # mid grey: half the area covered
TARGET_MEAN, TARGET_STD = 127.6, 47.7


def layer(rng):
    M = N * SS
    mu = np.log(R_MEAN * SS) - R_SPREAD ** 2 / 2
    er2 = np.exp(2 * mu + 2 * R_SPREAD ** 2)              # E[r^2]
    lam = -np.log(1 - COVER) / (np.pi * er2)               # discs per pixel for the wanted cover
    n = rng.poisson(lam * M * M)
    cx, cy = rng.uniform(0, M, n), rng.uniform(0, M, n)
    r = rng.lognormal(mu, R_SPREAD, n)
    img = np.zeros((M, M), bool)
    rmax = int(np.ceil(r.max())) + 1
    off = np.arange(-rmax, rmax + 1)
    for size in np.unique(np.ceil(r).astype(int)):
        sel = np.ceil(r).astype(int) == size
        ox, oy = np.meshgrid(off[rmax - size:rmax + size + 1], off[rmax - size:rmax + size + 1])
        for x, y, rr in zip(cx[sel], cy[sel], r[sel]):
            m = (ox + (x % 1)) ** 2 + (oy + (y % 1)) ** 2 <= rr * rr
            xs = (int(x) + ox[m]) % M
            ys = (int(y) + oy[m]) % M
            img[ys, xs] = True
    f = img.reshape(N, SS, N, SS).mean((1, 3))             # covered share of each tile pixel
    f = ndimage.gaussian_filter(f, 0.7, mode="wrap")         # the enlarger's lens
    f = (f - f.mean()) / f.std() * TARGET_STD + TARGET_MEAN
    return np.clip(f, 0, 255)


def main(out):
    rng = np.random.default_rng(8122026)
    ch = [layer(rng) for _ in range(3)]
    a = np.full((N, N), 255.0)
    Image.fromarray(np.stack(ch + [a], -1).round().astype(np.uint8), "RGBA").save(out)


if __name__ == "__main__":
    main(sys.argv[1])
