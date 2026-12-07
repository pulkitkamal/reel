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


def upscale(small, w, h):
    jj, ii = np.meshgrid(np.arange(h, dtype=F), np.arange(w, dtype=F), indexing="ij")
    return sample(small, (ii + F(0.5)) / F(w), (jj + F(0.5)) / F(h))


def drift_and_pattern(frames, base):
    """frame-to-frame noise: how much one frame's noise resembles the next one's moved by a few dots (drift), and
    how much one frame's noise resembles itself moved (a grid or stripes); both should be near 0"""
    n = [(fr - base).mean(-1) for fr in frames]
    def corr(a, b):
        a = a - a.mean(); b = b - b.mean()
        d = np.sqrt((a * a).sum() * (b * b).sum())
        return float((a * b).sum() / d) if d > 0 else 0.0
    drift = 0.0; pattern = 0.0
    for k in range(len(n) - 1):
        a, b = n[k], n[k + 1]
        for dy in range(-8, 9):
            for dx in range(-8, 9):
                bb = np.roll(np.roll(b, dy, 0), dx, 1)
                drift = max(drift, abs(corr(a[8:-8, 8:-8], bb[8:-8, 8:-8])))
                if (dx, dy) != (0, 0):
                    aa = np.roll(np.roll(a, dy, 0), dx, 1)
                    pattern = max(pattern, abs(corr(a[8:-8, 8:-8], aa[8:-8, 8:-8])))
    return drift, pattern


def main():
    src_path, out = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    still = os.path.join(out, "_still.png")
    if src_path.lower().endswith((".mov", ".mp4", ".m4v")):
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", "0.5", "-i", src_path, "-frames:v", "1", still], check=True)
    else:
        Image.open(src_path).convert("RGB").save(still)
    im = Image.open(still).convert("RGB")
    W = 540; H = int(round(im.height * W / im.width))                 # a phone-ish size, small enough to run quickly here
    src = np.asarray(im.resize((W, H), Image.LANCZOS), dtype=F) / F(255)
    hv = min(H, 480); wv = max(1, W * hv // H)
    report = {}
    for name, t0 in (("start", 1.0), ("late", 590.0)):              # the clock runs to 600 s and wraps
        smalls = [dv_tape(src, wv, hv, t0 + k / 30.0) for k in range(8)]   # measured at the tape's own size, dot for dot
        clean = dv_tape(src, wv, hv, t0, noise=False)                    # the same frame with no noise: what is left is the noise
        drift, pattern = drift_and_pattern([f[:200, :200] for f in smalls], clean[:200, :200])
        frames = [upscale(f, W, H) for f in smalls[:2]]
        report[name] = {"drift": round(drift, 3), "pattern": round(pattern, 3)}
        if name == "start":
            for k, fr in enumerate(frames[:2]):
                Image.fromarray((fr * 255).astype(np.uint8)).save(os.path.join(out, f"frame{k}.png"))
            vid = [upscale(dv_tape(src, wv, hv, t0 + k / 30.0), W, H) for k in range(60)]
            for k, fr in enumerate(vid):
                Image.fromarray((fr * 255).astype(np.uint8)).save(os.path.join(out, f"_v{k:03d}.png"))
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-framerate", "30", "-i", os.path.join(out, "_v%03d.png"),
                            "-pix_fmt", "yuv420p", os.path.join(out, "two_seconds.mp4")], check=True)
            for k in range(60): os.remove(os.path.join(out, f"_v{k:03d}.png"))
            first = frames[0]
            report["clipped"] = round(float((first.min(-1) > 0.98).mean()), 3)
            side = np.concatenate([src, first], 1)
            Image.fromarray((side * 255).astype(np.uint8)).save(os.path.join(out, "before_after.png"))
    ok = all(report[n]["drift"] < 0.1 and report[n]["pattern"] < 0.15 for n in ("start", "late")) and report["clipped"] < 0.05
    report["pass"] = bool(ok)
    json.dump(report, open(os.path.join(out, "report.json"), "w"), indent=1)
    print(json.dumps(report))


if __name__ == "__main__":
    main()
