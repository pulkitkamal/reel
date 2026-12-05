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
  Two layouts drawn for him to pick from (4 Dec): /home/claude/cardmock/films_options.png (a short strip ending in
  "More" that opens every film in groups with stars; or group names above the strip). Not built.
- **Halation**: done 3 Dec (style E in the app; Glow starts at 0 except on Neon).
- **New design trial** (3 Dec): built from the winning "simple first" mock-up (/home/claude/uiloop/C/v4/board.png),
  tried on the phone, and Pulkit turned the whole idea down ("doesn't look that good"). Parked: the code stays
  (NewUI.swift, the extension at the end of ContentView.swift) but the switch is gone and the current design stays.
- **Settings, under the picture** (built 4 Dec, Pulkit's idea, many rounds). Tapping the middle film swaps the
  buttons below the picture for the settings (MoreSheet with inline: true); the picture moves up and stays whole.
  On the picture: film name, its words, "Based on <STOCK>" (stock in capitals, fixed-width); the star top-right;
  reset and an orange tick bottom-right; "18 FPS" top-left as light fixed-width text. Tabs have icons, settings do
  not (he found those forced). Sliders use a UIKit sideways-only drag (SidewaysDrag) so the list scrolls freely.
  Still to hear from him: whether the three round buttons now look one size, and the gentler fade behind the name.
  Tried and turned down: a card over the picture; a film-edge strip of orange print ("confusing"); the film's
  symbol above its name.
- **White balance** (4 Dec): Auto / Sun / Cloud / Lamp in the Camera tab. Not yet confirmed by Pulkit on the phone.
- **Sound in clips**: the code records the microphone (CameraModel audio output -> Recorder.appendAudio, mono AAC).
  Not yet checked on a clip from the phone app itself; the clips he has sent so far came from the web app.
- Still unanswered: loosening the Super 8 ties (name, frame softness, 18 fps start, roll countdown); the list of
  8 small animations.
- **My films** (built 4 Dec): the starred films are the strip, ten at most (MoreSheet.toggle / stackMax / starter;
  FilmPicker opens from More › My films). A starter ten is set the first time. Films outside the ten are reached
  only through that list. Pulkit's later thought: extra stacks (more than one set of ten) could be a paid add-on.

## 4 Dec, later (to do, in Pulkit's words where possible)
- **Step print example clip** (waiting on Pulkit): he will shoot a 3 to 5 second step-print clip "tonight", no
  recognisable face. Put it in the first-time card (StepIntro in ShutterFX.swift) looping silently, step print
  only, in place of the two moving dots. Add the file to the Reel8 folder (the project picks up new files itself).
- **Aspect ratio / true frame**: tried a "Full" shape with a dashed frame line and taken out the same day
  ("it's not right. i need time to think about this"). Known problem underneath: with 1:1 and 4:3 the saved shot
  is wider than what the camera screen shows. He liked dashed lines as a way to show a shape. Do not rebuild
  until he says how.
- **Built 4 Dec, each still to be confirmed by him on the phone**: night burst (hold the shutter in photo: 8
  flashed photos, a loop clip and a GIF); step print as a way of shooting (video / step print / photo switch,
  strength Soft or Hard in the Camera tab); shutter animations (photo blink, video light with a fading tail,
  burst ring, step print spin); Films button on the picture (glass, word fades to icon after 5 s); islands for
  Share / Save / Delete; back button in Shots.
- **Two materials only**: dark glass on black (containerGlass), clear Liquid Glass over pictures (barGlass).
  Still off the system: the delete panel, the first-time tips card, the orange "Open the camera" pill.
- **Features still to build, in order**: bring in your own photos and clips; save your own looks; make a film
  from a photo; double exposure; self-timer and interval; open from the Action button; paid film stacks
  (needs his App Store account). Night burst could later become a fourth way of shooting in the switch.
- **Gulal**: an approximation of his Lightroom edit, not a true copy. To get closer he can send the edited photo
  as a full-size JPEG and a screenshot of Gulal on a similar scene.

## 4 Dec, afternoon
Done and seen working by Pulkit: tips that point at things (orange ring, one at a time); Sharp picture with clean edges.
Built, not yet confirmed by Pulkit:
- Settings button top left of the picture; five direct tabs plus Lens; plain hints beside technical names; Glow renamed Halation.
- Lens tab: lens bend (both ways), colour fringing, soft edges (web_lens.msl, written for the phone; the web has no such pass).
- Pinch to zoom no longer changes the film.
- Film sound off with no switch; roll countdown and photo frame off and out of settings ("maybe next release").
Open questions for Pulkit:
- Does Sharp lag or warm the phone? Should Sharp become the default?
- Grain and glows are not retuned for Sharp yet.
- Saved pictures are still 1152 wide; larger photos would be a separate step.
- Lens presets (Vintage, Plastic, Fisheye) on top of the three sliders, if wanted.
Still waiting on him: the step print clip; 6 to 8 base photos for the film wall and a yes on the one-liner tone.
Parked: imported clips and their sound; the aspect ratio true frame.

## 4 Dec, evening: recipes
- Recipes.swift: save film + sliders under a name, use, change and save again, rename, delete, share as link or QR card, paste a link.
- Link page: /r/index.html on the site; opens the app with reel8://r?d=… (Info.plist beside the project holds the reel8 link type).
- Open: what to do when a recipe uses a film the receiver has not got (paid films later). For now the settings are added and the film stays.
- Not done: scanning a QR code from inside the app.

## 4 Dec, evening: hygiene pass
- Fixed: Edge outline and Colour smear now the same width on Sharp as on Film; phone no longer auto-locks mid-clip; the "Reel8 light" console line is debug-only; one VoiceOver label said "favourites" (now "My films").
- Checked, fine: no crash-prone unwraps on user data; recording stops and saves when the app leaves the screen; save failures tell the user; clips cleaned up on delete.
- Done after Pulkit's answers: parked code deleted (NewUI.swift, PhotoFrame.swift, roll countdown, film sound; camera whirr stays). VoiceOver: a closer check found only the Shots tiles unlabeled (now labeled); the "about 20" guess was wrong. Sharp: bloom and halation now worked out from a half-size copy, so they match Film and cost less; grain was already the same size on both (it is sized against the saved picture).
- Still open: privacy file before the App Store; text does not grow with the phone's text-size setting; saved photos only 1152 wide (a bigger job: the screen, clips and photos share one size); grain strength on Sharp is a matter of taste, needs Pulkit's eye.

## 5 Dec: hotspots
- Pulkit's screen recording (Dune, orange-lit room): flat cream patches on a bright door, changing shape each frame. Cause: the "lamp heart to white" step in web_film.msl (hk) fired on bright coloured surfaces. Now gated by the camera picture's own colourfulness. Not yet installed or seen on the phone. Watch: cores of coloured lights (tail lights, neon) are no longer forced white.

## 5 Dec: cameras (first build)
- Cameras.swift: Reel 8 (the app's own, keeps the user's settings), Super 8, 16mm, Plastic cam; VCR shown as "coming later".
- Each camera keeps its own look, films, film speed and Film/Sharp (CameraStore). The one in use lives in the usual keys.
- Main screen: camera button at the left of the film row, plus at the right (opens the film wall). Films button and the 18/24 button are gone; film speed is in Settings > Camera.
- Swipe the picture sideways: the viewfinder slides to the next camera (a dark card with its name), then comes alive. Films change on their row only.
- The picture is 22 pt narrower so the next camera's card peeks in at the right.
- Not done: VCR effects; preset numbers are first guesses, untuned; recipes do not yet record the camera; the film wall still says "My films".
