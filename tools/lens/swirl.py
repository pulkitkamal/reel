import numpy as np, design as D, sys
def make(p):
    R1, R3, R4, R6, gap, sp, hr, fno = p
    rows = [(R1, 4.0, 9.0, 'N-BK7'), (-19.9, 1.5, 9.0, 'N-F2'), (R3, gap, 9.0, 'air'),
            (R4, 1.5, hr, 'N-F2'), (19.9, 4.0, hr, 'N-BK7'), (R6, 0.0, hr, 'air')]
    S, st = D.build(rows, 3, sp, 1.0)
    efl, _ = D.paraxial(S); k = 26.0 / efl; S, st = D.scale(S, st, k)
    epr = 26.0 / fno / 2
    # iris sized so the axial beam is exactly the f-number's (paraxial: marginal ray height at the iris)
    y, u, n = epr, 0.0, 1.0
    for i, s in enumerate(S[:3]):
        n2 = s['n'][0] if s['glass'] != 'air' else 1.0; c = 1 / s['r']; u = (n * u - y * c * (n2 - n)) / n2; n = n2
        if i < 2: y += u * s['t']
    st['radius'] = y + u * st['distance_mm']
    return S, st, epr
if __name__ == '__main__':
    p = [19.9, -370.0, 370.0, -19.9, 13.0, 6.5, 6.5, 2.4]
    S, st, epr = make(p); D.report('Swirl start', S, st, epr)
