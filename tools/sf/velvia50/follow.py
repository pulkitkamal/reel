import numpy as np
def follow(m, p0, d0, step=4, r0=6, r1=10, cone=50, maxn=3000, stop=None):
    """walk along a curve in ink mask m from point p0=(x,y) heading d0 (deg, 0=right, 90=down)"""
    H,W=m.shape; pts=[p0]; p=np.array(p0,float); d=np.radians(d0)
    ys,xs=np.nonzero(m)
    for _ in range(maxn):
        found=False
        for rr in (r1, r1*1.8, r1*3):
            x0,x1=int(p[0]-rr-1),int(p[0]+rr+2); y0,y1=int(p[1]-rr-1),int(p[1]+rr+2)
            if x0<0 or y0<0 or x1>=W or y1>=H: return np.array(pts)
            sub=m[y0:y1,x0:x1]; yy,xx=np.nonzero(sub); xx=xx+x0; yy=yy+y0
            dx=xx-p[0]; dy=yy-p[1]; r=np.hypot(dx,dy)
            ang=np.arctan2(dy,dx); da=np.angle(np.exp(1j*(ang-d)))
            sel=(r>=r0*(rr/r1))&(r<=rr)&(np.abs(da)<np.radians(cone))
            if sel.sum()>=3:
                c=np.array([xx[sel].mean(),yy[sel].mean()]); nd=np.arctan2(c[1]-p[1],c[0]-p[0])
                v=0.5*np.array([np.cos(nd),np.sin(nd)])+0.5*np.array([np.cos(d),np.sin(d)])
                d=np.arctan2(v[1],v[0])                    # smooth heading (vector average, no wrap problem)
                p=p+step*np.array([np.cos(d),np.sin(d)])*(rr/r1)
                pts.append(tuple(p)); found=True; break
        if not found: break
        if stop and stop(p): break
    return np.array(pts)

def heading(m, p, r=18):
    x,y=int(p[0]),int(p[1]); sub=m[y-r:y+r+1,x-r:x+r+1]; yy,xx=np.nonzero(sub)
    xx=xx-r; yy=yy-r; c=np.cov(np.vstack([xx,yy])); w,v=np.linalg.eigh(c); d=v[:,1]
    if d[0]<0: d=-d
    return np.degrees(np.arctan2(d[1],d[0]))
def both_ways(m, p, stop, cone=35):
    h=heading(m,p)
    fw=follow(m,p,h,cone=cone,stop=stop); bw=follow(m,p,h+180,cone=cone,stop=stop)
    return np.vstack([bw[::-1],fw])
