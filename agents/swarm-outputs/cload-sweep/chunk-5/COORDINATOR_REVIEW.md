# Coordinator review — opus/cload-sweep-5 (LIST rows 94–114, files 81–100 of 267)

Row 108 (log-polar-droste) was excluded when the list was frozen, so this chunk has 20 files. HEAD is origin/main 74a15b1. None of the 20 read C, and none is in multipassRegistry or a nextShader chain. The branch merged origin/main aba5a8e (chunk 4) before the gates; main touched none of these files.

**Method.** This is the same review as chunks 2–4. Every file was rendered at HEAD and at NEW (SwiftShader, 256²) with `agents/mr_render.mjs`, at the saved defaults, mouse 0.5,0.5 and audio 0.3,0.2,0.1:
- frames 40 vs 39 at a 0.1 s step;
- frame 1 with zero C;
- a magenta foreign seed in C at frame 3;
- T0 = 600 with loud audio (1,1,1) and mouse down.

Where seeded frame 3 differed from zero-C frame 1, NEW was rendered at frame 3 with and without the seed. This covered hypercube, neural-fractal, stellar-mycelium, rainbow-clouds, lighthouse, quantum-foam, quantum-fractal and galaxy: 0.0% difference in all eight. The gap is each read warming up, not latching. Reads that need the pointer, a beat or a moving source were measured by the forks with harness copies (NOFB-isolated, at 60 fps and 10 fps steps). Their figures are in NOTES-f1…f10.

**Timing.** All 20 files were re-timed after the forks had finished, on a quiet box, with `agents/mr_ab_sweep.mjs`: interleaved, 10 rounds × 4 frames, paired median vs HEAD, with a byte-identical HEAD copy as the noise control. The control read 0.95–1.07. The forks' timings were taken at load averages near 30 and are superseded.

## Verdicts

