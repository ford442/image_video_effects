# NOTES — fork f9 (chunk 3)

Harness copy: `agents/mr_render_f9.mjs` is mr_render plus `BINS=<Hz>`. It fills FFT bins [5..132] with a percussive beat envelope, exp(−15·t_since_beat), because the stock harness keeps the bins at zero.

## gen-bismuth-quantum-reef: DONE

**Brief change.** My first read was a swept-facet glint: last frame's normal, reprojected, used to integrate the specular over the tumble. I dropped it. Its isolated read was 0.0% at 60 fps and 0.2% at 10 fps, because the crystals turn about 0.003 rad/frame and the pow-32 lobe is wide. So it was not meaningful.

**Idea 4, THE READ: heat-tint quench.**
- Bismuth's rainbow is a heat-tint oxide.
- Heat sources:
  - the mouse gravity well, up to 0.95;
  - a per-crystal melt drip, about 1 s in 7 s, scaled by 1+2·bass.
- A heated face goes bare silver, then cools back through straw → bronze → purple → blue → zoning.
- History: heat is stored in A.w as −36 − heat (band (−37,−36]).
  - The hit is reprojected into last frame's dolly camera, assuming one 60 fps step.
  - One clamped textureLoad.
  - Accepted only if C.w is in band, |n|≈1, and dot(n, nPrev) > 0.97 (same facet).
  - heat = max(input, prev×0.95).
- No colour feedback.

**Idea 5: polished riser lips.** A thin bright line on each hopper riser, reusing Idea 1's stair profile. Stateless.

**A packing.** A.xyz is still the normal. A.w changed from a copy of depth to heat history; writeDepthTexture keeps depth. Nothing reads A (no chain).

**Results**

| check | result |
|---|---|
| read alone (NOFB), 60 fps step | 5.5% px >4/255 |
| read alone (NOFB), 10 fps step | 10.9% px >4/255 |
| read alone (NOFB), mouse down, 60 fps | 1.8% px >4/255 |
| HEAD vs NEW at defaults | 17.2% px >4/255, meanL 0.190 → 0.199 |
| HEAD vs NEW, mouse down | 28% px >4/255 |
| frame 1 HEAD vs NEW | 16.4%: drip input + lips; the read adds nothing on a zero C |
| SEEDC magenta, and SEEDC 0,0,1,−36.5, at f3 | identical to no seed (0.0%) |
| N-1 vs N | 15.2% (HEAD 10.6%): temper colours shift as faces cool; no alternation |
| T600, loud audio, mouse down | NaN 0, meanL 0.181 → 0.203, bounded |
| timing, paired median (copy control) | 0.94 (0.84) at 256²; 1.02 (0.96) at 384² |
| gates | precommit ✓, naga-wasm ✓, dead sliders PASS, extraBuffer PASS |

**Open calls**
- The decay (0.95/frame) and the reprojection assume 60 fps; frame-rate dependent.
- Mouse-well heat washes near crystals pale silver while held. That is by design: strain heat burns the film off.

## audio-reactive-pyramid: DONE

**Idea A, THE READ: sharpening release envelope (§12.9 I neighbourhood-clamped, motion-masked).**
- C = last display; one clamped textureLoad at the same pixel.
- Its added detail (C − original, clamped to this frame's display envelope) is held ×0.92 per frame, per channel, wherever it is the same sign as, and larger than, the detail added now.
- Motion mask: |luma(C − output)| over 0.04–0.08 drops the history.
- Tag: A.a = source alpha + 2; C.a > 1.5 means ours. writeTexture alpha is unchanged.
- Steady audio on a still photo gives HEAD's picture exactly (0.0%).

**Idea B: contrast-adaptive fine gain (CAS-style).** The gain is ×1.8 on soft or low-contrast edges and ×0.5 on already-crisp ones.

**Results**

| check | result |
|---|---|
| read alone, beats at 1.5 Hz, 60 fps, SRC=tex | f46 54.3% >1/255, 1.2% >4/255; f50 57.6% / 1.1%; gone by about f64 |
| read alone, SRC=img (soft image) | 38% >1/255, 0% >4/255 |
| CAS at defaults, HEAD vs NEW, SRC=tex | 8.1% >1/255, 0.3% >4/255 |
| CAS at defaults, SRC=img (few edges) | 0.4% >1/255 |
| SEEDC magenta and grey at f3 | 0.0% (rejected by the tag) |
| N-1 vs N, static, steady audio | 0.0% |
| T600, loud, beats, sliders max | NaN 0, meanL 0.401 → 0.401 |
| timing, paired median (copy control) | 1.05 (1.02) at 256²; 1.07 (1.03) at 384² |
| gates | precommit ✓, naga-wasm ✓, dead sliders PASS, extraBuffer PASS |

**Weak at defaults.** Both ideas are subtle. The enhancer is bounded by its anti-halo envelope and blend 0.7. The release shows only when the band energy falls, and the harness has no FFT bins (hence the harness copy).

**Open calls**
- ×0.92/frame is frame-rate dependent.
- The A.a tag (+2) is now a convention: a chain that read this shader's A.a would see alpha + 2. There is none.

## Gates (both files)
Precommit 2/2, naga-wasm ✓, dead sliders PASS, extraBuffer PASS. JSONs: one appended description sentence plus "temporal" in features. Params are byte-exact.
