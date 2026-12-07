# NOTES — fork f3 (chunk 3)

## hybrid-spectral-decomposed (advanced-hybrid, image input, defaults 0.4,0.5,0.3,0.3): DONE

**Idea 8, THE READ: spectral-flux onsets.**
- **The read.** `textureLoad(dataTextureC, clamp(id), 0)` returns last frame's band field: A = signed DoG band lumas, raw data and never colour.
- **The flux.** It is the half-wave-rectified rise of |midLow|, |midHigh|, |high| minus a 0.006 floor. Each band flares in its own palette tint, gains 8 / 10 / (12 + 6·treble), capped at 0.9, added before ACES like the existing band gains.
- **Gates.**
  - One frame only, with no loop, so it cannot run away.
  - A zero C (all four channels exactly 0) is skipped.
- **Motion-masked by construction.** On a still photo it changes 0.0% of pixels, so the photo stays sharp.
- **Moving-source test.** I used `agents/mr_render_f3.mjs`: a copy of the c2f10 harness plus MOVE, a textured dark disc sliding at 0.006 uv per frame.
  - With the read isolated (NOFB vs normal), the leading and trailing rims of the moving disc flare.
  - 60 fps step: 1.0% px > 4/255. 10 fps step: 1.0%. No streaks, no stepped copies.

**Idea 9: subband quantisation.**
- The three re-added detail bands are dead-zone quantised (step 0.022, rounding offset 0.3). Faint texture drops out and edges come back stepped.
- The base, A and the flux keep the exact bands.
- At defaults HEAD vs NEW is 4.2% px > 4/255 on SRC=img and 22.9% on SRC=tex (speckle cleaned).
- I first tried posterised sort runs. That moved 0.0% because runs are almost always 1 step on photos, so I dropped it before finishing.

**Checks.**
- **Zero-C frame 1:** identical to the isolated render (0.0%).
- **Magenta seed:** a 4.6% px flare at f1 only. f3 matches the unseeded render (0.0%).
- **Band-like seed (0.5, 0.05, −0.05, 0.05):** 1.0% at f1, 0.0% at f3.
- **T0 = 600, audio (1,1,1), mouse down:** nan 0. meanL 0.667 vs HEAD 0.667.
- **Packing:** A is unchanged. The header `A packing:` line now records that C is read as the band field.

## gen-prismatic-quantum-glass-chrysalis-engine (generative, defaults 1.5,1.0,0.5,0.2): DONE

**Idea 10, THE READ: cooling glass afterglow (§12.9 I per-channel lag).**
- **Heat.** heat = spark (junction × blink) + 0.5 × fissure, clamped to [0, 1].
- **Storage.**
  - A.a = −24 − heat (band (−25, −24]).
  - A.rgb = the glow-free display colour.
  - writeTexture shows the glow and keeps HEAD's alpha.
- **Reprojection.** The hit's chrysalis-space point is run back through chrysalisSpace at time − 1/60 (inverse yz turn, then inverse xy turn) and projected through the camera. C is read at that clamped pixel.
- **Surface gate.** A luma-ratio gate of 1.2–1.6 compares the clean colours.
- **Cooling.** heatNow = max(heatHere, 0.82 · heatPrev · sameSurf). The glow is mixed in display space toward a cooling ramp (deep red → amber → white by heat), weight min(1.5 × (heatNow − heatHere), 0.85).
- **Read isolated (NOFB):**
  - 60 fps: 3.1% px > 4/255, soft warm patches behind the fissure and sparks.
  - 10 fps: 11.8%. The reprojection is off by 6× there, so it shows as fine amber ember dashes, not blocks. meanL −0.006.

**Idea 11: dorsal heartbeat with reversal.**
- A pink haemolymph pulse train runs along the +y midline inside the windows. It tints the glass rather than adding to it, because white glass clips under ACES.
- The direction flips every 6 s, and the amplitude pauses at each flip.
- Alone (HEAD vs NEW with NOFB): 1.4% px > 4/255, on the dorsal facets.

**Checks.**
- **Zero-C frame 1:** 0.0%.
- **Magenta seed:** f1 and f3 both 0.0%, so it is rejected by the key.
- **Same-key seed (1, 0.5, 0.1, −24.9):** 61% at f3, decaying ×0.82 per frame. This is an artificial case: the band is unique to this shader.
- **T0 = 600, loud audio, mouse down:** nan 0. meanL 0.486 vs HEAD 0.495 (the glow mixes toward amber).

## Gates (both files)
- precommit 2/2, naga-wasm PASS, dead sliders AUDIT PASS, extraBuffer AUDIT PASS.
- Saved params untouched. Each JSON gets one appended description sentence plus `"temporal"`.

## Timing
Paired median, interleaved. The box is heavily contended: the HEAD-copy control reads 0.85–1.23.
- **hybrid-spectral-decomposed:** 256: 0.94 (copy 1.22). 384: 0.99 and 0.95 (copies 0.85 and 1.12). One noisy 384 run read 1.80 and did not reproduce.
- **chrysalis:** 256: 1.10 (copy 1.23). 384: 0.82 (copy 1.07).
- Both are within noise of HEAD. The coordinator should re-time.

## Open calls (not fixed)
- **chrysalis reprojection assumes one 60 fps step.** At low fps the glow lands slightly beside the source as ember dashes. This is frame-rate-dependent like every per-frame decay.
- **hybrid: per-row `hash12(…, time·0.5)` makes bandEnergy shimmer every frame.** This is HEAD behaviour: N−1 vs N on a still photo already moves about 78% px > 1/255.
