# Coordinator review — opus/cload-sweep-9 (LIST rows 176–196, files 161–180 of 267)

Row 189 (sph-fluid-density) was excluded at the freeze as an intermediate pass. HEAD is origin/main a706f06. Triage: none of the 20 reads C (literal or helper), none is in multipassRegistry or a nextShader chain; galaxy-compute was checked by its fork as a single pass with no other state. Before the gates the branch merged origin/main 51cabea (chunk 8 merged); no chunk-9 file was touched on main.

**Method.** Same as chunks 2–8: every file rendered at HEAD and NEW (SwiftShader, 256²) at the saved defaults, mouse 0.5,0.5, audio 0.3,0.2,0.1 — frames 40 vs 39 at a 0.1 s step; frame 1 with zero C; a magenta foreign seed at frame 3; T0 = 600 with loud audio and mouse down (no NaN in any file). Eleven files showed a seeded frame 3 above zero-C frame 1; NEW frame 3 with vs without the seed is 0.0% in all eleven. Files static frame-to-frame on HEAD (neon-edge-diffusion, perspective-tilt) stay 0.0% on NEW. Pointer-, click-, beat- and moving-source reads were measured by the forks with harness copies (NOFB isolation at 60 and 10 fps steps); see NOTES-f1…f10.

**Timing.** All 20 re-timed on a quiet box after the forks finished: interleaved, 10 rounds × 4 frames, paired median vs HEAD, byte-identical HEAD-copy control. The forks' numbers (load 12–25; up to 1.68) are superseded; the four files flagged as at risk (perspective-tilt, split-dimension, vaporwave-horizon, digital-waves) all came in ≤ 1.25, so no trims were needed. Highest: digital-waves 1.25.

| file | 256² | 384² |
|---|---|---|
| spectral-rain | 1.19 (ctl 0.98) | 1.17 (ctl 0.98) |
| mouse-julia-morph | 1.04 (ctl 0.99) | 1.04 (ctl 0.99) |
| hex-mosaic | 1.05 (ctl 1.02) | 1.05 (ctl 1.03) |
| galaxy-compute | 1.02 (ctl 1.04) | 1.11 (ctl 0.96) |
| cyber-grid-pulse | 1.16 (ctl 1.01) | 1.16 (ctl 0.92) |
| neon-edge-diffusion | 0.96 (ctl 0.98) | 1.00 (ctl 1.03) |
| film-cross-process | 1.23 (ctl 1.01) | 1.16 (ctl 1.01) |
| bismuth-crystallizer | 1.11 (ctl 1.00) | 1.06 (ctl 0.97) |
| velvet-scatter-bloom | 1.08 (ctl 1.01) | 1.03 (ctl 0.97) |
| vaporwave-horizon | 1.22 (ctl 0.98) | 1.20 (ctl 1.01) |
| split-dimension | 1.24 (ctl 1.00) | 1.22 (ctl 0.99) |
| moire-interference | 1.17 (ctl 1.01) | 1.14 (ctl 0.99) |
| vhs-tracking-mouse | 1.19 (ctl 1.03) | 1.16 (ctl 1.02) |
| perspective-tilt | 1.23 (ctl 1.02) | 1.21 (ctl 0.98) |
| cursor-aura-explosion | 1.20 (ctl 0.97) | 1.22 (ctl 1.02) |
| mouse-polarized-light-field | 1.10 (ctl 1.04) | 1.18 (ctl 1.00) |
| kaleido-portal-interactive | 1.11 (ctl 1.00) | 1.10 (ctl 0.99) |
| digital-waves | 1.25 (ctl 1.02) | 1.23 (ctl 1.02) |
| refractive-bubbles | 1.10 (ctl 1.01) | 1.08 (ctl 0.97) |
| gen-aetherial-chromatic-tesseract | 1.07 (ctl 1.04) | 1.11 (ctl 1.07) |

## Verdicts

