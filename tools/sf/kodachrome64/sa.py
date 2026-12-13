import json,numpy as np
def sa_products(wl):
    B={420:3.602,430:4.819,440:5.0,450:4.912,460:4.620,470:4.040,480:2.989,490:1.566,500:0.165}
    G={500:1.650,510:3.822,520:4.782,530:5.0,540:4.906,550:4.644,560:4.221,570:3.609,580:2.766,590:1.579}
    R={600:2.568,610:4.638,620:5.0,630:4.871,640:4.604,650:4.286,660:3.900,670:3.551,680:3.165,690:2.776,700:2.383,710:1.970,720:1.551,730:1.141,740:0.741,750:0.341}
    def ext(d,s0,s1):
        k=sorted(d); x=np.array(k,float); y=np.array([d[i] for i in k])
        out=np.interp(wl,x,y)
        out=np.where(wl<x[0], y[0]+s0*(wl-x[0]), out); out=np.where(wl>x[-1], y[-1]+s1*(wl-x[-1]), out)
        return 10**out
    return np.stack([ext(R,0.27,-0.04),ext(G,0.22,-0.17),ext(B,0.38,-0.14)],1)
def load(film):
    D=json.load(open(f'/home/claude/sfrepo/src/spektrafilm/data/profiles/{film}.json'))['data']
    return {k:np.array(D[k],float) for k in ['wavelengths','channel_density','log_exposure','density_curves']}
def statusA_of_amounts(film_d, amounts):
    wl=film_d['wavelengths']; cd=np.nan_to_num(film_d['channel_density']); P=sa_products(wl)
    spec=amounts@cd.T
    T=10**-spec
    return -np.log10((T@P)/P.sum(0))
def curve_stats(le,d):
    r=[]
    for k in range(3):
        g=-np.gradient(d[:,k],le); g=np.convolve(g,np.ones(5)/5,'same'); r.append('Dmax %.2f gam %.2f'%(d[:,k].max()-d[:,k].min(),g.max()))
    return r
if __name__=='__main__':
    for f in ['fujifilm_velvia_100','kodak_kodachrome_64','kodak_ektachrome_100','fujifilm_provia_100f']:
        d=load(f); dc=np.nan_to_num(d['density_curves']); sa=statusA_of_amounts(d,dc); print(f'{f:22s}',curve_stats(d['log_exposure'],sa))
    c=np.load('/home/claude/reel/tools/sf/velvia50/v100_char.npy',allow_pickle=True).item(); g=c['logH']
    print('Fuji V100 sheet       ',['Dmax %.2f gam %.2f'%(np.nanmax(c[k])-np.nanmin(c[k]), np.convolve(-np.gradient(c[k][np.isfinite(c[k])],g[np.isfinite(c[k])]),np.ones(7)/7,'same').max()) for k in 'RGB'])
    K=np.load('kodak_k64_curves.npy',allow_pickle=True).item()
    print('Kodak K64 sheet       ',['Dmax>=%.2f gam %.2f'%(K[k][:,1].max()-0.18, np.convolve(-np.gradient(K[k][:,1],K[k][:,0]),np.ones(9)/9,'same')[5:-5].max()) for k in 'RGB'])
