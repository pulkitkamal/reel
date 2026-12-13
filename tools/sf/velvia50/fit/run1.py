import sys,time; sys.argv
from fit import *
film,ev,inter,same=sys.argv[1],float(sys.argv[2]),float(sys.argv[3]),float(sys.argv[4])
t=time.time(); o,gr=sim(film,ev,inter,same)
print(f"{film} ev{ev} inter{inter} same{same} ({time.time()-t:.0f}s)\n  ",fmt(metrics(o)),"\n   greys",greyfmt(gr),flush=True)
cv2.imwrite(f'o_{film}_{ev}_{inter}_{same}.png',o[...,::-1].astype(np.uint8))
