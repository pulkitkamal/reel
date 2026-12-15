import numpy as np
from scipy.optimize import least_squares
raw=np.load('mtf_raw.npy',allow_pickle=True).item()
# film MTF from the datasheet: values above 100% at low frequency are the developer's edge effect (a coupler matter,
# rebuild 4), so the curve is taken relative to its own low-frequency level; read from 4 to 75 cycles/mm (the end labels
# sit beyond)
def prep(a):
    a=np.array(a); a=a[(a[:,0]>=4)&(a[:,0]<=75)]
    base=np.median(a[a[:,0]<8][:,1]) if (a[:,0]<8).any() else a[:5,1].mean()
    return a[:,0],a[:,1]/base
def gm(s,f): return np.exp(-2*np.pi**2*(s*1e-3)**2*f**2)   # Gaussian of sigma s micrometres, f in cycles/mm
out={}
for film,d in raw.items():
    data={c:prep(a) for c,a in d.items()}
    # one shared pair of widths for the three colours, each colour its own mix: a share spread s1, a share spread s2,
    # the rest unspread (finer than any pixel)
    def model(p,c,f):
        s1,s2=p[0],p[1]; i='RGB'.index(c); a,b=p[2+2*i],p[3+2*i]; w1,w2=a*(1-b),a*b
        return (1-w1-w2)+w1*gm(s1,f)+w2*gm(s2,f)
    def resid(p):
        r=[]
        for c,(f,m) in data.items(): r.append(model(p,c,f)-m)
        return np.concatenate(r)
    p0=[3,10,0.4,0.4,0.4,0.4,0.4,0.4]
    lo=[0.5,2]+[0]*6; hi=[8,40]+[1]*6
    res=least_squares(resid,p0,bounds=(lo,hi))
    p=res.x; rms=np.sqrt(np.mean(res.fun**2))
    W={c:(p[2+2*i]*(1-p[3+2*i]),p[2+2*i]*p[3+2*i]) for i,c in enumerate('RGB')}
    out[film]={'s1':p[0],'s2':p[1],'w':W,'rms':rms}
    print(f"{film}: widths {p[0]:.2f} and {p[1]:.2f} um; fit error {rms*100:.1f}% | "+'  '.join(f"{c}: {W[c][0]:.2f}/{W[c][1]:.2f} (sharp {1-W[c][0]-W[c][1]:.2f})" for c in 'RGB'))
    for c,(f,m) in data.items():
        for q in (10,20,40,60):
            j=np.argmin(abs(f-q)); 
        print('   ',c,'sheet',' '.join(f'{m[np.argmin(abs(f-q))]:.2f}' for q in (10,20,40,60)),' fit',' '.join(f'{model(p,c,q):.2f}' for q in (10,20,40,60)))
np.save('fit.npy',out,allow_pickle=True)
