import numpy as np, cv2, glob
fs="0807e653 f59a0361 c2de0577 63dfcfc4 102004e6 94810673 e1940eeb 8f5ca212 438b4886 a7e503ae f8388e48 4f745913 e689d9d4 36b9ae3e e4d948db de9db625 868c9524 84843a44 cada1ce4 804f877a 35f24ad5".split()
tiles=[]
for f in fs:
    a=cv2.imread(f'/mnt/user-data/uploads/{f}-image.jpg')[...,::-1]
    ph=a[10:1495,1150:2300]
    tiles.append(cv2.resize(ph,(72,93),interpolation=cv2.INTER_AREA))
m=np.concatenate([np.concatenate(tiles[i:i+7],1) for i in range(0,21,7)],0)
cv2.imwrite('phone_mosaic.png',m[...,::-1]); print(m.shape)
