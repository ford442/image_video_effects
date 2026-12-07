# NOTES — fork f10 (chunk 3): particle_dreams_alpha, pixel-explode

Both files: DONE.
- Both use the A.a band (-39,-38]. They never share a slot's C, and each tests the band.
- Each reads C once (rg = 1 per file).
- Saved params are byte-exact. Each JSON diff is one description sentence plus `"temporal"`.

## particle_dreams_alpha (artistic, SRC=img, defaults 0.5,0.5,0.3,0.2)

**Frame graph.**
- HEAD wrote no A and never read C.
- NEW: A.rgb = ACES display without the tails. A.a = -38 - heldGlow.
- writeTexture = display + tails. Alpha and depth are unchanged.

**Idea 4: dream motes.**
- The effect is called "Particle Dreams" but had no particles. Sparse motes sit on a log-polar cell grid around the zoom centre (aspect-corrected).
- The grid scrolls in log r at `flight = 0.25 + 0.3*(x+y)` per second, so the motes fly outward, accelerating and growing.
- They are drawn in front of the fog. Hue = a warm base rotated by Color Shift plus a per-mote hash.
- Cost: one hash and one exp per pixel.

**Idea 5: warp comet tails (THE READ, §12.9 I lag).**
- Last frame's held glow is read from C.a one 60 fps flight step inward, `c + (uv-c)*exp(-flight/60)`, with the coord clamped.
- `held = max(glow, prev*0.88)`. Only the deficit is drawn, as a warm white-gold to amber tail added in display space.
- The tail is drawn only behind a live mote of this pixel's own cell. Without that clip, at the 10 fps step old positions lingered as long dotted lines (32% px).
- Only the mote field has history: the photo and the zoom layers never trail, so a still image stays sharp.

**Measurements (256²).**
- Read isolated (NOFB vs normal): 1.1% px >4/255 at the 60 fps step; 2.9% at the 10 fps step (short dashes, no streak lines).
- HEAD vs NEW at f40 (60 fps): 6.9%, meanL 0.548 → 0.556.
- N-1 vs N: HEAD 1.5%, NEW 6.9%. The motes move smoothly; no strobe.
- Frame 1: 6.8% (the motes are stateless and appear at once; there is no fade-in).
- Seeds:
  - Magenta: 0.0% at f3 and f8.
  - In-band worst case `SEEDC=1,1,1,-38.5`: 3.5% at f3, 1.7% at f8, decaying ×0.88 per frame and only behind live motes.
- T600 with loud audio: no NaN; meanL 0.649 → 0.662.
- Sliders, min vs max (% px >4/255): x 91%, y 78%, z 5.3% (hue only), w 100%.
- Dead sliders: PASS.
- Timing (paired median, 16 rounds; the box is shared and noisy):
  - 256²: 1.03 / 1.15 (copy control 0.68 / 1.00).
  - 384²: 1.19 (copy 1.03).

## pixel-explode (interactive-mouse, SRC=img, defaults 0.5×4)

**Frame graph.**
- HEAD wrote A = writeTexture (display RGBA), unread.
- NEW: A.rgb is the same display RGB. A.a = -38 - held slot heat.
- writeTexture alpha (coverage vs gap) and depth are unchanged.

**Idea 8: residual heat (THE READ).**
- C.a is read at the same pixel, as a scalar heat field: no advection, so it cannot smear.
- `slotHeat = max(now, prev*0.965)`.
- On the gap, the existing torn-socket ember uses the held heat, so abandoned craters keep glowing and redden as they cool (the ember hue already maps heat to colour).
- Tiles that have fallen back glow along their bevel rim with the residual (held − now).
- With a static pointer the read adds exactly 0.0%, because the held heat equals the current heat.

**Idea 9: heat shimmer.**
- The tile texture lookup is wobbled by a travelling sinusoid, amplitude 0.007 uv × the slot heat.
- It is subtle because the magnified tiles are smooth: 1.5% px >4/255 at defaults vs HEAD.

**Measurements (256², 60 fps step).**
- Pointer path (0.25,0.35)→(0.75,0.65) over 40 frames:
  - Read isolated: 12.1% px >4/255. Warm seams and rims trail along the path, with glowing craters behind the pointer.
  - HEAD vs NEW: 13.2%.
- Static defaults:
  - HEAD vs NEW: 1.5% (shimmer only).
  - N-1 vs N: HEAD 1.6%, NEW 1.6%.
  - Read alone: 0.0%. Frame 1: 0.4%.
- Seeds:
  - Magenta: 0.0% at f3.
  - In-band worst case `SEEDC=1,1,1,-38.2`: 25.9% at f3, cooling ×0.965 per frame, about 1 s at 60 fps.
- T600 with loud audio: no NaN; meanL 0.530 → 0.530. With a pointer path, mouse down and all sliders at 1: no NaN.
- Timing: 256² 1.03 (copy 1.38, noisy); 384² 1.01 (copy 0.98). The 13×13 neighbour loop dominates (≈430 ms/frame at 256²).
- Gates: precommit 2/2, naga-wasm, dead sliders PASS, extraBuffer PASS.

## Open calls (not fixed)
- **particle_dreams_alpha:**
  - `mousePos` divides the uv-space mouse by the resolution; it is unused (dead code).
  - extraBuffer[10] is read as a click intensity (HEAD behaviour).
  - `calculateVolumetricAlpha` takes a fixed layerDepth of 0.5.
- **pixel-explode:**
  - Its per-frame cooling (×0.965) is frame-rate dependent, like every hold.
  - The neighbour search's cost dominates the frame.
