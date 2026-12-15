import cv2,numpy as np,json
cfg={
 '5213_200T':(2003.5,404.5,2868.0,370.0,(2001,2014,2936,2871),'BGR'),
 'portra400':(1935.5,406.0,2839.0,400.0,(1933,1916,3067,2842),'BGR'), # file: (x_at_1, px per decade x, y_at_1, px per decade y, frame l,t,r,b, top-to-bottom colour order at high freq)
 '5219_500T':(2014,405.0,2720.5,369.0,(2013,1870,3140,2722),'RGB'),
 '5207_250D':(443.5,400.5,2103.5,366.0,(441,1260,1558,2106),'BGR'),
 '5203_50D':(2003.5,395.5,2720.5,369.0,(2001,1869,3130,2723),'BGR'),
}
res={}
for f,(x1,dx,y1,dy,(l,t,r,b),order) in cfg.items():
    im=cv2.imread(('h_%s-4.png' if f=='portra400' else 'h_%s-3.png')%f,0); dark=(im<150)
    fs=dark[t:b,l:r]
    gridr=set(); 
    for y in np.where(fs.sum(1)>0.55*fs.shape[1])[0]: gridr.update(range(y-3,y+4))
    gridc=set()
    for x in np.where(fs.sum(0)>0.55*fs.shape[0])[0]: gridc.update(range(x-3,x+4))
    pts={}
    for x in range(l+5,r-5):
        if x-l in gridc: continue
        col=dark[t+5:b-5,x].copy()
        for g in gridr:
            if 5<=g<b-t-5: col[g-5]=False
        # only the plot's upper part: curves live above 1.3% and outside the legend box (bottom-left)
        ys=np.where(col)[0]+t+5
        runs=[];
        for y in ys:
            if runs and y-runs[-1][-1]<=2: runs[-1].append(y)
            else: runs.append([y])
        cs=[np.mean(rn) for rn in runs if 2<=len(rn)<=14]
        f_=10**((x-x1)/dx); cs=[c for c in cs if 10**((y1-c)/dy)>12]   # above 12%: clear of the legend
        if cs: pts[f_]=cs
    res[f]=pts
    # turn into 3 curves
    fr=sorted(pts); last3=max(q for q in fr if len(pts[q])==3); fr=[q for q in fr if q<=last3]; curves={c:[] for c in order}
    for q in fr:
        cs=sorted(pts[q])
        if len(cs)==1: vals=[cs[0]]*3
        elif len(cs)==2: vals=[cs[0],cs[0],cs[1]]
        elif len(cs)==3: vals=cs
        else: vals=None
        if vals is None: continue
        for c,v in zip(order,vals): curves[c].append((q,10**((y1-v)/dy)*1.0))
    out={}
    for c in order:
        a=np.array(curves[c]); out[c]=a
    res[f]=out
    # overlay check
    big=cv2.cvtColor(im[t-40:b+40,l-40:r+40],cv2.COLOR_GRAY2BGR)
    colr={'R':(0,0,255),'G':(0,180,0),'B':(255,0,0)}
    for c,a in out.items():
        for q,v in a[::3]:
            x=x1+np.log10(q)*dx; y=y1-np.log10(v)*dy
            cv2.circle(big,(int(x-l+40),int(y-t+40)),3,colr[c],-1)
    cv2.imwrite('chk_%s.png'%f,cv2.resize(big,None,fx=0.7,fy=0.7))
    for c,a in out.items():
        def at(q): 
            i=np.argmin(abs(np.log(a[:,0]/q))); return a[i,1] if abs(np.log(a[i,0]/q))<0.06 else float('nan')
        print(f,c,'n',len(a),' '.join('%g:%.0f'%(q,at(q)) for q in (3,5,10,20,30,50,80,100,150)))
np.save('mtf_raw.npy',{f:{c:a.tolist() for c,a in d.items()} for f,d in res.items()},allow_pickle=True)
