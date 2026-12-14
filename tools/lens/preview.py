import json, numpy as np, cv2, sys
J = json.load(open('/home/claude/reel/ios/Reel8/Reel8/sf_lens_helios44.json')); R = J['rows']
H = np.array([r['h_mm'] for r in R])
def apply(img_lin, frame_w_mm):
    h, w = img_lin.shape[:2]; um_px = frame_w_mm * 1000 / w
    yy, xx = np.mgrid[:h, :w].astype(np.float32); cx, cy = (w - 1) / 2, (h - 1) / 2
    dx, dy = xx - cx, yy - cy; rp = np.hypot(dx, dy); rmm = rp * um_px / 1000
    ux, uy = np.where(rp > 0, dx / np.maximum(rp, 1e-6), 1), np.where(rp > 0, dy / np.maximum(rp, 1e-6), 0)
    def interp(key, idx=None):
        vals = np.array([r[key] if idx is None else r[key][idx] for r in R])
        return np.interp(rmm, H, vals).astype(np.float32)
    out = np.zeros_like(img_lin)
    for c in range(3):
        sh = interp('shift_um', c) / um_px; sc = interp('scale', c)
        acc = np.zeros((h, w), np.float32)
        for k in range(24):
            tr = np.interp(rmm, H, [r['taps'][k][0] for r in R]) * sc / um_px + sh
            tt = np.interp(rmm, H, [r['taps'][k][1] for r in R]) * sc / um_px
            wk = np.interp(rmm, H, [r['w'][k] for r in R])
            mx = (xx + ux * tr - uy * tt).astype(np.float32); my = (yy + uy * tr + ux * tt).astype(np.float32)
            acc += wk * cv2.remap(img_lin[..., c], mx, my, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REFLECT)
        out[..., c] = acc
    return out * interp('pass')[..., None]
src = cv2.imread(sys.argv[1])[:, :, ::-1].astype(np.float32) / 255
src = cv2.resize(src, (1536, int(1536 * src.shape[0] / src.shape[1])), interpolation=cv2.INTER_AREA)
lin = src ** 2.2
res = []
for name, fw in [('none', None), ('16mm', 10.26), ('35mm', 21.95), ('full', 36.0)]:
    o = lin if fw is None else apply(lin, fw)
    res.append((np.clip(o, 0, 1) ** (1 / 2.2) * 255).astype(np.uint8)[:, :, ::-1])
    cv2.imwrite(f'/tmp/lens_{name}.jpg', res[-1], [cv2.IMWRITE_JPEG_QUALITY, 92])
print('ok')
