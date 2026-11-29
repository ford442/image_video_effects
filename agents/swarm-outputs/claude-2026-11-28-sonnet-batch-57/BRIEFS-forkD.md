# BRIEFS — fork D (gemstone-fractures, gen-live-studio-tab)

Written before any WGSL edit.

## HEAD defects proven first (rescues)

| file | defect | proof on HEAD |
|---|---|---|
| gemstone-fractures | Voronoi `m_dist`/`second_dist` start at 1.0, but real F1/F2 exceed 1.0 | debug render 768×448, defaults, t=4 and 11: F1 stuck at 1.0 on 0.10–0.23 % of pixels (no owning shard → cell (0,0)); F2 stuck on 6.1–6.3 %; edgeDist wrong on 5.7–6.0 %; false edges (edge FX drawn where no boundary is) 0.15–0.28 % |
| gen-live-studio-tab | R1 chroma split overwrites R and B after grade + scanlines, so Scanline Intensity darkens green only (magenta/green stripes) | flat 0.5 source, slider 0→1: mean drop R 0.0000, G 0.0187, B 0.0000 |
| gen-live-studio-tab | R2 treble VU meter centred at x = 1.01·aspect, fully off screen | treble 0→1 changes 0 pixels |
| gen-live-studio-tab | R3 overlay composited with `max()`: LIVE tally, VU, waveform and vectorscope vanish on bright video | flat 0.9 source: only lower third and timecode (the two `mix()` elements) survive |
| gen-live-studio-tab | R4 vectorscope radius is `0.12*aspect` around y=0.18, so it is clipped by the bottom edge at 16:9 | radius 0.206 > centre 0.18 |

---

SHADER: gemstone-fractures
IDENTITY (one sentence): the source photo broken into rotating Voronoi gem shards that read as cut-apart crystal (needles, stars, tinted bodies, bright walls).
KEEP VERBATIM: 3×3 animated Voronoi; per-shard static tilt + bounded spin; four params (facet size / IOR+refraction / rotation / fracture density); R/G/B offset sampling; pleochroic tint; silk, asterism, TIR rim, conchoidal ridges, fire; transmission alpha; depth passthrough.
INTERROGATION:
  1 (deepen kernel): absorption is scalar Beer–Lambert used only for alpha → give it a per-channel coefficient on the body colour.
  2 (physics one step further): an anisotropic crystal that is pleochroic is also birefringent: the second ray is displaced and carries the other axis colour. Corundum also shows hexagonal growth zoning on the same trigonal axes the silk needles follow.
  3 (promote an intermediate): `pathLength`, `axisAngle` and `pc` (crystal-frame pixel) are computed and used once.
  6 (history): the file reads no C; no history added.
ADD (2):
  1. Hexagonal growth colour zoning (§12.2F Beer–Lambert): concentric hexagonal bands in the crystal frame around a per-shard seed, aligned with the three silk axes; per-channel `exp(-k·(zone−½)·path)` with `k` chosen by the shard's pleochroic axis; energy-neutral about the mean; fades when a band is under ~3 px.
  2. Birefringent facet doubling: an extraordinary-ray sample displaced along the projected c-axis (distance grows with IOR slider and path length), carrying the complementary pleochroic tint, mixed in by shard purity and a per-shard axis inclination. One extra texture tap.
ADMISSION: Beer–Lambert is on fork D's row list for gemstone only; consumes `pathLength` (existing). Doubling is domain-native (not a §12.2 row). Deleting either leaves the same effect; neither alone is a gemstone filter.
FORBID: thin-film wash, springs, ripple fronts, new sliders, IQ palette.
A PACKING: ACES display RGBA (unchanged; nothing reads it back).

---

SHADER: gen-live-studio-tab
IDENTITY: a broadcast control-room overlay on the video: graded programme preview, LIVE tally, timecode, lower third, VU meters, waveform and vector scopes, dropout tears.
KEEP VERBATIM: 4 params and roles (scanline / overlay opacity / scope scale / glitch); LIVE letterforms, timecode, lower-third wipe, dropout tears; audio waveform sum-of-sines and audio vectorscope rose; safe-area lines, crosshair, status strip, bass border glow, 5 % C ghost, edge vignette; alpha = luma-based; depth passthrough.
INTERROGATION:
  1 (deepen kernel): the two "scopes" are synthetic sines; a waveform monitor / vectorscope measures the programme.
  2 (physics one step further): CRT scope phosphor and a tally lamp are emitters — hot cores roll off toward white while the glow keeps colour; instruments sit on dark bezels.
  3 (promote an intermediate): `scopeScale` is only a VU level gain; on a real scope it is the vector gain.
  6 (history): C already gives a 5 % ghost; unchanged.
ACES (user-flagged "the ACES one"): HEAD has none although the header says `upgraded-rgba`. Plan: HDR emission buffer for tally, VU segments, scope traces, border glow; separate HDR dropout flash on the video layer; `aces(emit)` screen-composited over the untouched video. Where emit = 0 the video is bit-identical to the un-tone-mapped path. A whole-frame ACES variant is rendered only to measure the drift it would cause.
ADD (2):
  4. Programme waveform monitor: the waveform panel also plots luma of the real video, 24 rows per column on a 0–100 IRE graticule, phosphor green; coincident rows stack into the hot core.
  5. Programme vectorscope: BT.709 Cb/Cr of 24 video samples joined as vector traces, with the six 75 % colour-bar target boxes and the skin-tone (I) line; Scope Scale = vector gain.
ADMISSION: both domain-native; consume `readTexture` (existing) only inside the two scope shapes. Delete either and it is still this overlay.
FORBID: springs, ripple fronts, IQ palette, whole-frame re-grade, new sliders.
A PACKING: display RGB × 0.95, a = 0.95 (unchanged; C read back as colour ghost).
