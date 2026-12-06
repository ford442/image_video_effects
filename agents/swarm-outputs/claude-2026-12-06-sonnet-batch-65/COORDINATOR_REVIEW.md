# COORDINATOR REVIEW — sonnet/batch-65 (2026-12-06)

Ten files, all second or third pass (every one carried an `Ideas:` line and a November `Upgraded:` stamp). Five forks, two files
each; cards in `BRIEFS-fork{A..E}.md`, results in `NOTES-fork{A..E}.md`, shared brief in `COMMON.md`.
Nothing is committed. `reports/shader-upgrade-ledger.json` was recorded with `--ids=` for exactly these ten ids.

## What I checked myself (not taken from the fork reports)

- Gates on all ten: `wgsl_precommit_gate.py --files` 10/10, `verify-naga-wasm.mjs --files` 10/10, `audit_dead_sliders.py --files` 0 new.
- Every `Upgraded:` line ends `, 2026-12-06`; every `Ideas:` line keeps the earlier items and appends the new ones. All ten JSONs differ
  from HEAD in `description` only, and `params` compare equal to HEAD.
- The diff adds no `extraBuffer[133..255]` or `plasmaBuffer[1..]` read (the only matches are removed lines and one REPAIR comment).
- Re-rendered all ten at t=4 and T0=600 on a quiet box (load ~6), 384x224, JSON default params, thumbnail scene. No NaN, no blank or
  saturated frame. I looked at HEAD | NEW | alpha for every file. Fork C's claim that HEAD `mirror-dimension` tears into 16x16 tiles is
  visible in the HEAD render itself (the spring in zeroed `extraBuffer[133..138]` races across workgroups).
- Timing, two interleaved rounds with a HEAD-copy control (control p25 0.91 to 1.09), p25 ratio of NEW vs HEAD:
  audio-voronoi-displacement 1.13 / 1.22, spec-importance-sampled-bokeh 1.22 / 1.21, gen-quasicrystal-iridescence 1.20 / 1.14,
  chroma-vortex 1.06 / 1.19, pixel-tornado 1.03 / 1.11, luma-topography 1.01 / 1.04, neon-edge-glow 1.06 / 0.94, conv-fractal-kernel
  0.99 / 0.97, gen-bioluminescent-mycelial-nexus 0.95 / 0.97, mirror-dimension 0.91 / 0.93. All under the 1.3x cap. Box was shared with other sessions' renders at times.

## Per shader

| id | new ideas | rescues (HEAD defects proved by the fork) | default picture vs HEAD |
|---|---|---|---|
| gen-bioluminescent-mycelial-nexus | rhizomorph cords (1 line in 5 is a 2.3x dark rind with wet sheen); foxfire (steady 525 nm glow on fine hyphae, per-hypha breathing) | held pointer pulled a fixed world point at z=0 (dead after seconds); hard blue/green seam at every plane z=5k; Subsurface slider dead (max 5/255) now wrap diffuse; Glow Intensity dead in silence | 86.8 % of pixels at t=4: LOUD (see open call 1) |
| gen-quasicrystal-iridescence | STM-style relief lit by a pointer-dragged lamp, beads at n-fold sites; 1/phi Penrose-inflation engraved seams | film hue cast (flat spectrum orange, never blue); pointer bump changed at most 4/255 | relief 57.8 % + seams 46.7 % when each is on alone |
| conv-fractal-kernel | field-varying aperture (window centre moves with field position, scaled by Fractal Zoom); pointer-led optical axis (fades off-frame) | none: HEAD kernel window sat inside the main cardioid, alpha exactly 1.0, Fractal Iterations moved 0.0 % (treated as an idea, not a rescue) | 18.7 % of pixels, left edge only: teal/yellow tint and a grey alpha map |
| spec-importance-sampled-bokeh | 7-blade rounded iris; depth-signed spherical-aberration rim | Airy J1 was a truncated Taylor series (rim 0.52 where true value is 0.017); dead focus spring in zeroed extraBuffer; per-column audio read plasmaBuffer[1..] now 8 log-spaced FFT bands | 11.8 % from the Airy rescue, ideas faint (4 to 5 % each) |
| mirror-dimension | reflection loss with a glass tint per bounce; object-cell tumble | spring in zeroed extraBuffer raced (HEAD differs from itself by 18.5 %); dead FFT shimmer; time x bass jump; clamp smear beyond the photo (now mirrored repeat); bevel on only n of 2n mirror lines; texel corners | LOUD: meanL 0.263 to 0.430, tears gone (open call 2) |
| audio-voronoi-displacement | exact even-width walls (border distance) with a lit bevel; per-cell FFT bin; dome glint on the bulge | grid-aligned cut-outs at loud audio; cell identity re-rolled every frame; column-wide sparkle; pupil dot at every site; pointer ellipse | LOUD: pupil rescue alone ~26 % (open call 3) |
| neon-edge-glow | white-hot tube core with gas colour kept in the halo; rolling-shutter mains band | `neonSpectrum` near-black over ~30 % of the hue sweep (vertical dead bands); fixed with a magenta line at the wrap | 51 % at 384x224, 43.9 % at 960x544; rescue alone 33 % |
| luma-topography | Imhof sky-light hillshade; hypsometric layer tint; index contours every 5th | spring in zeroed extraBuffer made the lamp the raw pointer all along (removed, picture identical) | 33.8 % of pixels, meanL 0.171 to 0.165 |
| pixel-tornado | translation asymmetry of the wind field; orbiting suction vortices | texel corners; debris spin / hook echo multiplied absolute time by the Strength slider; Turbulence slider dead in silence | 28.2 % (16.2 % of it is the texel-centre sharpening) |
| chroma-vortex | spectral fan (five angles per vortex, each channel integrates a band); Kelvin-wave core wobble | Twist clamped to 0..1 although JSON is -1..1 (negative twist byte-identical to 0); texel corners | 21.4 % (15.3 % is texel-centre sharpening) |

