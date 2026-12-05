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
