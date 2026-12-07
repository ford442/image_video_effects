# NOTES — chunk 10, fork f9

Harness: SRC=img, 256², defaults, mouse 0.5,0.5, audio 0.3,0.2,0.1 unless stated. Scratch output is in `<S>/c10f9/`.

## parallax-glow-compositor (tag band (-181,-180])

**C read.** Idea 4, bloom afterglow.
- Read: `textureLoad(dataTextureC, gid.xy, 0)`, same pixel.
- A = (held bloom light, ACES display 0..1; a = −180 − 0.99·fract(t/8)).
- Accepted only when the tag is in band and the real-time dt ≤ 0.5 s. Decay is exp(−dt/0.2).
- Only the deficit (held − now) is drawn: screened ×0.8 onto the ACES display, on writeTexture only. Alpha and depth are unchanged.
- There is no feedback path: the drawn deficit never re-enters A.

**Idea 5: radial zoom-streak bloom.** The 8 existing taps are stretched along the radius from the zoom centre, ×(1 + 2.5|v|). No new fetches.

**Rejected idea.** The planned aperture ghosts were dropped: flare-ghosts is SATURATED.

**HEAD vs NEW (static).**
- 24.1 % px > 1/255, 0.5 % > 4/255.
- meanL 0.398 → 0.398. This difference is the streak alone; the static deficit is 0.

**Read isolation** (NEW vs NOFB, MOVE=0.3 moving source):
- 60 fps step: 22.5 % / 5.3 % px.
- 10 fps step: 19.1 % / 4.4 %.
- Smooth crescent trail behind moving highlights; no stepped copies (`pg-cmp.png`).

**Frame N vs N−1 (static):** 0 px. No smear.

**Pointer path with the source still:** < 1/255. The streak-axis change is too small to leave a deficit.

**C seeds** (zero, 1,0,1,1, warm, own band with stale clock, neighbour bands): frame 1 and the 0.5 s frame are both identical to zero-C.

**T0=600, loud 1,1,1, 120 frames:**
- NaN 0.
- Identical to NOFB, because the source is static.

**Slider sweep:** 6 corners, NaN 0.

**Timing** (paired median, NEW/HEAD at 256): 1.18; copy control 0.99. Noisy, under 1.3x.

## kintsugi-repair (tag −181.5, band (-182,-181])

**C read.** Idea 5, cooling molten-gold runner trail.
- Read: `textureLoad(dataTextureC, global_id.xy, 0)`.
- A = (held runner light in the halo, settled interaction, clock fract(t/8)·8, tag −181.5).
- Accepted when |a + 181.5| < 0.25 and dt ≤ 0.5. Decay is exp(−dt/0.12).
- The deficit is screened ×0.7 in the tint (1, 0.42, 0.12) after ACES. The previous value is also masked by `halo`, so stale or foreign C can only show on seams.

**Idea 6: shard settle lag.**
- `interaction` is a first-order lag of the pointer field (τ 0.25 s) from the same read.
- It feeds shift, halo and alpha.
- A resting pointer converges to HEAD.

**A semantics.** A was HEAD's display mirror, which nothing reads. It is now state.

**HEAD vs NEW:** 8.7 % > 1/255, 3.6 % > 4/255, meanL 0.523 → 0.524.

**Read isolation (NEW vs NOFB):**
- Defaults at 10 fps: 11.4 % / 3.9 %.
- Defaults at 60 fps: 19.0 % / 9.1 %.
- Held pointer path: 26.3 % / 14.1 %.
- The trail sits on seams only (`kr-cmp.png`).

**Frame N vs N−1:** 51.7 % / 34.5 % vs HEAD's own 48.5 % / 32.9 %. The runners animate in HEAD too, so the change is not a strobe.

**C seeds:**
- Zero, magenta, warm, a stale own-tag clock and a neighbour band all match zero-C at frame 1 and at 0.5 s.
- An own-tag seed with the clock matched (1,1,0,−181.5 at t≈0) is accepted by design (it is our own format). It shows as an orange seam glow plus the settle offset, and decays: frame 3 is 23.6 % > 4/255, and at 0.5 s 1.7 % > 4/255, meanL +0.003.

**T0=600, loud 1,1,1, held pointer:** NaN 0, meanL 0.552 → 0.555 vs NOFB. Bounded.

**Slider sweep:** 6 corners, NaN 0.

**Timing** (paired median, NEW/HEAD):
- 256: 1.27, with copy control 1.17.
- 384: 1.12, with copy control 1.01.

## Gates

All four pass for both files: precommit gate, naga-wasm, dead sliders, extrabuffer.

## Open calls

- **pg afterglow at defaults on a still image is 0 by design.** It needs moving content (the upstream zoom) or a bass release.
- **kr matched-clock own-tag stale state** is accepted, roughly once in 16 re-entries. It decays within about 0.3 s.
