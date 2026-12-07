# Coordinator review — opus/cload-sweep-6 (LIST rows 115–134, files 101–120 of 267)

Row 128, gen-chrono-erosion-feedback-melting, is excluded. It already read the previous frame at the freeze, through `loadBilinear(dataTextureC, …)`; the STEP 0 rg loop only matched a literal `textureLoad(dataTextureC`. That leaves 19 files.
- HEAD is origin/main c3e3b68. None of the 19 reads C, and none is in multipassRegistry or a nextShader chain.
- gen-cymatic-void-glass-geode mentions dataTextureC only in a rescue comment.
- The branch merged origin/main 1d0bfe9 (chunk 5) before the gates.

**Method.** This is the same review as chunks 2–5. Every file was rendered at HEAD and at NEW (SwiftShader, 256²) at the saved defaults, mouse 0.5,0.5 and audio 0.3,0.2,0.1:
- frames 40 vs 39 at a 0.1 s step;
- frame 1 with zero C;
- a magenta foreign seed in C at frame 3;
- T0 = 600 with loud audio (1,1,1) and mouse down.

Eight files showed a seeded frame 3 above zero-C frame 1: abyssal geode, pixel-tornado, chroma-vortex, dreamweaver, chronos, yggdrasil, impasto and cyber-focus. For each, NEW was rendered at frame 3 with and without the seed: 0.0% difference in all eight, so the gap is the read warming up, not latching. Pointer-, beat- and moving-source reads were measured by the forks with harness copies; see NOTES-f1…f10.

**Timing.** All 19 files were re-timed on a quiet box after the forks finished: interleaved, 10 rounds × 4 frames, paired median vs HEAD, with a byte-identical HEAD-copy control reading 0.97–1.09. The forks' numbers were taken at load averages of 18–28 (one fork reported 1.53 and another 1.51) and are superseded.

## Verdicts

| # | file | C-read idea | other idea | rescue | verdict |
|---|---|---|---|---|---|
| 115 | honey-melt | set-back hysteresis: held melt (τ 0.55 s) drives every melt term, so a cell the heat left stays runny and re-sets | granulation on re-setting cells | fork: grain was a wash | PASS. Pointer-driven: 0% with a still pointer |
| 116 | gen-abyssal-geode-matrix | fluorite phosphorescence: held vein excitation (τ 0.18 s), same-surface gate on hit distance | marine snow | fork: τ 0.35 s gave stepped copies at 10 fps | PASS |
| 117 | pixel-tornado | debris dust pall: held debris coverage (τ 0.5 s), deficit as a brown veil | funnel translation lag (eye state at texel (0,0)) | fork: dust too faint | PASS |
| 118 | gravity-lens | Shapiro time-delay counter-image: a real-time delay line of the source, shown only in the counter-image inside θE | Kerr D-shaped shadow | fork: delay line limited to the lens zone for cost | PASS. 0% on a still photo and on a lens drag; needs a moving source |
| 119 | chroma-vortex | vortex core dye streaks: held core coverage (τ 0.8 s) | low-pressure eye | fork: gain | PASS |
| 120 | alucinate-hdr | peak-hold markers on the LED ladder: per-bar state in A texel (i,0), 0.6 s hold then a fall | unlit LED segments | fork: stray marker, fetch gated to the bars | PASS. Beat-only (0.3% px on a beat) |
| 121 | hyperbolic-dreamweaver | luminous thread persistence (τ 0.2 s), fetch skipped outside the disk | circle at infinity | none | PASS |
| 122 | rgb-distance-split | optical-axis glide (τ 0.12 s, state at texel (0,0)) | cos⁴ natural vignetting | none | PASS. Vignette moves 34.8% px, meanL 0.500 → 0.488 |
| 123 | gen-chronos-crystal-labyrinth | chrono-echo of the receding walls (held nearness, τ 0.3 s) | chlorite phantom shell | none | PASS |
| 124 | gen-celestial-yggdrasil-matrix | sap phosphorescence: held up- and down-pulse (τ 0.35 s), same-surface gate | amber resin beads | none | PASS |
| 125 | mouse-hyperbolic-navigator | hyperbolic coasting: the view travels the geodesic to the pointer target (τ 0.3 s), state at texel (0,0) | tile vertex studs | none | PASS. Pointer-driven |
| 126 | impasto-swirl-bilateral | slumping impasto relief: held relief (τ 0.4 s), deficit as a trough | wet-ink stroke sheen | fork: Sobel normalisation for the sheen | PASS |
| 127 | gen-magnetic-field-warp | synchrotron cooling afterglow: held field emissivity (τ 0.5 s), reddening deficit | Faraday rotation | fork: the beamed hold washed the frame; **coordinator: Faraday toned down** | PASS after fix |
| 129 | gen-cymatic-void-glass-geode | resonant ring-down: held bass drive E (τ 0.7 s, texel (0,0)) keeps the cymatic displacement ringing after a beat | agate growth banding | fork: two failed designs | PASS. Beat-only; steady bass = HEAD |
| 130 | neon-edge-glow | striation afterglow (τ 0.4 s) | glass-envelope glint | fork: τ 0.18 → 0.4 s | PASS. Small at defaults (1.4% px) |
| 131 | electric-contours | Debye dielectric relaxation: the probe charge's position and strength ease (state at texel (0,0)) | grass-seed field alignment | none | PASS. Pointer-driven |
| 132 | gen-plasma-mandala | recombination afterglow of the moving crests, beads and click fronts (τ 0.3 s) | magnetic flux-surface contours | fork: cores alone gave 0% | PASS |
| 133 | gen-sentient-plasma-silk-nebula-forge | glow-discharge afterglow (τ 0.35 s) | embedded protostars | fork: shuttle-heat hold gave 0% | PASS (see note) |
| 134 | cyber-focus | P-frame skip macroblocks: starved 8-px blocks outside the aperture freeze on last frame's shown colour, 12 Hz slots | focus peaking | fork: motion-vector copy hatched the tiles | PASS |

