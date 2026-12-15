import re,sys,numpy as np
def paths(fn):
    s=open(fn).read(); out=[]
    for m in re.finditer(r'<path([^>]*)/>',s):
        a=m.group(1)
        d=re.search(r' d="([^"]+)"',a); 
        if not d: continue
        if 'stroke=' not in a or 'fill="none"' not in a: continue
        t=re.search(r'transform="matrix\(([^)]+)\)"',a); M=[float(v) for v in t.group(1).split(',')] if t else [1,0,0,1,0,0]
        dash='dasharray' in a; sw=float(re.search(r'stroke-width="([^"]+)"',a).group(1))
        for sub in re.split(r'(?=M )',d.group(1)):
            nums=[float(v) for v in re.findall(r'-?\d+\.?\d*',sub)]
            if len(nums)<4: continue
            P=np.array(nums[:len(nums)//2*2]).reshape(-1,2)   # L and C points alike
            X=M[0]*P[:,0]+M[2]*P[:,1]+M[4]; Y=M[1]*P[:,0]+M[3]*P[:,1]+M[5]
            out.append((dash,sw,np.c_[X,Y]))
    return out
if __name__=='__main__':
    for dash,sw,P in paths(sys.argv[1]):
        if len(P)>15: print('dash' if dash else 'line', sw, len(P), 'x %.0f-%.0f y %.0f-%.0f'%(P[:,0].min(),P[:,0].max(),P[:,1].min(),P[:,1].max()))