| # | file | C-read idea | other idea | rescue | verdict |
|---|---|---|---|---|---|
| 94 | gen-ethereal-chrono-flora-loom | phosphorescent petal afterglow: the shuttle lamp charges what it lights; real-time τ 1 s, same-surface gate, deficit only | plain-weave cloth | fork: two earlier designs showed 0% | PASS. Weak while the shuttle is far (open call) |
| 95 | hybrid-sdf-plasma | form-roller ink memory: last sheet's key-plate coverage ghosts and wears off (τ 0.15 s) | ink-fountain key zones | none | PASS. Needs a changing picture |
| 96 | spec-hypercube-projection | vector-scope phosphor trails of the turning wireframe (τ 0.12 s); fetch gated to the bounding box | w = 0 cross-section beads | none | PASS |
| 97 | blueprint-reveal-guided | cyanotype after-print where the lens just passed (τ 0.35 s), palette from the current photo | sheet fold creases | none | PASS. Needs pointer motion |
| 98 | gen-neural-fractal-hdr | refractory afterhyperpolarisation: a cool, dimmed wake behind the wavefront (τ 0.35 s) | synaptic sparks | none | PASS |
| 99 | gen-stellar-mycelium-overdrive | phosphorescent pulse wake along the strands (τ 0.4 s, same-surface gate) | cosmological redshift | none | PASS |
| 100 | gen-bioluminescent-mycelial-nexus | luciferin afterglow: lit hyphae fade teal, reprojected into the previous camera with a same-surface gate (τ 0.25 s) | spore dust | none | PASS. Treble-driven (open call) |
| 101 | volumetric-rainbow-clouds | evaporation hysteresis: cloud forms at once and evaporates slowly (τ 1.2 s) | cloud glory | fork: invisible, then hard blobs | PASS. Weak at the default Flow Speed |
| 102 | selective-color | hand-tint wash lingers: held island coverage and hue-window tint (τ 0.35 s) re-weight this frame's tint | watercolour tide line | none | PASS. 0% with a still pointer (open call) |
| 103 | lighthouse-reveal | scotopic afterimage: held reveal, drawn as a cool rod-vision luma lift of this frame's picture (τ 0.4 s) | drizzle glints in the shaft | none | PASS. C carries a scalar only, which feeds the pre-ACES lift (state, not colour) |
| 104 | gen-quasicrystal-iridescence | viscous film healing: a pointer dimple thins the film and climbs back through the interference colours (τ 0.45 s) | Fibonacci terrace steps | fork: first version 0.1% | PASS. Pointer only |
| 105 | quantum-foam-bilateral | temporal bilateral tap: last output as one more range-gated kernel tap (§12.9 I), 0.9·exp(−dt/0.12 s) | Casimir dimming in narrow necks | none | PASS. Halves HEAD's per-frame re-roll sparkle; moving edges stay sharp |
| 106 | astral-kaleidoscope-julia | filament afterglow (τ 0.25 s), deficit only | reflection-order dimming (R^n per wedge) | fork: read too weak, loss too dark | PASS. The dimming moves 76% px, meanL 0.333 → 0.311 (open call) |
| 107 | luma-slice-interactive | leak fogging: held light-leak exposure (τ 0.5 s) as a warm fog | torn paper fibre edge | fork: fibre band covered 41% px | PASS. Weak with a still pointer |
| 109 | vortex-prism | vortex inertia: the eye eases to the pointer (0.15 s), the twist spins up/down with bass (0.12/0.45 s); state read from texel (0,0) | dimple caustic ring | fork: per-texel load cost 1.26–1.40x | PASS |
| 110 | scanline-sorting | sort relax-back wake: held band coverage (τ 0.6 s), only the deficit sorts | CCD charge bloom | fork: wake tiles washed pale | PASS. Subtle on smooth sources |
| 111 | quantum-fractal | decoherence wake of the nodal lines: held phase opposition (τ 0.2 s) | eigenstate shells | fork: first version 0.1% | PASS |
| 112 | luma-topography | thermal inertia of sun-warmed slopes: held lamp/flash energy (τ 0.6 s) glows dull red | Lehmann hachures | fork: broad wash after a fling | PASS. Re-timed 1.21/1.19 (fork measured up to 1.77 under load) |
| 113 | spec-importance-sampled-bokeh | focus-motor slew: the focus point and focal depth ease in real time (0.15/0.25 s); A = lens state | longitudinal-colour bokeh fringing | fork: onion rings averaged to 0% | PASS. Pointer only |
| 114 | galaxy (galaxy-sim) | star-formation afterglow behind the density wave: held arm mask (τ 1.2 s), reprojected for pointer parallax | central stellar bar | none | PASS. Re-timed 1.27/1.22, the highest in the chunk |

Every read decays in real time from a frame clock stored in A, except quantum-foam-bilateral, whose tap weight is also real-time. No file in this chunk uses a per-frame k.

## Coordinator decisions

- **Timing re-checks.** I re-timed every file the forks flagged (luma-topography, lighthouse-reveal, selective-color, luma-slice, galaxy, the bokeh). All are at or below 1.27x on the quiet box, so no trims were needed.
- **astral-kaleidoscope-julia, mirror-loss dimming.** Each wedge is dimmed by (0.955, 0.975, 0.96)^n for n reflections, which darkens the fan sector by sector (meanL −0.022). I looked at the HEAD | NEW | diff panel: the look is preserved and the dimming reads as a subject-native mirror loss, not a blanket darkening. Kept, and listed.
- **gen-ethereal-chrono-flora-loom, N vs N−1.** This rose from 76.4% to 88.7% at the 10 fps step. All of it is the weave texture moving with the cloth's twist; without the weave, NEW equals HEAD. In the panel the weave is a soft surface pattern, not a strobe. Kept.

## Timing (paired median vs HEAD; columns are HEAD, HEAD-copy, NEW)

