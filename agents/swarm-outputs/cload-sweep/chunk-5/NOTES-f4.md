# NOTES f4 — chunk 5: gen-bioluminescent-mycelial-nexus, volumetric-rainbow-clouds

All renders at 256², the JSON defaults, mouse 0.5,0.5 and audio 0.3,0.2,0.1 unless stated. The nexus uses a black source; the clouds use SRC=img. Pixel figures are the share of pixels that differ by more than 4/255. The "read" figures compare NOFB=1 against normal feedback, at a 60 fps step (40 frames, tEnd 0.66) and a 10 fps step (40 frames, tEnd 4.0).

## gen-bioluminescent-mycelial-nexus (band (-71,-70], tag -70.5)

### Idea 7: luciferin afterglow (the C read)
- **State in A** (nothing else reads it): (held pulse emission E, hit distance t (999 on a miss), clock = time mod 8 s, -70.5).
- **Two loads:**
  - A same-texel `textureLoad` gives the frame clock and so the real dt.
  - On hits, this frame's hit point is reprojected into the previous camera (time − dt). The previous camera is analytic, the same path as `ro` and `ta`. The C texel there is loaded, with a same-surface gate: |stored t − distance to the previous camera| < 10%.
- **Hold:** E = max(E_now, E_prev·exp(−dt / 0.25 s)), in real time. Only the deficit is drawn, a teal add after ACES on writeTexture only. It is faded by fog.
- **The read alone:**

  | Audio | 60 fps step | 10 fps step |
  |---|---|---|
  | stock (treble 0.1) | 15.1%, meanL 0.192 → 0.195 | 6.0% |
  | loud treble (0.3,0.2,1) | 36.2% | 14.6% |

  It shows as teal tails filling the dark gaps behind each pulse front along the hyphae. There is faint stepping at reprojection seams on the nearest tube.

### Idea 8: drifting spore dust
- Two hashed screen layers, offset by the camera's own sway (`ro.xy`) and drifting slowly down.
- Each layer hangs at a depth (0.45 / 0.85 units), so a mote shows only in front of what the ray hit.
- Alone: 1.2% px. The first try was 0.2% because the motes were placed deeper than the near hits.

### Results

| Check | Result |
|---|---|
| HEAD vs NEW @40 | 7.1%, meanL 0.137 → 0.139 |
| N vs N−1 | HEAD 93.5% → NEW 93.8% (the camera flies, so everything moves) |
| Frame 1 vs HEAD | 0.0% |
| Magenta seed @3 (vs no seed) | 0.0% |
| Forged own-tag seed (2,1,0,−70.5) | 0.0% @3 and @10 (the depth gate rejects it) |
| T0=600, audio 1,1,1, mouse down | no NaN, meanL 0.466 → 0.504 (the afterglow under loud treble; bounded by the E clamp and gain < 1) |
| Slider sweep min → max | 86 / 96 / 85 / 92% px, no NaN |
| Timing, paired median (control) | 1.03 (1.10) at 256, 1.04 (1.13) at 384 |
| Gates | precommit ✅, naga-wasm ✅, dead sliders PASS, extraBuffer PASS; rg 2 |

## volumetric-rainbow-clouds (band (-72,-71], tag -71.5)

**Frame graph.**
- The header says "PASS 1 of 2 → prismatic-3d-compositor", but nothing chains it: no registry entry and no nextShader.
- HEAD wrote no dataTextureA. A now holds state, not colour: (held density D, clock, 0, -71.5).
- writeTexture (ACES display, alpha = 1 − exp(−τ)) and depth are unchanged.

### Idea 7: evaporation hysteresis (the C read)
- A same-texel `textureLoad`. The clouds are screen-anchored and drift a few px/s.
- D = max(D_now, D_prev·exp(−dt / 1.2 s)), in real time.
- The deficit becomes w = 1 − exp(−(D − D_now)/0.04). The display colour is mixed toward a pale haze by 0.3·w, so it is never brighter than the haze.
- **Rescues:**
  - τ 0.8 with a thin threshold was invisible at defaults (0.0%), because the density barely changes at Flow Speed 0.5.
  - τ 2 s with an additive add made hard white blobs at Flow Speed 2.
  - The soft mix form fixed both.
- **The read alone:**

  | Flow Speed | 60 fps step | 10 fps step |
  |---|---|---|
  | 0.5 (default) | 1.4% | 1.2% |
  | 2 | 17.6%, meanL 0.631 → 0.641 | 13.4% |

  The dark gaps close softly as they open and move, instead of snapping. A still frame would show nothing.

### Idea 8: cloud glory
- Coloured backscatter rings around the antisolar point, which is the mouse light mirrored through the frame centre.
- Weighted by the existing thin-cloud term and by Light Intensity. No fetches.
- This is the whole frame-1 diff: 3.1% px.

### Results

| Check | Result |
|---|---|
| HEAD vs NEW @40 | 3.8%, meanL 0.633 → 0.635 |
| N vs N−1 | HEAD 65.7% → NEW 64.6% |
| Frame 1 vs HEAD | 3.1% (glory only) |
| Magenta seed @3 (vs no seed) | 0.0% |
| Forged own-tag seed D=1 | 100% haze at frame 3, 55% by frame 10, decaying with τ 1.2 s (it is read as "cloud everywhere is evaporating"; only this shader writes that tag) |
| T0=600, audio 1,1,1, mouse down | no NaN, meanL 0.720 → 0.723 |
| Slider sweep min → max | 98 / 95 / 100 / 100% px, no NaN |
| Timing, paired median (control) | 0.88 (1.28) at 256, 0.91 (0.94) at 384; noisy, clearly under 1.3x |
| Gates | precommit ✅, naga-wasm ✅, dead sliders PASS, extraBuffer PASS; rg 1 |

## JSON
Each file gets one description sentence and `"temporal"` in features. Params are byte-exact.

## Open calls (HEAD behaviour, not fixed)
- volumetric-rainbow-clouds tone-maps twice (finalWithFog is ACES, then acesToneMap again) and washes toward white at defaults.
- volumetric-rainbow-clouds' header claims a pass 2 (prismatic-3d-compositor) that nothing chains.
- The evaporation read is weak at the default Flow Speed (0.5): about 1.3% px.
- The nexus afterglow scales with treble: in silence it shows nothing.
- The gates rewrote files under `reports/*`; they are left for the coordinator.
