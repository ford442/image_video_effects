# BRIEFS f10 — chunk 5: spec-importance-sampled-bokeh, galaxy (galaxy-sim)

## Frame graphs
- **spec-importance-sampled-bokeh** (advanced-hybrid, image): A = (linear bokeh RGB before the sharp blend, importance alpha); no ACES in A.
  writeTexture = ACES display RGB + importance alpha; depth = source depth passthrough. Not in multipassRegistry, no nextShader;
  no shader reads its A. C (= own previous A) is unread at HEAD.
- **galaxy** (definition id galaxy-sim, artistic overlay on the photo): A = (density, armDensity, starBright, alpha) raw fields
  ("for downstream multi-pass glow", but nothing chains in or out: grep of multipassRegistry/shader_definitions finds no reader).
  writeTexture = ACES galaxy composited over the photo (alpha = max(input a, presence·opacity)); depth = mix(input, 1-0.5r).

## Idea cards
### bokeh — Idea 5: focus-motor slew (THE READ)
- Subject: a lens focus motor moves the focus group at a finite rate; a follow-focus pull racks through depth instead of snapping.
- Read: `textureLoad(dataTextureC, gid, 0)` = last frame's focus state (focus point xy, focal depth, tag+clock in A.a band (-83,-82]).
  The focus point eases to the pointer (τ 0.15 s) and the focal DEPTH slews toward the depth under it (τ 0.25 s), real time
  (clock in A.a). A holds lens state, not colour: no colour reused, nothing can smear; zero/foreign/stale C → start at target.
- Visible: only when the pointer moves (or the scene depth under it changes). Still pointer = HEAD.
### bokeh — Idea 6: onion-ring bokeh
- Aspheric elements carry lathe/moulding ripples: bright bokeh discs show fine concentric rings. Applied in the bright-tap
  profile branch only (no new fetch). Visible at defaults on highlights.

### galaxy — Idea 5: star-formation afterglow behind the density wave (THE READ)
- Subject: the arm is a density wave; gas compressed at the crest forms stars, and the HII regions (H-alpha pink) light up and
  recombine over ~Myr AFTER the crest has passed — so pink glow trails the arms.
- Read: held arm mask H = max(armMask, H_prev·exp(-dt/1.2 s)) in A.b; only the deficit (H − armMask) glows pink, added in display
  space after ACES. C is reprojected for the mouse-parallax centre shift (prev centre stored in A.rg; coord offset by the shift,
  clamped) so moving the pointer does not leave ghost arms. Tag + clock in A.a band (-84,-83].
- A changes from raw fields to state (nothing reads it). Zero C → H = armMask → no glow, no fade-in.
### galaxy — Idea 6: central stellar bar
- Barred spirals (SBb): an elongated old-star bar through the bulge, rotating with the pattern; arms leave its ends. Yellow,
  through the dust lanes. Visible at defaults.

## §12.1 / formula admission
- idea-usage: no SATURATED formula used (no beer-lambert/cauchy/fresnel/thin-film added; existing dust lanes untouched). The
  bokeh read is a state ease of the lens, not a param spring; galaxy read is a held subject quantity (§12.9 I deficit form).
