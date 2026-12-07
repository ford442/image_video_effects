# Coordinator review — opus/cload-sweep-7 (LIST rows 135–154, files 121–140 of 267)

HEAD is origin/main 1d0bfe9. Triage at that commit: none of the 20 files reads C (no literal or helper reads), none is in multipassRegistry, and none is the target of a nextShader chain. tone-histogram is named as `prevShader` by tone-histogram-apply, but that field is declared in `src/types/ShaderDefinition.ts` and never read at runtime, so tone-histogram runs standalone with its own C. Main did not move during the chunk, so no merge was needed.

**Method.** Same as chunks 2–6. Every file was rendered at HEAD and NEW (SwiftShader, 256²) at the saved defaults, mouse 0.5,0.5, audio 0.3,0.2,0.1:
- frames 40 vs 39 at a 0.1 s step;
- frame 1 with zero C;
- a magenta foreign seed in C at frame 3;
- T0 = 600 with loud audio (1,1,1) and mouse down: no NaN in any file, all bounded.

Nine files showed a seeded frame 3 above zero-C frame 1 (fractal-noise-dissolve, mirror-dimension, liquid-volumetric-zoom, hyb-kaleidoscope-pulse, gen-solar-wind-ribbons, gen-abyssal-ferrofluid-singularity, reality-tear, particle-dreams-hdr, luma-magnetism). NEW frame 3 with vs without the seed: 0.0% in all nine. Every file that is static frame-to-frame on HEAD (encaustic, cmyk, temporal-slit-scan, paper-cutout, dimension-slicer, conv-fractal-kernel) is still 0.0% N vs N−1 on NEW: no smear. Pointer-, click- and beat-driven reads were measured by the forks with harness copies (NOFB isolation at the 60 fps and 10 fps steps); see NOTES-f1…f10.

**Timing.** All 20 re-timed on a quiet box after the forks finished: interleaved, 10 rounds × 4 frames, paired median vs HEAD, with a byte-identical HEAD-copy control. The forks' numbers (load 23–29; up to 1.73) are superseded. Highest: fractal-noise-dissolve 1.26 / 1.28.

| file | 256² | 384² |
|---|---|---|
| fractal-noise-dissolve | 1.26 (ctl 1.05) | 1.28 (ctl 0.96) |
| holographic_interference | 1.17 (ctl 1.00) | 1.13 (ctl 1.04) |
| encaustic-wax-blackbody | 1.14 (ctl 1.03) | 1.17 (ctl 1.04) |
| tone-histogram | 1.13 (ctl 0.99) | 1.02 (ctl 1.01) |
| luma-magnetism | 1.00 (ctl 0.99) | 1.10 (ctl 1.01) |
| cmyk-halftone-explosion | 1.10 (ctl 0.93) | 1.19 (ctl 0.96) |
| particle-dreams-hdr | 0.92 (ctl 1.01) | 0.95 (ctl 0.99) |
| mirror-dimension | 1.13 (ctl 1.02) | 1.15 (ctl 1.08) |
| conv-fractal-kernel | 1.06 (ctl 1.02) | 1.05 (ctl 1.03) |
| reality-tear | 1.22 (ctl 1.01) | 1.26 (ctl 1.04) |
| liquid-volumetric-zoom | 1.11 (ctl 0.98) | 1.19 (ctl 1.02) |
| hyb-kaleidoscope-pulse | 1.11 (ctl 1.04) | 1.11 (ctl 0.98) |
| gen-solar-wind-ribbons | 1.04 (ctl 1.07) | 1.01 (ctl 0.99) |
| temporal-slit-scan | 1.21 (ctl 1.05) | 1.23 (ctl 0.93) |
| gen-abyssal-ferrofluid-singularity | 0.93 (ctl 0.99) | 0.96 (ctl 0.99) |
| paper-cutout | 1.02 (ctl 0.99) | 1.05 (ctl 1.01) |
| chroma-shift-grid | 1.06 (ctl 0.99) | 1.05 (ctl 1.03) |
| mouse-voronoi-mosaic | 1.19 (ctl 0.98) | 1.26 (ctl 0.98) |
| dimension-slicer-guided | 1.07 (ctl 1.02) | 1.08 (ctl 0.97) |
| lenticular-holographic-shift | 1.24 (ctl 1.01) | 1.17 (ctl 0.96) |

## Verdicts

