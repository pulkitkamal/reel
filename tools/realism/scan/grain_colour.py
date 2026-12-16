import cv2, numpy as np, sys, glob
def meas(path):
    im = cv2.imread(path).astype(np.float32)
    h,w = im.shape[:2]
    n = im - cv2.GaussianBlur(im,(0,0),6)
    Y = n[...,2]*.2126+n[...,1]*.7152+n[...,0]*.0722
    cb = n[...,0]-Y; cr = n[...,2]-Y
    t=48; out=[]
    for y in range(t,h-2*t,t):
        for x in range(t,w-2*t,t):
            p=im[y:y+t,x:x+t]; m=p.mean()
            if 60<m<200 and p.std()<12:  # flat tiles only
                out.append((Y[y:y+t,x:x+t].std(), np.hypot(cb[y:y+t,x:x+t].std(), cr[y:y+t,x:x+t].std())))
    return np.array(out), (w,h)
for p in sys.argv[1:]:
    o,sz = meas(p)
    if len(o)<5: print(p.split('/')[-1], sz, 'too few flat tiles'); continue
    r = o[:,1]/np.maximum(o[:,0],1e-3)
    print('%-28s %s tiles %3d  bright %.1f colour %.1f  colour/bright %.2f' % (p.split('/')[-1], sz, len(o), np.median(o[:,0]), np.median(o[:,1]), np.median(r)))
