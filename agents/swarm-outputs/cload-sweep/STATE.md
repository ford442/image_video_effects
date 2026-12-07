# cload-sweep — STATE (resume from here)

Resume recipe: read this + LIST.md; `git fetch origin`; list PRs with head `opus/cload-sweep-*` (`gh api 'repos/ford442/image_video_effects/pulls?state=all&per_page=100'`);
resume at the first LIST row not "PR open"/"merged"/"deferred"/"excluded". Never redo a file in an open or merged PR.
Tools (gitignored, recreate if lost): agents/mr_render.mjs (= scripts/shader-minirender.mjs with executablePath
/opt/pw-browsers/chromium_headless_shell + repo playwright), agents/mr_ab_sweep.mjs (interleaved paired timing), agents/mr_cdiff.py.
Scratch: /tmp/claude-0/s/348013241724/scratchpad (headsrc/ = HEAD copies of the current chunk).

## Current
- chunk 1: PR #1786 open (opus/cload-sweep-1) — all 20 gated; coordinator review in chunk-1/COORDINATOR_REVIEW.md
- last gate results (chunk 1): rg 20/20 ≥1; precommit 20/20; naga-wasm 20/20; dead sliders PASS; extraBuffer PASS; verify:shaders:fix 11/11;
  vitest 238/238; typecheck 0; lint 0 err / 100 warn; build OK; timing all ≤1.20x (vhs trimmed from 1.36x)
- NOTE: upgrades:record MUST use --ids=<chunk ids> (without it, it credits every unrecorded catalog change to the sweep)
- A.a negative-key registry (history marker ranges in use; new forks pick a free band): (-1,0) neural-raymarcher-gabor, poincare-tile, hyb-chromatic-circuit, chrono-kinetic(heat); (-3,-2] crystal-mosaic; (-5,-4] koch-snowflake + spec-quaternion-julia; -7-E crystal-illuminator; -12-E neuro-lace; temporal-frequency-decomposition A.a<=0 (check)
- NOTE: LIST.md/STATE.md also live on each later chunk branch (branched from main); on conflict take the newer copy
- chunk 2: branch opus/cload-sweep-2 from origin/main acb0cb2 (LIST rows 31–50); forks c2f1–c2f10 launched
- all chunk-2 forks reported: 18 done, 1 excluded (fractal-image-surf), 1 deferred (gen-quantum-mycelium)
- chunk 2: PR #1787 open (opus/cload-sweep-2) — 18 gated; coordinator review in chunk-2/COORDINATOR_REVIEW.md
  gates: rg 18/18 ≥1; precommit 18/18; naga-wasm PASS; dead sliders PASS; extraBuffer PASS; verify:shaders:fix 11/11;
  vitest 238/238 (2215); typecheck 0; lint 0 err / 100 warn; build OK; timing ≤1.29 except neuro-lace ~1.3 (1.28–1.35)
- LESSON (chunk 2): reprojected / long holds smear at the harness's 10 fps step — always run the NOFB-isolated read at
  BOTH 60 fps (tEnd 0.66) and 10 fps (tEnd 4.0) steps; holds ≥0.98/frame are too long; keep the trace out of A when a
  brightness gate compares C with the current frame (crystal-refraction / neuro-lace pattern)
- chunk 3: branch opus/cload-sweep-3 from origin/main acb0cb2 (LIST rows 51–70); COMMON in chunk-3/; HEAD copies in <S>/headsrc3/;
  forks c3f1–c3f10 launched (2 files each, A.a free bands per fork listed in chunk-3/COMMON.md)
- chunk 3: PR #1788 open (opus/cload-sweep-3) — 20 gated; review in chunk-3/COORDINATOR_REVIEW.md; timing all ≤1.26
  coordinator fixes: hyperbolic-dreamweaver-julia read rewritten (generic body mix -> dream-thread afterimage); pixel-explode band -> (-41,-40]