A packing is unchanged on all ten (display-ACES RGBA, except chroma-vortex which keeps its pre-ACES colour RGBA); no file starts writing B or reading C.

## Open calls for you

1. **Nexus default look is loud and darker.** The dark cords cover large areas when the camera is close (clearest at T0=600) and the
   wet-sheen highlight can blow out. It reads murkier than HEAD's glow. Strength is one expression: `cordMix * 0.92` toward
   (0.060, 0.034, 0.026) in `gen-bioluminescent-mycelial-nexus.wgsl`; the rind radius is `1.3 * step(0.80, lineH)`. Lower either to
   keep more glow. A real-GPU look is needed.
2. **mirror-dimension changes a lot on purpose.** Rescues alone move 19.8 % of pixels. Mirrored repeat replaces the edge smear, twice the
   bevel lines, and the sampled wedge now tumbles slowly. If you want a quieter default, the tumble rate (`0.37`) is the single knob.
3. **audio-voronoi-displacement loses its pupil dots.** The dot at every site was a defect, but removing it moves about 26 % of
   pixels in silence because the push length is about the cell radius.
4. **conv-fractal-kernel is still subtle at defaults** (left-edge only, 18.7 %). `FIELD_K` 0.25 sets it; 0.4 gave green blotches. HEAD
   itself showed no fractal at the default params.
5. **Texel-centre sampling** visibly sharpens pixel-tornado, chroma-vortex and mirror-dimension; it is a rescue (HEAD sampled texel
   corners, a 2x2 blur) and is the loudest part of those defaults.
6. **luma-topography header** keeps the name "spring-weighted light" in `Ideas:` with a REPAIR clause, because that earlier idea never ran.
   Delete the name if you prefer.
7. **Left as found, flagged by forks:** the existing "60 Hz mains beat" in neon-edge-glow is `sin^2(60 pi t)` sampled at frame rate and
   aliases (about 10 Hz at 25 fps, ±17 to 25 % on tube pixels); luma-topography's `depth * 0.1` is inverted under 0 = near and would change the no-depth default if flipped.

## Findings outside this batch (not fixed here)

- **Contract bug, `docs/SHADER_UPGRADE_BATCH.md` §12.9.1 F1:** the `airy()` snippet is a four-term Taylor series for J1, accurate only
  below x of about 3, but its comment says "polynomial J1 for x < ~8". Past x of about 3.2 it grows again, so the first ring is far too bright
  (0.517 against 0.0174 at x = 5.2). Fork B replaced it in the bokeh with Abramowitz and Stegun 9.4.4 / 9.4.6 (max error 1.5e-8). Six other shaders on main carry the same coefficients
  (`0.0000543` / `0.0026042`): cosmic-flow, crystalline-veins, gen-chronomorphic-glass-tesseract, gen-luminescent-quantum-silicate-diatom,
  kimi_spotlight, refractive-bubbles. I did not edit the doc or those files.
- `reports/dead_sliders_audit_baseline.json` still lists `chroma-vortex` with all four sliders dead (an audit blind spot: the scanner
  could not see its indirect `zoom_params` reads; fork E's explicit field reads make the audit see them live). That entry is not special:
  the baseline has 83 entries while the full audit (1428 definitions, run on this tree) reports 0 known and 0 new dead sliders, so the
  whole baseline looks stale. I left the file alone; trimming it is a separate cleanup.

## Not verified

- No real-GPU visual QA at full size or frame rate (SwiftShader structure only). The fork-A hash `fract(sin(n)*43758)` was already in HEAD;
  at t=600 n reaches about 5e5, accurate on SwiftShader but unchecked on real hardware.
- Synthetic FFT spectra were used for the audio-driven ideas (mirror-dimension, audio-voronoi-displacement, bokeh).
- The white-hot thresholds in neon-edge-glow were set on the sharp-edged fixture; check on a real photo.
- Bokeh timing used a smooth synthetic source; highlight-dense frames pay the full Airy / rim cost and were not measured.
