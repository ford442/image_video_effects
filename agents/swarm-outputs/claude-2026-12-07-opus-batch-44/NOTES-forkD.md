# NOTES fork D
Frame graph (both): A = ACES display RGBA (writeTexture identical), alpha HEAD semantics kept, depth = geometry. No chain/multipass. C = last frame's display colour; mixed in display space via max() after ACES.
## gen-astral-plasma-accretion-forge
- Idea 10 ISCO hot-spot: clump on r_xz=1.05 at Keplerian rate, evaluated at the bent ray's midplane crossing (lenses), redshift-dimmed, audio-boosted.
- Idea 11 synchrotron cooling tails (C read): prev display * (0.84,0.66,0.5) * smoothstep(0.35,0.75,lumPrev), max() with current. Gain<1, zero-C no-op.
- diff vs HEAD 0.8% px, meanL 0.359->0.360; timing min ratio 1.02.
## gen-stellar-plasma-ouroboros
- Idea 9 ecdysis molt seam: line travelling back along z (fract(p.z*0.08+time*0.11)), pale split edge + dark peel band; mids-boosted.
- Idea 10 bolus-heated glass cooling afterglow (C read, §12.9 I per-channel lag): prev * (0.86,0.7,0.42) gated by luma, max() after ACES. Visible as amber trails off the moving coil edge.
- diff vs HEAD 1.4% px (40 frames), 0.3% at 1 frame (zero-C start fine); meanL 0.522->0.523; timing min 1.21 (noisy box, paired-median 1.07).
Gates: precommit, naga-wasm, dead-slider audit pass both. No HEAD defects found. Molt seam visibility at defaults is low (not separately measured) — coordinator may want to judge.
