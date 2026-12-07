# BRIEFS f1 — chunk 4: radial-rgb, gen-neuro-kinetic-bloom

## radial-rgb (distortion, image input)

### Frame graph
- **A per texel:** HEAD writes `outColor` = ACES display RGB plus the lens alpha (0.25..0.95), the same as writeTexture.
- **ACES:** yes, A is display space. Depth is a passthrough of readDepthTexture.
- **Readers:** no other shader or chain reads this slot. A grep of shader_definitions and multipassRegistry finds only its own JSON.
- **C:** the previous frame's A. HEAD never reads it.

### Idea Card — Idea 5: shift-element glide (THE READ)
- **Subject.** The held-pointer decentred optical axis is a decentring or shift element: a physical glass element that slides in its mount. In HEAD it teleports to the pointer on press and snaps back to centre on release.
- **Idea.** The element has mass and glides. The axis eases toward its target (the pointer while held, the frame centre when released) with a time constant τ = 0.12 s, in real time.
- **What C holds.** C holds the axis the lens used last frame. A becomes state, not colour:
  - A = (axis.x, axis.y, frame clock = time mod 64, tag −42.5).
  - The tag sits in band (−43, −42].
  - writeTexture keeps the colour and alpha, and nobody else reads A.
- **The read.** Exact same-texel `textureLoad(dataTextureC, gid, 0)`. Every texel holds the same axis, so any texel would do.
  - **Validity:** tag in band, the clock within 0..1 s of now, and the axis in [0.1, 0.9]².
  - **Otherwise** the axis starts at its target, so a zero or foreign C means no glide and no fade-in.
- **Decay.** dt comes from the clock, so the glide is frame-rate independent.
- **Bounds.** It is an exponential approach with gain < 1 toward a clamped target. It cannot run away, strobe or smear: no colour is ever reused.
- **Visible when.** Pressing, dragging or releasing the pointer. A still pointer gives 0 (honest: weak at defaults, the way any decentring is).

### Idea Card — Idea 6: Petzval field curvature
- An uncorrected lens focuses onto a curved surface, so the flat sensor sees the corners defocused. This is radial-symmetric blur growing with the field radius r², unlike the tangential astigmatism smear (Idea, HEAD) or the radial coma.
- **Implementation:**
  - A 4-tap rotated disc around uvG, radius 0.010 · r²/0.5 · (0.5 + Lens Curvature).
  - It is blended over `sampled` in proportion to r².
  - Taps are skipped when the radius is under half a texel, so the centre costs nothing.
- **Visible at defaults:** soft corners.

### §12.1 answers
- **Mood:** a camera lens with physical glass. Both ideas are lens optics and mechanics.
- **Formula admission:** an exponential approach (first-order lag) and a disc blur. Neither is SATURATED.

## gen-neuro-kinetic-bloom (generative)

### Frame graph
- **A per texel:** HEAD writes `out` = ACES display RGBA (alpha = bloom presence), the same as writeTexture.
- **Readers:** no chain. Generative mode flips y; that is irrelevant for a same-texel read.
- **C:** the previous frame's A, never read in HEAD.

### Idea Card — Idea 9: afterdepolarisation glow (THE READ)
- **Subject.** After a spike leaves a node of Ranvier, the membrane stays partly depolarised for a few ms: the depolarising afterpotential. The node that just fired keeps a fading teal glow as the spike hops on.
- **What A stores.**
  - The action-potential excitation E at the hit, clamped to 0..1, goes in A.a = −43 − 0.99·E (band (−43.99, −43]).
  - A.rgb = display colour without the afterglow.
  - writeTexture alpha is unchanged.
- **The read.**
  - Same-texel C. The camera orbits at 0.1 rad/s, well under a pixel per frame, so no reprojection is needed.
  - E_held = max(E_now, E_prev·0.85).
  - The deficit (E_held − E_now) glows teal after ACES, on hits only.
  - Zero C and other bands read E_prev = 0.
- **Bounds.** Gain 0.85 < 1, so it is bounded. A resting spike adds nothing. This decay is per frame and noted as an open call.

### Idea Card — Idea 10: Schwann cell nuclei
- Each myelin internode is one Schwann cell wrapped round the axon, with its nucleus bulging midway along the sleeve.
- **Implementation:**
  - One lavender nucleus spot per sleeve, at the sleeve midpoint and at a hashed angle.
  - It is shaded on the myelin surface only.
  - It is computed after the hit from the hit point's local tissue frame (a lightweight copy of map's transforms). The march is unchanged.

### §12.1 answers
- **Mood:** a neuron garden. Both ideas are neurophysiology and neuroanatomy.
- **Formula admission:** a decaying hold and a gaussian spot. Neither is SATURATED.
