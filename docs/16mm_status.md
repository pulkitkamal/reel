# 16mm: where it stands (night of 10 Dec)

One goal: 16mm as real as possible, every step measured. The ruler is spektrafilm (film on Kodak 2383 print, 10.26 mm
frame; slide films scanned, no print), run off the phone; its figures per film are in 16mm_reference_figures.txt.

## How it is measured
- The self-test (ContentView.runSelfTest, ChartMeter in PhotoImport.swift). It runs only in a build where
  ChartMeter.runOnLaunch is true and the app was started from Xcode. It develops the test chart through each film,
  measures on the phone and prints short lines ("S <film> ...") in Xcode's console, four films to a page.
- Leave runOnLaunch false in any build left on the phone: a test that starts while filming changes films under the user.
- Chart mode (FilmRenderer.chartClean) holds off: corners, mist, bloom, wobble, dust, flicker, lens bend/fringe, the
  built-in colour fringe (uCa), the exposure lag, the brightness and contrast sliders, hand-set film colour (mina).

## What was built
- Reference tables sf_r16_<film>.png for 500T, 250D (kept as "50D"), 200T, Verita, Ektar, Portra 400, Gold 200,
  Pro 400H, Kodachrome 64, Ektachrome 100, Velvia.
- Light pass before the film (web_s16lin.msl, web_s16mix.msl): a quarter of the light spread 2.2 dots, two faint warm
  tails (4.5 and 13 dots), clipped spots taken as lights (4x white by day, 16x in a dark room). Made at half size.
- Screen values to light by the sRGB curve on reference tables; rise to white spread over the upper half of the light.
- Grain: finer (camGs 0.54), per-film strength, extra on the deepest grey step and near white, slide films' own shape.
- Mist worked as light on reference tables (it used to lift a plain grey by 0.30 stop).
- 16mm is a looser, hand-wound camera: wobble +60, flicker +60.

## Known limits
- The working picture on 16mm is 900 dots on its short side and is enlarged to the output: that is the last bit of
  softness (edges about 0.9 of the reference). Raising it costs speed (the chip is 79% busy at 24 pictures a second).
- Ektar's reference is crisper than the app can make it without a sharpening step.
- The built-in colour fringe is Super 8's amount on every camera.
- Pro 400H carries a hand-set colour (mina) on top of its reference table.
