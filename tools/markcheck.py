#!/usr/bin/env python3
"""Watch a camera effect before it reaches the phone.

Runs the same maths as web_mark.msl (MiniDV for now) on a still picture, frame after frame, in 32-bit floats like the
phone's GPU, and checks the things a person would notice in a few seconds of footage:

  * drift    - does any pattern slide from one frame to the next? (the 8x8 grid did, corner to corner)
  * pattern  - does the noise in one frame have a shape (a grid, stripes) instead of being even?
  * late     - the same two checks an hour... well, ten minutes into the clock, where 32-bit numbers get coarse
  * clipping - how much of the picture goes to flat white

It writes a contact sheet, two seconds of video and a short report, so the frames can be looked at, not just measured.

usage: markcheck.py <picture or clip> <out folder> [--cam minidv]
"""
import sys, os, subprocess, json
import numpy as np
from PIL import Image

F = np.float32


def fract(x):
    return x - np.floor(x)


def hash12(px, py):
    """web_mark.msl's hash12, in 32-bit floats as on the GPU"""
    p3 = fract(np.stack([px, py, px], -1).astype(F) * F(0.1031)).astype(F)
    d = (p3 * (p3[..., [1, 2, 0]] + F(33.33))).sum(-1, dtype=F)
    p3 = (p3 + d[..., None]).astype(F)
    return fract((p3[..., 0] + p3[..., 1]) * p3[..., 2]).astype(F)


def sample(img, u, v):
    """a linear sampler, clamped at the edges, at texture coordinates u, v (0..1, top row first as Metal's)"""
    h, w, _ = img.shape
    x = np.clip(u * w - 0.5, 0, w - 1)
    y = np.clip(v * h - 0.5, 0, h - 1)
    x0 = np.floor(x).astype(int); y0 = np.floor(y).astype(int)
    x1 = np.minimum(x0 + 1, w - 1); y1 = np.minimum(y0 + 1, h - 1)
    fx = (x - x0)[..., None].astype(F); fy = (y - y0)[..., None].astype(F)
    a = img[y0, x0] * (1 - fx) + img[y0, x1] * fx
    b = img[y1, x0] * (1 - fx) + img[y1, x1] * fx
    return (a * (1 - fy) + b * fy).astype(F)


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


L = np.array([0.299, 0.587, 0.114], F)


def dv_tape(src, wv, hv, t, noise=True):
    """dvTape from web_mark.msl, drawn into a wv x hv target from the full-size picture src"""
    jj, ii = np.meshgrid(np.arange(hv, dtype=F), np.arange(wv, dtype=F), indexing="ij")
    u = (ii + F(0.5)) / F(wv); v = (jj + F(0.5)) / F(hv)
    px, py = F(1) / F(wv), F(1) / F(hv)
    p_x, p_y = u * F(wv), v * F(hv)
    bx = np.floor(p_x / F(4)) * F(4)
    cs = sum(sample(src, (bx + F(i) + F(0.5)) / F(wv), v) for i in range(4)) * F(0.25)
    c0 = sample(src, u, v)
    n4 = sample(src, u - px, v) + sample(src, u + px, v) + sample(src, u, v - py) + sample(src, u, v + py)
    y = c0 @ L
    y = y + (y - (n4 @ L) * F(0.25)) * F(0.5)
    col = y[..., None] + (cs - (cs @ L)[..., None]) * F(1.08)
    hi = smoothstep(F(0.9), F(1.0), y)
    col = col + (F(1) - col) * (hi * F(0.7))[..., None]
    f = np.floor(F(t) * F(30))
    sx, sy = (p_x + f * F(17.13)).astype(F), (p_y + f * F(41.77)).astype(F)
    sh = ((F(1) - y) ** 2).astype(F) * F(1 if noise else 0)
    col = col + ((hash12(sx, sy) - F(0.5)) * F(0.045) * sh)[..., None]
    cr = hash12(sx + F(3.1), sy + F(3.1)) - F(0.5)
    cb = hash12(sx + F(7.7), sy + F(7.7)) - F(0.5)
    col[..., 0] += cr * F(0.02) * sh
    col[..., 2] += cb * F(0.02) * sh
    return np.clip(col, 0, 1).astype(F)