- A.a bands used in chunk 3: (-21,-20] f1 (tesseract -20..-20.49, neon -20.5..-20.99), (-23,-22] f2, (-25,-24] f3, (-27,-26] f4,
  (-29,-28] f5 loom, (-31,-30] f6, (-33,-32] f7 dispersion, (-35,-34] f8, (-37,-36] f9 bismuth (A.w), (-39,-38] particle_dreams, (-41,-40] pixel-explode
  -> chunk 4 forks: use (-43,-42] .. (-61,-60] (two per fork pair: fork N gets (-41-2N, -40-2N]) or split a band in halves per file
- LESSON (chunk 3): the loom's real-time decay (frame clock in a spare A channel) beats per-frame k when a channel is free
- chunk 4: branch opus/cload-sweep-4 from origin/main acb0cb2 (LIST rows 71–90: 17 files; 72/83/87 excluded at freeze);
  COMMON in chunk-4/; HEAD copies in <S>/headsrc4/; forks c4f1–c4f9 launched (bands per file in chunk-4/COMMON.md)
- chunk 4: all 9 forks done; all 17 files committed+pushed (last b3cc3e2); main has no overlap (checked vs acb0cb2..origin/main)
- chunks 1–5 (#1786, #1787, #1788, #1790, #1794): merged into main 2026-12-07
- chunk 4: PR open #1790 (opus/cload-sweep-4); gates: rg 17/17 ≥1; precommit 17/17; naga-wasm 17/17; dead sliders PASS; extraBuffer PASS; verify:shaders:fix 11/11; ledger 17; vitest 2215; tc 0; lint 0/100; build OK
  coordinator fixes: origami real-time fade (A.b clock); temporal-rgb-ghost halo 4->2 taps (1.33/1.36 -> 1.24)
- chunk 4 extras (rows 91–93) done: forks f10/f11, coordinator review (coord4/reviewx, timingx), gates all pass; in #1790 (now 20 files, files 61–80)
- chunk 5: PR open #1794 (opus/cload-sweep-5, merged origin/main aba5a8e); gates: rg 20/20 ≥1; precommit 20/20; naga 20/20; dead sliders PASS;
  extraBuffer PASS; verify:shaders:fix 11/11; ledger 20; vitest 2215; tc 0; lint 0/100; build OK. Timing ≤1.27 (galaxy). No coordinator code fixes.
- chunk 6: PR open #1795 (opus/cload-sweep-6, merged origin/main 1d0bfe9); 19 files (row 128 chrono-erosion excluded: already reads C).
  gates: rg 19/19; precommit 19/19; naga 19/19; dead sliders/extraBuffer PASS; verify:shaders:fix 11/11; ledger 19; vitest 2215; tc 0; lint 0/100; build OK.
  Timing ≤1.28 (gravity-lens). Coordinator fix: magnetic-field-warp Faraday relative-to-green, gain 0.6.
- chunk 7: branch opus/cload-sweep-7 from origin/main 1d0bfe9 (LIST rows 135–154: 20 files; triage clean: no C refs, no chains, none in registry);
  COMMON in chunk-7/; HEAD copies in <S>/headsrc7/; bands (-105,-104]..(-124,-123]; forks c7f1–c7f10 launched
- chunk 7: f2 pair committed (encaustic-wax-blackbody, tone-histogram)
- chunk 7: f8 pair committed (gen-abyssal-ferrofluid-singularity, paper-cutout)
- chunk 7: f1 pair committed (fractal-noise-dissolve [re-time: fork 1.73@384], holographic_interference)
- chunk 7: f3 pair committed (luma-magnetism, cmyk-halftone-explosion [re-time]); f4–f7,f9,f10 hit usage limit mid-work, resumed via SendMessage
- chunk 7: f4 pair committed (particle-dreams-hdr [weak read ~1.8%px, re-time 384], mirror-dimension)
- chunk 7: f9 pair committed (chroma-shift-grid [re-time: fork 1.44/1.56@256 noisy], mouse-voronoi-mosaic)
- chunk 7: f10 pair committed (dimension-slicer-guided, lenticular-holographic-shift [both re-time])
- chunk 7: f7 pair committed (gen-solar-wind-ribbons, temporal-slit-scan [RESCUE: ring holds own output (frame.ts:221 copies blitReadTex) -> HEAD left 2/3 black on 8-layer ring; live refresh 0.35/frame])
- chunk 7: f6 pair committed (liquid-volumetric-zoom, hyb-kaleidoscope-pulse [faint global lift 2-3/255])
- chunk 7: f5 pair committed (conv-fractal-kernel [subtle focus pull], reality-tear); all 20 files committed
- chunk 7: PR open #1796 (opus/cload-sweep-7, origin/main 1d0bfe9 unchanged); 20 files. gates: rg 20/20; precommit 20/20; naga 20/20;
  dead sliders/extraBuffer PASS; verify:shaders:fix exit 0; ledger 20; vitest 2215; tc 0; lint 0/100; build OK. Timing ≤1.28 (fractal-noise-dissolve).
  Rescue: temporal-slit-scan (history ring holds own output). No coordinator code fixes.
- chunk 8: branch opus/cload-sweep-8 from origin/main 1d0bfe9 (LIST rows 155–175: 20 files; triage clean); COMMON in chunk-8/;
  HEAD copies in <S>/headsrc8/; bands (-125,-124]..(-144,-143]; forks c8f1–c8f10 launched
- chunk 8: f6 pair committed (knitted-fabric, interactive-rgb-split [both re-time])
- chunk 8: f4 pair committed (scan-slice, steampunk-gear-lens [re-time: fork 1.31–1.60@256, trim = lateral colour taps])
- chunk 8: f3 pair committed (quantized-ripples, fiber-optic-weave)
- chunk 8: f7 pair committed (rainbow-cloud, hybrid-chromatic-liquid [re-time: fork 1.25–1.73@256])
- chunk 8: f9 pair committed (cyber-halftone-scanner [per-row read], biomimetic-scales)
- chunk 8: f8 pair committed (gravity-well, chromatic-swirl [re-time: fork 1.13–1.72 noisy])
- chunk 8: f10 pair committed (neon-contour-interactive [glass idea 36% px >4/255, meanAbs 0.012], gen-harmonic-ferrofluid-kinetics)
- chunk 8: f2 pair committed (gravity-well-em [RESCUE: extraBuffer[133..134] prev-mouse race -> tiled strobe; now from C], chrono-luma-slit-scan [ring-depth gated, no rescue needed])
- chunk 8: f1 pair committed (breathing-kaleidoscope-morph, radial-hex-lens)
- chunk 8: f5 pair committed (pixel-stretch-interactive, speed-lines-focus [RESCUE: extraBuffer[133..137] spring race -> torn bands; state now in C (0,0)/(1,0)]); all 20 committed
- chunks 6–7 (#1795, #1796): merged into main 2026-12-07; opus/cload-sweep-8 merged origin/main a706f06
- chunk 8: PR open #1798 (opus/cload-sweep-8, merged origin/main a706f06); 20 files. gates: rg 20/20; precommit 20/20; naga 20/20;
  dead sliders/extraBuffer PASS; verify:shaders:fix exit 0; ledger 20; vitest 2215; tc 0; lint 0/100; build OK. Timing ≤1.29 (gravity-well-em).
  Rescues: gravity-well-em, speed-lines-focus (extraBuffer[133..] state race). No coordinator code fixes.
- chunk 9: branch opus/cload-sweep-9 from origin/main a706f06 (LIST rows 176–196: 20 files; triage clean); COMMON in chunk-9/;
  HEAD copies in <S>/headsrc9/; bands (-145,-144]..(-164,-163]; forks c9f1–c9f10 launched
- chunk 9: f10 pair committed (refractive-bubbles, gen-aetherial-chromatic-tesseract)
- chunk 9: f9 pair committed (kaleido-portal-interactive [throat shading 21.8% px >4/255], digital-waves [RESCUE: extraBuffer spring race 0.5% px; state in C], re-time 1.29)
- chunk 9: f1 pair committed (spectral-rain [flat-window wet film], mouse-julia-morph)
- chunk 9: f7 pair committed (vhs-tracking-mouse, perspective-tilt [RE-TIME: fork 1.38@384; trim = gloss])
- chunk 9: f8 pair committed (cursor-aura-explosion, mouse-polarized-light-field [Michel-Levy wash 28% px; both re-time])
- chunk 9: f2 pair committed (hex-mosaic, galaxy-compute [beat-only echo, weak at defaults])
- chunk 9: f6 pair committed (split-dimension [RE-TIME: fork 1.28–1.38@256], moire-interference [flat-window lift while moving])
- chunk 9: f5 pair committed (velvet-scatter-bloom, vaporwave-horizon [re-time; fork trimmed 1.68->1.26])
- chunk 9: f4 pair committed (film-cross-process [per-channel dye lag, moving-source only], bismuth-crystallizer)
- chunk 9: f3 pair committed (cyber-grid-pulse [global lift meanL +0.021], neon-edge-diffusion); all 20 committed
- chunk 8 (#1798): merged into main; opus/cload-sweep-9 merged origin/main 51cabea
- chunk 9: PR open #1799 (opus/cload-sweep-9, merged origin/main 51cabea); 20 files. gates: rg 20/20; precommit 20/20; naga 20/20;
  dead sliders/extraBuffer PASS; verify:shaders:fix exit 0; ledger 20; vitest 2215; tc 0; lint 0/100; build OK. Timing ≤1.25 (digital-waves).
  Rescue: digital-waves (extraBuffer spring race). No coordinator code fixes.
- chunk 10: branch opus/cload-sweep-10 from origin/main 51cabea (LIST rows 197–216: 20 files; triage clean); COMMON in chunk-10/;
  HEAD copies in <S>/headsrc10/; bands (-165,-164]..(-184,-183]; forks c10f1–c10f10 launched
- next action: collect c10f1–c10f10, commit each pair on arrival, coordinator review coord10, gates, PR; then chunk 11 (setup_chunk.py 11 10 -184)
- chunk 10: f8 pair committed (gen-liquid-metal-chrono-flora, pixel-focus [alpha follows held focus])
- chunk 10: f10 pair committed (focal-pixelate, black-hole [COORD FIX: Doppler beta 0.3->0.2, meanAbs 0.020->0.014])
- chunk 10: f6 pair committed (virtual-lens, signal-modulation)
- chunk 10: f1 pair committed (foil-impression, engraving-stipple-blue-noise) — coordinator-checked fork report; full review pending rest.sh
- chunk 10: f3 pair committed (neon-topology, quantum-tunnel-interactive) — coordinator-checked fork report; full review pending rest.sh
- chunk 10: f5 pair committed (kaleido-scope, cursor-aura) — coordinator-checked fork report; full review pending rest.sh
- chunk 10: f2 pair committed (chromatic-shockwave, chroma-lens) — coordinator-checked fork report; full review pending rest.sh
- chunk 10: f7 pair committed (kimi_spotlight RESCUE — extraBuffer spring race moved to C; iso-hills) — coordinator-checked fork report; full review pending rest.sh
- chunk 10: f9 pair committed (kintsugi-repair, parallax-glow-compositor) — coordinator-checked fork report; full review pending rest.sh
- chunk 10: f4 pair committed (poly-art, mouse-chromatic-explosion) — all 20 chunk-10 files in; coordinator review next
- chunk 10: coordinator review done (20/20 PASS, kimi_spotlight rescue, black-hole fix); gates pass (precommit/naga/dead-sliders/extrabuffer, verify:shaders:fix, vitest 2215, typecheck, lint 0/100, build)
- chunk 10: PR open https://github.com/ford442/image_video_effects/pull/1800 (LIST rows 197–216 marked)
- chunk 11: started opus/cload-sweep-11 from origin/main 51cabea; LIST rows 217–237 (20 files, row 224 excluded at freeze) in progress; bands (-185,-184]..(-204,-203]; 10 forks launched
- chunk 11: f1 pair committed (wave-halftone, interactive-voronoi-web) — coordinator-checked fork report; full review pending rest.sh
- chunk 11: f5 pair committed (voronoi, magnetic-rgb) — coordinator-checked fork report; magnetic-rgb re-time; full review pending rest.sh
- chunk 11: f8 pair committed (data-stream, ring_slicer) — coordinator-checked fork report; ring_slicer re-time; full review pending rest.sh
- chunk 11: f6 pair committed (hybrid-spectral-sorting, gamma-ray-burst) — coordinator-checked fork report; gamma-ray-burst re-time; full review pending rest.sh
- chunk 11: f4 pair committed (quantum-superposition, gen-stardust-nebula) — coordinator-checked fork report; full review pending rest.sh
- chunk 11: f10 pair committed (x-ray-reveal, rain) — coordinator-checked fork report; rain re-time; full review pending rest.sh
- chunk 11: f7 pair committed (flux-core, digital-compression RESCUE — extraBuffer focus-spring race moved to C) — coordinator-checked fork report; full review pending rest.sh
- chunk 11: f3 pair committed (cross-stitch, halftone) — coordinator-checked fork report; cross-stitch re-time; full review pending rest.sh
- chunk 11: f2 pair committed (reactive-glass-grid RESCUE — extraBuffer spring race moved to C + exact critically-damped step; phase-shift) — coordinator-checked fork report; full review pending rest.sh
- chunk 11: f9 pair committed (gen-symbiotic-neuro-lattice, bayer-dither-interactive) — all 20 chunk-11 files in; coordinator review next
- chunk 11: coordinator review done (20/20 PASS; rescues reactive-glass-grid, digital-compression); gates pass (precommit/naga/dead-sliders/extrabuffer, verify:shaders:fix, vitest 2215, typecheck, lint 0/100, build)
- chunk 11: PR open https://github.com/ford442/image_video_effects/pull/1802 (LIST rows 217–237 marked)
- chunk 12: started opus/cload-sweep-12 from origin/main 51cabea; LIST rows 238–257 (20 files) in progress; bands (-205,-204]..(-224,-223]; 10 forks launched
- chunk 12: f10 pair committed (entropy-grid, spectral-mesh) — coordinator-checked fork report; full review pending rest.sh
- chunk 12: f8 pair committed (zipper-reveal, quantum-cursor) — coordinator-checked fork report; quantum-cursor re-time; full review pending rest.sh
- chunk 12: f3 pair committed (velvet-vortex, posterize-neon-edges) — coordinator-checked fork report; full review pending rest.sh
- chunk 12: f1 pair committed (neon-contour-drag, dynamic-halftone) — coordinator-checked fork report; full review pending rest.sh
- chunk 12: f7 pair committed (hyb-iridescent-fbm-glow, tilt-shift) — coordinator-checked fork report; full review pending rest.sh
- chunk 12: f6 pair committed (spec-blue-noise-stipple, plastic-bricks) — coordinator-checked fork report; plastic-bricks re-time; full review pending rest.sh
- chunk 12: f9 pair committed (interactive-ripple, cross-spec-alpha-spectral-bloom) — coordinator-checked fork report; interactive-ripple re-time; full review pending rest.sh
- chunk 12: f4 pair committed (conv-guided-filter-depth, parallax-shift) — coordinator-checked fork report; full review pending rest.sh
- chunk 12: f2 pair committed (pp-bloom, chroma-threads-gabor) — coordinator-checked fork report; full review pending rest.sh
- chunk 12: f5 pair committed (origami-fold, fractal-noise-dissolve-nlm) — all 20 chunk-12 files in; coordinator review next
- chunk 12: coordinator review done (20/20 PASS; no rescues); gates pass (precommit/naga/dead-sliders/extrabuffer, verify:shaders:fix, vitest 2215, typecheck, lint 0/100, build)
- chunk 12: PR open https://github.com/ford442/image_video_effects/pull/1803 (LIST rows 238–257 marked)
- chunk 13: started opus/cload-sweep-13 from origin/main 51cabea; LIST rows 258–277 (20 files) in progress; bands (-225,-224]..(-244,-243]; 10 forks launched
- chunk 13: f7 pair committed (hybrid-noise-kaleidoscope, polka-wave) — coordinator-checked fork report; full review pending rest.sh
- chunk 13: f5 pair committed (halftone-reveal, hyb-hex-voronoi-distort) — coordinator-checked fork report; full review pending rest.sh
- chunk 13: f8 pair committed (sonar-pulse, rotoscope-ink) — coordinator-checked fork report; full review pending rest.sh
- chunk 13: f9 pair committed (nano-assembler, interactive-rgb-split-explosion) — coordinator-checked fork report; full review pending rest.sh
- chunk 13: f6 pair committed (engraving-stipple, pp-ssao) — coordinator-checked fork report; full review pending rest.sh
- chunk 13: f4 pair committed (thermal-vision, sim-volumetric-fake) — coordinator-checked fork report; thermal-vision re-time; full review pending rest.sh
- chunk 13: f3 pair committed (breathing-kaleidoscope, double-exposure-hdr) — coordinator-checked fork report; full review pending rest.sh
- chunk 13: f2 pair committed (spec-spherical-harmonics-light, pixel-sort-radial) — coordinator-checked fork report; full review pending rest.sh
- chunk 13: f1 pair committed (warp_drive, volumetric-god-rays) — coordinator-checked fork report; full review pending rest.sh
- chunk 13: f10 pair committed (radiating-displacement, rgb-ripple-waves) — all 20 chunk-13 files in; coordinator review next
- chunk 13: coordinator review done (20/20 PASS; no rescues; rgb-ripple-waves at budget 1.30/1.31); gates pass (precommit/naga/dead-sliders/extrabuffer, verify:shaders:fix, vitest 2215, typecheck, lint 0/100, build)
- chunk 13: PR open https://github.com/ford442/image_video_effects/pull/1804 (LIST rows 258–277 marked)
- chunk 14: started opus/cload-sweep-14 from origin/main 51cabea; LIST rows 278–285 (7 files, row 279 excluded at freeze) in progress; bands (-245,-244]..(-251,-250]; 4 forks launched
- chunk 14: f4 file committed (venetian-blinds) — coordinator-checked fork report; full review pending rest.sh
- chunk 14: f1 pair committed (chromatographic-separation, neon-flashlight) — coordinator-checked fork report; full review pending rest.sh
- chunk 14: f3 pair committed (color-blindness, light-leaks) — coordinator-checked fork report; color-blindness timing noisy (1.20–1.54), coordinator re-time pending
- chunk 14: f2 pair committed (pp-tone-map, rainbow-vector-field) — coordinator-checked fork report; pp-tone-map timing near 1.3, coordinator re-time pending
- chunk 14: coordinator review done (all 7 PASS; color-blindness trimmed to 1.24/1.27; pp-tone-map and light-leaks at budget); gates pass
- chunk 14: PR #1805 opened; LIST rows 278, 280–285 → PR open. Sweep complete: every LIST row is PR-open, merged, deferred or excluded.
