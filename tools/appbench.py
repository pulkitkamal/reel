"""(8 Dec) The look bench as the app runs today: measured tables for the everyday looks (FilmRenderer.measured), the
neutral shoulder / paper / burn (reset), plain character on measured looks. Run from the repo root:
    python3 tools/appbench.py            -> one line per film, as the app draws it on the 24-patch chart
"""
import os, re, sys, json
sys.path.insert(0, os.path.dirname(__file__))
import lookbench as LB

def measured_map():
    src = open(os.path.join(LB.APP, 'FilmRenderer.swift')).read()
    i = src.index('static let measured'); j = src.index(']', src.index('[', src.index('=', i)))
    return dict(re.findall(r'"(\w+)":\s*"(\w+)"', src[i:j + 1]))

def names():
    src = open(os.path.join(LB.APP, 'Films.swift')).read()
    return dict(re.findall(r'Film\(id: "(\w+)", name: "([^"]+)"', src))

def as_app(fid, stocks, char, M):
    st = dict(stocks[fid]); ch = char[fid]
    if fid in M:
        st['lut'] = M[fid]; st['sf'] = True; ch = LB.plain if hasattr(LB, 'plain') else dict(m0=[1,0,0], m1=[0,1,0], m2=[0,0,1], shT=[0,0,0], hiT=[0,0,0], ch=[1,1,0.5])
    return st, ch

if __name__ == '__main__':
    opts = dict(reset=True); opts.update(json.loads(sys.argv[1]) if len(sys.argv) > 1 else {})
    stocks, char = LB.load(); M = measured_map(); N = names()
    keys = ['film', 'name', 'white', 'grey_tint', 'wall_tint', 'mid', 'deep', 'sat', 'skin', 'hue_drift', 'result']
    print(' | '.join(keys)); n = 0; p = 0
    for fid in N:
        if fid not in stocks or fid not in char: continue
        st, ch = as_app(fid, stocks, char, M)
        r, _ = LB.measure(fid, st, ch, opts); r['name'] = N[fid] + (' *' if fid in M else '')
        n += 1; p += r['result'] == 'pass'
        print(' | '.join(str(r[k]) for k in keys))
    print(f'{p} of {n} pass   (* = on a measured film table)')