# ------------------------------------------------------------------------------------------------ VHS (web_mark.msl vhsTape)
kY = np.array([0.05668, 0.19205, 0.27982, 0.25013, 0.16300, 0.07848, 0.02287, -0.00359, -0.01115, -0.01007, -0.00678, -0.00405, -0.00245, -0.00167, -0.00131, -0.00108, -0.00088], F)
kIo = np.array([-7.19698, -4.54006, -1.77998, 1.08583, 4.01309, 6.97433, 9.95220, 12.93538, 15.91794, 18.89628, 21.86409, 24.79869, 27.49644, 31.37697, 34.07656, 37.01137, 39.97933, 42.95765, 45.93963, 48.92191, 51.90139, 54.87255, 57.81872], F)
kIw = np.array([0.00081, 0.01771, 0.07678, 0.14680, 0.18033, 0.17411, 0.14728, 0.11440, 0.08237, 0.05438, 0.03191, 0.01527, 0.00395, -0.00300, -0.00662, -0.00790, -0.00770, -0.00668, -0.00530, -0.00389, -0.00262, -0.00158, -0.00080], F)
kQo = np.array([-11.18033, -8.47587, -5.67961, -2.80090, 0.12258, 3.06992, 6.03077, 8.99964, 11.97322, 14.94911, 17.92495, 20.89718, 23.85756, 26.77399, 29.18224, 33.24412, 36.05385, 38.99948, 41.97069, 44.95048, 47.93314, 50.91539, 53.89366, 56.86073, 59.79099], F)
kQw = np.array([0.00006, 0.00185, 0.01235, 0.03882, 0.07878, 0.12037, 0.15024, 0.16051, 0.15091, 0.12679, 0.09566, 0.06433, 0.03735, 0.01682, 0.00293, -0.00526, -0.00916, -0.01019, -0.00949, -0.00794, -0.00612, -0.00436, -0.00284, -0.00165, -0.00077], F)
YIQ = np.array([[0.299, 0.587, 0.114], [0.5959, -0.2746, -0.3213], [0.2115, -0.5227, 0.3112]], F)
RGB = np.array([[1, 0.956, 0.619], [1, -0.272, -0.647], [1, -1.106, 1.703]], F)


def vh(x, y):
    x, y = np.broadcast_arrays(np.asarray(x, F), np.asarray(y, F))
    return hash12(x.astype(F), y.astype(F))


def vnoise1(x, seed):
    x = np.asarray(x, F); i = np.floor(x); f = x - i
    a, b = vh(i, seed), vh(i + F(1), seed)
    return (a + (b - a) * (f * f * (F(3) - F(2) * f))) * F(2) - F(1)


def fbm1(x, seed):
    return vnoise1(x, seed) + F(0.5) * vnoise1(np.asarray(x, F) * F(2), np.asarray(seed, F) + F(17))


def recorded(src, u, v):
    c = sample(src, np.minimum(u, 1), v)
    return np.where((u < 0)[..., None], F(0), c)


