# Night of 11-12 Dec — deep dive (nothing built: Mac offline)

## 1. Blown lamp highlights (Image) — cause found, fix written, OFF until measured
- Proof: Pulkit's iPhone HDR clip of the bathroom (IMG_2109) holds the real light (up to ~5x white). Simulated the phone's
  plain picture (cut at white) through chai: "now" makes the same flat white shape with a hard edge as on his phone.
  Taking the picture 0.8 stop darker and bringing it back up with a soft top: middle walls the same (183 vs 183),
  flat white 27.6% of the frame -> 14.2%, the glow 4 levels -> 19-29. Still: /mnt/user-data/outputs/highlights_proposal.jpg
- Code (this commit): CameraModel exposure bias -0.8 on the plain picture, FilmRenderer passes `lift`, Shaders.metal
  web_ingest brings it back with a soft knee at 0.55. Behind FilmRenderer.headroomOn = false.
- Risk: the phone's picture is not straight light (HDR taught us). Test on the phone: headroomOn true vs false, same view,
  mid-grey must match within ~5 levels; then the bathroom.
- Cost: 0.8 stop darker means a little more noise in dark rooms. If it shows, fade the bias out above ISO ~800.

## 2. Lamp films turning teal under LED (Image)
- The real-film table (Vision3 500T on 2383 print, from spektrafilm) itself leans cyan in the middle: grey 0.18 in -> 62,72,72.
  Blue-ish light through it comes out cyan-blue. The phone's own colour hold (camera read 4724 K vs film 3200 K) then
  adds the rest. So teal is partly what the film model says, partly our light shift.
- Suggest (already put to Pulkit): phone's own colour by default; "True film colour" as a switch.

## 3. HDR on 16mm that switches itself (Image) — plan
- HDR aims 2 stops under; in a dim room that starves the shade -> red blotches (measured: HDR iso 192 1/50 vs plain 644 1/33).
- Rule: light = iso x shutter time (as the camera reports). HDR on when light < ~3 (bright: daylight, windows), off when
  > ~8 (dim room); in between keep what it is (no flicker). Decide only when not recording; never switch mid-clip.
- Cost: switching restarts the camera (~0.5 s freeze); show the skeleton over the picture while it does.
- Dynamic aim (tried 11 Dec) failed: the phone's HDR tone is not straight light. Do not retry that.

## 4. Lag (Engineering) — see docs/lag.md
- Done in code (this commit, free, no visible change): HitchWatch off, the 2-second light/calm prints quiet.
- Next: measure (ScreenMeter + speedLog), then a lighter preview behind settings, then split the giant camera screen.

## 1b. How much darker (03:00 sweep, chai and mocha, two scene brightnesses)
- Middle tones identical at every setting (115/117 of 255): the lift brings them back exactly.
- Flat white: none 27.6% -> 0.5 stop 14.1% -> 0.8 / 1.0 / 1.3 stop 14.2%. Same on mocha (28.2 -> 16.1).
  In the dimmer scene: 11.0% -> 3.5% at 0.5 stop, no further gain beyond.
- So 0.5 stop is enough: the soft top does the work, and less darkening means less noise in dark rooms.
  headroomStops set to 0.5 (still off until the phone test). Exposure bias lives in CameraModel (setExposureTargetBias,
  the `bias` line in the camera setup); the lift in Shaders.metal web_ingest (buffer 3).
