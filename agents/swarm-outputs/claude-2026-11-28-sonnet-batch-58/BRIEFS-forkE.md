# BRIEFS — fork E (vhs-chroma-bleed, gen-neon-lotus)

Written before any WGSL edit.

## HEAD defects proven first (rescues)

| file | defect | proof on HEAD (512x288 / 384x224, thumbnail scene) |
|---|---|---|
| vhs-chroma-bleed | "microJitter" is a per-row **vertical** offset of ±0.5·Noise·(1+treble) UV — ±11 % of screen height at the default 0.2, destroying the picture. The 2026 "Visualist" rewrite dropped the `*0.02` the original (9cebb6af) used | Noise 0.2 → 0 changes 67.6 % of pixels and turns row garbage back into a readable VHS picture; Noise 0.8 leaves no picture (91 %) |
| gen-neon-lotus | petal outline is `cos(localTheta*0.5 + phase)` with localTheta only ±π/nP, so every "petal" is a circular arc: the flower renders as a flat disc with hue wedges | t = 4/14/28 and all-max renders show no petals; radius jumps between sectors give jagged steps at max |
| gen-neon-lotus | generative present flips Y, but pointer shift and click rings use `mouse.y` / `ripple.y` unflipped | held at mouse (0.7, 0.3 = top) the flower moves DOWN in the presented view |
| gen-neon-lotus | glow colour steps hard at sector boundaries; bead seed differs across the atan2 cut | visible wedge lines (all-max render) |

---

SHADER: vhs-chroma-bleed
IDENTITY (one sentence): the source video played back from a worn VHS tape: horizontal chroma bleed, soft delayed colour, line noise, tracking faults, scanlines on a gently curved CRT.
KEEP VERBATIM: 4 params and their HEAD roles (x chroma shift, y noise/jitter/grain/head-switch amount, z drift speed, w bleed width + R/B shift); colour-under 7-tap chroma plane, cross-colour crawl, chroma-loss dropout rows, head-switching band, luma peaking; vhsChromatic, tape tracking, bass row dropouts, grain, scanlines, vignette, warmth, roll-off, block artifacts, noise bands, ACES, source alpha, depth passthrough, pointer jitter push.
INTERROGATION:
  1 (deepen kernel): "dropout" is only a sideways shove of a whole row; a real dropout is a short segment with an RF noise head and decaying tail, patched by the compensator.
  2 (physics one step further): the head switch is modelled at the bottom; its other half is flagging — the horizontal PLL is still re-locking in the first lines of the next field, so the top of picture bends.
  3 (promote an intermediate): `driftSpeed` only wiggles a sine; a mistracking band rolls through the picture at a rate set by tape-speed error.
  6 (history): no C read; none added (stateless).
ADD (3):
  1. Flagging (§12.2B sync-pulse timing): top-of-field PLL recovery skew `A·exp(−y/τ)` with a slowly wandering sign; A grows with Noise.
  2. Rolling mistracking bar (§12.2B sync-pulse timing): band at `fract(phase − t·rate(Jitter))`, saw-tooth line tear from the sync edge, FM snow dashes, colour-under carrier lost inside it; strength grows with Noise.
  3. Dropout comets with 1H compensator (§12.2B dropout bursts): sparse oxide-flake segments on tape lines — bright noisy head with exponential tail, picture under it replaced by the line above (the delay-line compensator); bass raises the rate.
ADMISSION: both rows are fork E's; both consume existing uv/row/time/noise quantities. Delete them and it is still this VHS; they alone are not it.
FORBID: springs, click ripples, IQ palette, history, new sliders, vertical roll of the whole frame.
A PACKING: ACES display RGB + source alpha (unchanged, never read).

---

SHADER: gen-neon-lotus
IDENTITY: a neon lotus blossom seen from above on a lily pad: three counter-phased petal whorls, seed pod with golden-angle carpels, stamens, water beads, mercury drops, click pond ripples.
KEEP VERBATIM: 3 whorls (scale 1/0.7/0.4, nP = Petal Count + 4·layer, golden-angle offset, rotation by Speed); Bloom/nyctinasty open amount; hue wheel per petal; edge glow × Glow Scale; midline vein; Nelumbo receptacle; beads with Cauchy rims; peltate pad; mercury drop field; click rings; ACES; alpha/depth formulas; 4 params.
INTERROGATION:
  1 (deepen kernel): one midline vein stands in for venation; a Nelumbo petal has many longitudinal veins converging at the apex.
  2 (physics one step further): a petal is a waxy cupped surface: its margins turn away from the viewer and catch grazing light.
  3 (promote an intermediate): `sdf` of each whorl is used for glow only; it also tells where an upper petal shades the one below.
  6 (history): C unread; unchanged.
ADD (3):
  1. Apex-converging venation (domain-native): lines at constant fraction of the local petal half-width, so they fan from the claw and meet at the tip; fade when under ~2 px apart.
  2. Cupped petals with Fresnel–Schlick margins (§12.2F row, fork E): cup normal across the width → side shading + grazing-angle neon rim.
  3. Imbricate whorls (domain-native): each upper petal occludes and casts a contact shadow on the whorl (and pad) beneath it.
ADMISSION: all consume existing sector/sdf quantities. Delete them → same lotus; they need the lotus to exist.
FORBID: springs, extra ripples, new motif, rescaling pad or flower, IQ palette as new look.
A PACKING: ACES display RGBA (unchanged).
