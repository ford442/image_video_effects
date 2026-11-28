# NOTES — fork A (sonnet/batch-57): bismuth lattice + dragon-core

> **Coordinator correction (supersedes the pointer rescues below).** In Generative input mode the
> app presents storage row 0 at the screen BOTTOM (`GENERATIVE_BLIT_WGSL = makeBlitWGSL(false)`)
> while `zoom_config.z` stays 0 at the top. The harness shows rows unflipped, so HEAD's vertical
> pointer mapping was correct in that mode. Reverted: the whole lattice pointer rescue, and the
> y sign of the dragon-core well (its x / scale fix stays). The pixel and timing figures below are
> unaffected at the centred default pointer.

Cards: `BRIEFS-forkA.md`. Nothing committed. Touched: the two `.wgsl`, the two definition JSONs (description append only; `params`, `features`, `x-meta` unchanged). My gate runs re-dirtied `reports/*` (coordinator discards). All pictures/timings are SwiftShader; no real-GPU visual QA.

## Changes from the cards
- Lattice idea 10 was "molten mirror" (second march). Built, rendered, **dropped**: from this camera the reflection falls almost entirely below the frame. Replaced with melt-light (below).
- Dragon idea 7 was "incandescent hopper lips" (blackbody). Two edge masks and a two-scale-normal test showed the floor()-quantised SDF has no usable edge signal. **Dropped**; replaced with the mirrored artery. **No §12.2 row is used by fork A** (Blackbody is free).

## gen-hyperdimensional-bismuth-lattice
ADD (both domain-native, no §12.2 row):
- Idea 9 square growth spirals: face-plane frame from the normal, tiled square screw-dislocation terraces; oxide phase steps per turn; riser highlight/shadow; flows at Speed; footprint fade against aliasing. Footprint when switched off: 19.8 % px.
- Idea 10 melt-light: downward faces take the crucible's orange, falling off with height over the bath, flickering with the melt's convection term, scaled by bass. 8.7 % px (mean 1.2/255): the quieter of the two.
KEEP VERBATIM: 4–8 generation fold, hopper shells, serration, ideas 1–8, orbit camera, melt, params.
RESCUE: twist centre mirrored in y (`aspect, 1.0` → `aspect, -1.0`). Proof: HEAD twist 1, pointer at bottom bends the **top** face. Default picture unaffected (centred pointer). Pointer x still follows world x, not the orbiting camera's right (unfixed).
A packing: ACES display RGBA (unchanged).
Checked, no fix: unconverged-step hits 0.02 % of px; Complexity 0 vs 1 is nearly invisible at this distance (pre-existing, param roles kept).
vs HEAD (384x224, t 4, defaults): 22.7 % px, meanL .204 → .203. NaN 0 across slider/audio/time extremes.
Timing (interleaved, 256, load 5–10): 0.90–1.06x (HEAD-vs-HEAD itself spread 0.87–1.06).

## gen-symbiotic-bismuth-crystal-dragon-core
**The capsule:** it is the flat end cap of the artery (batch-50's camera rescue capped it at z = -2.5), seen face-on and magnified ~1.6x by the centred pointer well. It was flat because HEAD's `spec = pow(ndotv,32)` is view-aligned, so a face-on plane gets ≈+1 white everywhere, plus the mouth flare. With pointer at 0,0 it is smaller but still flat. Defect in shading, not in the camera rescue; SDF cap and camera unchanged.
ADD:
- Idea 6 semilunar valve on the cap (shading only): three cusps, concave triangular orifice opening on each lub-dub, free-edge lips, nodules of Arantius, collagen lines, commissure creases, annulus, throat with rising bolus rings. Replaces the side-wall gold shading on the cap only. 35.9 % px.
- Idea 7 heart in the mirror: analytic closest approach of each face's mirror ray to the artery axis; ribbed gold reflection carrying the bolus. No extra map() calls. 15.4 % px (mean 4.9/255).
KEEP VERBATIM: fold + floor stair, lumen, cap, bolus, ichor seep, furnace underlight/haze, fold-count oxide, Schlick rim, pointer well, params. A packing: ACES display RGBA, no C read.
RESCUES (default picture changes — rescue alone: 37.0 % px, meanL .487 → .500):
- R1 degenerate normals. Proof (HEAD, defaults, t 4, flagging zero raw gradient): 52.2 % of all pixels = ~82 % of crystal hits had gradient exactly 0 → `normalize(0)`; unsigned box distance is 0 everywhere inside. Oxide/Fresnel shading was NaN fallout (undefined on real GPUs). Fix: signed box, normal step .001 → .0003 (longer steps straddle floor() jumps and speckle), guarded normalise. Faces now show per-face iridescence; fine dithering remains on some small far faces and a few speckle dots along stair jumps.
- R2 pointer well mirrored in y and x/y scale ±5 put it off-screen. Proof: HEAD pointer at bottom magnifies the **top-left** shard. Fix: `(mouse-0.5) * (aspect,1) * 1.8`, no y flip (screen-down is world +y here). Default unchanged.
vs HEAD total: 79.8 % px, meanL .487 → .368 (the blown disc is gone). NaN 0 across zoom .1–5, complexity 1–8, breathing 0–2, iridescence ±3.14, pointer corners, audio 2, t 200.
Timing: 0.92–1.09x (load 5–10; HEAD-vs-HEAD spread up to 1.26x on `min`).

## Gates
precommit 2/2, naga-wasm 2/2, dead sliders 0 new (2 ids), audit:extrabuffer pass.

## Open for the user
- Dragon default look changes heavily (rescue + valve). At Zoom ≥ 2 the valve fills the frame (HEAD filled it with the flat disc).
- Lattice melt-light is subtle by design.
