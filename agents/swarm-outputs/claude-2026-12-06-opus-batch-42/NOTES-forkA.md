# NOTES — fork A

## gen-hyperdimensional-bismuth-lattice
Kept verbatim: all 12 prior ideas, fold map, orbit camera, params, depth convention (near=1).
A packing: ACES display RGBA (unchanged). New: one `textureLoad(dataTextureC, hc, 0)` (clamped in-bounds).
Ideas in diff:
 13. Heat shimmer over the melt — `heatH` set in the crystal branch (height over bath) and the melt branch (distance from the foot);
     after ACES, display mixes with last frame's A at a rising sinusoidal pixel offset (1.2–2.8 px @384, bass widens), gain
     0.35·heatH·clamp(prev.a·2). Zero C → weight 0. Slot switch → decays ×0.65/frame at most.
 14. Seed pull-rod — analytic vertical cylinder (r 0.045) at the crystal axis, occluded by tScene, 1-px AA, key spec + melt-light.
Render (384², 40 fr, defaults): HEAD meanL 0.273 → NEW 0.273, nan 0, 5.1 % pixels moved (rod + shimmer band over the bath).
Timing (mr_ab 256/4, loaded box): 0.93× HEAD.
Gates: precommit gate ✅, naga-wasm ✅, dead sliders ✅, extraBuffer ✅. JSON: +temporal, description appended.

## gen-auroral-ferrofluid-monolith
Kept verbatim: all 11 prior ideas, march, aurora volume, HEAD's in-shader gamma (pre-existing, not touched).
A packing: ACES display RGBA (+HEAD gamma), unchanged. New: `textureLoad(dataTextureC, coord, 0)`.
Ideas in diff:
 12. Oxygen-red afterglow — `max(col, prevC.rgb·(0.965,0.82,0.88))` weighted by aurora opacity × (1 − solid coverage);
     display space, gain < 1 → bounded; zero C no-op; foreign C only inside curtains, gone in ~1–2 s.
 13. Pulsating-aurora patches — hashed (azimuth, height) cells in the volume march pulse 0.55–1.45 on 6–14 s periods
     (smoothstep of sin, no strobe); mids raise the off level.
Render (384², 16 fr, defaults 0.5/0.8/0.3/0.9): meanL 0.497 → 0.490, nan 0, ~39 % pixels moved (patch pulsing over the whole
curtain volume + red ember tails); pillar untouched.
Gates: precommit ✅, naga-wasm ✅, dead sliders ✅, extraBuffer ✅. JSON: +temporal, description appended.
Open: afterglow is per-frame decay (frame-rate dependent length; ~1 s at 60 fps). Aurora dither hash re-rolls per frame and
`max` keeps the brighter sample, biasing curtains slightly brighter/smoother — judged acceptable.
