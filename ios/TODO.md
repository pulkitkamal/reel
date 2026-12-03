# Reel 8 iPhone app: to do

- **Film gate** (parked 3 Dec 2026). The drawn gate edge did not look real to Pulkit. Plan: rebuild it from a real
  scanned gate (a full-size still from an 8mm overlay he has the right to use), used as it is rather than drawn.
  The shader code is still in web_film.msl (uLab2.z switches it; uLab3 = shake); the switch is out of the Lab tab.
  No black dirt specks and no long scratch: he did not want them.
- Smudge "clips/crops": waiting for a screenshot from Pulkit.
- App icon: waiting for a reference.
- **Too many films** (3 Dec, for tomorrow). Pulkit agrees there are too many but doesn't want to lose good ones.
  Ideas: he stars favourites while shooting for a few days; before launch the strip shows ~10 main films with
  "More films" opening the rest. Nothing deleted. Draft keep/cut sheet: /home/claude/film_cut.jpg.
- **Halation, spektrafilm's way** (3 Dec, for tomorrow; Pulkit said yes). Write our own version of spektrafilm's
  model (do not copy its GPL code): rebuild light above clipping from the camera's real exposure, light scatter in
  the emulsion, then 3 back-bounces (strength R 5%, G 1.5%, B 0; first spread 65 µm on a Super 8 frame, each
  bounce sqrt(k) wider, half as strong). Show before/after first, on Pulkit's corridor clip with a bright tube light
  (/home/claude/halation_ref/corridor_tube_light.mov, plain iPhone 15 video, 15 s).
- **New design trial** (3 Dec): built from the winning "simple first" mock-up (/home/claude/uiloop/C/v4/board.png),
  tried on the phone, and Pulkit turned the whole idea down ("doesn't look that good"). Parked: the code stays
  (NewUI.swift, the extension at the end of ContentView.swift) but the switch is gone and the current design stays.
