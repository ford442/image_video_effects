# Coordinator review — opus/cload-sweep-3 (LIST rows 51–70, files 41–60 of 267)

**Method.** This is the same review as chunk 2. Every file was rendered at HEAD and at NEW (SwiftShader, 256²) with `agents/mr_render.mjs`, at the saved defaults, mouse 0.5,0.5 and audio 0.3,0.2,0.1:
- frames 40 vs 39 at a 0.1 s step;
- frame 1 with zero C;
- a magenta foreign seed in C at frame 3;
- T0 = 600 with loud audio (1,1,1) and mouse down.

Flagged files were also checked with the read isolated (NOFB=1 keeps C zero), at a 60 fps step and at a 10 fps step. Shaders that are inert in the stock harness were checked with the forks' harness copies:
- dispersion: FFT kicks;
- pyramid: beat bins;
- obsidian: bass beats;
- spatio-temporal-3d-conv: the 8-layer ring;
- hybrid: a moving disc.

**Timing.** All 20 files were re-timed after the review, on a quiet box. The method is `agents/mr_ab_sweep.mjs`: interleaved runs, 10 rounds × 4 frames, reporting the paired median vs HEAD, with a byte-identical HEAD copy as the noise control. That control read 0.93–1.11.

## Verdicts

| # | file | C-read idea | other idea | rescue | verdict |
|---|------|-------------|------------|--------|---------|
| 41 | tesseract-fold | hypercube came echo: came coverage held in A.a, a cool shadow line where the lattice just left | grozed pane edges | none | PASS |
| 42 | gen-neon-plasma-chrono-bloom | neon recombination afterglow (§12.9 I per-channel lag, lead gate, A.a tag) | glow-discharge striations | none | PASS. Defaults wash out (HEAD); see open call 3 |
| 43 | infinite-zoom | Möbius flow streaks: the moving etched lattice leaves soft silver trails; streak-free A | Möbius fixed points (sink and source) | none | PASS (strong: 35% px at 60 fps) |
| 44 | gen-acoustic-obsidian-resonator | resonant ring-down: a held bass drive D in C.a decays ×0.88; only the excess rings, on visible gold and cores | snowflake spherulites | none | PASS. Only a scalar envelope enters HDR, never C colour (see the packing note) |
| 45 | hybrid-spectral-decomposed | spectral-flux onsets: last frame's band field as data; detail bands that gained energy flare for one frame | subband quantisation | none | PASS. A still photo gives 0.0% |
| 46 | gen-prismatic-quantum-glass-chrysalis-engine | cooling glass afterglow: spark and fissure heat in A.a, reprojected; glow-free A | dorsal heartbeat with reversal | none | PASS |
| 47 | neural-raymarcher | calcium-indicator afterglow: a single scalar in A.a, ×0.93 | synaptic vesicle quanta | none | PASS |
| 48 | gen-raptor-mini-flow | pounce dust: kicked dust hangs and settles ×0.94 | leap shadow | none | PASS. A soft tan haze at a 10 fps step (open call 1) |
| 49 | chromatic-focus | rack-focus lag: the lagged focus mask in A.xy, 22% per frame | Petzval swirl | none | PASS. A still cursor gives 0.0% |
| 50 | gen-luminescent-singularity-loom | weft afterglow: E in A.a, decay in real time via a frame clock in A.b | yarn sheen (Kajiya–Kay) | none | PASS, weak after the opening shot |
| 51 | audio-voronoi-gabor | sparkle phosphor afterglow: a treble-flashed cell fades white to blue, ×0.78 | triple-junction beads | none | PASS. Brighter under loud audio (open call 2) |
| 52 | magnetic-chroma | remanent shadow-mask magnetisation: the purity shift is remembered and degausses ×0.95 | Barkhausen crackle | none | PASS. Invisible with the cursor still |
| 53 | audio-reactive-rgb-dispersion | chromatic ring-down: R ×0.93, B ×0.86 held, G as the validity check | spherochromatism | none | PASS. Inert without FFT (HEAD is pass-through); 10.8% px 6 frames after a kick |
| 54 | voronoi-dynamics | swept-film wake: a border crossing confirmed by last frame's owner leaves a fading band | bubble dome magnifier | none | PASS |
| 55 | spatio-temporal-3d-conv | neighbourhood-clamped recursive history in Denoise mode (§12.9 I) | bilateral edge-preserving 3×3 | none | PASS. Flicker −27% on noisy input; a still photo gives 0.0% |
| 56 | hyperbolic-dreamweaver-julia | **dream-thread afterimage**, rewritten by the coordinator | hyperbolic distance contours | none | PASS after the coordinator rewrite |
| 57 | gen-bismuth-quantum-reef | heat-tint quench: facet heat in A.w, reprojected; silver → straw → bronze → purple → blue | polished riser lips | none | PASS. A.w is no longer a copy of depth (open call 5) |
| 58 | audio-reactive-pyramid | sharpening release: beat-added detail held ×0.92, inside the anti-halo envelope | contrast-adaptive fine gain | none | PASS, weak: only shows on beat release |
| 59 | particle_dreams_alpha | warp comet tails: mote glow in A.a, read one step inward along the flight path | dream motes | none | PASS |
| 60 | pixel-explode | residual heat: slot heat in A.a cools ×0.965; abandoned craters redden | heat shimmer | none | PASS. Band moved by the coordinator |

