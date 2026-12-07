# NOTES f8 — chunk 6: neon-edge-glow, electric-contours

All renders: 256², SRC=img, JSON defaults, mouse 0.5,0.5,0, audio 0.3,0.2,0.1, unless noted. Pixel figures are px > 4/255.

## neon-edge-glow (band (-99,-98], tag -98.5)

**Idea 5, striation afterglow (THE READ).**
- An exact same-texel `textureLoad(dataTextureC, gid, 0)`.
- Excitation X = edgeMask × striBand: the travelling positive-column bands of Idea 2. H = max(X, H_prev · exp(−dt/0.4 s)), in real time from the clock in A.g. History counts only for a tag in band with dt ≤ 0.5 s.
- Only the deficit H − X is drawn: a neon-red recombination glow (0.95, 0.22, 0.06) × 0.85 × intensity, added after ACES on writeTexture only.
- Change from BRIEFS: τ 0.18 → 0.4 s. At 0.18 s the slowly crawling bands left only 0.7% px; 0.4 s gives 1.4%.

**Idea 6, glass-envelope glint.** smoothstep(0.55, 0.95, n·L) × tubeGeometry × 0.45 × intensity, with L fixed at the upper left, as a white add before ACES. It reuses `gDir`; no taps.

**A packing.** A = (H, clock mod 8 s, 0, −98.5). HEAD's A was an unread duplicate of the display. writeTexture alpha and depth are unchanged.

| Check | Result |
|---|---|
| HEAD vs NEW at f40 | 12.2% px, meanL 0.608 → 0.614 |
| Glint alone (NEW minus a glint-off copy) | 12.4% px, meanL +0.005 (faint lines on the photo's texture edges and the disc rims) |
| Read alone (NOFB) at 60 fps | 1.4% px, meanL 0.622 → 0.623 |
| Read alone (NOFB) at 10 fps | 1.3% px, meanL 0.614 → 0.615 |
| How the read looks | red dashes trailing each band along the rims; the same at both rates, no stepped copies |
| Frame N vs N−1 | HEAD 4.7% → NEW 4.3% |
| Frame 1 vs HEAD | 11.6% (the glint only) |
| Seeds (magenta, warm red, own tag −98.5, −99.5) vs none at frame 3 | 0.0% |
| T600 with loud audio, mouse down | no NaN, meanL 0.655 → 0.668 |
| Slider sweep min → max | 83.8 / 16.2 / 83.5 / 95.0%, no NaN |
| Timing, paired median (HEAD-copy control), load ~27 | 1.03 (0.71) at 256², 0.97 (0.77) at 384². Noisy; please re-time |

## electric-contours (band (-100,-99])

**Idea 5, Debye dielectric relaxation (THE READ).**
- An exact `textureLoad(dataTextureC, vec2(0,0), 0)`. The state is uniform across the frame, so one texel serves all.
- State: eased probe position (τ 0.15 s) and eased probe charge (τ 0.12 s rising, 0.3 s falling), in real time.
- The eased probe drives the potential, the field and the probe electrode disc. The spark brush still follows the raw pointer.
- Invalid tag, dt > 0.5 s or out-of-range values all mean starting at the target.

**Idea 6, grass-seed field alignment.**
- One hashed seed per cell (40 per frame height, 70% of cells), each a thin capsule along the local E.
- Faded where |E| < ~1 and on the electrodes; pale straw × 0.4, before ACES. No taps.

**A packing.**
- Every texel keeps HEAD's raw diagnostics, except texel (0,0).
- Texel (0,0) holds (eased x, eased y, eased q, −99 − 0.99·fract(t/8)), with tag and clock in one channel, band (−100,−99].
- Nothing else reads A.

| Check | Result |
|---|---|
| HEAD vs NEW at f40 | 6.5% px, meanL 0.612 → 0.623, all seeds; the read is 0% with a still pointer |
| Read alone, pointer moving 0.3,0.4 → 0.7,0.6 at 60 fps | 77.3% px (the whole field lags) |
| Read alone, same path at 10 fps | 43.1% px |
| Read alone, 0.2 s after a press at 60 fps | 71.8% px (the charge ramps) |
| Read alone, still pointer | 0.0% |
| Frame N vs N−1 | HEAD 70.0% → NEW 69.4% (HEAD's hash sparks re-roll every frame) |
| Frame 1 vs HEAD | 6.5% (the seeds) |
| Seeds (magenta, warm red, −98.5, −99.5) vs none at frame 3 | 0.0%. SEEDC cannot forge the clock, so in-band seeds show rejection, not decay |
| T600 with loud audio, mouse down | no NaN, meanL 0.823 → 0.828 |
| Slider sweep min → max | 58.1 / 84.4 / 65.9 / 31.6%, no NaN |
| Timing, paired median (control), load ~27 | 0.87 (1.01) at 256², 1.07 (0.97) at 384². Noisy |

**Gates (both files):** precommit, naga-wasm, dead sliders and extraBuffer all PASS. rg: 1 each.

**JSON:** one description sentence each, plus `"temporal"` in features. Params are byte-exact.

## Open calls (not fixed)
- **electric-contours, the read needs input.** It shows only with pointer motion, a press or a probe-charge audio swing (0% with a still pointer in the stock harness).
- **electric-contours, HEAD's spark brush.** At defaults it saturates a large white blob around the pointer (`noise × influence × 6` passes the smoothstep for most pixels). It re-rolls every frame (HEAD N vs N−1 is 70%).
- **neon-edge-glow, small read.** It is small at defaults because tubes are only the photo's edges (1.4% px).
- **reports/.** The gates rewrote reports/*; I left them for the coordinator.
