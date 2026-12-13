# Push tables (13 Dec 2026)
Vision3 200T on 2383. Normal table = mk_prints_v2 method (levels 4/242), checked identical to the 500T method.
Push 1 (sf_r16p1_200T.png): camera -1 EV, each colour's curve steepened about log exposure 0 by Kodak's measured Portra 800
push data (spektrafilm kodak_portra_800 vs _push1, fitted: R x1.269 G x1.195 B x1.258), print timed so 18% grey prints as
the normal table's (print exposure 0.782, y +5.54, m -2.22, timing.py), same scanner levels as the normal table.
Push 2 built (R x1.396 G x1.309 B x1.385; pe 0.796 y 5.27 m -3.86) but not shipped: flat navy blacks, Portra's red fit at
push 2 is poor (rms 0.22), and the data is borrowed from another film.

## 13 Dec night: every shown negative film, every print (mkall.py)
`python3 mkall.py <500T|250D|P400|X400|200T> [c|cp|sp|bp|ue]` rebuilds the film's normal table first and checks it against
the shipped one (all mean 0.3/255, max 1), then times the push-1 print back to that print's 18% grey and writes sf_r16<tag>p1_<film>.png.
Shipped: 200T, 500T, 250D (Original + cp/sp/bp/ue), P400 (Original + c/cp/bp/ue). Not shipped: X400 (Superia; the borrowed Kodak
Portra 800 push data took its darks to deep blue-cyan, 0/24/40), Velvia (slide film, E-6: no push data). Push 2 still not shipped.
