import json
d=json.load(open('data.json'))
def f(x): return repr(float(x))
def v3(a): return '['+', '.join(f(x) for x in a)+']'
out=['// Made from the web app\'s own tables (app.js) by port/gen_data.py. Do not edit by hand: change the web app and run it again.','import Foundation','',
'struct WebStock { let wb, gam, kc, black, white, tone: [Float]; let sat, k, gain, off, sh, hd, grain, hal, bloom, bw: Float; let sf: Bool; let lut: String? }',
'struct WebChar { let m0, m1, m2, shT, hiT, ch: [Float] }','','enum WebData {']
out.append('    static let stocks: [String: WebStock] = [')
for k,s in d['FILM_STOCKS'].items():
    tone=s.get('tone',d['TONE0'])
    out.append(f'        "{k}": WebStock(wb: {v3(s["wb"])}, gam: {v3(s["gam"])}, kc: {v3(s["kc"])}, black: {v3(s["black"])}, white: {v3(s["white"])}, tone: {v3(tone)}, '
               f'sat: {f(s["sat"])}, k: {f(s["k"])}, gain: {f(s["gain"])}, off: {f(s["off"])}, sh: {f(s["sh"])}, hd: {f(s["hd"])}, grain: {f(s["grain"])}, hal: {f(s["hal"])}, bloom: {f(s["bloom"])}, bw: {f(s["bw"])}, '
               f'sf: {"true" if s.get("sf") else "false"}, lut: {json.dumps(s["lut"]) if s.get("lut") else "nil"}),')
out.append('    ]')
out.append('    static let char: [String: WebChar] = [')
for k,c in d['CHAR_U'].items():
    out.append(f'        "{k}": WebChar(m0: {v3(c["uM0"])}, m1: {v3(c["uM1"])}, m2: {v3(c["uM2"])}, shT: {v3(c["uShT"])}, hiT: {v3(c["uHiT"])}, ch: {v3(c["uCh"])}),')
out.append('    ]')
out.append('    static let halfit: [String: Float] = ['+', '.join(f'"{k}": {f(v)}' for k,v in d['HALFIT'].items())+']')
out.append('    static let filters: [[Float]] = ['+', '.join(v3(x[1]) for x in d['FILTERS'])+']   // '+', '.join(x[0] for x in d['FILTERS']))
L=d['LOOK'];H=d['HALO'];F=d['FORMATS']['s8']
out.append(f'    static let lookHal: Float = {f(L["hal"])}, lookBloom: Float = {f(L["bloom"])}, lookLift: Float = {f(L["lift"])}, lookShoulder: Float = {f(L["shoulder"])}')
out.append('    static let halo: [String: Float] = ['+', '.join(f'"{k}": {f(v)}' for k,v in H.items())+']')
out.append('    /// the Super 8 format: '+json.dumps({k:v for k,v in F.items() if k not in ("stocks",)}))
for k in ['pShort','gs','grainMul','weave','vig','vexp','ca','corner','strip','edge','soft','halo','dsz','dmg']:
    out.append(f'    static let s8{k[0].upper()+k[1:]}: Float = {f(F[k])}')
out.append('    static let s8Stocks: [String] = '+json.dumps(F['stocks']))
out.append('}')
open('/home/claude/reel/ios/Reel8/Reel8/WebData.swift','w').write('\n'.join(out)+'\n')
print(len(out),'lines')
