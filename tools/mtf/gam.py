import cv2, numpy as np, json
S=json.load(open('/home/claude/reel/tools/sf/sf_split.json'))
def lut(im, q):   # q: 3 values 0..1 -> table value (33 tiles of 33x33, as web_dirc lut3)
    n=33; b=q[2]*(n-1); b0=int(np.floor(b)); b1=min(b0+1,n-1); f=b-b0
    def at(bb):
        x=bb*n+q[0]*(n-1); y=q[1]*(n-1)
        x0=int(x); y0=int(y); fx=x-x0; fy=y-y0
        v=lambda yy,xx: im[min(yy,32),min(xx,bb*n+32)].astype(float)
        return (1-fx)*(1-fy)*v(y0,x0)+fx*(1-fy)*v(y0,x0+1)+(1-fx)*fy*v(y0+1,x0)+fx*fy*v(y0+1,x0+1)
    return ((1-f)*at(b0)+f*at(b1))/65535
def enc(L):
    lt=min(L*1.41421356,2.0); return 0.875*(lt*0.5)**(1/3)
for k in ['500T','200T','250D','P400','X400']:
    dmax=S[k]['dmax']; ss=S[k]['slope_scale']
    D=cv2.imread('/home/claude/reel/ios/Reel8/Reel8/sf_s16d_%s.png'%k,cv2.IMREAD_UNCHANGED)[..., ::-1]
    F=cv2.imread('/home/claude/reel/ios/Reel8/Reel8/sf_s16f_%s.png'%k,cv2.IMREAD_UNCHANGED)[..., ::-1]
    Ls=0.18*2**np.array([-1.0,1.0])
    d0=[lut(D,[enc(L)]*3)*dmax for L in Ls]; df=[lut(F,[enc(L)]*3)*dmax for L in Ls]
    dlog=np.log10(Ls[1]/Ls[0])
    s=(d0[1]-d0[0])/dlog; g=(df[1]-df[0])/dlog
    print(k,'no-coupler slope s (R,G,B)',s.round(3),' with couplers gamma',g.round(3), ' mid density',df[0].round(2))
