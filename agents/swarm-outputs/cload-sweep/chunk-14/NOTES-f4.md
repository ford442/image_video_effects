# NOTES — chunk 14, fork f4

## venetian-blinds — band (-251,-250]

### Ideas
- **C read — Idea 4: ladder cascade.**
  - State: column x=0 of A holds, per row, the held openness of that row's slat (`.r`) and a clock tag (`.a` = −250 − 0.99·fract(t/8)).
  - Read: `textureLoad(dataTextureC, vec2(0, coord.y), 0)`, one texel per row. All threads in a row compute the identical update, so it is deterministic.
  - Update: a real-time first-order lag toward HEAD's openness target. τ = 0.05 s for the top slat rising to 0.45 s for the bottom one.
  - Validity: only applied if the tag is in band and 0 < dt ≤ 0.5 s. Otherwise it snaps to the target, so there is no fade-in and no latch.
  - Bounds: a convex mix clamped to 0..1, so it cannot run away.
  - What it drives: slat geometry, tilt view, alpha and depth. No colour is ever mixed.
  - The rest of A stays ACES display RGBA (HEAD alpha); depth semantics are unchanged.
- **Idea 5: tilt shading.** `light *= 1 − 0.22·tilt·normY`: the slat face lit by its own (held) tilt.
  - At defaults (bass 0.3 → openness 0.605): 29.0 % px >1/255, 0.0 % >4/255, meanAbs 0.0028. Gentle.
  - At openness exactly 0.5 the effect is neutral.
- Ledger: the "(overlay) spring" row is SATURATED. This is not a spring: it is a first-order per-slat lag native to the ladder mechanism.

### Measurements
| Check | Result |
|---|---|
| HEAD vs NEW, defaults, frame 40 | 29.0 % >1/255, 0.0 % >4/255; meanL 0.590 → 0.590 (only the tilt shading) |
| Frame 40 vs 39, defaults | 0.0 % (still pointer, constant audio → state = target) |
| Read alone (NOFB vs normal), pointer Y path, 60 fps step (tEnd 0.66) | 83.0 % >1/255, 60.5 % >4/255, meanAbs 0.074 |
| Read alone, pointer Y path, 10 fps step (tEnd 4.0) | 40.6 % / 14.6 % |
| Read alone, BEAT=2 copy (mr_render_c9f2), audio 1,0.5,0.2, tEnd 0.66 | 57.6 % / 25.4 % |
| Read alone, BEAT=2 copy, tEnd 4.0 | 84.0 % / 59.8 % |
| Stock harness with a still pointer | 0 % (motion/beat-only read, as for chunk 7) |
| Zero-C frame 1 vs HEAD | Identical apart from tilt shading (same 29.0 % / 0.0 %) |
| SEEDC frame 3 vs unseeded (1,0,1,1 / in-band 0.6,…,−250.5 / 0.9,0,0,−250.1) | 0.0 % for all three |
| T0=600 with audio 1,1,1, still and down-pointer sweep | nan 0, meanL 0.54 / 0.51 (bounded) |
| HEAD determinism (two runs) | 0.0 %; extraBuffer unused, so no rescue |
| Slider p1 / p2 / p3, 0 → 1 | 87.7 / 96.9 / 58.1 % px >4/255 |
| Slider p4, 0 → 1 | 0 % (identical endpoints: fract(y + 1)); 0 → 0.5 moves 99.8 % |
| Timing, 256² (paired median, noisy load 4–6) | 1.29 at 10 rounds, 1.17 at 16 rounds; control 1.03 / 0.98 |
| Timing, 384² | 1.15; control 0.94 |
| Gates | precommit OK, naga-wasm OK, dead-slider AUDIT PASS, extrabuffer AUDIT PASS |

The montage (`<S>/c14f4/panel2.png`) shows clean cascading slat widths with no smear and no stepping artefacts.

### Open calls (not fixed)
- Phase Shift endpoints coincide (a full slat period), as in HEAD.
- The glint uses `time*2`: fine.
