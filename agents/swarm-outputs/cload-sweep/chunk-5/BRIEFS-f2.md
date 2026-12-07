# BRIEFS f2 — chunk 5: spec-hypercube-projection, blueprint-reveal-guided

## spec-hypercube-projection (A.a band (-67,-66], tag -66.5)
**Frame graph.** Single pass. A = ACES display RGBA (copy of writeTexture). Nothing reads A (no registry entry, no
nextShader; grep of shader_definitions shows only its own JSON). Alpha = src.a·0.35 + glow + faces + nodes coverage.
Depth = input depth + glow·0.05. C = previous frame's A in this slot; HEAD never reads it.

**Idea Card — Idea 3: vector-scope phosphor trails (THE READ).**
- Subject: a rotating tesseract drawn as a vector (oscilloscope / Tektronix storage-scope) wireframe. On a vector
  display the beam leaves the phosphor glowing after it moves on, so a rotating wireframe trails faint ghosts of its
  edges in the rotation direction.
- Mechanism: A becomes STATE, not colour: (held edge intensity G, frame clock = time mod 8 s, 0, tag -66.5).
  G = max(gNow, G_prev·exp(-dt/τ)), τ = 0.12 s, dt from the clock; history only if the tag is in band and 0 < dt ≤ 0.5.
  Only the deficit (G − gNow) is drawn, as a green-cyan P31-ish phosphor add in display space after ACES, on
  writeTexture only. No colour is reused → a still frame cannot smear; gain < 1 → bounded; zero/foreign C → G = gNow
  → frame 1 = HEAD.
- §12.1: subject-native (vector displays are how tesseracts were first shown); visible at defaults because the cube
  always rotates; no params.

**Idea Card — Idea 4: w = 0 cross-section beads.**
- The 3D slice of the tesseract (what a 3D observer sees as it passes through our space) is where each edge crosses
  the hyperplane w = 0. Along the nearest edge, w(h) = mix(w_i, w_j, h); if it changes sign, a small bright bead sits
  at h* = w_i/(w_i − w_j). Beads slide along the edges as the cube rotates through w — the "Flatland" cross-section.
- Cost: two floats kept in the edge loop + one exp. No texture fetch.

## blueprint-reveal-guided (A.a band (-68,-67], tag -67.5)
**Frame graph.** Single pass. A = (guided-filtered colour, confidence) — documented "nothing reads C"; no registry
entry or nextShader. writeTexture alpha = confidence-modulated (0.85–1). Depth = pass-through. Image effect.

**Idea Card — Idea 5: cyanotype after-print (THE READ).**
- Subject: a cyanotype (blueprint) is a sun print. Where the reveal lens has just exposed the photo and moves on,
  the sheet keeps a fading Prussian-blue print of what was revealed before the navy wash closes over it.
- Mechanism: A = (held reveal R, frame clock = time mod 8 s, confidence, tag -67.5). R = max(reveal, R_prev·exp(-dt/0.35 s)).
  Deficit d = R − reveal is drawn as the CURRENT guided photo's luma in a cyanotype palette (deep Prussian blue →
  paper white), mixed into the blueprint by d·0.75. No history colour is reused (only a scalar mask) → a still
  photo + still pointer is exactly HEAD; zero/foreign C → R = reveal.
- Visible only when the pointer moves (by design, like the lens reveal itself).

**Idea Card — Idea 6: sheet fold creases.**
- Plan sheets are stored folded: a crease at the horizontal half and at vertical thirds. Each crease darkens the
  ground slightly with a lit edge on one side (paper relief), pre-ACES on the ground only. Static, no fetch.

## Formula admission
`npm run -s upgrades:idea-usage`: none of phosphor persistence / cross-section / fold crease is SATURATED.
