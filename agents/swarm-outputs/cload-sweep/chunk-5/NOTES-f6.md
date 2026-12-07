# NOTES f6 — chunk 5: gen-quasicrystal-iridescence, quantum-foam-bilateral

All renders are 256², default params 0.5,0.5,0.5,0.5, mouse 0.5,0.5,0 and audio 0.3,0.2,0.1 unless stated. "px" means the share of pixels that differ by more than 4/255.

## gen-quasicrystal-iridescence (band (-75,-74], tag -74.5)

**Idea 5 — viscous film healing (the C read).**
- An exact same-texel `textureLoad(dataTextureC, coord, 0)`.
- **A = state, not colour:** (dimple D, clock = t mod 8 s, 0, −74.5). Nothing else reads A; writeTexture alpha and depth are unchanged.
- **Hold:** D = max(press now, D_prev·exp(−dt / 0.45 s)), in real time. History counts only when the tag is in band and dt ≤ 0.5 s.
- The held dimple keeps HEAD's ringing bump. Its healing part (held minus pressed now) thins the film by up to 85%, toward black film, and raises the film weight by up to 0.6 there. A drag therefore leaves a grey trough that climbs back through the interference colours, and a release fades instead of snapping.
- **Rescue:** the first version only extended HEAD's bump. It changed 0.1% px, because HEAD's bump itself is almost invisible (a 9-px Gaussian under a 25%-weight film). The thinning and the film-weight lift fixed it.

**Idea 6 — Fibonacci terrace steps (STM).**
- Two iso-levels of the density sum, qc = 0.30 and 0.30·φ, drawn as constant-width step edges using |qc − L| / |∇qc| (Idea 3's analytic gradient).
- Edges are lit on the lamp side and shadowed on the far side. No new taps.

**Measurements.**

| Check | Result |
|---|---|
| HEAD vs NEW @40 (10 fps step) | 11.5% px, meanL 0.507 → 0.507 (all Idea 6) |
| HEAD vs NEW, frame 1 | 13.1% (Idea 6) |
| Read isolated (NOFB vs FB), drag 0.2 → 0.8 uv | 5.4% at 60 fps, 1.1% at 10 fps |
| Read isolated, hold then release | 0.8% at 60 fps (0.26 s after release); 0.0% at 10 fps (1.6 s after release, healed, as designed in real time) |
| Read isolated, pointer up | 0.0% |
| N vs N−1 @60 fps | HEAD 20.7% → NEW 21.2% (slow rotation plus HEAD's per-frame hash noise); no strobe |
| Seeds: magenta, warm, in-band with stale clock | 0.0% vs no seed at frames 3 and 10 |
| Seed: forged in-band with matching clock (D = 1) | black film everywhere at frame 3 (100%), 49.7% at frame 10, 0.0% at frame 20; decays, never latches |
| T0 = 600, audio 1,1,1, mouse down | NaN 0, meanL 0.527 → 0.528 |
| Sliders min → max | 99.4 / 99.4 / 97.6 / 4.7% (p4 = Projection Angle maps to 0..2π, so its endpoints are identical, HEAD); no NaN |
| Timing (paired median, HEAD-copy control) | 1.09 (0.75) at 256, 1.03 (0.82) at 384. The box was loaded; the coordinator re-times. |
| Gates | precommit, naga-wasm, dead sliders and extraBuffer all PASS |

**Open calls (HEAD, not fixed).**
- Generative mode flips y, so HEAD's gravity drainage ("thin at the top", uv.y = 0) is thin at the bottom on screen.
- p4's endpoints are identical: the angle wraps at 2π.
- `hash12(uv·12 + t·0.1)` is per-frame white noise in the film thickness (turbulence), so the film sparkles every frame.
- The read only shows when the pointer is pressed or dragged. That is HEAD's interaction.

## quantum-foam-bilateral (band (-76,-75], tag -75 − 0.99·clock)

**Idea 3 — temporal bilateral tap (the C read, §12.9 I range-gated).**
- An exact same-texel `textureLoad`.
- Last frame's display output is one more bilateral tap. Its weight is HEAD's range kernel (σ 0.185, applied in display space after ACES) × 0.9·exp(−dt / 0.12 s).
- out = (cur + w·prev) / (1 + w). This is a convex combination with w ≤ 0.9, so it is bounded.
- **A packing:** A.rgb = shown colour (the history); A.a = −75 − 0.99·fract(t/8) (tag plus clock). writeTexture keeps HEAD's alpha (edge confidence).
- **Why it is native:** HEAD re-rolls the whole foam every frame (every fbm octave and the Voronoi seeds hash `time`), so N vs N−1 is 96.6% px on a still photo. Video bilateral denoising extends the kernel along time. The photo does not change, so it stays sharp. The moving-disc test shows no ghost: the disc's edge fails the range kernel.

**Idea 4 — Casimir dimming in narrow foam necks.** Where cell.x + cell.y is small (a squeezed cell), the foam layer darkens by up to 25%.

**Measurements.**

| Check | Result |
|---|---|
| Read isolated (NOFB vs FB), mean frame-to-frame change | 60 fps: 78.0% px, meanAbs 0.017, meanL flat. Frame-to-frame change 0.056 → 0.029 (N vs N−1 98.1% → 87.0%). 10 fps: 57.4%, change 0.053 → 0.038 (96.6% → 93.1%). |
| Casimir alone (NOFB vs HEAD) | 4.9% px, meanL 0.519 → 0.517 |
| HEAD vs NEW | 78.5% @60 fps, 59.0% @10 fps (the calmer grain); meanL 0.519 → 0.518 |
| Moving white disc (fork f4's harness, DISC) | disc sharp, no trailing ghost; disc-band meanL 0.540 / 0.540 (NOFB / FB) |
| Frame 1, zero C | 4.2% vs HEAD (Casimir only) |
| Seeds: magenta, warm, in-band magenta with stale or matching clock | 0.0% vs no seed at frames 3 and 10 (range-gated) |
| T0 = 600, audio 1,1,1, mouse down | NaN 0, meanL 0.519 → 0.518 |
| Sliders min → max | 95.0 / 94.1 / 96.6 / 99.3%; no NaN |
| Timing (paired median, HEAD-copy control) | 0.93 (0.76) at 256, 0.97 (0.94) at 384. Noisy; the coordinator re-times. |
| Gates | precommit, naga-wasm, dead sliders and extraBuffer all PASS |

**Open calls (HEAD, not fixed).**
- The foam is temporally incoherent white noise: `hash3(…, time)` in fbm and in the Voronoi seeds. The read calms it but does not make it coherent.
- The A history includes the tap, so the filter is recursive (IIR). The range kernel bounds it, and moving content is rejected.
- The tap weight is per pixel, so on frame-rate changes the calming strength follows real time, but the noise statistics are per frame by nature (10 fps calms less).

**JSON.** One description sentence each, plus `"temporal"` in features; params are byte-exact.
