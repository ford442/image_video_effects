# cursor/batch-71 — notes (2026-12-06)

Four later-pass upgrades. Saved `params` (ids, names, defaults, min/max/step) are unchanged. Prior `Ideas:` lines are still in the headers. No saturated §12.2 / §12.9 row was added. No `extraBuffer` writes. Clocks are `time * defaultRate + phase`, not `time * slider`.

SwiftShader only (`npm run shader:render`, `SRC=img`). Not real-GPU QA. The tool's history ring is one layer, so temporal echoes do not run there. Vortex pass 1's display is the source photo; the flow is in `dataTextureA`, so field proof used a throwaway viz that paints `(vx, vy, vorticity)` into `writeTexture` and was not committed.

## vortex-pass1

Kept: four cores and their spin signs, Lamb-Oseen speed and the 0.1 inflow, confinement, the 0/1 pairing jet, the pointer fifth core and its jet, self-advected memory (`C.a > 1.5`, mix 0.42, back-trace 0.04). A stays `(vx, vy, vorticity, velMag+2)`.

Rescues: Rotation Speed and bass no longer multiply the orbit clock, the core pulse, or the turbulence scroll. Defaults (rotation 0.5, silence) still use `time * 0.85`, `time * 0.1`, and `time * 0.05`. ACES is on the passthrough photo only.

Ideas in the diff: `Idea 6` Crow kink along the existing join; `Idea 7` wall-image cores, masked to an edge band because this kernel's tangential speed does not fall as 1/r (an unmasked image counter-rotated the whole frame).

Field viz, 160², 12 frames, tEnd 2, defaults: HEAD meanL 0.591 stdL 0.084 frameMs 124 (quiet rerun); edit meanL 0.542 stdL 0.114 frameMs 207. 73.6% of pixels moved. Interior lobes stay; the frame edge darkens. `nan=0`. Photo ACES: meanL 0.408 → 0.504, 98.3% moved, still the test photo. Pointer up vs held moves 99.7% of the field.

Slider min→max on the field (96²): strength 99.7%, core 51.1%, rotation 99.7%, turbulence 1.7%. Turbulence was already `turbulence * 0.02`; it is quiet, not dead, and the amplitude was not retuned. At T0=600, rotation 0.5 vs 1.0 still moves 99.4% and meanL stays 0.53–0.61 (`nan=0`).

## alucinate

Kept: domain warp, IFS fold count and orbit-trap vein, conformal dilation, Gray-Scott feed/kill wobble, chromatic taps and lenslets, reaction-front glow, fitted `acesDisplay`. A stays `(a, b, |grad a|, front)`.

Rescue: Speed no longer multiplies the warp and IFS clocks. Default 0.5 keeps `time * 0.65` and `time * 0.2` on the half-rate clock.

Ideas in the diff: `Idea 6` lattice pitch `mix(8, 16, luma)` (exactly 12 at mid-grey); `Idea 7` cool inhibitor stain where pattern B is high and the front is not.

160², 12 frames: HEAD meanL 0.629 stdL 0.112 frameMs 126; edit meanL 0.634 stdL 0.113 frameMs 175 (that run overlapped other renders). 95.6% of pixels moved. Still the marbled remix. `nan=0`.

Slider min→max (96²): intensity 99.9%, speed 99.8%, scale 99.9%, detail 100%. At T0=600, speed 0 vs 1 moves 99.5%, meanL 0.60–0.66, `nan=0`.

## ink-dispersion-guided

Kept: guided window, edge-tangent screen, variance feather, perspective pitch, coffee ring, wick, silhouette, paper tooth, mouse vignette, and the four sliders' double roles.

Rescue: ACES on `writeTexture` and on A together (both are display ink). Alpha stays coverage. C is unread, so the tone map does not compound.

Ideas in the diff: `Idea 7` the halftone grid is shifted by `(-0.40, 0.26)` cells; contours, wick, and silhouette are not. `Idea 8` verso show-through from the source flipped left-right, hidden under heavy ink, strength on Ink Density.

160², 10 frames: HEAD meanL 0.303 stdL 0.201 frameMs 131; edit meanL 0.367 stdL 0.202 frameMs 166. 89.2% moved. Still a halftone of the test photo with rings on both discs. `nan=0`. The mean lift is mostly the ACES shoulder on dark ink.

Slider min→max (96²): dot 77.3%, edge 90.5%, depth 95.3%, density 96.2%. T0=600 defaults: meanL 0.316 stdL 0.201 `nan=0`.

## temporal-layered-time-stamps

Kept: spiral, peg shift, smear, onion outlines from the clean luma ring, `frameAt` clamped to the real ring depth. A stays `(luma, C.r, C.g, C.b)` and is not tone-mapped.

Rescue: ACES on `writeTexture` only.

Ideas in the diff: `Idea 5` light table through pale paper, blocked by onion ink. `Idea 6` three peg-bar punches per sheet, shifted by that sheet's peg. On a one-layer ring the live sheet still draws its punches.

160², 8 frames: HEAD is the source photo, meanL 0.409 stdL 0.178 meanA 0.425 frameMs 76. Edit meanL 0.510 stdL 0.181 meanA 0.426 frameMs 128. 98.2% moved. Three punches are visible along the top; highlights go cool. `nan=0`. Echo, warp, and color sliders move 0% of pixels here because `echoLayers` clamps to 0 on the tool's 1-layer ring. That was already true on HEAD (HEAD RGB matched the photo). Blend moves the over-white and alpha panels 100% and the RGB panel 0% (a one-layer composite is `mix(base, base, blend)`). T0=600: meanL 0.510 `nan=0`.

## Gates

Naga precommit 4/4, extraBuffer violations 0, pasted headers 0. Real-GPU visual QA is still external.
