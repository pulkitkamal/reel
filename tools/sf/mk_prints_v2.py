# (12 Dec 23:35) the Lab's print choices for the kept real films, rebuilt with sRGB input (the old ones said ProPhoto RGB:
# red skin, magenta reds). Papers confirmed by rebuilding each old table the old way: cp 2393, sp Portra Endura,
# bp Fujifilm Crystal Archive II, ue Ultra Endura. Lab-scan levels as each film's plain table.
import sys, numpy as np
sys.path.insert(0, '.')
from mk_r16 import make
from PIL import Image
papers = {'cp': 'kodak_2393', 'sp': 'kodak_portra_endura', 'bp': 'fujifilm_crystal_archive_typeii', 'ue': 'kodak_ultra_endura'}
films = {'P400': ('kodak_portra_400', 10, 245), '250D': ('kodak_vision3_250d', 4, 242), '500T': ('kodak_vision3_500t', 4, 242)}
out = sys.argv[1]
for name, (film, b_out, w_out) in films.items():
    for tag, paper in papers.items():
        t = make(film, paper, space='sRGB').astype(float)
        g = np.array([t[i, i * 33 + i] for i in range(33)]); b_in = g[0].mean(); w_in = g[32].mean()
        o = b_out + (t - b_in) * (w_out - b_out) / (w_in - b_in)
        Image.fromarray(np.clip(o + 0.5, 0, 255).astype(np.uint8)).save(f'{out}/sf_r16{tag}_{name}.png')
        print(name, tag, 'black %.1f white %.1f' % (b_in, w_in), flush=True)
