# Reel 8 Camera

A Super 8 film-look camera for the phone. This is a test build.

Open it on a phone: https://pulkitkamal.github.io/reel/

What it does now:

- The screen is a camera, laid out from Pulkit's own design: the picture is a card with the film's name on it (bottom left) and the clock (bottom right, video only). The picture has the whole width. Slide it sideways and the next film comes in from the edge like a film frame, live, showing the same view through that film; let go past a quarter of the way (or flick) and the next film is in the camera. Under the picture: one row with the film's name, the zoom figures and the video/photo switch; then the tools (film, effects, torch, shape, fps); then the shutter with two small round keys beside it (your last shot, turn the camera). Every key is at least 44 px. Brightness: slide up or down on the picture; a slim strip shows on its right edge while you do, then goes away and leaves nothing on the picture (tap its figure while it shows, or tap the strip twice, to set brightness back to normal).
- On the picture: the film's name and number at the lower left (press it for the films), the zoom figures 1× 2× 3× 4× in the middle at the foot (tap one, or slide across them for anything in between), and in video the clock at the top.
- Rulers are a scale of fine marks with a thin white needle. One tap does nothing; slide to change; two quick taps put it back.
- Films rise as a sheet over the controls: twenty live pictures of your own view, each with its name and one plain line saying what it is good for. Tapping one loads it and leaves the sheet up so the next can be tried; "done" closes it.
- Effects rise the same way, as a list in three groups: look (saved looks, diffusion, bloom, halation, grain), wear (dark corners, flicker, wobble, dust, lens smudge, light leak, lens flare), more (colour filter, grid, light graph, sound, old film sound, camera whirr, about). The picture does not move when a sheet comes up.
- The light graph is a switch under effects, more: when on, a small live graph sits at the top left of the picture.
- Effects: each effect is a key (diffusion, bloom, halation, grain and so on). Tap a key and one wide ruler under the keys sets it; a small dot under a key shows the effect is on. Tap the ruler twice to put it back.
- Gate weave (the "wobble" ruler) is organic: the frame drifts slowly, sways, shakes a little on every frame and now and then takes a small kick, more up-and-down than side-to-side, as film does in a worn gate.
- Auto exposure like an old camera (a switch under effects, wear; on to begin with): when the light changes suddenly, the picture is too bright or too dark for a moment and settles over about a second, instead of the phone's instant correction. Live camera only.
- Halation is a clear red glow round burnt-out light (lamps, the sun, a white window); its ruler goes to 200 for the heavy look.
- 25 films. Each has a character of its own. Latte (deep blacks, rich reds, amber leaves) has a family of five that start from its colours: mocha (darker, chocolate browns), chai (warm and golden), matcha (cool sky, teal shadows), espresso (almost colourless, deep blacks), cortado (milky and soft).
- Saved looks: "save this look", under the ruler in effects, keeps the film and every ruler under a number (up to six). One press brings a look back; the cross removes it.
- Films carry our own names on screen. The twelve film looks are clario50, silvia200, islands, velo, laurel, crème, verda, mina, temple, sona, latte and grafit (inside the code they keep their old keys). Eight more of our own: cindra (silver, drained), solane (faded gold), lagra (cross-processed), rosel (pink haze), noctar (blue night), umbrin (brown and white), rubra (loud colour), noira (hard black and white, heavy grain).
- 1:1 and 4:3 use the camera's whole sensor; 16:9 uses the wide video picture.
- Photo or Video: a small switch beside the picture shape. In Photo the round button turns white and one tap keeps the frame on screen, film look and all, as a JPEG. Photos sit with the clips and save the same way.
- Small touches: the picture fades in at start-up, blinks softly when the film changes, glides when the shape changes, and the record button pulses.
- Tap the film name to open the Films sheet: a row of live previews, one for each film. Tap one to load it. A sideways flick on the picture also changes film.
- Twelve films, each clearly its own: 50D, 100D, 200T, 250D, 500T, K64 (Kodachrome 64), Velvia, Pro 400H, Portra 400, Gold, Ektar and B&W.
- On the picture: slide a finger up or down for exposure (the figure shows on the picture; tap it for zero), pinch with two fingers to zoom.
- "More" holds light (the phone's lamp), lens (the rear lenses the browser offers), speed (9, 12, 18 or 24 frames a second), sound on or off, the exposure scale and lock, zoom keys, a live histogram, grid lines, and the settings. Light and lens depend on the phone and its browser; where one is missing the key says so.
- The Super 8 look is strong: a soft picture, glow and bloom round lights, and blacks lifted to a milky dark grey.
- Two color choices for the first five films: "Reel 8" is our own color, "spektrafilm" uses color tables made with spektrafilm (see Credits). The other color films always use their tables. Black and white always uses our own.
- Exposure, color filter, zoom, and the film edge (overscan).
- Lens flare when a lamp or the sun is in the shot, and a film flare at the start of a shot. Both can be switched off in Settings.
- Film movement: film frames follow the camera's own pictures, so the rhythm is even, and each frame is a mix of camera pictures, so moving things smear slightly. This works best with a camera that runs at 54 or 60 pictures a second. If the camera's speed does not fit, it works the plain way. The last line in Settings says which. It can be switched off in Settings.
- Grain is built on a physical grain model: strongest in the middle tones, fading towards white and black, with a little color, no repeating pattern, and edges a hair ragged as on film. For now Settings also keeps the two older grains to compare.
- The screen stays on while the camera page is open.
- It can be put on the phone's Home Screen and then opens like an app, full screen, with a bigger picture (iPhone: Share, then Add to Home Screen). It keeps a copy of itself, so it also opens without a connection.
- If the phone takes the camera away (for example after switching to another app), the camera starts again by itself.
- Zoom cleans the camera's own noise, so it does not grow as you zoom in. Test only: add `?camzoom=1` to the address to use the phone's own zoom where the browser offers it.
- Super 16 and VHS looks are built but switched off for now, while Super 8 is being perfected.

Credits:

- The "spektrafilm" color choice, and the films from 250D onward, use color tables made with [spektrafilm](https://github.com/andreavolpato/spektrafilm) by Andrea Volpato, licensed [CC BY-SA 4.0](https://github.com/andreavolpato/spektrafilm/blob/main/SPEKTRAFILM_LICENSE.txt). The tables are in `lut/` with the licence and a note of what was changed (format only). They stay under CC BY-SA 4.0: anyone may copy and share them with the same credit.
- The typeface is [Archivo](https://github.com/Omnibus-Type/Archivo) by Omnibus-Type, under the SIL Open Font License 1.1. A cut-down copy travels inside the page; `fonts/` holds it with the licence and a note of how it was cut down.

Files:

- `index.html` is the whole app in one file. It asks no other site for anything.
- `src/` holds the parts it is built from (`luts.js` carries the color tables as text, `font.css` the typeface). Run `./build.sh` to rebuild `index.html` after a change.
- `lut/` holds the color tables as pictures, with their licence.
- `fonts/` holds the typeface file, with its licence.
- `manifest.webmanifest`, `icons/` and `sw.js` are what make it an app on the Home Screen and let it open without a connection.


Not on the screen any more: the overscan switch, the grain and colour comparisons, the lens flare (off until it is redone) and the film movement switch (always on).

The typeface is Outfit (SIL Open Font Licence), built into the page. VT323 and Silkscreen from the earlier screen are still in the file.

Zoom uses the phone's own zoom wherever the browser offers it, so a zoomed picture stays sharp; anything the phone cannot do is made up by enlarging the picture. The last line in About says which is in use. Adding `?camzoom=0` to the address switches the phone's zoom off, for comparing.

There is no lens look and no star filter any more (swirl, anamorphic and the star filter were taken out).

Halation is the thin red ring that film shows round light strong enough to pass through it and bounce off its back. Only burnt-out light causes it (a lamp, the sun, a white sky behind leaves); ordinary bright things do not.

Lens smudge (a ruler under effects, wear, off to begin with): dust on the front glass, far out of focus, as pale discs and specks. It shows only where burnt-out light is in the frame (a lamp, the sun, a white window); with no such light nothing shows at all. The dirt itself is two pictures supplied by Pulkit, laid together and kept inside the page.

The Super 8 picture is worked out 520 points on its short side, with a light blur for the softness of small film.

Finding your way: every tool carries a word, and the film name carries "change film". After each photo or clip a card shows it for a few seconds, with "view" to open it and save or share; a photo also blinks the picture white for an instant. The first time the camera opens, three short tips point at the film name, the effects key and your shots; taps pass straight through them, and About can show them again.

Halation, 1 Dec (v56, on top of v55's tighter rim): the glow round a light is now worked out in finer steps where the phone allows (half-float pictures), so it fades smoothly from the light's edge. Before, its faint outer part came out as a flat pale band with a hard edge, like a faded copy of the light. A thin light (a neon tube) no longer shows stripes beside it. Films whose rim came out faint and pink-grey (the daylight and pale films) are each set stronger, so every colour film shows a red-orange rim; the strengths are in `HALFIT` in the code.

Note for whoever edits next: `src/` is behind `index.html` (it has been for several versions). Edit `index.html` directly; running `build.sh` now would bring back an old app.