| # | file | C-read idea | other idea | rescue / fork fix | verdict |
|---|---|---|---|---|---|
| 176 | spectral-rain | wet glass film: held wetness (τ 0.2 s) weakens the chromatic split, faint cool sheen | drop bead lensing (no extra fetches) | fork: τ 0.6 → 0.2 s (whole pane stayed wet) | PASS. Flat-window lift: rain covers the frame (meanL +0.005–0.007) |
| 177 | mouse-julia-morph | filament morph trails: held trap glow (τ 0.3 s), violet deficit | exterior equipotential lines | fork: Fatou shading rejected (flat lift); gain trimmed | PASS. Mostly pointer-driven |
| 178 | hex-mosaic | closing-window hysteresis: held clear amount (τ 0.35 s) shows the sharp photo | hand-blown pane thickness | none | PASS. Pointer-driven; pane thickness 4.7% px >4/255 |
| 179 | galaxy-compute | core-flare light echo: bass-onset state at texel (0,0), ring expands ~0.9 s | HII star-forming knots | none (single pass, no other state; in scope) | PASS. Beat-only; small galaxy at default zoom |
| 180 | cyber-grid-pulse | captured-cell phosphor release: held capture (τ 0.12 s), cyan deficit | HUD lock-on corner brackets | fork: τ 0.3 s flooded the frame | PASS. Global lift meanL 0.585→0.606 (crest sweeps every cell) |
| 181 | neon-edge-diffusion | cursor-excited gas persistence: held edge excitation (τ 0.35 s) | overdriven white-hot core | none | PASS. Pointer-driven; still photo = HEAD |
| 182 | film-cross-process | dye-layer development lag: per-channel held dye densities (τ 0.10 / 0.05 / 0 s), clamped ±0.3 of live | edge-fog light piping | fork: bromide drag too costly (1.28–1.57) → edge fog | PASS. Lag is mixed in bounded 0..1 dye space (A holds dye, not display colour); 0% on a still photo |
| 183 | bismuth-crystallizer | fresh-oxide wake: held terrace lip (τ 0.22 s), straw-gold deficit | growth striations | fork: drag wash trimmed (+0.072 → +0.044 meanL) | PASS |
| 184 | velvet-scatter-bloom | brushed-pile shading mark: held brush (τ 0.9 s), dark warm track | pile fibre-tip glints | none | PASS. Pointer-driven; glints 3.2% px >4/255 |
| 185 | vaporwave-horizon | neon phosphor persistence: held cyan/magenta line cores (τ 0.1 s), floor only | sun glitter path | fork: cost trimmed 1.68 → 1.26 (glitter column-gated, C read floor-only) | PASS |
| 186 | split-dimension | dimensional hysteresis: held side (τ 0.25 s) trails the old dimension behind the cut | slip-tear lip | none | PASS. Pointer-driven; defaults = HEAD |
| 187 | moire-interference | fringe afterimage: held null depth (τ 0.25 s), pale complement | white-light chromatic fringes | fork: gain 0.35 → 0.2 (washed the frame) | PASS. Flat-window pale lift while the pointer moves |
| 188 | vhs-tracking-mouse | AGC recovery tail: held AGC (τ 0.35 s) | dropout compensator (1H substitution) | none | PASS. Compensator 4.6% px >4/255 |
| 190 | perspective-tilt | hand-held card inertia: pointer offset at texel (0,0), first-order lag (τ 0.15 s) | print gloss highlight | none | PASS. Pointer-driven; defaults = HEAD |
| 191 | cursor-aura-explosion | retinal afterimage of the bow: held ring strength + hue (τ 0.22 s), complementary hue | droplet corona | fork: τ/gain trimmed (broad wash) | PASS. Corona 6.1% px >4/255 |
| 192 | mouse-polarized-light-field | liquid-crystal switching lag: held retardation eases (τ 0.18 s) | Michel-Lévy high-order white | none | PASS. Michel-Lévy wash 28.3% px >4/255, meanAbs 0.0069 |
| 193 | kaleido-portal-interactive | lip afterglow trail: held lip glow (τ 0.1 s) | throat shading | fork: τ 0.2 / gain 0.5 washed a band | PASS. Throat shading 21.8% px >4/255, meanL −0.008 |
| 194 | digital-waves | phosphor crest persistence: held crest (τ 0.15 s) | cursor bow wake (spring velocity from C) | **RESCUE** (see below) | PASS after rescue |
| 195 | refractive-bubbles | glint streak persistence: held specular glint (τ 0.12 s) | ball-lens caustic | fork: contact walls dropped (dashes at 10 fps) | PASS |
| 196 | gen-aetherial-chromatic-tesseract | edge phosphor trace: held box-edge light (τ 0.15 s) | mirror-fold seam | fork: τ 0.25 → 0.15 (stepped spikes) | PASS. Trace lifts meanL ~0.01 |

