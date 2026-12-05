# Reel 8 audit, 5 Dec 2026

Read file by file: CameraModel, Recorder, Shots, FilmRenderer, ContentView, PreviewView, ShotsGallery, Burst, PhotoImport,
MoreSheet (main part), WebGPU (loading), Films (Look, Lab), Recipes, project settings. Skimmed only: LiquidGlass, FilmScrubber,
Tips, ShutterFX, Damage, the .msl picture programs (too long to read line by line). Nothing was run: findings come from reading.

## Could lose someone's work
1. Leaving the app mid-recording: stopIfRecording() finishes the movie file without asking iOS for background time
   (no beginBackgroundTask). If iOS suspends the app first, the clip is broken. ContentView.stopIfRecording.
2. Storage full mid-recording: the writer fails, appendVideo returns silently, the timer keeps counting, and the whole
   clip is lost at stop with only "Could not keep the clip." No free-space check at start. Recorder.appendVideo / start.
3. Hold-to-compare works while recording, so a resting finger records "without the effects" into the clip.
   PreviewView onHold -> look.compare; FilmRenderer.settings().
4. Shots does not scale: Shots.load() decodes every photo and makes its thumbnail on the main thread at launch, and every
   thumbnail (about 1.2 MB each once decoded) stays in memory. A few hundred shots: slow launch, then memory pressure.
5. A crash or force-quit mid-recording leaves an unfinished .mov in Shots, shown as a blank 0:00 tile for ever.

## Annoying in daily use
6. Opening the app stops the user's music: audio session is .playAndRecord without .mixWithOthers, set active at launch.
7. The camera, the film drawing and the microphone keep running behind the Shots gallery (battery, heat).
8. Flipping the camera or changing Shape sets the camera up again: zoom goes back to 1x and locked exposure goes back to
   auto, while the screen still shows the old zoom and the old switch. CameraModel.configure, ContentView zoom state.
9. Saved photos: the JPEG is decoded and re-compressed on its way into Photos, and carries no date, camera or film info.
10. A photo brought in from the library is developed at 1152 wide whatever its real size.
11. Recipes (new): a recipe from a link can show as "changed" straight after use, when a value in the link is out of range
    or sits at its default. Fix: tidy the values once when the link is read. Recipes.swift RecipeCode.read.
12. Shots live in the app's Documents folder: they count toward the user's iCloud backup, and nothing shows how much
    space they take.
13. Photos are written and thumbnailed on the main thread (a small hitch per photo). Opening a big library photo to
    develop does its resizing on the main thread too.

## Missing for a "serious" camera
- No tap to focus or to set exposure on a point; no focus lock.
- Upright only: no landscape shooting.
- Only the main lens is used: 2x to 4x is digital zoom, the phone's other lenses are never used.
- No stabilisation (deliberate, to match the web app).

## Before selling it
- Real brand names are shown (e.g. Superia 400, Ultramax 400; Lab: Kodak 2383, Portra Endura, Fujifilm Crystal Archive).
  Possible trademark trouble. Needs a lawyer's view; not judged here.
- Privacy file (PrivacyInfo.xcprivacy) is missing; the App Store asks for it.
- No signing team set; version 0.4, build 1.
- spektrafilm tables are CC BY-SA 4.0: credit is in the app; the share-alike duty on the tables should be checked.

## Small
- Two photos inside the same tenth of a second get the same file name (the second overwrites the first).
- A second photo tap before the first is drawn replaces it (takePhoto holds one request).
- A phone call mid-recording leaves a frozen stretch in the clip; the timer keeps running.
- Microphone refused: clips are silent with no word about it.
- The word "Films" comes back for five seconds every time its button reappears.
- A recipe link opened while Shots is open shows its question only after Shots is closed.
- Leftovers: ZoomDial.swift, modeButton, shapeButton, LensIf, the settings sheet's old non-inline mode, FilmRenderer's
  scratch and preview fields, debug prints at launch.
- Values shared between the camera thread and the screen thread without a lock (fps, step, mirror, device). No known harm.

## Waiting to be seen on the phone (changed, not yet run)
- New film frame and the hotspot fix both edit web_film.msl, which is only compiled on the phone. If either has a
  mistake the camera picture goes blank ("web shader film did not load" in Xcode).

## Fixed 5 Dec (built, not yet tried on the phone case by case)
- 1: background time is asked for while a clip is finished on leaving the app.
- 2: no recording under 200 MB free; under 80 MB mid-clip it stops and keeps the clip; a failed file now says so.
- 3: hold-to-compare is ignored while recording.
- 4 (part): photo thumbnails are made off the main thread, read small from the file. Still open: all thumbnails stay in memory.
- 5: a clip that cannot be opened at launch (no length, no picture, not playable) is removed.
- 11: a recipe's numbers are tidied when its link is read.

# Second audit, 5 Dec 2026 (after cameras, film row, tray, flash, Shots card, frame picture)

Read: Cameras, FilmTray, FilmScrubber, ShotsGallery, Shots, Recorder, PreviewView, the camera/flash/slide/film-row parts of
ContentView, the frame block of web_film.msl and its wiring in FilmRenderer. Nothing was run on a phone by me.

