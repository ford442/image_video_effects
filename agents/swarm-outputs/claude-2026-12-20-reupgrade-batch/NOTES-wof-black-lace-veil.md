# Notes: gen-wof-black-lace-veil re-upgrade (2026-12-20)

Card: `BRIEFS-wof-black-lace-veil.md`. Three ideas, no rescues. Saved params byte-exact (raw JSON `params` text identical to HEAD); JSON gained words in `description` only. No new params (only `zoom_params.xyzw`, all four saved): rim rides Lace opacity and the existing drop envelope, ripples ride clicks / held pointer, gel rides audio.

## Kept verbatim
`_wof.wgsl` face guard (Face Radius default 0 = off, parked in A texel (0,0), lace trim around the opening, clicks stop sending gusts while on), segment drop envelope (gust at 0.7 of each 10 s, click gust, hem lift), `veilLace` layers, sway / pleat / gust / pointer brush, hem and picots, lace shadow on the footage, ACES on the added light only (clamped to 8), procedural stand-in portrait. A packing unchanged: display RGBA, texel (0,0) = (0, 0, face centre).

## Ideas in the diff
- 1 backlight laser rim along the filaments: `rimEdge = clamp(lace.x − shadowLace, 0, 1)` (two samples of the same pattern a few pixels apart — a rim for free, no extra lace evaluation); a slow tilted cyan sheet beam (`beamAng = 0.55 + 0.35·sin(t·0.29)`, width `0.09 + 0.1·gustAmt`) plus a flare along the gust front `exp(−flareY²)·gustAmt`; `rimLight = beamCol·rimEdge·(0.5·beam + 1.4·flare)·(0.5 + 0.5·laceAmt)`.
- 2 silk tension ripples: click ring from `dropLastHit()` → `ring = (lastHit.xy, age, dropEnvelope(age, 0.02, 1.4))`, a damped travelling cosine ring added to the fold height in `veilDrape(…, ring, aspect)` (3 call sites updated); held pointer pulls radial creases `cos(atan2·9)`. Both are off while the face guard is on.
- 3 crimson / cyan stage-gel bleed on bass: `bassHit = smoothstep(0.25, 0.75, bass)`, `gel = mix(VEIL_CRIMSON, cyan, side)`, `gelWash = gel·bassHit·insideVeil·(1 − shadowLace)·0.13·(0.5 + 0.5·laceAmt)` (lace as gobo: the wash falls through the holes), sheen tint mixes toward the gel. Gain cut 0.35 → 0.13 after the first render moved 85 % of pixels at bass 0.95.
- Floor: emissive `sheen + glint + rimLight + gelWash` clamped to [0, 8] before ACES.

## Proof (SwiftShader minirender, 384 px, t = 4, guard off unless stated)
HEAD meanL 0.050 → 0.056 silent default, ≈3.4 % of pixels move > 0.04. Bass 0.95: 0.051 → 0.101 (was 0.211 before the gain cut); bass 0.5: +43 %. **Guard exactness:** guard on, loud audio, click: max |new − HEAD| inside the face ellipse = 0.0 / 255. nan 0, no validation errors over the 32-combo sweep; naga 30.0 valid; extraBuffer unused.

## Limits
Rim and beam are ambient (a modest default-look change); ripples and gel are zero at rest / silence. Stills only, SwiftShader; real-GPU look is external QA.