No file was excluded or deferred in this chunk.

## Coordinator fixes

### hyperbolic-dreamweaver-julia

**Problem.** The fork's read was `mix(cur, C, 0.45)` over the whole Julia body: a generic history blend, restricted to the body but not a subject-native idea. There is no neighbourhood clamp, so it is not §12.9 I either.

**Rewrite.**
- **Dream-thread afterimage.** The warp/weft thread coverage W (Idea 5) is held in A.a as −34.5 − 0.4·W, band [−34.9, −34.5]. Each frame W = max(weave, W_prev × 0.82). Only the deficit glows, as a pale thread tint added in display space after ACES, to writeTexture only; A keeps the trace-free colour.
- **Description.** The JSON description sentence was rewritten to match.

**Result.**
- The isolated read changes 1.0% of pixels (>4/255) at 60 fps and 2.7% at 10 fps, confined to the body's threads.
- The magenta seed gives 0.0%. T600 under loud audio: no NaN.
- Cost: 1.11 / 1.13.

### pixel-explode

pixel-explode shared the A.a band (−39, −38] with particle_dreams_alpha, from the same fork. It is moved to (−41, −40].

## Packing note: gen-acoustic-obsidian-resonator

C.a carries one scalar, the resonator's held bass drive. It feeds the ring-down emission before ACES. No history colour ever enters HDR, A stores the picture without the ring-down, and D ≤ 0.99 decays ×0.88 per frame. Accepted as "C holds state, not colour" (rule b). Listed for visibility.

## Timing (paired median vs HEAD; columns are HEAD, HEAD-copy, NEW)

