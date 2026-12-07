# NOTES — fork E (256x256 SwiftShader, mr_wide, defaults unless stated)

## gen-quantum-mycelial-neural-web (params 0.5,1,0.8,0.2)
- Idea 3 saltatory conduction: central axons' spike phase quantised to Ranvier nodes (2.4/unit) + node rings. Alone: 4.44% px.
- Idea 4 GCaMP afterglow (C read, exact textureLoad at coord, hit texels only): max(cur, prev*(0.78,0.93,0.86)) in display space.
  §12.9 I per-channel lag. Alone (40 frames): 4.89% px.
- Total vs HEAD 40f: 8.38% (>8/255 6.41%), meanL 0.1131 -> 0.1161. 2 frames: 4.73% (zero-C start = current frame).
  Static-time 30 frames: 3.78% ≈ saltatory only (no static smear). t=600 + audio 1,1,1: meanL 0.187 -> 0.186, no runaway, NaN 0.
- Timing (mr_ab 256, 4 rounds, paired median): 0.92-1.03 vs control 0.98-1.04 => ~1.0x.
- A packing unchanged (ACES display RGBA, HEAD semantic alpha). Depth unchanged.

## gen-sentient-quantum-chrono-leviathan-moth (params 1.5,2,0.5,0.8)
- Rescue: flapAt sin(time*(4+bass*10)) -> sin(time*4 + bass*1.5): absolute time*audio-rate phase (checklist 6). Bit-identical at
  bass=0; under audio the wing pose changes (audio-case diff 25.6% mostly this).
- Idea cooling scale-dust embers (C read): on miss texels, max(cur, prev*k*hot); prev = textureLoad(C) at own coord, or 2 rows
  fore inside the wake plume (plume = accumulated trailMask along the volume march, 4..12) so plume embers drift aft (+z).
  k = (0.72,0.52,0.32) open space / (0.88,0.74,0.55) plume: blue cools first (§12.9 I per-channel lag). hot gate on prev max.
  Alone ~0.56% px at defaults (subtle: sparks + wing-edge flecks); larger under audio (wider flaps).
- Idea thoracic pile: hair-scale strands on the thorax top. ~0.83% px.
- Total 40f: 1.39%, meanL 0.0882 -> 0.0894. Static 30f: 1.41% (≈ pile; no smear). 2f: 2.23%.
  t=600 audio 1,1,1: meanL 0.134 -> 0.146 (wing pose differs by the rescue), NaN 0.
- Timing: paired median 0.96-1.05 vs control 1.00-1.06 => ~1.0x.
- A packing unchanged (ACES display RGBA, alpha 0.8..1).
Gates: precommit 2/2, naga 2/2, dead sliders PASS x2, audit:extrabuffer PASS. Slider sweeps beyond the audit not done.