| file | 256² | 384² |
|---|---|---|
| gen-ethereal-chrono-flora-loom | 1.00 1.03 0.95 | 1.00 1.05 0.95 |
| hybrid-sdf-plasma | 1.00 1.01 1.13 | 1.00 1.00 1.11 |
| spec-hypercube-projection | 1.00 1.03 1.16 | 1.00 1.00 1.16 |
| blueprint-reveal-guided | 1.00 1.04 1.02 | 1.00 0.98 1.08 |
| gen-neural-fractal-hdr | 1.00 0.98 0.98 | 1.00 1.01 1.02 |
| gen-stellar-mycelium-overdrive | 1.00 0.99 0.99 | 1.00 1.01 1.00 |
| gen-bioluminescent-mycelial-nexus | 1.00 1.02 1.03 | 1.00 1.01 1.04 |
| volumetric-rainbow-clouds | 1.00 1.03 1.02 | 1.00 1.04 1.01 |
| selective-color | 1.00 1.01 1.03 | 1.00 1.05 1.12 |
| lighthouse-reveal | 1.00 1.00 1.10 | 1.00 1.00 1.13 |
| gen-quasicrystal-iridescence | 1.00 1.04 0.90 | 1.00 1.04 0.91 |
| quantum-foam-bilateral | 1.00 0.99 1.04 | 1.00 0.98 1.00 |
| astral-kaleidoscope-julia | 1.00 1.04 0.96 | 1.00 1.05 0.88 |
| luma-slice-interactive | 1.00 1.06 1.18 | 1.00 1.04 1.17 |
| vortex-prism | 1.00 0.95 1.03 | 1.00 0.98 1.00 |
| scanline-sorting | 1.00 0.99 1.10 | 1.00 1.02 1.05 |
| quantum-fractal | 1.00 1.00 1.04 | 1.00 0.98 1.09 |
| luma-topography | 1.00 1.02 1.21 | 1.00 0.99 1.19 |
| spec-importance-sampled-bokeh | 1.00 1.02 1.07 | 1.00 0.98 1.00 |
| galaxy | 1.00 1.07 1.27 | 1.00 0.98 1.22 |

All files are at or below 1.27.

## Review measurements (HEAD vs NEW, 256²)

Each pixel figure is the share of pixels that differ by more than 4/255.

| file | @40 | N-1 vs N (HEAD → NEW) | frame 1 | foreign seed f3 | T600 loud meanL (HEAD → NEW) |
|---|---|---|---|---|---|
| gen-ethereal-chrono-flora-loom | 25.6% | 76.4 → 88.7 | 26.1% | 26.3% | 0.685 → 0.685 (NaN 0) |
| hybrid-sdf-plasma | 8.5% | 0.0 → 0.0 | 8.5% | 8.5% | 0.317 → 0.318 (NaN 0) |
| spec-hypercube-projection | 1.5% | 5.7 → 5.9 | 0.2% | 0.9% | 0.502 → 0.502 (NaN 0) |
| blueprint-reveal-guided | 1.7% | 0.0 → 0.0 | 1.7% | 1.7% | 0.489 → 0.489 (NaN 0) |
| gen-neural-fractal-hdr | 11.7% | 59.5 → 62.4 | 7.2% | 10.1% | 0.57 → 0.57 (NaN 0) |
| gen-stellar-mycelium-overdrive | 31.9% | 87.6 → 87.7 | 15.6% | 24.9% | 0.706 → 0.712 (NaN 0) |
| gen-bioluminescent-mycelial-nexus | 7.1% | 93.5 → 93.8 | 0.0% | 0.0% | 0.466 → 0.504 (NaN 0) |
| volumetric-rainbow-clouds | 3.8% | 65.7 → 64.6 | 3.1% | 4.1% | 0.72 → 0.723 (NaN 0) |
| selective-color | 0.0% | 0.1 → 0.1 | 0.0% | 0.0% | 0.521 → 0.521 (NaN 0) |
| lighthouse-reveal | 20.2% | 95.0 → 95.1 | 0.2% | 5.6% | 0.409 → 0.419 (NaN 0) |
| gen-quasicrystal-iridescence | 11.5% | 74.9 → 76.2 | 13.1% | 13.1% | 0.527 → 0.528 (NaN 0) |
| quantum-foam-bilateral | 59.0% | 96.6 → 93.1 | 4.2% | 59.9% | 0.519 → 0.518 (NaN 0) |
| astral-kaleidoscope-julia | 76.3% | 97.9 → 97.3 | 75.0% | 76.0% | 0.351 → 0.328 (NaN 0) |
| luma-slice-interactive | 5.3% | 12.6 → 11.9 | 5.3% | 5.8% | 0.494 → 0.503 (NaN 0) |
| vortex-prism | 42.6% | 0.0 → 0.0 | 42.6% | 42.6% | 0.527 → 0.518 (NaN 0) |
| scanline-sorting | 0.9% | 0.0 → 0.0 | 0.9% | 0.9% | 0.45 → 0.451 (NaN 0) |
| quantum-fractal | 16.9% | 99.3 → 99.5 | 7.4% | 7.9% | 0.582 → 0.594 (NaN 0) |
| luma-topography | 11.8% | 0.0 → 0.0 | 11.8% | 11.8% | 0.226 → 0.22 (NaN 0) |
| spec-importance-sampled-bokeh | 9.4% | 0.0 → 0.0 | 9.4% | 9.4% | 0.701 → 0.702 (NaN 0) |
| galaxy | 41.6% | 18.4 → 24.1 | 6.5% | 12.2% | 0.343 → 0.374 (NaN 0) |