Every read decays in real time from a frame clock stored in A. Six files read uniform state from a single texel: pixel-tornado's eye, rgb-distance-split, the navigator, electric-contours and the cymatic geode read texel (0,0), and alucinate-hdr reads texel (i,0) per bar.

## Coordinator fixes

### gen-magnetic-field-warp

**Problem.** The Faraday rotation added bNorm·1.4·λ² to every channel, including green. That moved the whole cos² fringe pattern and repainted the frame in pink and cyan quadrants: 100% px, meanAbs 0.055. The fork had called it subtle.

**Fix.** Only the dispersion relative to green is applied, with gain 0.6: `bNorm·0.6·(λ² − 1)`. The green fringes now stay where HEAD draws them, and the field shows as a gentle red/blue split.

**Result.** meanAbs 0.022 with meanL unchanged (0.434), checked on the HEAD | NEW | diff panel. naga passes. The read is untouched.

## Notes

- **gen-sentient-plasma-silk-nebula-forge.** At the default start, frame 40 (t = 4 s) is inside HEAD's flat camera-inside-the-gas window (t ≈ 2–5 s). There the whole glow falls uniformly, so its deficit lifts the flat purple frame evenly: 100% px, meanL 0.405 → 0.432. NOFB vs HEAD is 0.0%, so all of it is the read.
  - It is not a smear, a strobe or a runaway; it only appears in that degenerate window.
  - Started at T0 = 2, the isolated read is 0.0% at 60 fps and 0.4% at 10 fps.
  - From T0 = 10 the fork measured 1.8% px HEAD vs NEW.
  - Accepted and listed (open call 3).
- **cyber-focus.** The skip blocks reuse last frame's display colour on purpose, as a codec glitch. They are only on starved blocks outside the in-focus pool, and only within 12 Hz slots. N vs N−1 drops from 28.8% to 25.5%, because frozen tiles change less often.

## Timing (paired median vs HEAD; columns are HEAD, HEAD-copy, NEW)

