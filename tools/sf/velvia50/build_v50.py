import json, numpy as np, copy
src='/home/claude/sfrepo/src/spektrafilm/data/profiles/fujifilm_velvia_100.json'
P=json.load(open(src)); D=P['data']
wl=np.array(D['wavelengths'],float); le=np.array(D['log_exposure'],float)
ls=np.array(D['log_sensitivity'],float); cd=np.array(D['channel_density'],float)
dc=np.array(D['density_curves'],float); L=np.array(D['density_curves_layers'],float)
c100=np.load('v100_char.npy',allow_pickle=True).item(); c50=np.load('v50_char.npy',allow_pickle=True).item()
s100=np.load('v100_ss.npy',allow_pickle=True).item(); s50=np.load('v50_ss.npy',allow_pickle=True).item()
d100=np.load('v100_dye.npy',allow_pickle=True).item(); d50=np.load('v50_dye.npy',allow_pickle=True).item()
rep={}
# ---------- 1. density curves: profile100 = a*ds100(e+o)+b ; profile50 = a*ds50(e+o)+b
def dsfun(c,k):
    g=c['logH']; v=c[k]; ok=np.isfinite(v); g,v=g[ok],v[ok]
    return lambda x: np.interp(x,g,v,left=v[0],right=v[-1])
new_dc=dc.copy()
for i,k in enumerate('RGB'):
    f100=dsfun(c100,k); f50=dsfun(c50,k); best=None
    for o in np.arange(-1.6,0.01,0.005):
        x=f100(le+o); A=np.vstack([x,np.ones_like(x)]).T; ok=np.isfinite(dc[:,i])
        ab,res,_,_=np.linalg.lstsq(A[ok],dc[ok,i],rcond=None); e=np.sqrt(np.mean((A[ok]@ab-dc[ok,i])**2))
        if best is None or e<best[0]: best=(e,o,ab)
    e,o,(a,b)=best; rep[k]=(round(o,3),round(a,3),round(b,3),round(e,4))
    new_dc[:,i]=a*f50(le+o)+b
D['density_curves']=new_dc.tolist()
# layers: warp exposure so that each channel's total follows the new curve (curves fall with exposure: positive film)
new_L=L.copy()
for i in range(3):
    old=dc[:,i]; new=new_dc[:,i]
    # for each e, find e' where old(e') = new(e)  (old is decreasing)
    o_rev=old[::-1]; e_rev=le[::-1]
    ep=np.interp(new, o_rev, e_rev)
    for l in range(3): new_L[:,l,i]=np.interp(ep, le, L[:,l,i])
D['density_curves_layers']=new_L.tolist()
# ---------- 2. spectral sensitivity: add the datasheet's difference in shape, keep daylight balance
def grid(dct,k):
    return np.interp(wl, dct['wl'], dct[k], left=np.nan, right=np.nan)
new_ls=ls.copy()
for i,k in enumerate('RGB'):
    a50=grid(s50,k); a100=grid(s100,k); delta=a50-a100
    ok=np.isfinite(delta)
    idx=np.where(ok)[0]
    full=np.interp(wl, wl[ok], delta[ok])            # edge values carried outward
    # where V100 was defined but V50 had already fallen off its graph, V50 keeps falling: use the slope of V50's last part
    new_ls[:,i]=ls[:,i]+full
# daylight (D55-like, flat enough over 400-700) balance: keep each channel's summed sensitivity equal to Velvia 100's
for i in range(3):
    s_old=np.log10(np.sum(10**ls[:,i])); s_new=np.log10(np.sum(10**new_ls[:,i]))
    new_ls[:,i]+= s_old-s_new
D['log_sensitivity']=new_ls.tolist()
# ---------- 3. dye densities: Velvia 50's dye shapes at Velvia 100's strength
new_cd=cd.copy()
for i,k in enumerate('CMY'):
    a50=grid(d50,k); a100=grid(d100,k); ok=np.isfinite(a50)&np.isfinite(a100)&(a100>0.3)
    sc=np.nanmedian(cd[ok,i]/a100[ok])
    v=sc*a50; okv=np.isfinite(v)
    new_cd[okv,i]=v[okv]
    rep['dye'+k]=round(float(sc),3)
D['channel_density']=new_cd.tolist()
P['info']['stock']='fujifilm_velvia_50'; P['info']['name']='Fujifilm Velvia 50'
P['metadata']['datasource']=P['metadata'].get('datasource','')+' | Reel 8 (13 Dec 2026): Velvia 50 made from the Velvia 100 profile with the curves, spectral sensitivities and dye densities of the FUJICHROME Velvia 50 [RVP50] data guide AF3-0221E2 (traced), applied as differences to the Velvia 100 data guide AF3-202E.'
json.dump(P,open('/home/claude/sfrepo/src/spektrafilm/data/profiles/fujifilm_velvia_50.json','w'))
print(rep)
