# chunk-4 / f2 notes

## anamorphic-flare (band (-46,-45])
- READ, Idea 6, sensor image lag: A.a = -45 - 0.99*F, where F = 1 - exp(-L(flare)) is the flare energy only. The current frame shows `max(0.6*F_prev - F_now, 0)` as a cool residual.
  - The residual is a deficit only, and it is added to writeTexture only (A.rgb = clean ACES display), so it cannot feed itself.
  - Gain is 0.6 per frame.
- Idea 7, veiling-glare black lift: a flat blue floor of 0.03·Intensity·gate, weighted by (1 - smoothstep(0.02, 0.3, base luma)). It shows only in the shadows.
  - The first try was an unweighted 0.035 veil: 86% px, meanL +0.03. Too global; replaced.
- Measurements (256, SRC=img, 0.5,0.5,0,0):
  - Still mouse, HEAD vs NEW: 18.0% px >1, 12.1% >4, meanL 0.611→0.617. This is the veil, in dark regions only.
  - Isolated read with the mouse moving (MPATH 0.3,0.3→0.7,0.6), NOFB vs FB: 3.6% px >4 at 60 fps and at 10 fps.
    - The lag is per frame (gain 0.6), so the trail is a few frames long at any rate.
  - Isolated read with the mouse still: 0%.
- Seeds and loud runs:
  - SEEDC 1,0,1,1 and an in-band -45.5: same meanL as unseeded (0.617).
  - T0=600 with audio 1,1,1: stable, no NaN.
  - Sliders: 0,0,0,0 / 1,1,1,1 / 1,1,0,0.9 / 0.2,0.8,0.5,0.3 all OK.
- Timing, paired median NEW/HEAD (copy control):
  - 256: 1.04 (0.87)
  - 384: 1.10 (1.04)
- Gates: precommit, naga-wasm (naga skipped, bindgroup compatible), dead-sliders and extrabuffer all PASS.

## gen-sentient-bismuth-hypercrystal (band (-45,-44])
- READ, Idea 3, fresh-cleave oxidation: A.a is an oxide clock, not a colour.
  - Hit pixels store `-44 - 0.9*fract(birth/4)`; background pixels store -44.95.
  - A pixel that was background last frame is newly exposed crystal, so its age is 0.
  - A surviving hit keeps its birth time. The age is clamped at 2 s and re-stamped, so the 4 s wrap never fires.
  - Zero or foreign C reads as age 2, fully oxidised, which is exactly HEAD's look. No black fade-in.
  - The decay runs on real time (smoothstep over 0.9 s), so it does not depend on frame rate.
  - Oxide scales the film thickness (0.25 + 0.75·O) and fades out a bare-silver base; at O = 1 both are the identity.
  - Visually, cracks closing as the crystal grows flash silver seams that bloom back into rainbow.
- Idea 4, synaptic ledge pulse: a gold pulse steps outward through the hopper ledge rings, `exp(-10·fract(0.6t - 0.22·ring))`, scaled by 0.5 + 0.8·bass·AudioReact.
  - BRIEFS planned an O += 0.07 per-frame increment. I changed it to a real-time birth clock (Lesson: real-time decay).
- Measurements (256, gen, 1,1,0,1, flipped for viewing):
  - HEAD vs NEW: 4.0% px >4, meanL 0.134→0.137.
  - Isolated read, NOFB vs FB: 7.9% px >4 at 60 fps, 0.7% at 10 fps. The seam is silver for about 1 frame at 10 fps, by design, because it runs on real time.
  - SEEDC 1,0,1,1 and -44.5: the same as HEAD (0.334 vs HEAD 0.332).
  - SEEDC -44.95 ("all background last frame") flashes the whole crystal silver for about 0.9 s (0.633). This is an intended seeded cleave, not a zero-C start.
  - T0=600 with audio 1,1,1: 0.157 vs HEAD 0.151, stable.
  - Sliders 0,0,0,0 / 0,1,1,1 / 1,0,0.5,0.3 / 0.5,0.5,1,2 all render without NaN.
- Timing, paired median (copy control):
  - 256: 0.91 (0.95)
  - 384: 0.82 (1.12)
  - These are noisy, but the cost is well under 1.3x.
- The writeTexture alpha is still HEAD's semantic alpha. Only dataTextureA.a changed, from alpha to the tag.
- Open call, left untouched: HEAD's "TAA" reads readTexture, not history.
- Gates: all four PASS.
- JSON: the file had no "description" key, so I added one sentence and appended "temporal" to features.
