import numpy as np
from scipy.optimize import least_squares
from scipy.stats import norm
K=np.load('kodak_k64_curves.npy',allow_pickle=True).item()
dmin=0.19
def model(p,e):
    # sum of 3 decreasing normal CDFs
    a=p[0::3]; c=p[1::3]; s=np.abs(p[2::3])+1e-3
    return sum(a[i]*norm.sf(e,c[i],s[i])*1.0 for i in range(3))
fits={}
for k in 'RGB':
    e,d=K[k][:,0],K[k][:,1]-dmin
    # drop the glitchy merged points near 0.0 (trace artefact) by using monotone envelope
    order=np.argsort(e); e,d=e[order],d[order]
    d=np.maximum.accumulate(d[::-1])[::-1]  # non-increasing with e
    p0=[1.2,-1.9,0.3, 1.2,-1.3,0.35, 1.0,-0.6,0.4]
    r=least_squares(lambda p: model(p,e)-d, p0)
    fits[k]=r.x
    print(k,'rms %.3f'%np.sqrt(np.mean(r.fun**2)),'Dmax %.2f'%model(r.x,np.array([-4.0]))[0], 'at -2.38: %.2f (sheet %.2f)'%(model(r.x,np.array([-2.38]))[0],d[0]), 'gamma max %.2f'%(-np.gradient(model(r.x,np.linspace(-3,1,401)),0.01).max()))
np.save('kodak_k64_fit.npy',fits,allow_pickle=True)
