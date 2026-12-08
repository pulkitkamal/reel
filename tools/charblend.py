"""(8 Dec) How much of each look's own character fits on its measured film table within the colour limits.
For each look on a measured table: blend plain -> its own character by k, keep the largest k that still passes."""
import os, sys, json
sys.path.insert(0, os.path.dirname(__file__))
import numpy as np, lookbench as LB, appbench as AB
PLAIN = dict(m0=[1,0,0], m1=[0,1,0], m2=[0,0,1], shT=[0,0,0], hiT=[0,0,0], ch=[1,1,0.5])
def blend(a, b, k): return {f: (np.array(a[f]) + (np.array(b[f]) - np.array(a[f])) * k).round(4).tolist() for f in a}
def run(opts=dict(reset=True)):
    stocks, char = LB.load(); M = AB.measured_map(); N = AB.names(); out = {}
    for fid in M:
        st = dict(stocks[fid]); st['lut'] = M[fid]; st['sf'] = True
        best = 0.0; bestr = None
        for k in np.linspace(0, 1, 21):
            ch = blend(PLAIN, char[fid], k); r, _ = LB.measure(fid, st, ch, opts)
            if r['result'] == 'pass': best, bestr = float(k), r
        r1, _ = LB.measure(fid, st, char[fid], opts)
        out[fid] = dict(name=N.get(fid, fid.lower()), k=best, at_k=bestr, full=r1)
    return out
if __name__ == '__main__':
    for fid, v in run().items():
        b = v['at_k']; f = v['full']
        print(f"{v['name']:10s} keep {v['k']:.2f} of its character | at that: grey {b and b['grey_tint']} sat {b and b['sat']} skin {b and b['skin']} | full char fails: {f['result']}")

def neutral_safe(c, t):
    """the look's colour mixing with each row summing to 1 (grey stays grey), its own contrast and saturation, and t of its tints"""
    m = [list(np.array(c[f]) / max(sum(c[f]), 1e-6)) for f in ('m0', 'm1', 'm2')]
    return dict(m0=m[0], m1=m[1], m2=m[2], shT=(np.array(c['shT']) * t).tolist(), hiT=(np.array(c['hiT']) * t).tolist(), ch=list(c['ch']))
def run2(opts=dict(reset=True)):
    stocks, char = LB.load(); M = AB.measured_map(); N = AB.names(); out = {}
    for fid in M:
        st = dict(stocks[fid]); st['lut'] = M[fid]; st['sf'] = True
        best = None
        for t in np.linspace(0, 1, 21):
            ch = neutral_safe(char[fid], t); r, _ = LB.measure(fid, st, ch, opts)
            if r['result'] == 'pass': best = (float(t), r, ch)
        r0, _ = LB.measure(fid, st, neutral_safe(char[fid], 0), opts)
        out[fid] = dict(name=N.get(fid, fid.lower()), best=best, zero=r0)
    return out
if __name__ == '__main__' and len(sys.argv) > 1 and sys.argv[1] == 'safe':
    print()
    for fid, v in run2().items():
        b = v['best']; z = v['zero']
        if b: print(f"{v['name']:10s} PASS  tints kept {b[0]:.2f} | grey {b[1]['grey_tint']} sat {b[1]['sat']} skin {b[1]['skin']} drift {b[1]['hue_drift']}")
        else: print(f"{v['name']:10s} FAIL even with no tints: {z['result']} | sat {z['sat']} skin {z['skin']}")

def shaped(c, a, b, t):
    """a: how much of its colour mixing (rows sum to 1), b: how far its saturation and contrast ease toward plain, t: its tints"""
    I = np.eye(3); m = []
    for i, f in enumerate(('m0', 'm1', 'm2')):
        r = np.array(c[f]) / max(sum(c[f]), 1e-6); m.append((I[i] + (r - I[i]) * a).tolist())
    ch = [c['ch'][0] + (1 - c['ch'][0]) * b, c['ch'][1] + (1 - c['ch'][1]) * b, c['ch'][2] + (0.5 - c['ch'][2]) * b]
    return dict(m0=m[0], m1=m[1], m2=m[2], shT=(np.array(c['shT']) * t).tolist(), hiT=(np.array(c['hiT']) * t).tolist(), ch=ch)
def run3(opts=dict(reset=True)):
    stocks, char = LB.load(); M = AB.measured_map(); N = AB.names(); out = {}
    G = np.linspace(0, 1, 11)
    for fid in M:
        st = dict(stocks[fid]); st['lut'] = M[fid]; st['sf'] = True; best = None
        for a in G[::-1]:
            for b in G:
                for t in G[::-1]:
                    score = a + 0.5 * t + 0.5 * (1 - b)
                    if best and score <= best[0]: continue
                    ch = shaped(char[fid], a, b, t); r, _ = LB.measure(fid, st, ch, opts)
                    if r['result'] == 'pass': best = (score, dict(a=a, b=b, t=t), r, ch); break
        out[fid] = dict(name=N.get(fid, fid.lower()), best=best)
    return out
