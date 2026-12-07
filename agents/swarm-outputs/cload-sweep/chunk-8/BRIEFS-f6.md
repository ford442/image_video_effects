# BRIEFS — chunk 8, fork f6 (knitted-fabric, interactive-rgb-split)

## Frame graph
- **knitted-fabric** (image, interactive-mouse). HEAD: writeTexture = ACES display RGBA (alpha = yarn/gap translucency);
  A = the same display RGBA (nothing reads it; C unread); B = material masks (yarn, pull/ridge, shimmer, alpha); depth = mix of
  source depth and yarn height (0 = near). Not in multipassRegistry, no nextShader/prevShader chain (grep clean).
- **interactive-rgb-split** (image, distortion). HEAD: writeTexture = ACES display RGBA (alpha from displacement + luma);
  A = the same (C unread); depth passthrough. Not in multipassRegistry, no chain.

## Idea cards
### knitted-fabric
- **Idea 8 — stretch bagging (wool creep recovery)** [C read]. Knit wool is viscoelastic: stitches pulled open do not snap
  back, they recover over a fraction of a second. A holds STATE (r held strain, g clock = time mod 8 s, a tag -134.5).
  strain = max(strainNow, heldStrain·exp(-dt/0.6 s)); valid only with the tag in (-135,-134] and dt ≤ 0.5 s. Drives the
  existing yarn-thinning and gap-darkening (geometry, not colour), so a still pointer, zero C or foreign C renders as HEAD.
- **Idea 9 — slub yarn**. Hand-spun yarn thickness varies per stitch: yarnWidth × (1 ± 0.11) from a stitch hash.
- §12.1: subject-native (textile mechanics, spinning); no saturated formula (no Fresnel/Beer/Cauchy added).

### interactive-rgb-split
- **Idea 3 — lens-element inertia** [C read, single texel (0,0)]. The pointer moves a physical lens element; its optical axis
  glides after the pointer (τ 0.15 s, real time). A holds uniform STATE (rg axis, b clock, a tag -135.5); snaps to the
  pointer when invalid (tag outside (-136,-135], dt > 0.5 s, or axis out of range).
- **Idea 4 — decentred-element lateral colour**. While the element lags it is decentred by (pointer − axis); a decentred
  element adds lateral colour along the decentring. Applied to the split axis RELATIVE to green (uv pulled back by green's
  0.70 share), so no image shift and no repaint; zero at rest.
- §12.1: native lens optics (decentring tolerance → lateral colour); no saturated formula.
