# Coordinator review — opus/cload-sweep-8 (LIST rows 155–175, files 141–160 of 267)

Row 158 (murmuration-flock) was excluded at the freeze as an intermediate pass. HEAD is origin/main 1d0bfe9. Triage: none of the 20 reads C (literal or helper), none is in multipassRegistry or a nextShader chain. Before the gates the branch merged origin/main a706f06 (chunks 6 and 7 merged); no chunk-8 file was touched on main.

**Method.** Same as chunks 2–7: every file rendered at HEAD and NEW (SwiftShader, 256²) at the saved defaults, mouse 0.5,0.5, audio 0.3,0.2,0.1 — frames 40 vs 39 at a 0.1 s step; frame 1 with zero C; a magenta foreign seed at frame 3; T0 = 600 with loud audio and mouse down (no NaN in any file).

Seven files showed a seeded frame 3 above zero-C frame 1 (breathing-kaleidoscope-morph, quantized-ripples, scan-slice, cyber-halftone-scanner, gravity-well, neon-contour-interactive, speed-lines-focus): NEW frame 3 with vs without the seed is 0.0% in all seven. Every file static frame-to-frame on HEAD (chrono-luma-slit-scan, steampunk-gear-lens, knitted-fabric, biomimetic-scales) is still 0.0% N vs N−1 on NEW. Pointer-, click- and beat-driven reads were measured by the forks with harness copies (NOFB isolation at 60 and 10 fps steps); see NOTES-f1…f10.

**Timing.** All 20 re-timed on a quiet box after the forks finished: interleaved, 10 rounds × 4 frames, paired median vs HEAD, byte-identical HEAD-copy control. The forks' numbers (load 7–24; up to 1.85) are superseded. Highest: gravity-well-em 1.29 at 256².

| file | 256² | 384² |
|---|---|---|
| breathing-kaleidoscope-morph | 1.09 (ctl 1.03) | 1.01 (ctl 1.01) |
| radial-hex-lens | 1.02 (ctl 0.95) | 1.08 (ctl 0.99) |
| gravity-well-em | 1.29 (ctl 1.01) | 1.21 (ctl 0.98) |
| chrono-luma-slit-scan | 1.23 (ctl 1.07) | 1.24 (ctl 1.00) |
| quantized-ripples | 1.27 (ctl 0.99) | 1.24 (ctl 1.00) |
| fiber-optic-weave | 1.21 (ctl 1.07) | 1.12 (ctl 1.01) |
| scan-slice | 1.11 (ctl 1.00) | 1.10 (ctl 1.01) |
| steampunk-gear-lens | 1.20 (ctl 1.00) | 1.26 (ctl 0.99) |
| pixel-stretch-interactive | 1.00 (ctl 1.00) | 1.04 (ctl 1.00) |
| speed-lines-focus | 1.06 (ctl 0.99) | 1.06 (ctl 1.00) |
| knitted-fabric | 1.14 (ctl 1.03) | 1.19 (ctl 1.05) |
| interactive-rgb-split | 1.11 (ctl 1.02) | 1.10 (ctl 1.04) |
| rainbow-cloud | 0.99 (ctl 0.96) | 1.09 (ctl 1.03) |
| hybrid-chromatic-liquid | 1.04 (ctl 1.04) | 1.12 (ctl 1.00) |
| gravity-well | 1.10 (ctl 0.98) | 1.10 (ctl 0.98) |
| chromatic-swirl | 1.16 (ctl 0.97) | 1.10 (ctl 0.96) |
| cyber-halftone-scanner | 1.17 (ctl 1.01) | 1.14 (ctl 1.03) |
| biomimetic-scales | 1.21 (ctl 1.01) | 1.18 (ctl 0.99) |
| neon-contour-interactive | 1.10 (ctl 1.01) | 1.09 (ctl 1.00) |
| gen-harmonic-ferrofluid-kinetics | 1.03 (ctl 1.02) | 1.00 (ctl 1.02) |

## Verdicts