| # | file | C-read idea | other idea | rescue / fork fix | verdict |
|---|---|---|---|---|---|
| 135 | fractal-noise-dissolve | smouldering wake: held burn heat (τ 0.4 s), charred ember deficit | rising soot (held soot advected upward, 2 taps) | none | PASS |
| 136 | holographic_interference | live double-exposure interferogram: held reference phase (τ 0.2 s), fringes of equal displacement | time-average Bessel washout (J0 of bass) | none | PASS. Pointer-driven: 0% with a still object |
| 137 | encaustic-wax-blackbody | residual-heat melt wake: held heat (τ 0.45 s) as a blackbody ember | re-solidification crust front | none | PASS. Pointer-driven; still photo = HEAD |
| 138 | tone-histogram | spot-meter needle ballistics: needle at texel (0,0) glides (τ 0.22 s) | emulsion halation (reuses 4 taps) | none | PASS. Flat-window global glide while the pointer moves; 0% at rest |
| 139 | luma-magnetism | remanent filings print: held coverage (τ 0.35 s) | needle grains | none | PASS. Pointer-driven (0.7% px still) |
| 140 | cmyk-halftone-explosion | wet-ink doubling: held C/M/Y coverage (τ 0.1 s), K excluded | ink mottle | fork: trimmed from τ 0.18/gain 0.5 | PASS. Flat-window while pointer.x rotates the screen; clears in ~0.3 s |
| 141 | particle-dreams-hdr | warp-streak afterglow: held highlight (τ 0.18 s) | mote twinkle | none | PASS. Small at defaults (1.8% px on the synthetic source) |
| 142 | mirror-dimension | seam persistence: held seam shade (τ 0.15 s), deficit capped at half | eyepiece aperture | none | PASS. Eyepiece lowers meanL 0.467→0.454 |
| 143 | conv-fractal-kernel | focus pull: focal depth at texel (0,0) eases (τ 0.35 s) | focus breathing | fork: set-boundary afterimage could not show | PASS. Subtle; pointer- and depth-driven |
| 144 | reality-tear | ember wake: held rim heat (τ 0.35 s) | scorch trail (τ 1.6 s) | fork: widened held bands (stacked contours) | PASS |
| 145 | liquid-volumetric-zoom | zoom-burst highlight streaks: held highlight, τ 0.12 s / speed, dropped on layer wrap | aerial-perspective absorption | fork: first absorption tinted the frame blue | PASS |
| 146 | hyb-kaleidoscope-pulse | pulse wake: held pulse + star glow energy (τ 0.3 s) | pulse lens ripple (before the mirror fold) | fork: ring-only hold gave 0% | PASS. Faint global lift 2–3/255 from the star breathing |
| 147 | gen-solar-wind-ribbons | oxygen green-line afterglow: held core excitation (τ 0.7 s) | quenched red-line afterglow (τ 2.2 s) | none | PASS |
| 148 | temporal-slit-scan | long-exposure light trails: held highlight excess (τ 0.35 s) | Harris-shutter channel stagger | **RESCUE** (see below) | PASS after rescue |
| 149 | gen-abyssal-ferrofluid-singularity | draining film on retreating spikes: held tip (τ 0.15 s) | remanent spike field: held bass at texel (0,0) (τ 0.45 s), a second C read | none | PASS. Remanence is beat-only |
| 150 | paper-cutout | pressed dent memory: held click press (τ 1.2 s) | lamp pool | none | PASS. Click-driven; lamp pool moves 77% px >1/255 (34% >4/255) at defaults |
| 151 | chroma-shift-grid | pointer wake: held lens/chroma gain (τ 0.45 s) | finger-press dimple | none | PASS. Pointer-driven; defaults = HEAD |
| 152 | mouse-voronoi-mosaic | ghost came: old lead fades (τ 0.35 s) | hot solder (new seams cool, τ 0.5 s) | none | PASS. Click-driven; defaults = HEAD |
| 153 | dimension-slicer-guided | rift scar afterglow: held slab coverage (τ 0.2 s) | healing seam aberration | none | PASS. Pointer-driven; defaults = HEAD |
| 154 | lenticular-holographic-shift | ridge glint afterglow: held glint lobe in A.a (τ 0.18 s), clock at texel (0,0) | diffraction trail hue drift | none | PASS. Pointer-driven; defaults = HEAD |

**temporal-slit-scan rescue (changes the default picture in the app).** The app's history ring stores each frame's final output, not the input: `src/renderer/webgpu/frame.ts:221` copies `blitReadTex` into `historyTex`. HEAD reads older ring layers for older columns, so those columns only ever see the effect's own past output. On an 8-layer ring the left ~2/3 of the frame stays black forever (meanL 0.212 vs the source's 0.504, also at T0=600). The stock harness has a 1-layer ring, which hides it. The fix mixes taps in display space and gives every aged column 0.35 of the live frame per frame. On a 1-layer ring NEW is bit-identical to HEAD; on an 8-layer ring a still image converges to the source and an empty ring fills in ~0.75 s. Proof renders: fork harness copy with `RING=8` (`agents/mr_render_c7f7.mjs`, gitignored); see NOTES-f7.

No coordinator code fixes this chunk.

## Open calls (listed, not fixed)
- fractal-noise-dissolve: the ember-lift scroll steps per frame (time·16); depthFade is applied before ACES.
- holographic_interference, encaustic-wax-blackbody, luma-magnetism, chroma-shift-grid, dimension-slicer-guided, lenticular-holographic-shift, conv-fractal-kernel: the read shows only with pointer motion; mouse-voronoi-mosaic and paper-cutout only with clicks; ferrofluid's remanent field only on a bass beat.
- tone-histogram, cmyk-halftone-explosion: flat-window full-frame deficit while the pointer moves (global meter / screen rotation); hyb-kaleidoscope-pulse: faint 2–3/255 global lift.
- cmyk-halftone-explosion: Angle Offset 0 and 1 render identically (a π rotation).
- luma-magnetism: Filament Density is weak (3.6% px >4/255), as on HEAD.
- particle-dreams-hdr: HEAD's `exposure` variable is now unused (no visible effect).
- gen-abyssal-ferrofluid-singularity: Pulse Speed is time×slider (jumps when dragged); the breath uses raw sin(time).
- liquid-volumetric-zoom: the hard fract() layer wrap is a visible pop; the edge-glow term lights flat areas.
- mouse-voronoi-mosaic: with no clicks the mosaic spins the whole frame about the top-left corner.
- reality-tear: HEAD's uv lacks the half-texel centre offset.
- temporal-slit-scan: the 0.35 refresh is per frame (frame-rate dependent, like the ring); fast motion at 10 fps shows the ring's separate echoes.
- gen-solar-wind-ribbons: faint stepped copies of the wake at a 10 fps step.
