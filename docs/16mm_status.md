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

## 11 Dec: highlights (Pulkit's lamp)
- Finding (his own room photo run through spektrafilm, 500T): real film given the lamp's full light keeps tone and a soft
  warm edge; real film given a picture cut off at white is a flat grey-white shape, which is what the app gave. The
  film step was right for its input; the input lacked the light above white.
- Tables sf_r16*.png now reach 8 times white. Place u: light = 2 * (u / 0.875)^3 up to u = 0.875 (twice white), then the
  light doubles twice more by u = 1. Made by /home/claude/sf/mk9.py; as accurate as the old ones (Ektar greys 0.0096,
  colours 0.012; K64 0.016, 0.012). On the phone's chart: 500T, V50D, K64, Ektar read as before.
- HDR picture + real-film stock: the camera picture comes in with its light above white kept (ingest mode 3, up to 4.3
  times white, packed into the top half of the 8-bit range) and is unpacked in web_film.msl, web_s16lin.msl,
  web_s16mix.msl. uLab5.w carries .25 for it (.5 is still the self-test chart).
- Plain (not HDR) picture: a spot within the top tenth of the camera's range is read as up to 4 times as bright.
- No burn step on real-film tables.
- NOT yet seen on a real lamp by anyone: the HDR path and the plain path's new top.
- Filming: a real-film stock is drawn at the screen's size (0.75) and enlarged into the clip (recSmall); crash-safe
  movie pieces of one second.
- HDR, measured (11 Dec, one still view read plain then HDR, 15 brightness points): the plain picture is lifted against
  the HDR picture's light by about 5 times in the middle and 20 to 40 times in deep shade. The HDR picture for real film is
  put on the plain picture's curve up to half its range (Shaders.metal hdrToPlain, seven measured points), real light
  above; darkest steps fade to grey and get the plain picture's small floor. Film output, same view: plain half 68/255,
  HDR half 58 (was 2 before the lift); blown share 74 per 1000 plain, 16 HDR. Left: the very darkest corner is still
  harder black than the plain picture's. One scene, one lens (0.5x), one film (Verita): not yet checked elsewhere.

## 11 Dec (morning): HDR indoors, measured (Pulkit's room, phone still, 16mm Verita)
- The live probe now also reads the camera's colour lean in five brightness bands, and the finished picture's colour in its
  darkest tenth and the 10-30% band ("shade rgb"); it waits 12 s and holds off the app's own slow exposure before reading
  (at 6 s it was still easing after the switch, which made HDR look twice as bright as it was). Extra test names:
  @hdr15 (1.5 stops under), a final H (halation off), B (bloom and mist off). The camera's colour space is printed: HLG (2)
  on every HDR switch.
- Cause of the pink-purple shade: not halation (off: 54,24,36 -> 49,17,28), not bloom or mist (41,21,39), not colour noise
  (smoothing the colour planes changed nothing). The camera's own shade was neutral or barely warm; the lift kept each
  colour's share of the light while brightening the shade up to 20 times, so a faint tint stayed whole and the film
  deepened it. Now each colour goes through hdrToPlain by itself, as the plain picture's own curve does.
- Also fixed on the way: below-zero values near black are kept (mirrored HLG curve) and taken toward grey instead of being
  cut to zero (cutting raised red and blue); the colour planes are smoothed in deep shade (no harm, kept).
- Result, same view, HDR 2 under against plain: middle 86 vs 91 (was 95-97 vs 47-87), shade 7,3,3 vs 6,5,6 (was 27,6,5 and
  12,5,7), blown share 0 vs 50 per 1000.
- 1.5 stops under: middle 133 vs plain 91 and the shade still pinkish (27,8,13): too bright. HDR stays at 2 stops under.
- Left: the HDR shade still leans a little warmer than plain's. The daylight scene has not been run again with the
  per-colour curve (expect the middle as before; colours in the shade a little softer).
- (later, 11 Dec) shade colour: the plain picture also takes colour out of the dark; HDR now takes a third out in the shade
  (none from mid-grey up). Lamp: shade HDR 28,18,18 vs plain 17,10,11 (was 36,14,12).
