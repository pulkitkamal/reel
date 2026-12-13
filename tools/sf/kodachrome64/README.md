# Kodachrome 64 (13 Dec 2026, work in progress — not in the app)

Why spektrafilm's K64 looked flat, measured against Kodak's own data sheet (E-55 / E-88, curve F002_0490AC, traced
into kodak_k64_curves.npy, fitted in kodak_k64_fit.npy). Status A worked out from the profile's dyes with the
ISO 5-3 Status A spectral products (sa.py). Method checked on Velvia 100, where the profile matches Fuji's sheet.

| Status A | profile R/G/B Dmax | sheet | profile R/G/B gamma | sheet |
|---|---|---|---|---|
| Kodachrome 64 | 2.81 / 3.15 / 2.13 | >=3.50 / 3.27 / 3.14 | 2.09 / 2.19 / 1.70 | 2.44 / 2.33 / 2.17 |

build_k64.py: curves solved so the profile's dyes read Kodak's curves; dyes carried past 425/695 nm by their end
slopes (missing parts are treated as opaque by spektrafilm); clear base 0.19 neutral as the sheet's curves meet;
layer speeds balanced (balance.py) so daylight greys stay grey. Table: make(...,'kodak_2383',sRGB,scan,ev=-0.625), levels 2/245.

Still open: on Pulkit's photos it renders like Provia (sat 0.097) with skies hue 192 (cyan); 13 real K64 scans
(35mmc, David Hume; measured only) give sat 0.165, sky hue 213, p98 0.71. Scenes are not paired and Kodachrome
scans are known to come out blue, so this is not yet settled. The hanatos2025 window (edge 438 nm, cuts K64's 420 nm
blue layer) was tried off: skies more cyan (191) — not the cause.