def vhs_tape(src, wv, hv, t, noise=True):
    jj, ii = np.meshgrid(np.arange(hv, dtype=F), np.arange(wv, dtype=F), indexing="ij")
    u = (ii + F(0.5)) / F(wv); v = (jj + F(0.5)) / F(hv)
    LINES = F(480); S = F(754) * min(1.0, (wv / hv) / (4 / 3))
    line = np.floor((F(1) - v) * LINES); fr = np.floor(F(t) * F(29.97)); xs = u * S
    fromFoot = LINES - F(1) - line
    k = F(1 if noise else 0)
    tw = fr * F(0.2); tw0 = np.floor(tw); e = smoothstep(F(0), F(1), tw - tw0)
    wave = (fbm1(line * F(0.05), F(3) + tw0 * F(7)) * (1 - e) + fbm1(line * F(0.05), F(10) + tw0 * F(7)) * e) * F(0.9) * k
    lf = vh(line, fr) * F(4096)
    lumaOnly = np.zeros_like(u); yAdd = np.zeros_like(u)
    idx = fromFoot + F(1)
    hs = F(72) * ((idx + F(3)) / F(8)) ** F(1.5) + (vh(idx, fr) - F(0.5))
    hs = np.where((idx >= 5) & (xs < S * (F(0.95) + (vh(fr, F(9)) - F(0.5)) * F(0.03))), F(0), hs)
    lumaOnly = np.where(fromFoot < 5, hs, F(0)) * k
    tz = np.clip(F(1) - fromFoot / F(12), 0, 1)
    cyc = (t / 23.0) % 1.0
    on = float(smoothstep(0.0, 0.03, cyc) * smoothstep(0.2, 0.15, cyc))
    bandLine = (1 - cyc / 0.2) * 480 * 1.1
    bz = on * np.clip(F(1) - np.abs(line - F(bandLine)) / F(10), 0, 1)
    tr = np.maximum(tz, bz) * k
    lumaOnly = lumaOnly + fbm1(line * F(0.5), fr + F(7)) * tr * F(15) * F(0.25)
    yAdd = yAdd + fbm1(xs * F(0.25), lf + F(13)) * tr * tr * F(0.25)
    seg = np.floor(xs / F(24)); h = vh(seg + line * F(97), fr)
    x0 = (seg + vh(seg + fr * F(31), line) * F(0.5)) * F(24); x = xs - x0; ln = F(8) + F(40) * vh(line, seg)
    burst = np.cos(x * F(3.14159) / (ln * F(0.25))) * (F(1) - x / ln) ** 2 * (vh(x0, fr) * F(3) - F(1)) * F(0.5)
    yAdd = yAdd + np.where((h < F(0.2) * tr * tr) & (x > 0) & (x < ln), burst, F(0))
    px = F(1) / S
    Y = sum(kY[q] * (recorded(src, (xs - F(q) - wave - lumaOnly) * px, v) @ YIQ[0]) for q in range(17))
    cy = F(1) - (np.floor(line * F(0.5)) * F(2) + F(1)) / LINES
    I = sum(kIw[q] * (recorded(src, (xs - kIo[q] - wave) * px, cy) @ YIQ[1]) for q in range(23))
    Q = sum(kQw[q] * (recorded(src, (xs - kQo[q] - wave) * px, cy) @ YIQ[2]) for q in range(25))
    Y = Y + (fbm1(xs * F(0.5), lf + F(31)) * F(0.0125) + fbm1(xs * F(0.5), lf + F(53)) * F(0.0025)) * k + yAdd
    I = I + fbm1(xs * F(0.05), lf + F(71)) * F(0.025) * k
    Q = Q + fbm1(xs * F(0.05), lf + F(97)) * F(0.025) * k
    ph = (vh(line, fr * F(1.3)) - F(0.5)) * F(2) * F(0.002) * F(6.28318) * k
    I2 = I * np.cos(ph) - Q * np.sin(ph); Q2 = I * np.sin(ph) + Q * np.cos(ph)
    return np.clip(np.stack([Y, I2, Q2], -1) @ RGB.T, 0, 1).astype(F)


# ------------------------------------------------------------------------------------------------ film grain (web_film.msl)
GRAIN = None
ROT = [[1, 0, 0, 1], [0, 1, -1, 0], [-1, 0, 0, -1], [0, -1, 1, 0], [-1, 0, 0, 1], [1, 0, 0, -1], [0, 1, 1, 0], [0, -1, -1, 0]]


def wrap_sample(img, u, v):
    return sample(img, u % 1.0, v % 1.0)