| file | 256² | 384² |
|---|---|---|
| tesseract-fold | 1.00 0.95 1.07 | 1.00 1.00 1.19 |
| gen-neon-plasma-chrono-bloom | 1.00 1.06 1.08 | 1.00 1.00 1.06 |
| infinite-zoom | 1.00 1.01 1.26 | 1.00 1.08 1.26 |
| gen-acoustic-obsidian-resonator | 1.00 1.02 1.04 | 1.00 1.01 1.01 |
| hybrid-spectral-decomposed | 1.00 1.01 1.03 | 1.00 1.01 1.01 |
| gen-prismatic-quantum-glass-chrysalis-engine | 1.00 1.04 1.01 | 1.00 1.01 0.99 |
| neural-raymarcher | 1.00 1.05 1.07 | 1.00 1.01 1.05 |
| gen-raptor-mini-flow | 1.00 1.11 1.09 | 1.00 1.03 1.14 |
| chromatic-focus | 1.00 0.99 1.05 | 1.00 0.99 1.07 |
| gen-luminescent-singularity-loom | 1.00 0.93 1.03 | 1.00 1.05 1.02 |
| audio-voronoi-gabor | 1.00 1.10 1.03 | 1.00 0.96 1.03 |
| magnetic-chroma | 1.00 1.04 1.02 | 1.00 0.96 1.03 |
| audio-reactive-rgb-dispersion | 1.00 0.96 1.03 | 1.00 1.04 1.07 |
| voronoi-dynamics | 1.00 1.00 1.08 | 1.00 1.02 1.11 |
| spatio-temporal-3d-conv | 1.00 0.99 1.14 | 1.00 1.00 1.12 |
| hyperbolic-dreamweaver-julia | 1.00 1.02 1.11 | 1.00 0.98 1.13 |
| gen-bismuth-quantum-reef | 1.00 1.01 1.07 | 1.00 0.99 1.01 |
| audio-reactive-pyramid | 1.00 0.99 1.01 | 1.00 0.99 1.08 |
| particle_dreams_alpha | 1.00 0.98 1.13 | 1.00 0.99 1.08 |
| pixel-explode | 1.00 0.98 1.06 | 1.00 1.05 1.05 |

All files are at or below 1.26 (infinite-zoom is the highest).

## Review measurements (HEAD vs NEW, 256²)

Each pixel figure is the share of pixels that differ by more than 4/255.

| file | @40 | N-1 vs N (HEAD → NEW) | frame 1 | foreign seed f3 | T600 loud meanL (HEAD → NEW) |
|---|---|---|---|---|---|
| tesseract-fold | 53.9% | 98.7 → 98.6 | 19.5% | 36.7% | 0.465 → 0.442 (NaN 0) |
| gen-neon-plasma-chrono-bloom | 0.0% | 49.6 → 49.6 | 39.6% | 65.6% | 0.918 → 0.917 (NaN 0) |
| infinite-zoom | 42.4% | 96.6 → 96.8 | 0.6% | 78.0% | 0.51 → 0.541 (NaN 0) |
| gen-acoustic-obsidian-resonator | 1.8% | 79.8 → 80.4 | 5.4% | 5.5% | 0.552 → 0.554 (NaN 0) |
| hybrid-spectral-decomposed | 4.7% | 30.7 → 30.8 | 4.2% | 4.1% | 0.667 → 0.667 (NaN 0) |
| gen-prismatic-quantum-glass-chrysalis-engine | 11.8% | 52.8 → 52.7 | 0.0% | 5.9% | 0.506 → 0.498 (NaN 0) |
| neural-raymarcher | 10.2% | 20.9 → 22.2 | 1.6% | 2.0% | 0.503 → 0.51 (NaN 0) |
| gen-raptor-mini-flow | 54.8% | 77.5 → 75.0 | 32.0% | 39.1% | 0.382 → 0.382 (NaN 0) |
| chromatic-focus | 15.8% | 37.3 → 37.0 | 19.8% | 20.4% | 0.312 → 0.312 (NaN 0) |
| gen-luminescent-singularity-loom | 7.2% | 29.6 → 28.8 | 12.6% | 14.3% | 0.485 → 0.487 (NaN 0) |
| audio-voronoi-gabor | 18.4% | 28.0 → 30.8 | 2.5% | 6.6% | 0.57 → 0.616 (NaN 0) |
| magnetic-chroma | 0.0% | 9.7 → 9.7 | 0.0% | 0.0% | 0.519 → 0.519 (NaN 0) |
| audio-reactive-rgb-dispersion | 0.0% | 0.0 → 0.0 | 0.0% | 0.0% | 0.409 → 0.409 (NaN 0) |
| voronoi-dynamics | 20.4% | 5.6 → 5.7 | 12.4% | 13.6% | 0.589 → 0.591 (NaN 0) |
| spatio-temporal-3d-conv | 1.5% | 0.0 → 0.0 | 1.5% | 1.5% | 0.505 → 0.504 (NaN 0) |
| hyperbolic-dreamweaver-julia | 12.8% | 6.4 → 8.2 | 10.1% | 11.6% | 0.202 → 0.212 (NaN 0) |
| gen-bismuth-quantum-reef | 21.6% | 63.6 → 65.1 | 16.6% | 16.0% | 0.196 → 0.222 (NaN 0) |
| audio-reactive-pyramid | 0.0% | 0.0 → 0.0 | 0.0% | 0.0% | 0.409 → 0.409 (NaN 0) |
| particle_dreams_alpha | 8.1% | 89.9 → 90.6 | 7.2% | 8.2% | 0.649 → 0.662 (NaN 0) |
| pixel-explode | 1.6% | 11.7 → 12.3 | 1.7% | 1.6% | 0.532 → 0.532 (NaN 0) |

