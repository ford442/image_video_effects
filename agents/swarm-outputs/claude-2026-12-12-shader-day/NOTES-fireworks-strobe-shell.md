# Notes: gen-fireworks-strobe-shell re-upgrade (2026-12-14)

Card: `BRIEFS-fireworks-strobe-shell.md`. Four rescues and three ideas; saved params byte-exact; the JSON only gained words in `description`.

## Rescues (HEAD defects, verified on HEAD)
1. Lifecycle. HEAD at t0 = 19, 40 and 600: frame 43, 46, 41 ms, meanL 0.008, stdL 0.061 (starfield only); at t0 = 2 and 6: 510 and 746 ms, meanL 0.206 and 0.015. New at t0 = 2, 19, 40, 600: 173, 216, 216, 225 ms, shells present (meanL 0.049 to 0.127).
2. Time x audio, isolated against a lifecycle-fixed variant that keeps bass in the frequency: share of pixels changing when bass steps 0.10 to 0.14 at t0 = 4: 30.7 % with bass in the frequency, 11.1 % with the fixed rate (the rest is the bass amplitude on the burst's energy, the family idiom).
3. Afterglow. Light switched off after t = 3, measured at t = 8 (96 px, 240 frames): HEAD meanL 0.248, 57.8 % of pixels above 0.1, 55.0 % above 0.4; new meanL 0.009, 1.0 % above 0.1 (the twinkling stars).
4. Pointer. A held pointer at screen-top 0.20: HEAD's burst diff centroid is at y 0.740 from the top (mirrored), new 0.290 (the sparks fall below the pointer).

## Ideas
- 7, chase shells: `chase = hash(shell) > 0.55`; flash phase = `fract(ang * 3 / TAU)` instead of the spark hash. The dotted path uses the same phase so the dots still sit where the flashes fired.
- 8, pulse rings: peaks of the core pulse (phase 0) at `(n + 0.25) / strobeFreq`; the last three emit a ring, radius `0.32 * energy * a / (1 + 1.2 a)`, width `0.006 + 0.012 a`, fading `exp(-2.6 a)`, gated by the same blink budget.
- 9, click volley: 24 sparks, phase from angle, a core bokeh; click y flipped as in rescue 4.

## Proof (192 px, params 0.5 each, audio 0.3 / 0.3 / 0.2, 24 frames from t0, baseline = HEAD plus the four rescues; % changed by more than 2 % / more than 10 %)
- t0 = 7: chase 21.3 / 4.2 (1.00x), rings 5.4 / 3.8 (1.11x), all 23.7 / 7.5 (1.11x). t0 = 15: chase 18.3 / 2.9, rings 5.3 / 3.2 (1.05x), all 22.3 / 5.9 (1.05x).
- Click volley against the same frame without the click (best of three nearby times, because the pulse is spiky): age 0.5, 4.4 / 1.1 % for a click at screen-top 0.25 (diff centroid y 0.380) and 3.5 / 0.9 % for 0.75 (y 0.864); age 1.2, 2.2 / 0.2 and 1.0 / 0.1. The sparks are one pixel across at 192 px, like the held-pointer burst's.
- Sliders (min to max, 160 px, 20 frames): flash rate 46.9, pulse power 56.5, afterglow 39.8, color flash 37.9 (% of pixels moving more than 2 %).
- Cost, interleaved SwiftShader timing at 192 px: 0.71 x HEAD at t0 = 3 (HEAD shells alive; the new cycle keeps about five shells up, HEAD up to seven short ones), 0.73 with a click live; at t0 = 600 it is 9.6 x because HEAD draws nothing there (24 ms) and the rescue restores the work (about 220 ms). That is the cost of the designed show, not of the ideas.
- nan = 0 at t = 600 and 1200, max sliders with audio 1, all-zero, clicks at ages 0.01, 0.5 and 2.9 at corners, and a parked pointer.

## Proof limits
SwiftShader only, stills; the pinwheel's sweep and the rings' motion were not watched. Real-GPU look not checked. My first ring (width 0.004 + 0.008 a, gain 0.4) was 3 % of pixels and the first volley's sparks were faint; both were strengthened.

## Open, not changed
- The shader's blink is 4 to 16 Hz by design (a strobe); it exceeds 3 Hz at every slider position. This is the identity and HEAD behaviour, and no idea adds to it, but a photosensitivity review of the shader as a whole is the owner's call.
- Shell cycle (6.8 to 9.2 s) is my reading of the designed 6.5 s life; the owner may prefer a denser or sparser show.