def film_grain(src, W, H, t, noise=True, rng=None):
    """the grain every film camera shares (uGm = 2): the grain picture read at a new random place and turn each frame"""
    global GRAIN
    if GRAIN is None:
        GRAIN = np.asarray(Image.open(os.path.join(os.path.dirname(__file__), "../ios/Reel8/Reel8/grain_1024.png")).convert("RGB"), F) / F(255)
    r = rng or np.random.default_rng(int(t * 1000))
    off1, off2 = r.random(2).astype(F), r.random(2).astype(F); rot = np.array(ROT[int(r.random() * 8) & 7], F)
    jj, ii = np.meshgrid(np.arange(H, dtype=F), np.arange(W, dtype=F), indexing="ij")
    gpx = F(min(W, H) / 1080); gs = F(0.85) * gpx
    gx, gy = ii / (F(1024) * gs), jj / (F(1024) * gs)
    wq = (wrap_sample(GRAIN, gx / F(53) + off2[0], gy / F(53) + off2[1])[..., :2] - F(0.5)) * F(0.017578125)
    q0x = rot[0] * gx + rot[1] * gy + off1[0] + wq[..., 0]
    q0y = rot[2] * gx + rot[3] * gy + off1[1] + wq[..., 1]
    f1 = wrap_sample(GRAIN, q0x, q0y) - F(0.5)
    f2 = wrap_sample(GRAIN, q0y * F(0.59) + off2[1], q0x * F(0.59) + off2[0]) - F(0.5)
    f3 = wrap_sample(GRAIN, q0x * F(1.19) + F(0.613), q0y * F(1.19) + F(0.237)) - F(0.5)
    mtl = wrap_sample(GRAIN, gx / F(7.3) + off2[0] * F(1.7), gy / F(7.3) + off2[1] * F(1.7))[..., 1] - F(0.5)
    Ls = (F(0.8) * f1[..., 1] + F(0.52) * f2[..., 1] + F(0.3) * f3[..., 1] + F(0.3) * mtl) * F(5.32)
    g = src.copy()
    if noise:
        A = (g ** F(0.62)) * F(2.296) * (F(1) - g) ** F(0.58)
        g = g + Ls[..., None] * A * F(0.0685) * F(1.0)
    return np.clip(g, 0, 1).astype(F)


def upscale(small, w, h):
    jj, ii = np.meshgrid(np.arange(h, dtype=F), np.arange(w, dtype=F), indexing="ij")
    return sample(small, (ii + F(0.5)) / F(w), (jj + F(0.5)) / F(h))


def drift_and_pattern(frames, base, lines=False):
    """frame-to-frame noise: how much one frame's noise resembles the next one's moved by a few dots (drift), and
    how much one frame's noise resembles itself moved (a grid or stripes); both should be near 0"""
    n = [(fr - base).mean(-1) for fr in frames]
    def corr(a, b):
        a = a - a.mean(); b = b - b.mean()
        d = np.sqrt((a * a).sum() * (b * b).sum())
        return float((a * b).sum() / d) if d > 0 else 0.0
    drift = 0.0; pattern = 0.0
    for k in range(len(n) - 1):
        a = n[k]
        for g in range(1, min(5, len(n) - k)):                          # the next frame, and up to four on
            b = n[k + g]
            c = {}
            for dy in range(-8, 9):
                for dx in range(-8, 9):
                    bb = np.roll(np.roll(b, dy, 0), dx, 1)
                    c[(dx, dy)] = abs(corr(a[8:-8, 8:-8], bb[8:-8, 8:-8]))
            # sliding has a direction: the noise matches itself moved one way and not the other. A slow change in place
            # (VHS's edge wave easing) matches both ways alike, and is not sliding
            drift = max(drift, max(c[s] - c[(-s[0], -s[1])] for s in c))
        # VHS: the tape's slow wave is smooth over a few lines by design, so only stripes further apart than that count
        shifts = [(0, 8), (0, 12), (0, -8), (0, -12)] if lines else [(dx, dy) for dy in range(-3, 4) for dx in range(-3, 4)]
        for dx, dy in shifts:
                if (dx, dy) != (0, 0) and max(abs(dx), abs(dy)) >= 2:   # a dot's own neighbours may share a grain; further out, nothing
                    aa = np.roll(np.roll(a, dy, 0), dx, 1)
                    pattern = max(pattern, abs(corr(a[8:-8, 8:-8], aa[8:-8, 8:-8])))
    return drift, pattern