| file | 256² | 384² |
|---|---|---|
| honey-melt | 1.00 1.02 1.16 | 1.00 1.05 1.19 |
| gen-abyssal-geode-matrix | 1.00 0.99 1.00 | 1.00 1.02 1.02 |
| pixel-tornado | 1.00 1.04 1.18 | 1.00 0.97 1.06 |
| gravity-lens | 1.00 1.02 1.23 | 1.00 1.01 1.28 |
| chroma-vortex | 1.00 1.09 1.16 | 1.00 1.04 1.20 |
| alucinate-hdr | 1.00 0.99 1.20 | 1.00 1.05 1.14 |
| hyperbolic-dreamweaver | 1.00 0.98 1.13 | 1.00 1.08 1.14 |
| rgb-distance-split | 1.00 1.03 1.02 | 1.00 1.01 1.01 |
| gen-chronos-crystal-labyrinth | 1.00 1.05 1.11 | 1.00 0.99 1.07 |
| gen-celestial-yggdrasil-matrix | 1.00 0.98 0.98 | 1.00 1.00 0.98 |
| mouse-hyperbolic-navigator | 1.00 0.97 1.17 | 1.00 1.02 1.19 |
| impasto-swirl-bilateral | 1.00 0.99 1.07 | 1.00 0.98 1.09 |
| gen-magnetic-field-warp | 1.00 1.02 1.06 | 1.00 1.03 1.06 |
| gen-cymatic-void-glass-geode | 1.00 0.99 0.97 | 1.00 1.00 1.02 |
| neon-edge-glow | 1.00 1.00 1.07 | 1.00 1.05 1.11 |
| electric-contours | 1.00 1.01 1.15 | 1.00 0.98 1.11 |
| gen-plasma-mandala | 1.00 1.01 1.12 | 1.00 1.01 1.21 |
| gen-sentient-plasma-silk-nebula-forge | 1.00 1.04 1.06 | 1.00 1.01 1.00 |
| cyber-focus | 1.00 1.03 1.19 | 1.00 1.05 1.12 |

All files are at or below 1.28. gravity-lens is the highest at 1.23/1.28, then chroma-vortex and gen-plasma-mandala at 1.20/1.21. The magnetic-field-warp fix changes no cost: it reuses the same terms.

## Review measurements (HEAD vs NEW, 256²; magnetic-field-warp row is before the coordinator fix)

Each pixel figure is the share of pixels that differ by more than 4/255.