- Brightness, HDR 2 under against plain (middle of 255): dim room 86 vs 91, lamp in view 106 vs 84, daylight window 121 vs
  91 (old balcony 58 vs 68). With a bright light or window in view the plain picture darkens the whole frame; the fixed
  hdrToPlain curve does not, so HDR runs up to 3/4 stop brighter there. Blown share: lamp 20 vs 56, window 24 vs 30 per 1000.
- (later, 11 Dec) Auto-match: FilmRenderer reads the share of the HDR picture above white (code 699) every 8th picture and
  eases a gain toward +0.2 stop at 4% or less, -0.9 stop at 10% or more (Shaders.metal hdrGain). Window: HDR 90 vs plain 93
  (was 121 vs 91), blown 0 vs 31 per 1000. Lamp (second view, 5.9% above white): 106 vs 106. Dim room not re-run.

## 11 Dec (late morning): highlights, try 1 of 3 (Pulkit: "overly bright highlights are a turn off, in both 8mm and 16mm";
## loves the new colours; choppiness gone; if 3 tries fail, switch back to backup/last-night-0207)
- Safety net: branches backup/today-0919 (before this work) and backup/last-night-0207 (before the 04:40 changes);
  a copy of the Mac's code in Downloads/reel-main/backups/Reel8-code-11dec-0919.
- Speed test (ChartMeter.speedMode): 8mm 18/18, 8mm B 18/18, 16mm 24/24 pictures a second while filming, none dropped;
  crash-safe pieces cost nothing.
- Cause: the 07:42 lift on real-film tables raised everything near the top (1.5x at 0.8, 2.3x at 0.9, 6.7x at the top).
  Try 1 (web_film.msl): nothing up to 0.85, then 1 + 2 t^3 to 3x at the top (1.07 at 0.9, 1.6 at 0.95).
  16mm window, same view: top 5% 203 -> 195, blown 31 -> 23 per 1000, middle 93 -> 85. 8mm B blown 23 per 1000.
- Try 2 (Pulkit: "still blown out. just fix this"): on the plain picture the light read from a real-film table stops at
  twice white, where the tables stopped last night; the guessed lights (light pass 4x/16x, the lift) no longer run on to the
  8x end. HDR and the chart keep the full table. Same window: 16mm blown 23 -> 0 per 1000 (31 before try 1), 8mm B 23 -> 1;
  middle 85 -> 83. Pulkit also noticed: pointed at a light, the picture blows up, then tones down (exposure catching up).
- (10:05) Exposure on lights (Pulkit: "point the camera to light > highlight rolls off", wants it from the start): the app's
  slow exposure (FilmRenderer aeStep) now holds the old brightness at once when the picture gets brighter and eases up as the
  meter catches up (~4 s); getting darker keeps the old slow settle. Not measured on the phone yet; Pulkit to try.
- Try 3 (10:20, after Pulkit's four daytime 8mm clips: smooth, 18/s, no gaps; skies a flat pale sheet, sun a flat blob):
  the 16mm/8mm-B light pass no longer guesses lights by day (lightTimes = 16^(1 - day): 1x by day, 16x in a dark room);
  the plain picture's lift above 0.85 is gone (up = 1), so its bright end is read as the night before. NOT built or seen on
  the phone yet: the Mac was not reachable from this session. Build from looks3 and check a daytime sky on 8mm B and 16mm.
  If still washed: switch back to backup/last-night-0207 (agreed: 3 tries).
- (10:30) Pulkit's 16mm 500T car clips: "see how the highlight trails". Frame by frame: moving bright parts show a ghost a
  step behind (two camera pictures blended per film frame while filming; the screen never blends). The blend is skipped
  when the phone is warm, which it was last night. Now clips take one camera picture per film frame (FilmRenderer
  oneCamPicture); the chosen open-shutter smear stays. NOT built yet (Mac not reachable from this session).
- (10:52) Built try 3 + one-camera-picture clips on the phone. Pulkit: "i think it's much better now." Kept.
  Still open: the phone's own ~1/3 s exposure flash when swinging onto a bright light (would need the app to set the
  exposure itself); HDR dim room not re-run after auto-match.

