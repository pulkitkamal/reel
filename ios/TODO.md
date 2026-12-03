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