| file | @40 | N-1 vs N (HEAD → NEW) | frame 1 | foreign seed f3 | T600 loud meanL (HEAD → NEW) |
|---|---|---|---|---|---|
| honey-melt | 0.0% | 0.5 → 0.5 | 0.0% | 0.0% | 0.536 → 0.536 (NaN 0) |
| gen-abyssal-geode-matrix | 8.0% | 79.9 → 81.2 | 1.1% | 6.0% | 0.313 → 0.323 (NaN 0) |
| pixel-tornado | 5.5% | 10.8 → 12.7 | 0.0% | 4.7% | 0.519 → 0.519 (NaN 0) |
| gravity-lens | 0.8% | 0.4 → 0.6 | 0.8% | 0.8% | 0.511 → 0.511 (NaN 0) |
| chroma-vortex | 4.1% | 9.1 → 10.6 | 0.9% | 1.7% | 0.292 → 0.293 (NaN 0) |
| alucinate-hdr | 5.8% | 0.9 → 1.0 | 5.8% | 5.8% | 0.539 → 0.539 (NaN 0) |
| hyperbolic-dreamweaver | 10.7% | 26.6 → 28.3 | 7.9% | 10.8% | 0.492 → 0.503 (NaN 0) |
| rgb-distance-split | 34.8% | 0.0 → 0.0 | 34.8% | 34.8% | 0.5 → 0.487 (NaN 0) |
| gen-chronos-crystal-labyrinth | 10.8% | 38.2 → 42.1 | 5.9% | 6.5% | 0.121 → 0.121 (NaN 0) |
| gen-celestial-yggdrasil-matrix | 8.1% | 24.6 → 25.2 | 0.9% | 7.0% | 0.199 → 0.202 (NaN 0) |
| mouse-hyperbolic-navigator | 1.1% | 5.0 → 4.8 | 1.1% | 1.1% | 0.393 → 0.395 (NaN 0) |
| impasto-swirl-bilateral | 10.1% | 7.0 → 7.3 | 8.8% | 15.7% | 0.315 → 0.306 (NaN 0) |
| gen-magnetic-field-warp | 100.0% | 93.9 → 96.7 | 100.0% | 100.0% | 0.317 → 0.32 (NaN 0) |
| gen-cymatic-void-glass-geode | 2.5% | 91.6 → 90.6 | 0.0% | 0.0% | 0.819 → 0.819 (NaN 0) |
| neon-edge-glow | 12.7% | 4.7 → 4.3 | 11.6% | 12.5% | 0.655 → 0.668 (NaN 0) |
| electric-contours | 6.5% | 70.0 → 69.4 | 6.5% | 6.5% | 0.823 → 0.828 (NaN 0) |
| gen-plasma-mandala | 4.5% | 32.2 → 33.6 | 3.2% | 2.6% | 0.597 → 0.602 (NaN 0) |
| gen-sentient-plasma-silk-nebula-forge | 100.0% | 100.0 → 100.0 | 0.1% | 0.4% | 0.462 → 0.462 (NaN 0) |
| cyber-focus | 6.5% | 28.8 → 25.5 | 0.3% | 6.8% | 0.507 → 0.509 (NaN 0) |

Seed vs no-seed at frame 3 (NEW): 0.0% for all eight files checked.

## Open calls (not fixed here, per LAW)

1. **Invisible or weak at defaults, by design:**
   - pointer-driven: honey-melt, the navigator, electric-contours, rgb-distance-split's glide, pixel-tornado's eye;
   - beat-only: alucinate-hdr, the geode;
   - moving source only: gravity-lens;
   - small at defaults: neon-edge-glow (the tubes are the photo's edges).
2. **gen-magnetic-field-warp:** the Faraday split still touches about 90% of pixels, gently (meanAbs 0.022).
3. **gen-sentient-plasma-silk-nebula-forge:** in HEAD's flat camera-inside window (t ≈ 2–5 s and ≈ 20 s), the afterglow lifts the whole flat frame by about 0.03 meanL.
4. **rgb-distance-split:** the cos⁴ vignette lowers meanL by 0.012 at defaults.
5. **New A conventions, each documented in its header. Nothing else reads these A textures:**
   - most files now hold state, not colour;
   - alucinate-hdr keeps HEAD's HDR in A except along row 0 near the bars;
   - electric-contours keeps HEAD's diagnostics except texel (0,0);
   - gravity-lens writes tag 0 outside the lens zone;
   - cyber-focus keeps the shown colour in A.rgb.
6. **HEAD behaviour, unchanged:**
   - Double gamma or double tone map: the navigator, the geode.
   - `gid/resolution` instead of pixel centres: honey-melt, gravity-lens, dreamweaver, the navigator.
   - `time*slider` jumps: silk forge (Spindle Speed), cyber-focus (mids).
   - Identical endpoints: silk forge's Color Shift, rgb-distance-split's Angle Offset.
   - Mouse-held-only sliders: chronos's Gravity Strength, the abyssal geode's Gravity Pull.
   - Camera starts inside the geometry: the cymatic geode, and the silk forge's flat windows.
   - alucinate-hdr samples texel corners and fetches depth twice.
   - chroma-vortex's shaderDefaults.ts differs from its JSON.
   - impasto: diagonal-biased edges, a uv·time paper hash, and an always-true vignette condition.
   - gen-magnetic-field-warp is filed as generative but samples readTexture.
7. **Stale thumbnails** for all 19 files: `npm run thumbs:generate -- --stale`.
