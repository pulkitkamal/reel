# Velvia 50 (13 Dec 2026)
Made from spektrafilm's Velvia 100 profile plus the differences between the two Fuji data guides
(Velvia 50 AF3-0221E2, Velvia 100 AF3-202E), page 8 traced: characteristic curves, spectral sensitivity, dye density.
chk_*.png show the traces over the datasheet graphs. Colour layers balanced so grey stays grey (tune.py: G +0.107, B +0.108 log).
Table: make('fujifilm_velvia_50','kodak_portra_endura',space='sRGB',scan=True,ev=0.9), levels 2/245, chroma 1.2 -> sf_r16_VELVIA.png
(copy fujifilm_velvia_50.json into spektrafilm/data/profiles first).