## 11 Dec (11:00): Film meter, step one (Pulkit: yes, "think long term")
- Built in CameraModel (runMeter: centre-weighted meter on every third camera picture, down fast / up slow, shutter half
  the frame time within the lamp-safe longest, ISO for the rest; tap moves the meter point; AE/AF lock holds it).
- Measured on the phone: never ran. The back camera is AVCaptureDeviceTypeBuiltInDualWideCamera (0.5x/1x combined), which
  takes no custom exposure. Settings switch hidden (if false). Options: the single wide lens while the meter is on (0.5x
  becomes a camera switch with a short cut), or steer Apple's exposure with its bias (keeps its lag).
- Pink shadows (Pulkit, 10:54): this morning's clips lean teal-green in the shade, not pink; waiting for film, HDR on/off
  and a clip.
- (11:15) Single lens (Pulkit's choice): with the Film meter on, the back camera is one real lens (ultra-wide below 1x,
  main lens from 1x; crossing 1x is a short cut, never during a clip). Same window view: meter target 112 -> middle 69
  (phone 100); 138 -> 111 (phone 92, still easing); left at 126. Shutter 1/127 at ISO 18 in daylight, 1/50 when dimmer.
  Settings > Film meter (test), off by default. Pulkit to try on lights (the white flash) and moving shots.
