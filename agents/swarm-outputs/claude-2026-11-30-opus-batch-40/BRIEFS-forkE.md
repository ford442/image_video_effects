# BRIEFS — fork E (opus/batch-40)

## Audio decision (both files)
Engine check (`src/renderer/webgpu/audioDepth.ts`): `writePlasmaBuffer` writes the SAME `state.bass/mid/treble` that
`writeExtraBuffer` puts in extraBuffer[0..2], and every caller (`useAudioReactiveParams`, `LiveStudioTab`) pushes
`updateAudioData` and `updateAudioFrequencyBins` together. So plasmaBuffer[0].xyz adds nothing the 128 FFT bins
(read-only engine slots [5..132], the P6 bridge) don't already carry. Chosen: **keep the bins, no plasmaBuffer read**.
New audio-driven ideas below draw on bin statistics HEAD did not use (in-band coring is not audio; see each card).

---
SHADER: audio-reactive-pyramid
IDENTITY: three-level DoG detail pyramid, band gains = FFT band energy (+ silence floor), photo stays a photo.
KEEP VERBATIM: 3 DoG levels / telescoping reconstruction, bandStats + pitch-slid steps, depth routing, chroma split,
  aniso gate, across-edge fine band, anti-halo envelope; param roles (bass/mid/treble gain, blend); no ACES.
ADD:
  1. Fine-band coring (noise dead-zone) — tactic 1 (next-better sharpen kernel): the fine level's *added* gain is
     soft-thresholded by |luma(levelFine)| (smoothstep 0.004..0.02), so sensor noise / JPEG mush in flat areas is not
     amplified while real edges are. Zero gain still = original (only the gain term is cored).
  2. Midtone clarity weighting — tactic 2/4 (what a real local-contrast "clarity" control does): the coarse+mid boosts
     are weighted by 4L(1−L) of the coarse base (×0.55 in deep shadow / clipped highlight → ×1.15 at mid-grey), so
     the pyramid stops crushing shadows and blowing highlights into halos.
§12.1: (1) kernel = DoG unsharp; next step = coring + tonal weighting. (2) physics: amplifying detail amplifies noise →
  coring; shadows/highlights clip → midtone weight. (3) intermediate thrown away: |levelFine| magnitude and blur2 luma.
  (6) no history (C not read) — N/A.
Formula admission: none from §12.2 (anti-halo §12.2A already used); both are domain-native sharpen controls.
FORBID: ACES, spring cursor, ripples, palettes, new tint motifs.
A PACKING: display RGBA (enhanced photo, source alpha); C not read — unchanged.

---
SHADER: audio-reactive-rgb-dispersion
IDENTITY: FFT-steered chromatic dispersion (R/B split along an axis, rainbow smear), exact pass-through at silence.
KEEP VERBATIM: analyseSpectrum single loop, centroid→direction/width, 5 Cauchy-spaced wavelength taps + channel
  responses, lateral/transverse mix, r³ radial, edge falloff, blue defocus; param roles; passthrough grade.
ADD:
  1. Emission-line ghost (spectral-line imaging) — tactic 3 (promote the per-bin max the loop already walks past): a
     prism images a line source as a monochrome copy at that line's wavelength. Crest factor (peak bin / mean) gates it;
     the peak bin's frequency picks λ (bass→red end, treble→blue end, same mapping as the centroid). One extra tap at
     that λ's offset, tinted by channelResponse(λ), mixed in ≤35 %. Flat / broadband spectra: crest≈1 → off.
  2. Secondary spectrum (green/magenta fringe) — tactic 5 (the artifact a lens tech names for a corrected achromat):
     HEAD's band balance ignores the mid band. When mids dominate, green leaves the anchor and splits AGAINST
     red+blue (green one way, magenta the other), as an achromat's residual CA does. Extra green tap along the axis.
§12.1: (1) kernel = discrete wavelength sampling; next step = line spectra + achromat residual. (2) physics: a real
  prism shows emission lines; a real corrected lens shows green/magenta, not red/blue. (3) peak bin / mid-band mean
  were walked over and dropped. (6) no history — N/A.
Formula admission: none (Cauchy §12.2F and Brown–Conrady §12.2B already in file; no new rows).
FORBID: generic overlays, plasmaBuffer double-read, any change at silence.
A PACKING: display RGBA (passthrough grade) — unchanged.
