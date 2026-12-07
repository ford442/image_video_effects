# BRIEFS — chunk 7, fork f4 (particle-dreams-hdr, mirror-dimension)

## particle-dreams-hdr (band (-111,-110], tag -110.5)
Frame graph: single pass, image effect. HEAD A = raw HDR rgb + exposure (nobody reads A; C unread). writeTexture = ACES display,
alpha = cover/bloom/fog mix. Depth = pass-through. Not in multipassRegistry, no nextShader into it (coordinator triage + grep).
Idea Card 1 — warp-streak afterglow (C read): the five layers fly outward through the vortex tunnel; held highlight luma of the
display (after ACES) decays exp(-dt/0.18 s), drawn only as the deficit (held - now) in a warm tint → radial streaks behind the
flying highlights. Still frame: deficit 0. A becomes STATE (held, clock mod 8 s, 0, tag). Validity: tag band + dt ≤ 0.5 s.
Idea Card 2 — mote twinkle: dream motes blink per mote cell (hash phase), 0.55–1.0 amplitude.
§12.1: subject = tunnel of flying layers and dust motes; persistence of moving highlights is native to a "dream" flythrough.
Formula admission: exp real-time decay + max-hold (domain: persistence of vision), sin twinkle (common, non-saturated use).

## mirror-dimension (band (-112,-111], tag -111.5)
Frame graph: single pass, image effect. HEAD A = ACES display RGBA (same as writeTexture); nobody reads A; C unread. Alpha =
radial/fold/bass. Depth pass-through. Not in registry or a chain.
Idea Card 1 — seam persistence (C read): bevelled mirror seams turn with the tube (and whirl on clicks); held seam shade (bevel)
decays exp(-dt/0.15 s); deficit darkens display ×(1 - 0.5·echo) → fading fan shadow behind each turning seam. A becomes STATE.
Idea Card 2 — eyepiece aperture: round eyepiece fall-off past r 0.5–0.86 (×0.55 at the rim), centred on the symmetry centre.
