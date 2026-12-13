import numpy as np, os
from PIL import Image
R='/home/claude/reel/ios/Reel8/Reel8/'
films={'P400':'P400','VELVIA':'VELVIA','250D (shown as Vision3 250D)':'250D','500T':'500T','200T':'200T','X400':'X400'}
tags=['','c','cp','sp','bp','ue','p1']
def load(p):
    a=np.asarray(Image.open(p).convert('RGB')).astype(float); N=33; l=np.zeros((N,N,N,3))
    for b in range(N): l[:,:,b]=a[:,b*N:(b+1)*N].transpose(1,0,2)
    return l
for name,k in films.items():
    have=[t or 'orig' for t in tags if os.path.exists(f'{R}sf_r16{t}_{k}.png')]
    print(f'== {name}: tables {have}')
    for t in tags:
        p=f'{R}sf_r16{t}_{k}.png'
        if not os.path.exists(p): continue
        l=load(p)
        g=np.array([l[i,i,i] for i in range(33)])
        mono_grey=np.all(np.diff(g,axis=0)>=-0.5)
        # per-channel monotonic along its own axis (more red light -> output red should not fall)
        dr=np.diff(l[...,0],axis=0); dg=np.diff(l[...,1],axis=1); db=np.diff(l[...,2],axis=2)
        fold=[(d<-2).mean() for d in (dr,dg,db)]
        # roughness: second difference along grey diagonal neighbourhood
        sec=np.abs(np.diff(g,2,axis=0)).max()
        # biggest jump between neighbours anywhere (banding risk)
        jump=max(np.abs(np.diff(l,axis=a)).max() for a in range(3))
        neutral=np.abs(g-g.mean(1,keepdims=True)).max(1)
        print(f'  {t or "orig":4s} grey monotone {mono_grey}  folds R/G/B {fold[0]*100:.2f}% {fold[1]*100:.2f}% {fold[2]*100:.2f}%  max neighbour jump {jump:.0f}  grey max off-neutral {neutral[4:29].max():.0f} (at step {4+neutral[4:29].argmax()})')