if __name__ == '__main__' and len(sys.argv) > 1 and sys.argv[1] == 'shape':
    res = run3(); keep = {}
    for fid, v in res.items():
        b = v['best']
        if not b: print(f"{v['name']:10s} no pass"); continue
        p = b[1]; r = b[2]; keep[fid] = b[3]
        print(f"{v['name']:10s} mixing {p['a']:.1f} ease {p['b']:.1f} tints {p['t']:.1f} | grey {r['grey_tint']} sat {r['sat']} skin {r['skin']} drift {r['hue_drift']} white {r['white']} mid {r['mid']}")
    json.dump(keep, open('/tmp/shaped_char.json', 'w'), indent=1)

def hue_turn(deg):
    """a turn of every hue round the grey line (grey stays grey): small turns pull skin back where a table pushed it"""
    th = np.radians(deg); k = np.ones(3) / np.sqrt(3); K = np.array([[0, -k[2], k[1]], [k[2], 0, -k[0]], [-k[1], k[0], 0]])
    return np.cos(th) * np.eye(3) + np.sin(th) * K + (1 - np.cos(th)) * np.outer(k, k)
def run4(opts=dict(reset=True)):
    stocks, char = LB.load(); M = AB.measured_map(); N = AB.names(); out = {}
    G = np.linspace(0, 1, 11)
    for fid in M:
        st = dict(stocks[fid]); st['lut'] = M[fid]; st['sf'] = True; best = None
        for deg in np.arange(-14, 14.5, 1.0):
            R = hue_turn(deg)
            for a in G[::-1]:
                for b in G:
                    for t in G[::-1]:
                        score = a + 0.5 * t + 0.5 * (1 - b) - abs(deg) * 0.03
                        if best and score <= best[0]: continue
                        ch = shaped(char[fid], a, b, t)
                        m = np.array([ch['m0'], ch['m1'], ch['m2']]) @ R
                        ch = dict(ch, m0=m[0].tolist(), m1=m[1].tolist(), m2=m[2].tolist())
                        r, _ = LB.measure(fid, st, ch, opts)
                        if r['result'] == 'pass': best = (score, dict(a=a, b=b, t=t, deg=deg), r, ch); break
        out[fid] = dict(name=N.get(fid, fid.lower()), best=best)
    return out
if __name__ == '__main__' and len(sys.argv) > 1 and sys.argv[1] == 'turn':
    res = run4(); keep = {}
    for fid, v in res.items():
        b = v['best']
        if not b: print(f"{v['name']:10s} no pass"); continue
        p = b[1]; r = b[2]; keep[fid] = b[3]
        print(f"{v['name']:10s} turn {p['deg']:+.0f} mixing {p['a']:.1f} ease {p['b']:.1f} tints {p['t']:.1f} | grey {r['grey_tint']} sat {r['sat']} skin {r['skin']} drift {r['hue_drift']} white {r['white']}")
    json.dump(keep, open('/tmp/turn_char.json', 'w'), indent=1)

# (8 Dec, Pulkit's lamp-lit photo on silvia200 came out blue) the limits never looked at the shadows: several looks had
# teal or blue blacks. A shadow limit: the black and grey 3.5 patches may differ by at most 7 levels across red, green, blue.
KEYS = list(LB.CHART)[:24]
SRC = np.array([LB.CHART[k] for k in KEYS], float) / 255
def shadows_ok(st, ch, opts, most=7 / 255):
    o = LB.film(SRC, st, ch, opts)
    return all(float(o[KEYS.index(k)].max() - o[KEYS.index(k)].min()) <= most for k in ('black', 'grey 3.5'))
def run5(opts=dict(reset=True)):
    stocks, char = LB.load(); M = AB.measured_map(); N = AB.names(); out = {}
    G = np.linspace(0, 1, 11)
    for fid in M:
        st = dict(stocks[fid]); st['lut'] = M[fid]; st['sf'] = True; best = None
        for deg in np.arange(-14, 14.5, 1.0):
            R = hue_turn(deg)
            for a in G[::-1]:
                for b in G:
                    for t in G[::-1]:
                        score = a + 0.5 * t + 0.5 * (1 - b) - abs(deg) * 0.03
                        if best and score <= best[0]: continue
                        ch = shaped(char[fid], a, b, t)
                        m = np.array([ch['m0'], ch['m1'], ch['m2']]) @ R
                        ch = dict(ch, m0=m[0].tolist(), m1=m[1].tolist(), m2=m[2].tolist())
                        r, _ = LB.measure(fid, st, ch, opts)
                        if r['result'] == 'pass' and shadows_ok(st, ch, opts): best = (score, dict(a=a, b=b, t=t, deg=deg), r, ch); break
        out[fid] = dict(name=N.get(fid, fid.lower()), best=best)
    return out
if __name__ == '__main__' and len(sys.argv) > 1 and sys.argv[1] == 'shadows':
    res = run5(); keep = {}
    for fid, v in res.items():
        b = v['best']
        if not b: print(f"{v['name']:10s} no pass"); continue
        p = b[1]; r = b[2]; keep[fid] = b[3]
        print(f"{v['name']:10s} turn {p['deg']:+.0f} mixing {p['a']:.1f} ease {p['b']:.1f} tints {p['t']:.1f} | grey {r['grey_tint']} sat {r['sat']} skin {r['skin']} drift {r['hue_drift']}")
    json.dump(keep, open('/tmp/shadow_char.json', 'w'), indent=1)
