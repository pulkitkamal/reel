"""Print timing (Pulkit picked "b", 14 Dec): the lab's printer lights, as spektrafilm prints.

An additive printer sets the red, green and blue light through the negative separately, in printer points (1/12 of a stop,
0.025 log exposure each): each light changes one print layer's exposure exactly. The app's print table starts from the
negative's density, so a change of print light dl (log exposure per print layer) is given to it as the change of density
that makes it: dD = A^-1 dl, where A = d(print log exposure)/d(negative density), from spektrafilm at the film's 18% grey on
that print. With A^-1 the result is within about half a level of 255 of spektrafilm's own exact printer light (checked
below over 300 negative densities; taking A as -1 was out by 2 to 6 levels, since the dyes overlap).
Adds 'light_inv' (A^-1, rows: negative layer, columns: print light r g b) to each print in sf_split.json.
"""
import sys, os, json, numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mk_rollout as MR
from mk_rollout import FILMS, PAP
from spektrafilm.runtime.pipeline import SimulationPipeline
from spektrafilm.runtime.topology import Tap

J = '/home/claude/reel/ios/Reel8/Reel8/sf_split.json'
info = json.load(open(J))
rng = np.random.default_rng(1)
for key, v in info.items():
    name = key[:-2] if key.endswith('p1') else key
    if v.get('positive'): continue                 # a slide film is not printed
    film, own, _, _ = FILMS[name]
    for tag in v['prints']:
        prt = own if tag == 'own' else PAP[tag]
        P = SimulationPipeline(MR.params(film, prt, 0))
        le = lambda d: np.asarray(P.process(d.reshape(1, -1, 3), inject=Tap.CMY_FILM, collect=Tap.LOG_E_PRINT))[0, :, :3]
        mid = np.asarray(P.process(np.full((1, 1, 3), 0.18), collect=Tap.CMY_FILM))[0, :, :3]
        A = np.zeros((3, 3)); h = 0.02
        for k in range(3):
            e = np.zeros((1, 3)); e[0, k] = h
            A[:, k] = (le(mid + e) - le(mid - e))[0] / (2 * h)
        Ai = np.linalg.inv(A)
        D = rng.uniform(0.1, v['dmax'] * 0.9, (300, 3))
        out_d = lambda d: np.asarray(P.process(d.reshape(1, -1, 3), inject=Tap.CMY_FILM))[0, :, :3] * 255
        out_l = lambda l: np.asarray(P.process(l.reshape(1, -1, 3), inject=Tap.LOG_E_PRINT))[0, :, :3] * 255
        errs = []
        for pts in ([-6, -6, -6], [12, 12, 12], [-4, 0, 4], [0, 4, 0]):
            dl = 0.025 * np.array(pts, float)
            errs.append(float(np.abs(out_d(D + Ai @ dl) - out_l(le(D) + dl)).mean()))
        v['prints'][tag]['light_inv'] = np.round(Ai, 4).tolist()
        v['prints'][tag]['light_check_mean'] = round(max(errs), 2)
        print(key, tag, 'worst mean error %.2f levels' % max(errs), flush=True)
json.dump(info, open(J, 'w'), indent=1)
