# Velvia 50 (13 Dec 2026)
Made from spektrafilm's Velvia 100 profile plus the differences between the two Fuji data guides
(Velvia 50 AF3-0221E2, Velvia 100 AF3-202E), page 8 traced: characteristic curves, spectral sensitivity, dye density.
chk_*.png show the traces over the datasheet graphs. Colour layers balanced so grey stays grey (tune.py: G +0.107, B +0.108 log).
Table: make('fujifilm_velvia_50','kodak_portra_endura',space='sRGB',scan=True,ev=0.9), levels 2/245, chroma 1.2 -> sf_r16_VELVIA.png
(copy fujifilm_velvia_50.json into spektrafilm/data/profiles first).

## 13 Dec 12:40 — why the Velvia 50 build failed (fit/)
Tested one change at a time on 21 of Pulkit's phone photos (fit.py, mosaic of phone halves):
- curves + sensitivities only, greys balanced (G -0.094, B -0.068 log): greys within +-6, green hue 66, sky hue 202 — same as the 8/10 Velvia 100 table (64.6 / 203).
- Velvia 50 dyes (traced correctly; older, broader dyes than Velvia 100): greens go olive (hue 59), skies go cyan (196), highlights green +8 that offsets can't remove.
- Stronger interlayer DIR couplers (x1.5-4) move greens back but break the shadows (grey curve folds over) — not usable.
Real Velvia 50 scans show deep skies and green leaves, so the dye-based result disagrees with the real film. Not shipped.
