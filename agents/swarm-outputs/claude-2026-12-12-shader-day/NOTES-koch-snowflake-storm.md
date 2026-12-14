# Notes: gen-koch-snowflake-storm re-upgrade (2026-12-13)

Card: `BRIEFS-koch-snowflake-storm.md`.

## Kept verbatim
The nine Ideas already in the header, the 2026-11-29 rescue, the A packing (A.rgb = ACES display, A.a = -(4 + spindrift density) read back from C), the four saved params (byte-exact; the JSON only gained words in `description`).

## Rescues in the diff (HEAD defects, both verified on HEAD before the edit)
- a. Time x audio. The flakes' orbit angle was `time * 0.08 * (1 + bass * 0.5)`, so every bass change moved every flake by time * 0.04 * d(bass) radians. Now `time * 0.08 + bass * 0.18` (identical to HEAD at bass = 0). Sensitivity, share of pixels changing when bass steps 0.10 to 0.14: HEAD 29.8 % at t = 4 and 80.1 % at t = 600; new 31.6 % and 22.0 %. (The remaining change is the legitimate bass amplitude on turbulence, offspring size and flash.)
- b. Off-canvas pointer. The app parks the pointer at (-1, -1) when it leaves the canvas, and HEAD's `mousePos * mouseAttract` then shoves every flake into the top-left corner (on HEAD the parked frame is almost empty). A pointer outside the canvas now counts as no pointer, centred (the app's default). Verified: new parked is identical to new centred (max difference 0.00000); a pointer inside the canvas is unchanged.

## Ideas in the diff
- 10, thin-film sheen: Newton-ring bands (three cosine phases a third of a cycle apart; phase from distance to the flake centre, the flutter angle and the flake index) run across each plate's body, signed about 0.5 and added to the display colour after the tone map (the plates are near white before it, so an addition before ACES is invisible), stronger toward the rim. Scaled by Chromatic Dispersion (zero = off).
- 11, lightning strike on click: each click calls a forked bolt from the cloud deck to the clicked point (a jagged path of two noise octaves along y, fixed per click by a hash of its position, plus one side branch from 55 % of the way up). It flashes the cloud deck beside the column, backlights the flake edges near it, and is added to the alpha. Single smooth decay (`exp(-4.5 age)`, 4 % rise, gone by 0.9 s), no oscillation, so the file's flicker rule stands; one flash per click (rapid clicking is the user's call).
- 12, blizzard streaks: two depth layers of hashed streaks (cells four times longer along the wind than across) running along the storm's westerly (right and a little down, the way the spindrift goes, with a slow bounded swing), sheared by the turbulence field, drawn into the sky so the flakes cover them. Scaled by Turbulence (zero = off); bass is an amplitude only.

## Proof (480 px, params 0.5 / 0.5 / 0.5 / 0.5, audio 0.3 / 0.3 / 0.2, centred pointer; baseline = HEAD plus the two rescues; % changed by more than 2 % / more than 10 %)
- t = 6: sheen 5.8 / 3.9 (0.998x), streaks 7.3 / 4.9 (1.04x). t = 18: sheen 5.7 / 3.9 (0.999x), streaks 4.9 / 3.3 (1.02x).
- Lightning, against the same render with the bolt off (so HEAD's click gust is not counted): at age 0.1, 25.9 / 11.5 (1.10x) for a click at screen-top 0.40 and 51.5 / 29.3 (1.20x) for one at 0.80 (the column is longer); at age 0.4, 13.6 / 5.2 and 32.9 / 12.8; gone by 0.8 (2 to 5 % / 0). Side: the bolt-only diff centroid sits above the click (y 0.176 for a click at 0.40, 0.445 for one at 0.80, measured from the screen top), so the strike runs from the cloud deck down to the click.
- Ideas off (Turbulence = 0, Dispersion = 0, no click) against the rescue-only baseline: max difference 0.00000 with audio on, a held pointer and t = 600.
- Sliders (JSON min to max, 192 px, 3 frames, % of pixels moving more than 2 %): turbulence 75.6, recursion depth 9.7 (HEAD behaviour: it only changes outline and etch generations), snowflake count 58.6, chromatic dispersion 82.0.
- Cost, interleaved SwiftShader timing at 256 px, 5 rounds: median ratio 1.06 x the HEAD file with no click; 1.16 with a click live (noisy: 54 to 91 ms frames).
- nan = 0 at t = 600 and 1200, at sliders max with audio 1, at all-zero, with a parked pointer, and with clicks at ages 0.01, 0.5, 0.89 and 2.0 at the corners and the top and bottom edges.

## Proof limits
SwiftShader only, stills; the sheen's slide, the streaks' flow and the bolt's decay were not watched. Real-GPU look not checked. The first sheen (added before the tone map) was invisible (0.5 % of pixels above 10 %) and the first lightning flash lit 1.2 to 1.5 x the frame; both were reworked against the measurements above.

## Open, not changed
Recursion Depth moves only about 10 % of the pixels over its range (the generations it adds are thin lines); not a defect.
