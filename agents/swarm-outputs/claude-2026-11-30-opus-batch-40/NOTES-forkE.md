# NOTES — fork E (opus/batch-40)

Audio: plasmaBuffer NOT added to either file. `src/renderer/webgpu/audioDepth.ts` writes the same bass/mid/treble to
plasmaBuffer[0] and extraBuffer[0..2]; callers always update bins + bands together. The FFT bins already carry
strictly more; new ideas use bin statistics HEAD dropped (peak bin / crest, mid-band share, |fine| magnitude is not audio).
Harness: private `agents/mr_b_forkE.mjs` = mrb.mjs + `AUDFN='<js expr of b>'` per-bin spectrum (peaky / mid-heavy tests).

## audio-reactive-pyramid (Upgraded +2026-11-30)
- Idea A fine-band coring: gainFine × smoothstep(0.004, 0.02, |luma(levelFine)|). Isolated: 7.98 % px (SRC=tex, AUDX 0.5).
- Idea B midtone clarity weighting: coarse/mid gains × mix(0.55, 1.15, 4L(1−L)) of blur2 luma. Isolated: 7.94 % px.
- Diff vs HEAD (defaults): silence, real scene 512x288 0.35 % px (maxd 0.013); SRC=tex silence 0.76 %; SRC=tex AUDX 0.5 17.2 %.
  meanL 0.4008 → 0.4010 (tex, audio); 0.3430 → 0.3430 (scene). Small at silence because HEAD's silence floor is gentle.
- A packing unchanged: display RGBA, C not read. No rescues. Timing vs HEAD ≈ 0.9–1.2 (control 0.86–1.23; noisy box).
## audio-reactive-rgb-dispersion (Upgraded +2026-11-30)
- Idea A emission-line ghost: crest = peak/mean bin, gate smoothstep(3,8); tinted luma-contrast echo at the peak bin's
  Cauchy-spaced λ offset (contrast only — first try mixed a tinted mono copy and graded the whole frame orange; rejected).
  Peaky spectrum (bin 20 = 1, rest 0.08): 65 % px on SRC=tex, 0.65 % on smooth SRC=img; flat spectrum: off.
- Idea B secondary spectrum: mid share (bins 16..47) smoothstep(0.3,0.55) moves G half the R/B span along the axis, R/B
  half back to anchor → green/magenta fringes. Mid-heavy spectrum: 98.9 % px (tex), 46.9 % (img); flat: 0.50 % px.
- Silence: exact pass-through kept (0.00 % px). NaN 0 everywhere. A packing unchanged (display RGBA).
- Timing vs HEAD ≈ 1.10–1.24 (HEAD-copy control 0.84–1.22): two extra taps.
Gates (both): wgsl_precommit_gate OK, verify-naga-wasm OK, audit_dead_sliders PASS, audit:extrabuffer PASS.
JSON: description appended only; features already true (audio-reactive, fft-bins); params untouched.
Not verified: real-GPU look; real-music crest/mid-share ranges (thresholds chosen from synthetic spectra).
Gate commands touched reports/* — left for coordinator.
