import numpy as np
from scipy.ndimage import median_filter
def track(out, Y, xs, start, tol=0.06):
    hist={k:[(xs[0]-1,v)] for k,v in start.items()}; res={k:{} for k in start}
    for x in xs:
        vals=[Y(c) for c in out.get(x,[])]
        if not vals: continue
        for k in hist:
            h=hist[k]
            if len(h)>=6:
                (x0,v0),(x1,v1)=h[-6],h[-1]; slope=(v1-v0)/max(1,x1-x0); pred=v1+slope*(x-x1)
            else: pred=h[-1][1]
            gap=x-h[-1][0]
            d=[abs(v-pred) for v in vals]; i=int(np.argmin(d))
            if d[i]<=tol+0.002*gap: res[k][x]=vals[i]; h.append((x,vals[i]))
    return res
def resample(res_k, X, grid, med=7):
    xs=np.array(sorted(res_k)); vs=np.array([res_k[x] for x in xs])
    vs=median_filter(vs,med,mode='nearest')
    return np.interp(grid, [X(x) for x in xs], vs, left=np.nan, right=np.nan)
