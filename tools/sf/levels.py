# lab-scan levels: the print's own black and paper white set to the scanner's black and white, the same for all three colours
import sys, numpy as np
from PIL import Image
src,dst=sys.argv[1],sys.argv[2]; b_out,w_out=float(sys.argv[3]),float(sys.argv[4])
t=np.asarray(Image.open(src).convert('RGB')).astype(float)
g=np.array([t[i,i*33+i] for i in range(33)])
b_in=g[0].mean(); w_in=g[32].mean()
o=b_out+(t-b_in)*(w_out-b_out)/(w_in-b_in)
Image.fromarray(np.clip(o+0.5,0,255).astype(np.uint8)).save(dst)
print('black %.1f->%g  white %.1f->%g'%(b_in,b_out,w_in,w_out))