- (11:17) Pulkit: single-lens Film meter "isn't fun to use" - removed (switch gone, filmMeter always false; code kept).
- (11:30) Calm the flash (Pulkit's pick): FilmRenderer reads each camera picture's average light against a 1 s average;
  a jump over 1/3 stop darkens the film by 1.3x the jump at once (uEv, the stronger of this and the slow exposure, not
  both), letting go over ~0.3 s. First swings on the phone: +0.51 / +0.60 stop caught (darkened 0.31 / 0.51 with the
  first setting); strengthened. Pulkit to judge by eye.
- (11:40) Magenta skin / pink shade (Pulkit, "in a lot of stocks"): the chart through all twelve 16mm films read greys
  bluish (e.g. Verita 255-331,479,537 against 479,482,477) and skin with extra blue, the same on every film. Cause: the
  16mm look's Warmth slider at -0.95 (the chart keeps 8mm/16mm sliders). Not the films. Self-test now prints the look's
  sliders (LOOK line) and skin + dark greys against the reference (S <film> skin ... | greys ...).
- (11:50) White balance (Pulkit: "is wb working?"): measured, it was not: Auto, Sun and Lamp gave the same camera colour
  (the joined 0.5x/1x camera cannot be locked to custom gains; the code fell back to auto). Now (CameraModel.wbFollow +
  web_ingest wbMul) the app shifts the colour itself: gains for the chosen light over the camera's own auto gains, in light.
  Same room (daylit office): shade Auto 24,15,14; Sun 15,15,17 (x .80/1/1.09); Lamp 13,19,31 (x .56/1/1.68), as tungsten
  film in daylight.

## 11 Dec (12:15): foundation work agreed (Pulkit): button check, one change at a time, saved good versions, clean-up
- Good version saved: branch good/2026-12-11-1200 (and Downloads/reel-main/backups/Reel8-good-11dec-1200 on the Mac).
- Button check (ChartMeter.buttonMode, ContentView.runButtonCheck, ~3.5 min, phone on a stand): every control switched and
  measured on the picture and on what the camera reports. First run: 19 pass, 0 fail. Brightness 107 -> 132; grain fine
  detail 3.0 -> 5.2; exposure lock locked, ISO held; tap focus at the tapped point; zoom 0.5x/2x/4x the camera's own
  factor and the picture changed; film change; 18/s; torch; Steady; HDR; front and back; a 3.5 s clip written. Sun
  (daylit office) bluer, as expected. Not covered yet: halation/bloom/mist/lens sliders, step print, burst, photos, gallery.

## 11 Dec, ~12:45 — clean-up (one change, checked)
- Removed the Film meter code (CameraModel, MoreSheet setting), the @meter/@hdr15/H/B test hooks; HDR aim is now a fixed constant (-2 stops).
- web_film.msl bright end for real-film tables rewritten as one clear block (same maths).
- Proof the picture did not change: CK chart for all 12 films matches tools/ck_before_1211.txt within grain noise.
- Button check: 19 pass, 0 fail (phone must face a lit scene; a dark scene gives false fails).
- Button check now silences the other log lines once it finishes, so the results can be read.

## 11 Dec, ~13:30 — shadow / light colour (split toning)
- Colour tab: Shadow colour, Shadow strength, Light colour, Light strength (Lab.shHue/shAmt/liHue/liAmt, recipe keys sh/sa/lh/la, shader uLab9 at the end of web_film.msl's colour).
- Colour slider -1...1 round the circle: 0 green, left warm (yellow, orange), right cool (blue, violet), ends pink. Multiplies, so black stays black.
- Phone test (16mm 500T, office, @split = shadow 0/0.8, light -0.6/0.8): shade 39,48,43 -> 32,52,32; top tenth 198,201,185 -> 215,203,157; black 3 -> 2.
- Button check 19 pass, 0 fail.

## 11 Dec, ~13:35 — anamorphic de-squeeze
- Lens tab: "Anamorphic" Off / 1.33x / 1.5x (AppStorage "desqueeze", FilmRenderer.desqueeze). The camera picture is taken as
  that much longer along the phone's long side (prep's uSrcA / desqueeze), so phone upright gives a tall 9:16 picture and
  phone sideways a 16:9 clip (the existing sideways-shooting turn writes it the right way up). 16:9 shape fits 1.33x exactly.
- Pulkit has a Moment T-series 1.33x coming; to be tested with the real lens. Button check 19 pass, 0 fail.

## 11 Dec, afternoon (Pulkit out shooting; NOTHING below checked on the phone yet)
- Halation slider on 16mm real-film stocks: was cut off (uHal = 0 when ref16On). Now the slider adds the red edge ("E")
  on top of the tables' own glow, from nothing at 0; by day at the halation's daylight strength.
- 8mm flicker: per-frame exposure wobble up to about 4% on super8 (was 1.5%). Film frame (bd) was already on for 8mm.
- Table maker rebuilt (tools/sf/mk_r16.py), checked against six existing tables (within 0.6 of 255).
- New 16mm tables: Portra 160, Portra 800, C200, Provia 100F (slide). Added to the 16mm strip (migration more16b),
  grain set from Portra 400 by Films.grain, not yet read against references.
- Print looks: spektrafilm has no older cinema prints; only 2383/2393 (both in) and papers.
- Found: on 16mm, choosing a print in Lab sends a real-film stock to the older pr_ tables (the 16mm table path needs print 0).

## 11 Dec, ~14:45 — against the official specs (not yet checked on the phone)
- 16mm is an Arri (16SR3 / 416: registration pin, crystal motor, 180 degrees): wobble -60, flicker -90 again (migration arri16a).
- Shape 1.66 (Super 16, 12.52 x 7.41 mm) between 4:3 and 16:9; cut from the 1920 x 1080 camera picture.
- VISION3 films (50D, 250D, 200T, 500T): the deepest-step extra grain is left off (Kodak: DLT "noticeably reduced grain
  in shadows"; uLab10.x). Kodak gives the direction, not numbers.
- Lab "85 filter" On/Off for tungsten films (500T, 200T, CineStill): Off multiplies camera colour by 0.576 / 1 / 2.215
  (CIE D55 against a 3200 K blackbody, in camera colours, green held).

## 11 Dec, 15:20 — motion blur pan test (Pulkit panning indoors, 16mm 500T, phone shutter 1/100)
- Fine detail while panning, blur off / on: 5.65 / 5.16, then 5.55 / 5.03 (9% less detail with the smear on). Smear 0.25
  of each move indoors (the phone's 1/100 already blurs some); outdoors at 1/1000+ it is near the full 0.5.

## 11 Dec, 15:40 — B films see the light as the film would (Pulkit picked "B")
- A B (real-film) stock on Auto light holds the camera to the film's own light: daylight films 5500 K, lamp films 3200 K
  (5500 K with the 85 filter). Lamp B films start with the 85 filter Off (one-time migration filmLightB1).
- Measured on the phone, office tube lights, Super 8: 500T (A) mid 36,29,32 top 198,200,195; 500T B no 85 mid 22,29,50
  top 145,196,212 (blue); 500T B with 85 37,29,32 / 199,201,196; 250D B 36,28,31 / 198,200,195 (these tubes are near daylight).
- Tried and dropped: one shared lab setting for all films (Vision3 films still alike; Ektar went pink).
- Grain not raised: spektrafilm/Kodak data give 500T and 250D about the same grain; Pulkit: no heavy grain on phone screens.

## 11 Dec, 15:55 — blown highlights on Lamp fixed (Pulkit: "look at the blown out highlights - wb is set to lamp")
- With a light chosen, the "85 filter off" blue was laid on a second time (lamp x 85-off: blue about 3.6x). Now the 85
  colour is only added while the camera is not already held to a light.
- The app-made light colour (phones that cannot lock the camera) cut each colour at white; now the colour is kept whole and
  only the top eases into white from 0.8.
- Phone, 500T B on Lamp, no 85: gains 0.61 / 1 / 1.65 (once); 99.5% at 186, nothing over 215.

## 11 Dec, 16:05 — white desk / carpet (Pulkit: "hdr on fixes the table highlight and hdr off crushes the carpet")
- HDR off: the phone's plain picture is already cut off at a white desk near the lens; the film cannot bring it back.
- HDR on: the desk holds, but a dark carpet came out in hard blotches (seen in Pulkit's picture). Added: the darkest
  brightness is taken from a ~12-dot patch before the shadow lift (Shaders.metal web_ingest, darkSmooth).
- Phone check (HDR, 500T B, view's darkest tenth at 2,2,3): patch-to-patch "dark blotch" 1.87 off / 1.88 and 2.12 on:
  no measurable change in that view (carpet probably not in it). Not proven; needs Pulkit's eye on the carpet.

## 11 Dec, 16:20 — Lamp highlights, second fix (Pulkit: "it's only happening on lamp white balance"; HDR on/off is not a workaround)
- The app-made light colour now keeps the camera's brightness and fades back to the camera's white in the brightest part
  (as a print's brightest parts run to paper white). Shaders.metal web_ingest, plain picture.
- Phone, plain picture, desk view (gains 0.54/1/1.85): 500T B Lamp top tenth 213,211,199 (white), nothing over 215.
  500T (A) Lamp 164,214,223 against Auto 157,201,221: same as Auto (that cyan top is the A look's own).

## 11 Dec, 18:40 — to do, in order (Pulkit, by voice)
1. Photo editor: your photo in every film, quick sliders, crop and straighten, switch 8/16/35mm while editing,
   next/previous photo, full-size saves (the hold "Original" button is done).
2. Main screen: three alarm-style wheels under the picture — camera | film | paper (print out of the Lab). Mockup approved.
3. New Chai-like films (needs 2-3 plain iPhone photos from Pulkit).
4. 2K scan: moved down (Instagram is the main audience).

## 11 Dec 23:20 — HDR red blotches in a dark room (16mm, 500T)
- Glow parts switched off one by one (halation slider, light pass, bloom, all three): no change. Not the cause.
- Cause: HDR aims 2 stops under. Measured in his dark room: HDR iso 192 1/50 vs plain iso 644 1/33 (2.3 stops less light). The shade sat at HLG codes 65-85 (a few steps above black) and was lifted 20-40x: blotches.
- Tried: easing the HDR aim to -0.5 in dim light, darkening by the same in ingest. The picture came out about twice too bright (half 120 vs 60): the phone's HDR signal is not linear with exposure (its own tone mapping moved the mids 2.5 stops for 1.5 stops of exposure). Reverted; patch kept at /tmp/hdr_dynamic_bias.patch (not in repo).
- Next (to agree with Pulkit): dim light = plain picture (what he approved at 22:23), HDR only in bright scenes, switching only when not recording.