def render(cam, src, W, H, t, noise=True):
    """one frame of a camera, and the size it was measured at (the tape's own for tape, the screen's for film)"""
    if cam == "minidv":
        hv = min(H, 480); wv = max(1, W * hv // H); small = dv_tape(src, wv, hv, t, noise)
    elif cam == "vhs":
        hv = min(H, 540); wv = max(1, W * hv // H); small = vhs_tape(src, wv, hv, t, noise)
    else:
        small = film_grain(src, W, H, t, noise)
    return small


CAMS = {"minidv": "MiniDV", "vhs": "VHS", "film": "Film grain (Reel 8, Super 8, 16mm, Plastic cam, Instant, Disposable)"}


def main():
    src_path, out = sys.argv[1], sys.argv[2]
    cams = sys.argv[3].split(",") if len(sys.argv) > 3 else list(CAMS)
    os.makedirs(out, exist_ok=True)
    still = os.path.join(out, "_still.png")
    if src_path.lower().endswith((".mov", ".mp4", ".m4v")):
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", "0.5", "-i", src_path, "-frames:v", "1", still], check=True)
    else:
        Image.open(src_path).convert("RGB").save(still)
    im = Image.open(still).convert("RGB")
    W = 540; H = int(round(im.height * W / im.width))                 # a phone-ish size, small enough to run quickly here
    src = np.asarray(im.resize((W, H), Image.LANCZOS), dtype=F) / F(255)
    report = {}
    for cam in cams:
        r = {}
        # VHS's tracking band rolls by design for a few seconds in every 23: measured outside it
        for name, t0 in (("start", 10.0), ("late", 590.0)):           # the clock runs to 600 s and wraps
            frames = [render(cam, src, W, H, t0 + k / 30.0) for k in range(8)]
            clean = render(cam, src, W, H, t0, noise=False)
            # VHS's foot (head switching, tracking noise) is rough by design: the picture above it is what is judged
            h0 = frames[0].shape[0]; rows = slice(int(h0 * 0.08), int(h0 * 0.92)) if cam == "vhs" else slice(None)
            drift, pattern = drift_and_pattern([f[rows, :360] for f in frames], clean[rows, :360], lines=cam == "vhs")
            r[name] = {"drift": round(drift, 3), "pattern": round(pattern, 3)}
            if name == "start":
                big = frames[0] if frames[0].shape[:2] == (H, W) else upscale(frames[0], W, H)
                r["clipped"] = round(float((big.min(-1) > 0.98).mean()), 3)
                Image.fromarray((np.concatenate([src, big], 1) * 255).astype(np.uint8)).save(os.path.join(out, f"{cam}_before_after.png"))
                for k in range(2):
                    fr = frames[k] if frames[k].shape[:2] == (H, W) else upscale(frames[k], W, H)
                    Image.fromarray((fr * 255).astype(np.uint8)).save(os.path.join(out, f"{cam}_frame{k}.png"))
        grain = cam == "film"                                          # grain is clumped by nature: only its sliding counts
        r["pass"] = bool(all(r[n]["drift"] < 0.1 and (grain or r[n]["pattern"] < 0.15) for n in ("start", "late")) and r["clipped"] < 0.05)
        report[cam] = r
        print(cam, json.dumps(r), flush=True)
    json.dump(report, open(os.path.join(out, "report.json"), "w"), indent=1)


if __name__ == "__main__":
    main()
