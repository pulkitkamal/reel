import numpy as np
def lut(im, q):
    n = 33; b = q[2] * (n - 1); b0 = int(np.floor(b)); b1 = min(b0 + 1, n - 1); f = b - b0
    def at(bb):
        x = bb * n + q[0] * (n - 1); y = q[1] * (n - 1); x0 = min(int(x), bb * n + 31); y0 = min(int(y), 31); fx = x - x0; fy = y - y0
        v = lambda yy, xx: im[yy, xx].astype(float)
        return (1-fx)*(1-fy)*v(y0,x0) + fx*(1-fy)*v(y0,x0+1) + (1-fx)*fy*v(y0+1,x0) + fx*fy*v(y0+1,x0+1)
    return (1 - f) * at(b0) + f * at(b1)
def enc(L):
    lt = L * 1.41421356
    return 0.875 * (lt * 0.5) ** (1 / 3) if lt <= 2 else min(1.0, 0.875 + 0.125 * np.log(lt / 2) / np.log(4))
