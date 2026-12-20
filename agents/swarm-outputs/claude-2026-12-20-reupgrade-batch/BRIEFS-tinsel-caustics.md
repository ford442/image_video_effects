# Idea Card: gen-tinsel-caustics (2026-12-20, written before the WGSL edit)

HEAD render (SwiftShader, 384 px, t = 4, defaults): meanL 0.143 stand-in / 0.397 over a photo, nan 0, frameMs 61 / 66. Healthy; §3b found no defect (caustic `pow` bases are `abs`/positive, audio is bounded offset, pointer is in `scr` space). RESCUES: none.

```
SHADER: gen-tinsel-caustics
IDENTITY (one sentence): scalloped swags of foil tinsel garland with icicle strands hanging under them, twisting strips that flash toward the light, and the caustic net and flecks that light throws onto the picture; a held pointer is a draft, a click a tug.
KEEP VERBATIM: 4 saved params and roles (Tinsel = rows/strips/icicles, Caustics = thrown-light strength, Sway = swing, Foil = silver→gold→party); swagCurve; garland (3 layers of twisted strips, crinkle flash); icicles; causticNet; flecks; relight of the picture; foil mirrors the room (env offset); ACES on emissive only, clamped to 8; alpha; generated depth; pointer stir + click tug; bass swing, mids caustics, treble sparkle.
MECHANISM INTERROGATION:
  tactic 2: metallised-film tinsel comes in a holographic / prismatic grade whose embossed lines are a diffraction grating; light leaves its edges split into a rainbow that moves as the strip twists.
  tactic 5: lightweight tinsel strands move with the air itself (a draught or a breeze passes along a garland as a front), not only with a pendulum each; the file only has per-strand pendulums and the pointer draft.
  tactic 3: `edge` of the strip (|f| near the half-width) and the strip phase `face` are computed inside `garland` and thrown away after one `pow`.
  tactic 6: the file never reads C. The foil flashes are short pulses; an eye or a camera keeps a flash for a moment (persistence), which A → C can carry.
ADD (4 native ideas):
  1. Prismatic grating fringe on the foil edges (§12.9M grating equation: sin θm = λ/d − sin θi, λ = 650/550/450 nm, d = 1 µm) — the strip edges and the icicle strands throw a rainbow whose spectral position follows the strip's twist and the crinkle phase, so it sweeps B→G→R along a strand as it turns. Chosen over Cauchy dispersion (91 files, saturated); grating is on 2 files.
  2. Breeze front with pointer turbulence — a gust (9 s period, a closed form in t) travels across the garland as a coherent front: icicle tips flutter with a high-frequency wobble inside it, the strips' twist phase races as it passes, and it scales with Sway. The held pointer adds a short-wavelength turbulence where it blows (the same `near` footprint the draft already uses). Domain-native.
  3. Audio caustic focus sweep (§12.9K band-to-scale mapping, bounded offset) — a travelling focal band sharpens the caustic net (exponent falls, so the lines thin and brighten) and lifts the thrown flecks inside it. Its position is `t·rate + k·mids` (a bounded offset, never audio × time), its strength is mids + a little bass. Zero in silence.
  4. Sparkle afterglow in A → C (§12.9K envelope in history) — the foil glints and the flecks leave a decaying memory: `mem = max(spark, prev·0.93)` read from C.a with an exact `textureLoad`; the excess over the current spark is re-emitted in the foil colour, so each flash trails off instead of cutting. The first and only use of C in the file.
FORBID on this file: new springs or extraBuffer state, Cauchy / Beer-Lambert / lens-flare rows, IQ palettes, ripple rings (the tug already is one), a second caustic system, changing Tinsel / Caustics / Sway / Foil roles, anything that dims the picture further.
A PACKING: CHANGED and stated. HEAD: display RGBA, not read back. Now: A.rgb = display colour (unchanged, not read back), A.a = sparkle memory in 0..1 (read back from C.a). writeTexture alpha stays semantic coverage; only the A copy carries the memory.
PARAMS: no new params (no free uniform slot). Idea 1 and 4 ride the existing foil flash and the treble sparkle gain; idea 2 rides Sway (and the pointer); idea 3 rides audio only.
```
