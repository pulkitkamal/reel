"""16mm grain, our own build from published measurements of real grain scans (not anyone's code).
Facts used (cinegrain 2 README, mr-berndt, measured on tdcat.com's free 4K DCI grain plates on a 50% grey card):
- at a 4K scan every pixel covers hundreds of crystals, so the grain is Gaussian noise (central limit theorem)
- its spectrum, the same for 8mm to 35mm: blurred noise (sigma = Size) minus 0.95 x a copy blurred 8.4 x wider
  (taking out the coarse structure; plain blurred noise shows blotches 3-8x stronger than real scans)
- 16mm: Size 1.16 px at 2160p; "16mm heavy": 1.68
- monochrome, as the scans
Our picture is 1152 on its short side (the app's video); the texture is made for that: sigma = 1.16 * 1152 / 2160.
Writes a tileable 1024 x 1024 grey picture, mean 127.5, unit variance stored as 32 levels per standard deviation.
usage: make_grain16.py out.png [size_at_2160] [short_side]
(8 Dec, "looks digital": now made for the film frame itself, 900 dots on its short side for 16mm, so the grain is
enlarged and softened with the picture instead of lying sharp on top of it)"""
import sys
import numpy as np
from PIL import Image

N = 1024
size2160 = float(sys.argv[2]) if len(sys.argv) > 2 else 1.16
short = float(sys.argv[3]) if len(sys.argv) > 3 else 900
sig = size2160 * short / 2160
rng = np.random.default_rng(16)
white = rng.standard_normal((N, N))
f = np.fft.fftfreq(N)
fx, fy = np.meshgrid(f, f)
r2 = fx ** 2 + fy ** 2
def gauss(s):                     # a Gaussian blur of width s px, as a filter on the (periodic, so tileable) grid
    return np.exp(-2 * np.pi ** 2 * s ** 2 * r2)
H = gauss(sig) - 0.95 * gauss(8.4 * sig)
g = np.real(np.fft.ifft2(np.fft.fft2(white) * H))
g = (g - g.mean()) / g.std()
img = np.clip(127.5 + 32 * g, 0, 255)
Image.fromarray((img + 0.5).astype(np.uint8)).save(sys.argv[1])
ac = [float(np.mean(g * np.roll(g, d, 1))) for d in (1, 2, 3, 5, 10)]
print("sigma px", round(sig, 3), "autocorr at 1,2,3,5,10 px:", np.round(ac, 3), "clipped share:", float(np.mean(np.abs(g) > 3.98)))
