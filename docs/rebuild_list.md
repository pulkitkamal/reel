# Rebuild — everything in the current picture path (12 Dec 2026)
Order as the code runs it, 16mm real-film case. Nothing removed yet.

## Phone camera
1. Picture format: 10-bit HDR (HLG) when "HDR picture" is on, else 8-bit — CameraModel.swift
2. White balance: Auto / Sun / Cloud / Lamp; True film colour holds daylight; lab-scan keeps 30% of the cast — CameraModel.swift
3. Exposure, frame rate (smooth zoom doubles it)
4. Phone's own sharpening / noise clean-up — not ours, can't fully switch off

## Before the film (FilmRenderer passes)
5. Lens: bend, colour fringing, soft edges, purple fringe — web_lens
6. 16mm softness + lens smudge — web_fx, web_blur
7. Glow from bright parts
8. Halation + lamp finder (what counts as a light) — web_s16lin, web_hot, web_hotw, web_hsrc
9. Star rays, rainbow bands, lens flare (only when on) — web_star, web_flare

## Inside the film shader (web_film.msl), in order
10. Gate weave, frame shape, colour fringing at edges
11. VHS edge line + colour smear (VHS only)
12. Picture turned into light (HDR and plain versions)
13. Glow + halation added
14. Vignette, exposure, flicker, flash
15. White-balance shift (Lamp / True film colour) + "daylight on tungsten" fix
16. Light leaks
17. Grain inside the film
18. Saturation + a 14% colour pull-down
19. Old tone curve (gain, gamma, shoulder, S-curve, black/white) — overwritten when a table is used
20. FILM TABLE (spektrafilm) + my edits: whites, sky, skin, reds, pinks
21. Colour mix, colour strength, contrast, shadow tint, highlight tint
22. Skin guard (stops faces going purple)
23. Highlight shoulder, "lamp heart to white", cream hot-patch step
24. Near-white "paper" step
25. Lab looks (extra colour moves)
26. Halation again in highlights
27. Contrast, black lift
28. Black and white
29. Light burns to white
30. Old 16mm finish curve (old mode only)
31. Old grade (old mode only)
32. Grain on top (several kinds; slides differ)
33. Dust, scratches, hair
34. Super 8 scan veil; subway shadow/highlight tint
35. Frame edges, gate, light bleed into the black

## Colour steps stacked on each other (the suspects)
15, 18, 20 (my edits), 21, 22, 23, 24, 25, 26, 27, 29 — plus 2 and 4 on the phone side.
Still to check: which of these actually run for 16mm Portra (some are off by setting).