Seed vs no-seed at frame 3 (NEW): 0.0% for all eight files checked.

## Open calls (not fixed here, per LAW)

1. **Invisible or weak at defaults, by design (needs pointer motion, a beat, a cut or a moving source):**
   - selective-color, blueprint-reveal-guided, gen-quasicrystal-iridescence, spec-importance-sampled-bokeh and vortex-prism: pointer;
   - hybrid-sdf-plasma and scanline-sorting: a changing picture;
   - luma-slice-interactive: weak with a still pointer;
   - volumetric-rainbow-clouds: weak at the default Flow Speed;
   - the loom: weak while the shuttle is at the far end of its 18 s traverse;
   - gen-bioluminescent-mycelial-nexus: scales with treble, so nothing in silence.
2. **Brighter under loud audio at T600** (all bounded, max-hold with real-time decay):
   - gen-bioluminescent-mycelial-nexus 0.466 → 0.504;
   - galaxy 0.343 → 0.374;
   - quantum-fractal 0.582 → 0.594.
3. **astral-kaleidoscope-julia:** the reflection-order dimming moves 76% px and lowers meanL by 0.022 at defaults; more segments darken further.
4. **New A conventions, each documented in its header. Nothing else reads these A textures.** Most files now store state, not colour, in A: held scalars plus a frame clock and a band tag. Exceptions:
   - quantum-foam-bilateral keeps the shown colour in A.rgb, and quantum-fractal keeps display RG in A.rg;
   - gen-neural-fractal-hdr's A was raw HDR that nothing read and is now state;
   - galaxy's A was raw fields and is now state.
5. **HEAD behaviour, unchanged:**
   - Double gamma or double tone map: volumetric-rainbow-clouds, quantum-fractal, luma-topography.
   - Header names a pass that nothing chains: volumetric-rainbow-clouds.
   - `time*slider` jumps: spec-hypercube-projection, gen-stellar-mycelium-overdrive.
   - Sliders whose two endpoints look the same: the loom's Color Shift, the quasicrystal's Projection Angle.
   - Sliders that barely move the picture: selective-color's Radius, Desat. Strength and Mask Feather; astral-kaleidoscope-julia's Spiral and Aberration.
   - Coupled sliders: gen-neural-fractal-hdr's Iterations also sets exposure, and its Color Speed sets bloom.
   - luma-topography writes extraBuffer[133..138], which the engine zeroes.
   - Pixel origin: luma-slice-interactive uses gid/resolution, not pixel centres.
   - Pointer: vortex-prism treats mouse (0,0) as no pointer.
   - Vertical flip: the quasicrystal's generative y-flip puts its drainage upside down.
   - hybrid-sdf-plasma's param descriptions are stale.
   - galaxy reverses time in silence.
6. **Stale thumbnails** for all 20 files: `npm run thumbs:generate -- --stale`.