**Notes on the measurements.**
- **Seed vs frame-1 differences are not latching.** tesseract-fold, neon-plasma and infinite-zoom were rendered with the seed and without it at frame 3: 0.0% difference in all three. The HEAD vs NEW gap at frame 3 is each file's own read warming up.
- **Inert rows:** audio-reactive-rgb-dispersion and audio-reactive-pyramid show 0% because the stock harness has no FFT bins. With the forks' FFT/beat harnesses:
  - dispersion read: 10.8% / 7.4% px at 6 / 12 frames after a kick (reproduced);
  - pyramid: up to 1.2% px > 4/255 on beat release.
- **Weak or empty at defaults:** magnetic-chroma gives 0% with the cursor still. spatio-temporal-3d-conv on a still photo is 0% by design; the 1.5% difference is the bilateral edges.
- **gen-raptor-mini-flow isolated read:** 11.2% at 60 fps and 35.7% at 10 fps, a soft tan haze with no blocks.

## Open calls (not fixed here, per LAW)

1. **Frame-rate-dependent decay.** Every per-frame hold depends on frame rate, and the reprojections in chrysalis, bismuth and particle_dreams assume a 60 fps step. The loom alone uses a real-time decay, via a frame clock stored in A.b; that pattern could be adopted sweep-wide.
2. **Brighter under loud audio at T600** (all bounded, max-hold with decay < 1):
   - audio-voronoi-gabor 0.570 → 0.616;
   - gen-bismuth-quantum-reef 0.196 → 0.222;
   - infinite-zoom 0.510 → 0.541.
3. **gen-neon-plasma-chrono-bloom defaults wash out** to a pale yellow field (meanL 0.92, HEAD). The afterglow only shows at lower intensity, and Hue Shift's two endpoints are identical (a full palette period).
4. **Weak or invisible at defaults:**
   - magnetic-chroma: needs cursor motion;
   - audio-reactive-pyramid: needs a beat release;
   - the loom: weak after the opening shot;
   - audio-voronoi-gabor: read alone 0.3% at default treble;
   - audio-reactive-rgb-dispersion: HEAD itself is inert without FFT input.
5. **New A conventions, each documented in its header; nothing else reads these A textures:**
   - bismuth: A.w = heat, no longer a depth copy;
   - audio-reactive-pyramid: A.a = alpha + 2;
   - the loom: A.b = frame clock;
   - chromatic-focus: A.xy = lagged masks.
6. **HEAD behaviour, unchanged:**
   - neural-raymarcher and particle_dreams_alpha: `mousePos` is unused;
   - particle_dreams_alpha: extraBuffer[10] is used as click intensity;
   - hybrid-spectral-decomposed: a per-row time hash shimmers about 78% of pixels each frame on a still photo;
   - voronoi-dynamics: the ripple loop runs twice per pixel;
   - obsidian: shockwave_force only acts with the mouse held;
   - magnetic-chroma: the Falloff slider is weak;
   - spatio-temporal-3d-conv: the temporal-depth slider is weak;
   - chromatic-focus: output is premultiplied by alpha, which the present blit ignores.
7. **voronoi-dynamics:** a newly spawned ripple cell lights up whole for one wake, because every pixel in it changes owner at once.
8. **Stale thumbnails** for all 20 files: `npm run thumbs:generate -- --stale`.
