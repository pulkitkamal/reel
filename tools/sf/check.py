# Offline copy of the 16mm real-film colour step (web_film.msl, plain picture): sRGB decode, light x1.414 up to 2x white,
# u = 0.875*(lt/2)^(1/3), trilinear read of the 33^3 table (x = r + 33*b, y = g). Grain, glow, halation left out.
import numpy as np, sys, glob, os
from PIL import Image
N=33
def load_table(p):
    t=np.asarray(Image.open(p).convert('RGB')).astype(np.float32)/255
    return t.reshape(N,N,N,3).transpose(1,0,2,3)   # stored [g][b][r] -> L[b,g,r]
def apply(img, L, ev=1.0):
    c=img.astype(np.float32)/255
    lin=np.where(c<=0.04045,c/12.92,((c+0.055)/1.055)**2.4)*ev
    lt=np.clip(lin*1.41421356,0,2)
    u=0.875*np.cbrt(lt*0.5)*(N-1)
    i0=np.clip(np.floor(u).astype(int),0,N-2); f=u-i0
    r0,g0,b0=i0[...,0],i0[...,1],i0[...,2]; fr,fg,fb=f[...,0:1],f[...,1:2],f[...,2:3]
    out=0
    for db in (0,1):
        for dg in (0,1):
            for dr in (0,1):
                w=(fr if dr else 1-fr)*(fg if dg else 1-fg)*(fb if db else 1-fb)
                out=out+w*L[b0+db,g0+dg,r0+dr]
    return np.clip(out,0,1)
def rgb2hsv(a):
    mx=a.max(-1); mn=a.min(-1); d=mx-mn+1e-9
    r,g,b=a[...,0],a[...,1],a[...,2]
    h=np.where(mx==r,((g-b)/d)%6,np.where(mx==g,(b-r)/d+2,(r-g)/d+4))*60
    s=np.where(mx>0,(mx-mn)/np.maximum(mx,1e-9),0)
    return h,s,mx
def fp(a):
    a=a.reshape(-1,3); L=a@np.array([.2126,.7152,.0722])
    mid=(L>.12)&(L<.92); h,s,v=rgb2hsv(a)
    out={'sat':(a.max(1)-a.min(1))[mid].mean(),'white':np.percentile(L,98),'med':np.median(L)}
    for n,lo,hi in [('skin',5,45),('green',60,170),('sky',180,250)]:
        m=mid&(s>0.12)&(h>=lo)&(h<hi)
        if m.sum()>200:
            hh=h[m]; out[n]=(np.degrees(np.angle(np.exp(1j*np.radians(hh)).mean()))%360, s[m].mean(), m.mean())
    # grey cast: low-chroma mid pixels mean
    c=(a.max(1)-a.min(1)); gm=mid&(c<np.percentile(c[mid],15)); out['grey']=a[gm].mean(0)
    return out
def fmt(o):
    s='sat %.3f white %.3f med %.3f'%(o['sat'],o['white'],o['med'])
    for n in ['skin','green','sky']:
        if n in o: s+=' | %s %3d° %.2f (%2d%%)'%(n,o[n][0],o[n][1],o[n][2]*100)
    g=o['grey']; s+=' | grey %d %d %d'%tuple((g*255).astype(int)); return s
if __name__=='__main__':
    tabs=sys.argv[1:]
    photos=sorted(glob.glob('/home/claude/reel/ios/Reel8/Reel8/fp_*.jpg'))
    Ls=[load_table(t) for t in tabs]
    sums={k:[] for k in ['phone']+tabs}
    rows=[]
    for p in photos:
        im=np.asarray(Image.open(p).convert('RGB').resize((385,514)))
        res=[im.astype(np.float32)/255]+[apply(im,L) for L in Ls]
        rows.append(np.concatenate(res,1))
        for k,r in zip(['phone']+tabs,res): sums[k].append(fp(r))
    for k in sums:
        os_=sums[k]; avg={'sat':np.mean([o['sat'] for o in os_]),'white':np.mean([o['white'] for o in os_]),'med':np.mean([o['med'] for o in os_]),'grey':np.mean([o['grey'] for o in os_],0)}
        for n in ['skin','green','sky']:
            v=[o[n] for o in os_ if n in o]
            if v: avg[n]=(np.degrees(np.angle(np.mean([np.exp(1j*np.radians(x[0]))*x[2] for x in v])))%360, np.average([x[1] for x in v],weights=[x[2] for x in v]), np.mean([x[2] for x in v]))
        print('%-40s'%os.path.basename(k), fmt(avg))
    sheet=np.concatenate(rows[:5],0); sheet2=np.concatenate(rows[5:],0)
    Image.fromarray((np.concatenate([sheet,sheet2],1)*255).astype(np.uint8)).resize((len(res)*385//2*2, 514*5//2)).save('/home/claude/fix/sheet.jpg',quality=88)
