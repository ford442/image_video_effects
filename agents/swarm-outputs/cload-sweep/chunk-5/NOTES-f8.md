# NOTES f8 — chunk 5: vortex-prism, scanline-sorting

All renders are 256², SRC=img, JSON defaults, mouse 0.5,0.5, audio 0.3,0.2,0.1, unless stated. "Read" means the NEW file with NOFB=1 vs normal feedback (isolates the C read). Pixel figures are px > 4/255.

## vortex-prism (band (-79,-78])

**Idea 6, THE READ: vortex inertia.**
- A = state: (eye centre xy, held twist, A.a = -78 - 0.99·fract(t/8), a tag with the frame clock in its fraction).
- `textureLoad(dataTextureC, (0,0), 0)`. The state is uniform, so every texel reads texel (0,0).
  - Rescue for cost: the per-texel load measured 1.26–1.40x at 384²; the single texel brings it to 0.97x.
- The eye eases to the pointer with τ 0.15 s. The twist spins up toward the bass-driven target with τ 0.12 s and spins down with τ 0.45 s. Real time.
- Snap to target when: the tag is out of band, dt > 0.5 s, |twist| > 13, or the centre is outside [-0.5, 1.5].
- No colour is reused.

**Idea 7: dimple caustic ring.**
- Bed irradiance = area Jacobian of the dimple map r' = r(1 − 0.16f), clamped to [0.75, 1.35], blended at 0.6.
- The first version used 1/Jacobian, which brightened the eye. That is physically wrong (a concave dimple diverges light) and was flipped.
- Now the eye dims. The wall ring is faint because f + r·f' is only slightly negative on the Rankine 1/r wall.

**Measurements.**

| Check | Result |
|---|---|
| HEAD vs NEW (f40, still pointer) | 42.6% px (meanL 0.525 → 0.515), all from Idea 7; the read is 0.0% with a still pointer |
| Read, pointer moving 0.3,0.4 → 0.7,0.6 | 95.8% at 60 fps (0.6 uv/s), 63.3% at 10 fps (0.1 uv/s) |
| Read on a bass beat (harness copy f2 BEAT, bass 1) | 77.3% at 60 fps, 77.2% at 10 fps |
| Frame N vs N−1 | 0.0% (HEAD 0.0%) |
| Zero C at frame 1 | equals the target; HEAD vs NEW at f1 equals f40 (no fade-in) |
| Seeds at f1 and f3 (magenta, a forged in-band seed with a stale clock, grey a=0) | 0.0% |
| T0=600, audio 1,1,1, mouse down | NaN 0, meanL 0.527 → 0.518 |
| Slider sweep (each min → max) | 99.6 / 87.5 / 100 / 99.2% px, no NaN; dead-slider gate PASS |
| Timing (paired median, 12 rounds; HEAD-copy control in brackets) | 1.12 (1.13) at 256, 0.97 (0.98) at 384 |
| Gates | precommit, naga-wasm, dead sliders and extrabuffer all PASS |

The whole swirl is displaced by the lagging eye, which is why the read moves almost every pixel. It is a geometric lag, not a colour smear.

## scanline-sorting (band (-80,-79])

**Idea 6, THE READ: sort relax-back wake.**
- A = (held band coverage B, clock, 0, -79.5). B = max(band_t, B_prev·exp(−dt/0.6 s)), and the wake is the deficit B − band_t.
- Exact same-texel `textureLoad` (clamped).
- Tiles the wake reaches join the vote (bit 1 of the tile flags), so the bitonic sort runs there.
- Rescue in my own work: HEAD tone-maps only band tiles, and outputs inactive tiles raw. My first version activated wake tiles through the full band path, which applied ACES and the band effects: a pale tile-edged wash, meanL +0.038. Wake-only tiles now output HEAD's inactive picture mixed with the sorted run, with no tone map.
- τ went from 0.22 to 0.6 s. At Auto Speed 0.5 (0.22 uv/s) the band takes 0.45 s to pass a pixel, so 0.22 s left almost no deficit.

**Idea 7: CCD charge bloom along the run.**
- Sorted neighbours lane ± 1 above luma 0.6 spill 1.5·excess into the texel, inside the band only. Shared-tile reads; no taps.

**Measurements.**

| Check | Result |
|---|---|
| HEAD vs NEW (defaults, still band) | 0.9% px (meanL 0.426 → 0.427, Idea 7); SRC=tex 2.6% |
| Read, still band | 0.0% (a still photo stays HEAD) |
| Read, pointer at 0.6 uv/s, 60 fps | 6.6% |
| Read, pointer at 0.1 uv/s | 0.4% at 60 fps, 0.3% at 10 fps |
| Read, Auto Speed 0.5 | 0.6% at 60 fps (0.66 s of crawl), 3.8% at 10 fps |
| Frame N vs N−1 | 0.0% |
| Seeds at f1 and f3 (magenta, in-band with a stale clock, grey a=1) | 0.0% |
| T0=600, loud, mouse down | NaN 0, meanL 0.450 → 0.451; with Auto Speed 0.7 meanL 0.456 |
| Sliders | 11.7 / 41.7 / 37.3 / 32.0% px, no NaN; dead sliders PASS |
| Timing (paired median, 10 rounds; HEAD-copy control in brackets) | 1.08 (1.12) at 256, 1.12 (1.04) at 384 |
| Gates | all four PASS |

The wake shows as striped, partly sorted residue trailing the band through bright areas, fading over about 1 s.

## Open calls (not fixed)
- **The read is weak on smooth sources.** scanline-sorting's read, and HEAD's own sort, show mostly on bright, textured areas. The vortex read needs pointer motion or a varying bass to show.
- **Pre-existing in HEAD:** scanline-sorting tone-maps band tiles and passes non-band tiles through raw, so 16-px tiles near the band change tone.
- **Pre-existing in HEAD:** vortex-prism treats mouse (0,0) as "no pointer".
