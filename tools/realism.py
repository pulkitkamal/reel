"""(8 Dec) Realism check: scores each camera on the sheet the app's "Realism check" makes (Settings > Realism check, then
the shutter). A row per camera, three frames a third of a second apart, each fitted in a 600 x 800 cell.

    python3 -I tools/realism.py sheet.jpg

Measured per camera, from its frames:
  grain     fine texture on the flattest patches (standard deviation after removing the picture's own detail)
  corners   brightness of the four corners against the middle
  softness  fine detail at the edges against the middle
  wobble    how far the picture shifts between frames, as % of its height
  flicker   how much the overall brightness changes between frames, %
Each is scored against a target for the real camera. THE TARGETS ARE ESTIMATES from published facts and common knowledge
of each camera (lens fall-off, film size, transport steadiness), not measured from real footage; change them as real
references arrive. Corners and softness depend on the scene too: shoot an evenly lit wall with a poster or picture on it.
"""
import sys, math
import numpy as np
from PIL import Image
from scipy import ndimage

PAD, CW, CH, LAB = 10, 600, 800, 60
ORDER = ["Reel 8", "Super 8", "16mm", "Plastic cam", "Instant", "Disposable", "MiniDV", "VHS"]
# grain (std, 0-255), corners (corner / middle), softness (edge detail / middle detail), wobble (% of height), flicker (%)
TARGET = {
    "Super 8":     dict(grain=6.0, corners=0.55, softness=0.45, wobble=0.30, flicker=3.0),
    "16mm":        dict(grain=4.0, corners=0.75, softness=0.65, wobble=0.10, flicker=0.6),
    "Plastic cam": dict(grain=1.5, corners=0.20, softness=0.30, wobble=0.02, flicker=0.3),
    "Instant":     dict(grain=1.5, corners=0.70, softness=0.55, wobble=0.02, flicker=0.3),
    "Disposable":  dict(grain=5.0, corners=0.50, softness=0.45, wobble=0.02, flicker=0.3),
    "MiniDV":      dict(grain=2.0, corners=0.90, softness=0.80, wobble=0.02, flicker=0.5),
    "VHS":         dict(grain=3.0, corners=0.85, softness=0.50, wobble=0.05, flicker=1.0),
}


def frames(sheet, r):
    out = []
    y = PAD + r * (LAB + CH + PAD) + LAB
    for i in range(3):
        x = PAD + i * (CW + PAD)
        cell = sheet[y:y + CH, x:x + CW]
        if cell.size == 0:
            continue
        lum = cell.mean(2)
        cols, rows = np.where(lum.mean(0) > 2)[0], np.where(lum.mean(1) > 2)[0]
        if len(cols) < 50 or len(rows) < 50:
            continue
        out.append(cell[rows[0]:rows[-1] + 1, cols[0]:cols[-1] + 1].astype(float))
    return out


def measure(fr):
    L = [f.mean(2) for f in fr]
    a = L[0]
    h, w = a.shape
    # grain: flattest 24px blocks in the middle brightness
    sm = ndimage.gaussian_filter(a, 3)
    hp = a - sm
    grad = ndimage.gaussian_gradient_magnitude(sm, 2)
    b = 24
    blocks = []
    for yy in range(b, h - 2 * b, b):
        for xx in range(b, w - 2 * b, b):
            m = sm[yy:yy + b, xx:xx + b].mean()
            if 40 < m < 215:
                blocks.append((grad[yy:yy + b, xx:xx + b].mean(), hp[yy:yy + b, xx:xx + b].std()))
    blocks.sort()
    grain = float(np.median([s for _, s in blocks[:max(3, len(blocks) // 10)]])) if blocks else float("nan")
    # corners vs middle
    k = int(min(h, w) * 0.1)
    mid = a[h // 2 - k:h // 2 + k, w // 2 - k:w // 2 + k].mean()
    cor = np.mean([a[:k, :k].mean(), a[:k, -k:].mean(), a[-k:, :k].mean(), a[-k:, -k:].mean()])
    corners = float(cor / max(mid, 1))
    # softness: fine detail at the side edges vs the middle third
    lap = ndimage.laplace(ndimage.gaussian_filter(a, 0.7))
    e = int(w * 0.12)
    soft = float(np.var(np.concatenate([lap[h // 4:3 * h // 4, :e].ravel(), lap[h // 4:3 * h // 4, -e:].ravel()])) /
                 max(np.var(lap[h // 3:2 * h // 3, w // 3:2 * w // 3]), 1e-6))
    # wobble and flicker between frames
    shifts, flick = [], []
    for p, q in zip(L, L[1:]):
        if p.shape != q.shape:
            continue
        F = np.fft.fft2(p - p.mean()) * np.conj(np.fft.fft2(q - q.mean()))
        c = np.fft.ifft2(F / (np.abs(F) + 1e-9)).real
        dy, dx = np.unravel_index(np.argmax(c), c.shape)
        dy = dy - h if dy > h // 2 else dy
        dx = dx - w if dx > w // 2 else dx
        shifts.append(math.hypot(dx, dy) / h * 100)
        flick.append(abs(q.mean() - p.mean()) / max(p.mean(), 1) * 100)
    return dict(grain=grain, corners=corners, softness=min(soft, 1.5),
                wobble=float(np.mean(shifts)) if shifts else float("nan"),
                flicker=float(np.mean(flick)) if flick else float("nan"))


def score(m, t):
    if not (m == m) or m <= 0:
        m = 1e-3
    return max(0.0, 10 - 10 * abs(math.log(m / t)) / math.log(2.5))


def main(path):
    sheet = np.asarray(Image.open(path).convert("RGB"))
    n = (sheet.shape[0] - PAD) // (LAB + CH + PAD)
    print(f"{'camera':12s} " + " ".join(f"{k:>16s}" for k in ["grain", "corners", "softness", "wobble", "flicker"]) + "   overall")
    for r in range(n):
        name = ORDER[r] if r < len(ORDER) else f"row {r + 1}"
        fr = frames(sheet, r)
        if len(fr) < 2:
            print(f"{name:12s} too few frames"); continue
        m = measure(fr)
        if name not in TARGET:
            print(f"{name:12s} " + " ".join(f"{m[k]:16.2f}" for k in m) + "   (no target: your own settings)"); continue
        t = TARGET[name]
        sc = {k: score(m[k], t[k]) for k in t}
        # wobble and flicker only count where the real camera moves the film
        w = dict(grain=1, corners=1, softness=1, wobble=1 if t["wobble"] > 0.05 else 0.3, flicker=1 if t["flicker"] > 0.5 else 0.3)
        overall = sum(sc[k] * w[k] for k in sc) / sum(w.values())
        print(f"{name:12s} " + " ".join(f"{m[k]:6.2f}/{t[k]:<5.2f}{sc[k]:4.1f}" for k in t) + f"   {overall:4.1f}")


if __name__ == "__main__":
    main(sys.argv[1])
