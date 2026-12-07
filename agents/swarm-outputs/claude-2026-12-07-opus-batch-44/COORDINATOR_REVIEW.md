# COORDINATOR REVIEW — opus/batch-44

Verification (384², 40 frames, mouse path, audio 0.5/0.4/0.3; "hist" = 40-frame vs 1-frame render at same end time, i.e. what the C read adds):

| id | vs HEAD | hist | meanL | t=600 loud |
|---|---|---|---|---|
| complex-exponent-warp | 0.9% | 0.5% | 0.580→0.580 | ok |
| crystalline-shatter | 25.6% | 0.5% | 0.653→0.648 | ok |
| fabric-zipper | 1.4% | 0.1% | 0.536→0.537 | ok |
| gen-aethereal-ferrofluid-chrono-core | 3.3% | 1.0% | 0.508→0.511 | ok |
| gen-astral-plasma-accretion-forge | 0.7% | 0.3% | 0.411→0.413 | ok |
| gen-crystalline-nebula-weaver-forge | 3.2% | 2.9% | 0.676→0.678 | ok |
| gen-cyber-organic-void-mycelium-pulsar | 4.5% | 1.0% | 0.447→0.448 | ok |
| gen-photonic-crystal-brain | 36.7% | 2.3% | 0.721→0.722 | ok |
| gen-stellar-plasma-ouroboros | 5.0% | 0.3% | 0.471→0.473 | ok |
| soft-vignette-bloom | 57.8% | 0.0% (static source) | 0.432→0.442 | ok |

Coordinator fixes:
- gen-photonic-crystal-brain Idea 10 (neuromodulator tide): fog amber 0.07→0.022; at the fork's strength every dark cell turned brown.
- gen-crystalline-nebula-weaver-forge Idea 9: prevHot threshold 0.35–0.7 → 0.62–0.9; at 0.35 the peak-hold caught the whole mid-bright nebula and swelled the core disc (hist 12.5% → 2.9%).

Timing (mr_ab 256², with HEAD-copy control; box noisy, control spans 0.6–1.3x): all ≤ ~1.17x p25 except complex-exponent-warp first run 1.31; re-run 2×16 cycles: 1.05 / 1.15 p25 → under cap.

Open calls for the user:
- Depth near=1 (app is 0=near) in gen-aethereal-ferrofluid-chrono-core, gen-crystalline-nebula-weaver-forge, gen-photonic-crystal-brain, gen-cyber-organic-void-mycelium-pulsar (HEAD behaviour, untouched).
- Weak C reads at defaults: fabric-zipper (0.1%), accretion-forge and ouroboros (0.3%), soft-vignette-bloom (only on moving sources by design). Molt seam (ouroboros) subtle.
- Four forks used the same "peak-hold bright texels, tinted decay" pattern for the C read.
- Image-input C reads (fabric-zipper, complex-exponent-warp, soft-vignette-bloom, crystalline-shatter) were only tested on a static image (plus fork E's panned source), never real video.