| # | file | C-read idea | other idea | rescue / fork fix | verdict |
|---|---|---|---|---|---|
| 155 | breathing-kaleidoscope-morph | mirror-seam glint trail: held glint (τ ~0.3 s), gated by mirror strength | bevel prism fringe | fork: whole star lingered / combed copies → wider seam profile, shorter fade | PASS. Fringe moves 6.0% px >4/255 at defaults |
| 156 | radial-hex-lens | photoreceptor light adaptation: held adapted luma (τ 0.3 s), gain bounded 0.6–1.6 | corneal thin-film iridescence | none | PASS. Pointer-driven; iridescence 3.5% px >4/255 |
| 157 | gravity-well-em | photon-sphere ring-down: held ring (τ ~0.2 s), never inside the shadow | n=2 photon subring | **RESCUE** (see below) | PASS after rescue |
| 159 | chrono-luma-slit-scan | hand-slit afterimage: held swath, swept between last and current pointer (τ 0.4 s) | drag time-dilation | none (HEAD already handles the output ring); both ideas gated to rings ≥ 3 layers | PASS. Needs a held drag, a moving source, ring ≥ 3; identical to HEAD otherwise |
| 160 | quantized-ripples | drying wet trail: held crest wetness (τ 0.6 s) | wet-film glint | none | PASS. Small wake at defaults (1.2% px >4/255) |
| 161 | fiber-optic-weave | plucked-fibre ring-down: held pluck (τ 0.5 s) drives a travelling bend wave at HEAD's 1.27 Hz | ring-down bend leakage | fork: gain 0.02 → 0.045 | PASS. Pointer-driven; defaults = HEAD |
| 162 | scan-slice | scan-lamp wake: held lamp line (τ 0.4 s), cyan deficit | line-sensor fixed-pattern streaks | fork: slice-coverage hold gave 0% | PASS. A fast sweep leaves a cyan wash (+0.08 meanL) for ~0.4 s |
| 163 | steampunk-gear-lens | tooth persistence blur: held brass rim (τ 0.12 s), gain 0.5 | loupe lateral colour | fork: gain 0.6 → 0.5 | PASS. Shows on spin/drag/click; default Speed does not spin |
| 164 | pixel-stretch-interactive | tear inertia: held tear direction (τ 0.2 s) | streak grain | fork: bloom afterglow and snap-back rejected (too faint) | PASS. Pointer-driven |
| 165 | speed-lines-focus | whip-pan surge: spring state at texels (0,0)/(1,0); velocity boosts blur and line contrast | screentone ground | **RESCUE** (see below) | PASS after rescue |
| 166 | knitted-fabric | stretch bagging: held strain (τ 0.6 s) drives yarn thinning and gap darkening | slub yarn | none | PASS. Slub moves 11.5% px >4/255 at defaults |
| 167 | interactive-rgb-split | lens-element inertia: optical axis at texel (0,0) glides (τ 0.15 s) | decentred-element lateral colour (relative to green) | none | PASS. Pointer-driven; defaults = HEAD |
| 168 | rainbow-cloud | fallstreak-hole refill: held punch (τ ~0.6 s) thins the march density | virga plume | fork: comb of stripes → sparse filaments | PASS. Pointer-driven; defaults = HEAD |
| 169 | hybrid-chromatic-liquid | cursor wake ripples: held cursor pull (τ 0.5 s) bends the sample point | churned foam | fork: ripple strength doubled | PASS. Pointer-driven; defaults = HEAD |
| 170 | gravity-well | orbital hot-spot afterglow: held hot disk light (τ 0.3 s), 2600 K deficit | photon-ring ring-down (held bass, τ 0.5 s) | fork: hold only the hot part (broad smear before) | PASS. Ring-down beat-only |
| 171 | chromatic-swirl | vortex spin-down wake: held static twist (τ 0.5 s, clamped ±40) | spin-down scatter haze (λ⁻⁴) | none | PASS. Pointer-driven; defaults = HEAD |
| 172 | cyber-halftone-scanner | latent drum charge: per-ROW held beam excitation (τ 0.3 s), one texel per row | dot gain | fork: per-pixel read cost 1.38 → per-row; dot gain halved | PASS. Dot gain meanL 0.439→0.453 |
| 173 | biomimetic-scales | erector-muscle settle: held lift force + push angle (τ 0.45 s) | lateral-line pores | none | PASS. Pointer-driven |
| 174 | neon-contour-interactive | de-ionization afterglow: held display colour (τ 0.12 s), orange deficit | unlit tube glass | fork: glass narrowed from 45% px | PASS. Glass moves 36% px >4/255, meanAbs 0.012, meanL 0.290→0.302 |
| 175 | gen-harmonic-ferrofluid-kinetics | viscous mound relaxation: mound state at texel (0,0); rise τ 0.12 s, slump τ 0.6 s, trail τ 0.2 s | flux-concentrated spikes | none | PASS. Press-driven; defaults = HEAD |