**One rescue changes behaviour while the pointer moves: digital-waves.** HEAD kept its spring cursor in `extraBuffer[133..138]`, which the engine zeroes every frame, while thread (0,0) rewrote it mid-dispatch; workgroups saw either (0,0) or the raw mouse, and two identical HEAD runs differ on 0.5% px in the interaction zone. The spring position and velocity now live in C texels (0,0)/(1,0) and every thread integrates the same state: NEW runs are bit-identical, and the spring actually glides while the pointer moves (a resting pointer converges to the same picture). Five other files keep dead spring state in extraBuffer that is deterministic (no race); those are listed as open calls, not rescued.

No coordinator code fixes this chunk.

## Open calls (listed, not fixed)
- Dead (deterministic) extraBuffer[133..] spring state, so the spring never engages: spectral-rain, kaleido-portal-interactive (also click spin), split-dimension, moire-interference (their JSON descriptions still promise a sprung seam/pointer), film-cross-process.
- Pointer-, press- or beat-only reads (0% with a still pointer at defaults): hex-mosaic, neon-edge-diffusion, velvet-scatter-bloom, split-dimension, moire-interference (at the default pointer the moiré itself is flat), perspective-tilt, kaleido-portal-interactive, mouse-julia-morph (mostly), vhs-tracking-mouse; galaxy-compute is beat-only and small at the default zoom; film-cross-process needs a moving source.
- Flat-window or broad gentle changes: spectral-rain wet film, cyber-grid-pulse (meanL +0.021), moire-interference afterimage while moving, vaporwave-horizon (a vertical pointer move flashes the whole floor ~0.2 s), bismuth-crystallizer fast-drag gold wash (+0.044 meanL), tesseract trace (+0.01). Other ideas above 3% px >4/255 at defaults: mouse-polarized-light-field 28.3%, kaleido-portal-interactive 21.8%, cyber-grid-pulse brackets 13.8%, film-cross-process edge fog 9.0%, cursor-aura-explosion 6.1%, hex-mosaic 4.7%, vhs-tracking-mouse 4.6%, velvet-scatter-bloom 3.2%.
- Stepped copies at a 10 fps step: split-dimension (fast drag), gen-aetherial-chromatic-tesseract (near the spikes).
- film-cross-process: Contrast Punch is inert on HEAD (`scurve()` computes `s` and never uses it).
- galaxy-compute: sliders are labelled Gravity / Damping / Star Size / Pattern Opacity but drive zoom / pan x / pan y / opacity.
- mouse-julia-morph: Iteration Depth moves 0% at the default pointer; Ripple Blend needs clicks.
- mouse-polarized-light-field: Polarization Angle endpoints coincide (π period); treble shimmer uses raw time; uv lacks the half-texel offset.
- vaporwave-horizon: Curve Strength is inert at pointer x = 0.5. velvet-scatter-bloom: Light Angle wraps a full turn, Edge Bloom weak on smooth sources.
- cyber-grid-pulse: pulseSpeed multiplies time and includes bass (phase jumps). neon-edge-diffusion: Ripple Strength inert without clicks; uv lacks the half-texel offset.
- bismuth-crystallizer: `IOR_BISMUTH` unused on HEAD. refractive-bubbles: HEAD's idea numbering repeats.
