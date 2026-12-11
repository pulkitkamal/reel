# Lag — Engineering officer, night of 11-12 Dec

Pulkit: "app feels laggy in the settings ... doesn't feel like a light friendly app"; picked "All settings screen" and "Everywhere".
Code read only (Mac offline, nothing built). These are ranked suspects, not yet measured on the phone.

## 1. One giant screen that rebuilds as a whole (most likely)
- ContentView.swift is one view of 5,631 lines with 133 @State values. The settings sheet (MoreSheet) is handed bindings into
  that state (`look`), so every slider tick, every scroll that changes a value, every zoom glide step makes SwiftUI work
  out the whole camera screen again: picture overlays, both rows, the shutter row and the settings sheet.
- Fix: give the settings sheet and the sliders their own small state (a draft look held inside the sheet, handed to the
  renderer directly while dragging, written back to ContentView once the finger lifts). Split the camera rows, zoom and
  top numbers into their own views so a change in one does not rebuild the others.
- Measure first: ScreenMeter.on = true prints "rebuilt per s: camera screen N, settings N" every 2 s.

## 2. The film keeps doing full work behind the settings
- While settings are open the picture is a small strip at the top, yet the camera, the film pass, the glow passes and
  the HDR / flash-calm pixel reads all run at full size and full rate. The phone warms, and a warm phone slows itself
  (the 5 Dec log: the same film frame 22 ms cool, 50+ ms hot), which makes every tap and scroll late.
- Fix: while settings are open, draw the preview at half size and skip the costly glow and HDR passes unless the
  slider being moved needs them (halation, grain); back to full as settings close.
- Measure first: FilmRenderer.speedLog prints "chip busy %" every 2 s; compare settings open vs closed.

## 3. Test tools left running
- HitchWatch (a stutter finder, its own note says "remove once the cause is found") runs a 120-per-second screen clock
  on the main thread all the time, which also keeps the screen at its highest refresh rate.
- "Reel8 light" and "calm" lines print every few seconds; the self-test hooks are still in the build.
- Fix: HitchWatch and the prints off in normal builds. Small, free, no visible change.

## Plan (one at a time, each checked on the phone)
1. Build with ScreenMeter + speedLog on; Pulkit opens All settings, scrolls and drags a slider for a minute. Read numbers.
2. Fix 3 (free), then 2, then 1, measuring after each.