**Two rescues change a default picture: gravity-well-em and speed-lines-focus.** Both HEADs kept per-frame pointer state in `extraBuffer[133..]`, which the engine zeroes every frame (§3b), while thread (0,0) rewrote it mid-dispatch. Each workgroup therefore saw either 0 or the current value, so the picture tore in workgroup tiles and was not deterministic: two HEAD runs with identical inputs differ on 45.4% px (gravity-well-em, the magnetic hue swirl strobes in tiles) and 48.1% px (speed-lines-focus, torn vertical bands with the burst centred on (0,0) in some columns). The state now lives in C (single texels at (0,0)/(1,0)); every thread reads the same previous-frame value, and NEW runs are bit-identical. Proof renders: `/tmp`-side fork scratch, described in NOTES-f2 and NOTES-f5. gravity-well-em at defaults moves 12.3% px vs HEAD; speed-lines-focus's burst is now always centred on the sprung pointer.

No coordinator code fixes this chunk.

## Open calls (listed, not fixed)
- Pointer-only reads (0% with a still pointer at defaults): radial-hex-lens, fiber-optic-weave, pixel-stretch-interactive, interactive-rgb-split, rainbow-cloud, hybrid-chromatic-liquid, chromatic-swirl, biomimetic-scales, gen-harmonic-ferrofluid-kinetics (press), steampunk-gear-lens (spin/drag/click at default Speed), chrono-luma-slit-scan (held drag + moving source + ring ≥ 3); gravity-well's ring-down is beat-only.
- Broad gentle default-picture changes from the other idea: neon-contour-interactive glass (36% px >4/255, meanL +0.012), cyber-halftone-scanner dot gain (meanL +0.014), knitted-fabric slub (11.5%), breathing-kaleidoscope-morph fringe (6.0%), radial-hex-lens iridescence (3.5%), scan-slice streaks (3.9%).
- steampunk-gear-lens, scan-slice: spring state in extraBuffer[133..138] is zeroed every frame, so spring tracking never engages (same class as the rescues; not needed to pass, left as is). steampunk-gear-lens adds relief to source depth (inverted-depth open call).
- scan-slice: a fast sweep leaves a cyan wash (+0.08 meanL) for ~0.4 s.
- breathing-kaleidoscope-morph, gravity-well-em: a fast drag at a 10 fps step shows 2–3 soft stepped echoes.
- chromatic-swirl: on a fast pointer the held and live twist meet in a fold that relaxes within ~0.5 s; HEAD is dark at defaults (meanL 0.19).
- chrono-luma-slit-scan: HEAD fades in from an empty ring over many frames.
- quantized-ripples: Damping and Decay Mode only shape click ripples.
- fiber-optic-weave: uv lacks the half-texel offset; HEAD's header called A "display RGBA" (it held pre-ACES RGB).
- interactive-rgb-split: Angle Offset is inert in the default radial mode.
- cyber-halftone-scanner: Scan Speed multiplies time (jumps when dragged); the field shear steps per frame.
- biomimetic-scales: bass shifts the grid density, so a held force can briefly land on the neighbouring scale (bounded, decays).
- hybrid-chromatic-liquid: HEAD tone-maps only the glint, not the photo.
- neon-contour-interactive: HEAD's in-code idea numbering repeats. gen-harmonic-ferrofluid-kinetics: iridescence uses raw time.
- radial-hex-lens: the bounded transient gain is applied per frame (decay is real-time).
