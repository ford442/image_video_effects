# Notes: gen-tinsel-caustics re-upgrade (2026-12-20)

Card: `BRIEFS-tinsel-caustics.md`. Four ideas, no rescues. Saved params byte-exact (raw JSON `params` text identical to HEAD); JSON gained words in `description` only. No new params (only `zoom_params.xyzw`, all four saved): prism and afterglow ride the foil flash and treble sparkle gain, breeze rides Sway, caustic sweep rides audio.

## Kept verbatim
Swag curve, 3-layer twisted-strip garland with crinkle flash, icicles, `causticNet` base, flecks, relight of the picture, foil env mirror, pointer stir + click tug, ACES on emissive only (clamped to 8), semantic alpha, generated depth, bass swing / mids caustics / treble sparkle.

## A packing: CHANGED (as the card said it would be), with one deviation from the card
HEAD: A = display RGBA, never read back. Now: `A.rgb` = display colour (still not read back), `A.a = 2.0 + mem` with `mem` in 0..1; C is read back with an exact `textureLoad`, and only `prevA >= 1.99` is trusted (`prevMem = clamp(prevA − 2, 0, 1)`), otherwise memory is 0. The card proposed a plain `A.a = mem`; the sentinel was added so a foreign alpha left in A/C (a shader switch, or semantic alpha 1.0) is never read as a full-strength afterglow. Test: foreign C.a = 1.0 → output equals the no-memory render (meanL 0.169); valid C.a = 2.8 → 0.537. The generator stage owns a private A/B/C triple dropped on shader change, so this is belt and braces. `writeTexture` alpha stays semantic coverage; only the A copy carries the memory.

## Ideas in the diff
- 1 prismatic grating fringe (§12.9M grating equation sin θm = λ/d − sin θi, λ = 0.65 / 0.55 / 0.45 µm, Gaussian order weight `exp(−d²/0.012)`): `foilGrating(sinView, sinIn)`; view sine `0.55 + 0.22·sin(phase)` follows the strip twist; strip-edge weight `smoothstep(halfW·0.5, halfW, |f|)`, `pow(face, 2.5)`; icicle strands use the same grating. Emissive `+ tPrism·tCov·1.8·sparkle`. Chosen over Cauchy (91 files).
- 2 breeze front with pointer turbulence: `breeze(x, aspect, t)` 9 s period, `sin(π·phase)` envelope; icicle tips flutter `gust·(0.35 + swing)·0.01·sin(t·(7 + 3h) + h·τ + below·18)` plus pointer turbulence `|stir|·0.01·sin(t·11 + h2·τ + below·40)`; strips add the front to the twist phase scaled by Sway.
- 3 audio caustic focus sweep (§12.9K): band centre `(fract(t·0.06 + 0.06·mids)·1.4 − 0.2)·aspect` (bounded offset, never audio × time), width 0.14·aspect, gain `0.8·mids + 0.35·bass + 0.25·treble`; net exponent `mix(8, 4, body)` and ×(1 + 1.6·focus), flecks ×(1 + 1.2·focus). Zero in silence.
- 4 sparkle afterglow in A → C (§12.9K envelope in history): `mem = max(sparkNow, prevMem·0.93)`; the excess over the live spark is re-emitted in the foil colour (`afterglow = glowCol·max(mem − sparkNow, 0)·sparkle`). Fleck share 0.35.
- Floor: emissive clamped to [0, 8] before ACES.

## Proof (SwiftShader minirender, 384 px, t = 4)
HEAD meanL 0.144; new 0.159 at 60 fps-equivalent history (+10 %), 0.167 at 30 fps (+16 %) at the silent default — the afterglow has no delta-time uniform to normalise against, so its tail is frame-rate dependent. First pass was +43 %; gains cut (afterglow 1.8 → 1.0, fleck share 0.8 → 0.35, flutter 0.014 → 0.01, wavelength 28 → 18, sweep gains 2.0 → 1.6 / 1.5 → 1.2). ≈24–30 % of pixels move > 0.04. nan 0 across the 32-combo extremes sweep; naga 30.0 valid; extraBuffer unused.

## Limits
Afterglow persistence depends on frame rate (no dt uniform in the engine). Default look drifts modestly (grating fringes, breeze, afterglow are ambient). Stills only, SwiftShader; real-GPU look is external QA.
