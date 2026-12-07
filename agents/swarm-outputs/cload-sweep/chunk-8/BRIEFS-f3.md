# BRIEFS — chunk 8, fork f3 (quantized-ripples, fiber-optic-weave)

## quantized-ripples (Haptic Ripple Field) — band (-129,-128]

**Frame graph.** Single pass, image source. HEAD A = raw (effectStrength, shimmer, roughness, finalAlpha), not ACES, C unread.
writeTexture = ACES display RGB + semantic alpha (original.a pulled toward depth by effect strength). Depth out = input depth
(0 = near). No chain: not in multipassRegistry, no nextShader into it, no other definition references it.

**Idea Card — Idea 5: drying wet trail (C read).** A ripple surface that a crest has just crossed stays wet: darker and a
little more saturated, drying back to the photo over ~0.6 s. Subject quantity = crest wetness
`wetNow = smoothstep(0.1, 0.6, |interference|) * clamp(energy*2, 0, 1)` (the effect's own moving layer only, so a still
photo with no rings is untouched). A becomes STATE: (heldWet, clock = time mod 8 s, 0, tag −128.5).
`held = max(wetNow, prevWet * exp(-dt/0.6))`, valid only if the tag is in (−129,−128] and 0 < dt ≤ 0.5 s; else held = wetNow.
Only the deficit `wet = held − wetNow` is drawn, after ACES, on writeTexture only: multiply ×(1 − 0.22·wet), saturation
×(1 + 0.3·wet). Bounded: deficit ∈ [0,1], gain < 1, decay real-time. Zero C → held = now → deficit 0 → frame 1 = HEAD.

**Idea Card — Idea 6: wet-film glint.** On the wet trail the cel-lit slope (Idea 3) catches a small specular: + 0.07·wet·max(lit,0)
after ACES. Native: a water film over the surface reflects the upper-left light.

§12.1: subject = water surface over a photo; the read stores the surface's own wetness, not colour; no generic blur.
Formula admission: no SATURATED formula (wet-edge row is 12, and this is a held-deficit wetness, not an edge darkening).

## fiber-optic-weave — band (-130,-129]

**Frame graph.** Single pass, image source. HEAD A = pre-ACES HDR RGB + semantic alpha (header says "display RGBA"), C unread.
writeTexture = ACES display + semantic alpha. Depth out = depth − glow/pluck lift. extraBuffer[133..138] = mouse spring (left
as is). No chain.

**Idea Card — Idea 3: plucked-fibre ring-down (C read).** A plucked fibre keeps vibrating after the pointer leaves it and rings
down (τ 0.5 s), like a released string. Subject quantity = pluck amplitude field `pluck` (already per texel). A becomes STATE:
(heldPluck, clock, 0, tag −129.5). `held = max(pluck, prev * exp(-dt/0.5))`, validity as above. The deficit
`ring = held − pluck` (0 under a still pointer) adds a travelling bend wave `ring * sin(uv.x*50 + time*8 + strip*PHI) * 0.02`
to the fibre's offset (same wave form/speed as HEAD's pluck, 1.27 Hz in time: no strobe at a 10 fps step).

**Idea Card — Idea 4: ring-down bend leakage.** The ringing bends leak light like Idea 2's macrobends: curvature of the added
wave `ring*0.02*2500*|sin|` feeds the same orange leak term (pre-ACES, it is the fibre's own emission, gated by the ring).

§12.1: subject = optical fibres with mass (HEAD already has a mouse spring); ring-down is the string physics of the pluck.
Formula admission: none saturated (string ring-down, not "spring" overlay — the spring row is the pointer smoothing).
