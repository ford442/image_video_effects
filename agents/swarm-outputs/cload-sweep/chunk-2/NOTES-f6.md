# NOTES — fork f6 (opus/cload-sweep-2)

All renders use `agents/mr_render.mjs` with the JSON default params. Judged at a 60 fps step (40 frames, tEnd 0.66).
"Read alone" = the same NEW file with `NOFB=1` (C stays zero) vs normal. Timing = `agents/mr_ab_sweep.mjs` with paired
medians on a shared, noisy 4-core box.

## gen-celestial-nanite-swarm-nebula (params 0.5,0.3,0.2,0.7; audio 0.3,0.2,0.1; T0=2.0; 128² because it costs ~0.8 s per frame at 128²)
- Idea 12 sync-flash afterimage (THE READ): same-pixel `textureLoad(dataTextureC, clamp(coord, 0, res-1), 0)` (static
  camera). It is a falling-edge-only per-channel lag in display space after ACES:
  `disp = mix(disp, max(C, disp), (0.60, 0.82, 0.92) * w)`, where
  `w = smoothstep(0.004, 0.03, prevL-nowL) * (1 - smoothstep(0.03, 0.06, prevL-nowL)) * smoothstep(-0.02, 0.06, C.b-C.r)`.
  The output stays between now and max(C, now), so it never darkens and has gain < 1. A static frame (C == now) is untouched.
  Changed from the brief: the brief's max(now, C·k) hold measured **0 % px**, because the flash falls slower per frame at 60 fps
  than any k < 1. Its hue gate also passed about 95 % of the pale bluish nebula, so it was not specific to the flashes.
- Idea 13 beacon-star occultation: a hot disc and halo along the existing `beaconDir`, scaled by the march's transmittance
  `trans`. Bass brightens it.
- Results:
  - HEAD vs NEW: 0.7 % px (that is the beacon alone, because zero C adds nothing).
  - Read alone: **6.8 % px > 1/255, 2.5 % > 4/255**. This is a subtle effect, on the edges where a flash is fading.
  - meanL 0.727 → 0.728.
  - N vs N−1: NEW 62.6 % / 9.8 %, read-less 61.8 % / 10.5 %. No strobe added.
- Foreign C:
  - Magenta seed `1,0,1,1`: 0.0 % at frames 1, 3 and 8.
  - Same-hue seed `0.6,0.9,1,1`: f1 92.7 % (one frame is allowed), f3 9.9 %, f8 0.5 %. Before the lead gate was tightened
    from 0.2..0.4 to 0.03..0.06, f8 was 75.9 %. That gate fixed it.
- T0=600 with loud audio 1,1,1: no NaN, meanL 0.705.
- Timing at 128² (8 rounds × 4 frames): NEW/HEAD paired-median **0.98** (copy control 0.94).
- Rescues: none. The HEAD render is clean (nan 0).

## gen-quantum-mycelium (params 1.5,0.8,2,0.5; audio 0.3,0.2,0.1; T0=3.0; 128²)
- RESCUES (§3b). Each one was proven on HEAD, and **the default picture changes**:
  - R1 fbm: HEAD summed raw `hash33(p)` per octave, which is white noise. The Growth Chaos domain warp therefore scattered
    every ray, and the frame was speckle from the day the file was created; no earlier version worked.
    Replaced with a 3-octave smooth sine fbm.
  - R2 camera bubble: the camera flies at 2 u/s into the folded lattice. At t ≈ 3.2, 4.6, 8, 10 and 15, HEAD is inside the
    threads: a flat frame (HEAD at T0=3: meanL 0.22, stdL 0.048). Fixed by `d = max(d, 0.9 - length(p - ro))`.
  - After R1 + R2, every sampled time from t = 1 to 15 is coherent (stdL 0.19–0.23).
  - Rescue vs HEAD: 99.8–100 % px. meanL is 0.517 → 0.486 at T0 = 2.5, and 0.22 → 0.42 at T0 = 3, where HEAD is the flat frame.
  - **Cost of the rescues: about 2.0x HEAD.** HEAD's broken rays end almost at once; the coherent geometry needs real march
    steps. 2 octaves instead of 3 is still 1.79x, so the extra cost is in the march, not in the fbm.
    Upgrade over the rescue alone: 1.00 (paired median; nuclei-less 1.03). The coordinator should decide whether the
    rescue's cost is acceptable, or ask for a cheaper rescue.
- Idea 11 luciferin afterglow (THE READ): the C fetch is camera-reprojected.
  - `v = rd*t + (0,0,-2/60)`, `uvPrev = v.xy/v.z`, then pix → clamp → `textureLoad(dataTextureC, pc, 0)`. Hits only.
  - Gate: `smoothstep(0.03, 0.12, C.g - max(C.r, 0.85*C.b))`. Hold: `min(C·(0.80, 0.94, 0.90), now·1.8 + 0.04)`, combined
    with `max(now, held·gate)`.
  - Read alone: **10.8 % px > 1/255 (10.4 % > 4/255)**, meanL 0.418 → 0.431.
  - First tuning (gate 0.08..0.25, k 0.93) gave 0.0–0.4 %. The gate fraction multiplied the hold down below "now".
  - Caveat: the stripes alias at 128², and per-pixel motion is dominated by that aliasing. Reprojection error (0.108) is
    no better than a same-pixel fetch (0.099). The glow sticks to the cyan crystals and flesh; a little vertical combing
    is visible at the top centre, where motion is fastest.
- Idea 12 dikaryon nuclei: two Gaussian dots against opposite flanks of the wall (±0.55·radius), drifting along each
  compartment, violet, weighted by SSS, brighter in the lit compartment. They cover 4.2 % px > 1/255 and read as
  discrete pairs. The first version used a radial falloff, which washed 32 % of the surface, so it was replaced.
- Foreign C:
  - Magenta seed `0.9,0.1,0.9,1`: 0.0 % at frames 1, 3 and 8.
  - Same-hue green seed `0.2,0.9,0.5,1`: f1 86 % (one frame is allowed), f3 30.7 %, f8 0.4 %.
- N vs N−1: NEW 97.9 % / 91.9 %, meanAbs 0.141. Read-less 97.6 % / 90.7 %, meanAbs 0.151. The scene is inherently busy, and
  the read adds no strobe.
- T0=600 with loud audio: no NaN, meanL 0.432.
- Timing (256², 8×4):
  - NEW/HEAD **1.98** (copy control 1.00). All of it is the rescue: NEW vs rescue-only is 1.00.

## Gates (both files)
- `rg -c 'textureLoad\(dataTextureC'`: 1 each.
- precommit: PASS. naga-wasm: PASS. dead sliders: AUDIT PASS. extrabuffer: AUDIT PASS.
- These gates rewrote reports/*. I left them for the coordinator.
- JSON: one description sentence plus `temporal` in features, for each file.

## Open calls (not fixed)
- Both reads are per-frame lags, so they depend on frame rate. Mycelium's reprojection also assumes about 60 fps.
- Depth uses near = 1 in both files (HEAD convention), which is inverted from the app's depth 0 = near.
- Nanite: HEAD drives the Wind Speed slider as time·slider, so moving it makes the picture jump.
- Mycelium: time·Pulse Speed in the pulse and step phases jumps when the slider moves. The septa alias at low resolution.
