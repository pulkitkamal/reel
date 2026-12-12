# (12 Dec, rebuild) the phone hands the film step linear sRGB (Rec.709) light, so the table must be made with sRGB input.
# The first tables (mk_r16.py) said ProPhoto RGB: every colour went in stronger and bent (red skin, cyan sky, magenta reds).
import sys
sys.path.insert(0, '.')
from mk_r16 import make
from PIL import Image
film, prt, dst = sys.argv[1], sys.argv[2], sys.argv[3]
scan = len(sys.argv) > 4 and sys.argv[4] == 'scan'
Image.fromarray(make(film, prt, space='sRGB', scan=scan)).save(dst)
print('done', dst)
