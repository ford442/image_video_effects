# Notes: gen-fireworks-willow-cascade re-upgrade (2026-12-14)

Card: `BRIEFS-fireworks-willow-cascade.md`. Two rescues and three ideas; saved params byte-exact; the JSON only gained words in `description`.

## Rescues (verified on HEAD)
1. Wash. 96 px, 240 frames from t0 = 600 to 608, default params (0.72 / 0.65 / 0.35 / 0.55), audio 0.3 / 0.3 / 0.2: HEAD meanL 0.564, stdL 0.062 (flat grey haze with a few bright points); new meanL 0.31, stdL 0.165 (gold strands on a dark sky). HEAD's early frames are clear (24 frames from t0 = 2: meanL 0.38, stdL 0.225); the haze builds as the loop fills. New, light switched off after 3 s, at t = 8: meanL 0.007, 0.6 % of pixels above 0.1.
2. Pointer. Held pointer at screen-top 0.20: HEAD's shell diff centroid y 0.456, new 0.262 (the strands fall below the pointer); the y is now scaled by the aspect like x.

## Ideas
- 5, curtain ripple: `sin(p.y * 13 + 1.6 t + 6.28 seed) * 0.010 * (1 + 0.5 mids) * smoothstep(0.6, 2, age)` added to the strand and trail positions (mids is an amplitude only).
- 6, shell-break ring: radius `0.62 (1 - exp(-3 burstAge))`, width about 0.009, `exp(-2.2 burstAge)`, for burstAge < 1.8.
- 7, trunk shed: five flecks per shell, shed from 0.25 s after the burst at 0.35 s spacing from random heights on the trunk, drift `0.05 * wind * dt`, fall `0.3 * droop * dt^2`, `exp(-1.1 dt)`.

## Proof (128 px, default params, audio 0.3 / 0.3 / 0.2, 30 frames; baseline = HEAD plus the two rescues; % changed by more than 2 % / more than 10 %)
- t0 = 7: ripple 5.7 / 0.7 (1.00x), ring 10.9 / 2.2 (1.03x), shed 2.8 / 0.9 (1.01x), all 18.2 / 3.7 (1.04x). t0 = 20: ripple 37.2 / 5.4, ring 8.4 / 1.6 (1.02x), shed 7.9 / 1.7 (1.02x), all 45.3 / 8.5 (1.03x).
- Sliders (min to max, 96 px, 24 frames, % of pixels moving more than 2 %): trail length 54.8, droop 50.8, wind 93.2, color warmth 34.1.
- Cost, interleaved SwiftShader timing at 128 px, t0 = 7: 1.08 x HEAD.
- nan = 0 at t = 600 and 1200 with audio, max sliders with audio 1, all-zero, a parked pointer.

## Proof limits
SwiftShader only, stills; the ripple's travel and the ring's spread were not watched. The default picture is dense (HEAD's design), so the ring and the shed read subtly; the first shed (radius 0.0035, gain 0.9) was invisible (1 % of pixels) and was raised. Real-GPU look not checked.

## Open, not changed
The burst centre (`baseY + 1.38 = 0.6`) is above the top of a 16:9 frame (uv.y spans -0.5 to 0.5), so the crown and its flash are never seen there, only the strands as they droop into the frame; a launch height tied to the frame is the owner's call.
