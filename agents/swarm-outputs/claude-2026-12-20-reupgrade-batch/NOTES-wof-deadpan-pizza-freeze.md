# Notes: gen-wof-deadpan-pizza-freeze re-upgrade (2026-12-20)

Card: `BRIEFS-wof-deadpan-pizza-freeze.md`. Four ideas, no rescues. Saved params byte-exact (raw JSON `params` text identical to HEAD); JSON gained words in `description` and `"click-reactive"` in `features`. No new params (only `zoom_params.xyzw`, all four saved): every new layer is multiplied by Spectacle × the face guard; fractures and snap flash ride `hit` (Decay lengthens tails), scan rides the segment clock, chaos rides audio.

## Kept verbatim
Snap / refresh logic (`prev.a`, hold < 0.42, phase < 0.02) and the held plate; guard (ellipse follows the pointer while held, rim line when on); porch lamp, ring + ticks, motes, hit ray; hit envelope (clicks via `dropFromClicks` + segment drop at 0.68); ACES on the output only; alpha; depth. **A packing unchanged:** rgb = held plate (pre-ACES, undisplaced), a = captured flag, texel (0,0) = (face centre xy, init flag, 0). Shard slide and every spectacle layer are display only and never stored.

## Ideas in the diff
- 1 slit-scan laser pass (time-slice): once per segment (phase 0.08–0.54, shortened from the card's 0.62 so the frame is calm before the hit at 0.68) a magenta/cyan neon line sweeps down the held frame (`scanY` over 0.1–0.52); the thin slit shows `live` (the stand-in plate is swayed so the slit visibly differs from the held pose).
- 2 freeze fractures: `pzCracks(a)` — 12 jittered radial cracks (even count, no seam) with a triangle-wave crystalline kink `(abs(fract(r·7 + km·0.37) − 0.5) − 0.25)·0.28`; returns (arc distance, shard index). Growth front from the hit age; shards slide the display copy `baseShown = textureLoad(dataTextureC, coord + slide)` by a few texels. A still stores the undisplaced `base`.
- 3 comic snap flash: `snapAge` (segment drop vs newest click); flash peak 0.3, τ ≈ 0.11 s, speed lines ×0.5 (`cos(sang·20)`), shock ring ×0.45; zero at rest.
- 4 background chaos on the audio (§12.9K band-to-scale): `pzStreaks(…)` thin neon lanes (`exp(−ly²)`, `ly = (fract − 0.5)/0.09`), bass → wide lanes ×7, treble → fine lanes ×23, masked off the subject ellipse anchored on `faceC + (0, 0.22)`. Zero in silence.
- Floor: ACES on output only; header gained Features / Upgraded / Ideas.

## Proof (SwiftShader minirender, 384 px)
**Guard exactness:** SRC = picture and stand-in, at the hit moment: max |new − HEAD| inside the face ellipse = 0.0 / 255. HEAD → new: ≈7 % of pixels move at rest (scan line, lamp unchanged), more during the scan and at the hit. nan 0, no validation errors over the 32-combo sweep; naga 30.0 valid; extraBuffer unused.

## Limits
The scan line is ambient once per segment, so the default look changes a little. Stills only, SwiftShader; motion and the real-GPU look of the fracture slide are external QA.
