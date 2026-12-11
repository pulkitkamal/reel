# Making 16mm film tables (sf_r16*.png)

`mk_r16.py` rebuilds the 33x33x33 real-film tables from spektrafilm (github.com/andreavolpato/spektrafilm, CC BY-SA 4.0).
Settings that reproduce the tables made on 10-11 Dec: input ProPhoto RGB (linear), gamut compress on, no auto exposure,
grain / halation / glare off, DIR couplers with their diffusion on, 10.26 mm frame, output sRGB encoded, light per
channel u: 2*(u/0.875)^3 up to u = 0.875, then doubling twice more by u = 1. Slide films: scan_film=True.

Checked 11 Dec by remaking existing tables: 500T 0.53, Ektar 0.62, Portra 400 0.60, 500T on 2393 0.56,
Velvia (slide) 0.17, Ektachrome 100 0.22 (mean difference, of 255).

Print tags: c = Kodak 2383, cp = 2393, sp = Portra Endura, bp = Fuji Crystal Archive II, ue = Ultra Endura.
Unused papers in spektrafilm: Supra Endura, Ektacolor Edge, Endura Premier. No older cinema prints (5384, 5386, dye transfer).

    python3 mk_r16.py <spektrafilm film> <spektrafilm print> <out.png>