## Found and fixed in this pass
- A. The shutter worked during a camera change (about a second): the shot was taken with the camera half set up, and the
  card then showed one camera while the picture stayed on another. The shutter now waits.
- B. Flash on the front camera: the button said "Flash on" with nothing lit. It now says there is no flash there.
  While filming, the button was blocked; it is a plain light switch again, as before today.
- C. The film tray could change the film in the middle of a clip (the volume buttons can start a clip while it is open).
  The tray closes when a clip starts.
- D. Shots: an open shot paged through every shot, newest first, even when the grid was filtered or sorted otherwise.
  It now pages through what the grid shows.
- Tips no longer pop up over the film tray or the camera shelf.

## Needs Pulkit's call
- E. Swiping the picture sideways also changes camera while developing a library photo. Useful (try Plastic cam on a
  photo) or a surprise?
- F. The frame turns a different way round at the moment recording starts, so the hair jumps corner as you press.
  Could turn only between clips, or never.
- G. Recipes do not record which camera they were made on, nor its picture size and film speed.
- H. Shots can be opened while filming (as before); the clip keeps recording behind the card.
- I. The frame picture was made with ChatGPT: check OpenAI's terms allow it inside a paid app (they usually give the
  maker the rights, but it is worth reading once).

## Still open from the first audit
6 music stops on opening, 7 camera runs behind Shots, 8 flip or shape resets zoom and exposure lock, 9 photo saved
twice-compressed with no date or film info, 10 developed photos 1152 wide, 12 Shots in iCloud backup, 13 photo written on
the main thread, 4 (part) every thumbnail kept in memory. Missing: tap to focus, landscape, other lenses. Before selling:
brand names, privacy file, signing.

## Leftovers (harmless, to clear in one go)
ContentView: step(_:), fpsButton, fpsWord, filmsWord, modeButton, shapeButton. RoundAction's glyph and onBlack no longer
do anything. AddFilmButton's round form, R8.pillGrey, ZoomDial.swift. Xcode warning: Shots.swift "variable 's' was never mutated".

## Fixed 5 Dec, later (built; not each tried on the phone)
- E: no camera change by swipe while developing a photo.
- F: the film frame turns after a clip ends, not as one starts.
- G: a recipe keeps the camera it was made on and brings it back when used (old recipes have none and change no camera).
- 6: music keeps playing when the app opens (.mixWithOthers). Side effect to watch: music may sound thinner while the app
  is open, and it is picked up by the microphone into clips.
- 7: the camera rests while Shots is open (not during a recording).
- 8: zoom and exposure lock are put back after the camera is flipped or the shape changes.
- 9: a photo's file carries its date, "Reel 8" and the film; Save to Photos sends that file itself, not a re-compressed copy.
- 13: photos are written off the main thread. Two quick photos can no longer share one file name.
- Leftovers removed: step(_:), fpsButton, fpsWord, filmsWord, shapeButton, nextShape, modeButton, R8.pillGrey, ZoomDial.swift;
  the Shots.swift warning.
Left: 10 developed photos 1152 wide, 12 iCloud backup (his choice), 4 thumbnails in memory, H Shots during filming, I the
frame picture's terms, the missing features, the before-selling list.

## Fixed 5 Dec, third pass (built; not each tried on the phone)
- H: Shots does not open while filming.
- 12 (part): Shots shows how much room the shots take, beside their count. They are still backed up to iCloud (safer).
- 4: small pictures are held in a store of at most 160, with copies in the phone's cache folder; a shot's length and shape
  are kept in shots.json, so launch no longer opens every clip.
- New: tap the picture to focus and set exposure there.
Left for their own sessions: bigger photos (10), landscape, the phone's other lenses. Before-selling list untouched.

# Fourth audit, 5 Dec 2026 (after the film grid, lenses, settings tabs, upright sliders, Instagram)
Read from the code; none of it seen on the phone.

## Found and fixed in this pass
- J. The small film pictures in the store and the tray were saved before the films were re-tuned, so they showed the
  old colours. They are made afresh now (FilmThumbs3), and the old ones are removed.
- K. With all lenses joined, the phone also changes lens by itself when something comes close or the light drops: the
  picture could jump with nobody touching the zoom. The lens now changes only when the zoom does.
- L. Instagram: the shot replaced whatever was on the clipboard even when Instagram was not installed. The app now asks
  first (Info.plist lists the two Instagram links), and says so if it is missing.
- M. The upright light slider on the right could overlap the column of buttons there. It now stands to their left.

## Needs Pulkit's call
- N. A new user's first ten films (MoreSheet.starter) and each camera's own films are not the 13 of the grid.
- O. The film row and the store list films in their old order, not in the grid's order (cool to pink, soft to bold).
- P. On a phone with a 3x long lens the zoom now ends at 3x; it ended at 4x before.
- Q. Sending a shot to Instagram replaces what the person had copied (Instagram's own method; cleared after 5 minutes).
- R. The 21 films outside the grid are untuned; several pairs are near-identical (linen/ember, latte/mocha, grafit/noira).
- Still true: the film row has no limit (99) for testing; it should go back to about 10 before release. The wand has no undo.

## Waiting to be seen on the phone
Film grid second pass; 0.5x to long lens; five settings tabs; upright sliders; green in the halation; icon thickness;
Instagram story and reel.
