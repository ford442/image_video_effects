# BRIEFS — fork f3 (chunk 3): hybrid-spectral-decomposed, gen-prismatic-quantum-glass-chrysalis-engine

## hybrid-spectral-decomposed (advanced-hybrid, image input)

**Frame graph.**
- A per texel is the signed DoG band lumas (low, midLow, midHigh, high) of the source. It is raw data, not ACES and not colour.
- writeTexture is ACES display. Its alpha is mix(0.7, 1, energy). Its depth is source depth × (1 − 0.2·bandEnergy).
- No chain: there is no multipassRegistry or JSON reference. C = last frame's band field in the same slot.

**Idea Card: spectral-flux onsets (THE READ).**
- **Subject.** Audio onset detection measures spectral flux: the half-wave-rectified frame-to-frame RISE of each band's energy. The 4-band image decomposition is the same filter bank. Last frame's band field is read at the same texel with `textureLoad(dataTextureC, id, 0)`, as raw bands, never as colour.
- **What it shows.** Each detail band (midLow, midHigh, high) that gained energy since the last frame flares in its own spectral tint. The flare is one frame only and there is no feedback.
- **Behaviour.**
  - A moving edge lights its leading rim; the trailing rim loses energy and shows nothing.
  - A still photo has zero flux, so it stays sharp. The idea is motion-masked by construction (§12.9 I).
- **Safety.**
  - Zero C (all four channels exactly 0) is skipped.
  - A foreign C can only cause a one-frame flare, because there is no loop. Large foreign values give negative flux.
  - Runaway is impossible: C feeds no state forward.
- **Packing.** A is unchanged (raw bands). The flare is added to recomposed before ACES. The value is band energy, a field, not display colour, so it is a gain on HDR before ACES just like the existing band gains. C itself is never fed into HDR as colour.

**Idea Card: posterised sort runs.**
- **Subject.** Glitch-art pixel sorts show sorted streak bodies as flat steps.
- **Change.** The sort body's run mean is snapped to 6 luma steps (hue kept), only inside runs of 2 or more.
- **Cost.** A few ALU ops.

**§12.1.** Native to the subject: spectral flux is the onset measure of a band filter bank, and posterisation is the pixel-sort artefact. Neither is a generic blur. Formula admission: no SATURATED family.

## gen-prismatic-quantum-glass-chrysalis-engine (generative)

**Frame graph.**
- A = writeTexture = ACES display RGBA (alpha is surface coverage). Depth is t/20.
- No chain. C is last frame's display.

**Idea Card: cooling glass afterglow (THE READ).**
- **Subject.** Crack-junction sparks blink on and off (step), and the helical fissure travels. Hot glass does not go dark at once: it cools from white through amber to deep red, with blue fading first (per-channel lag).
- **Heat.** heat = clamp(spark luma + 0.5·fissure, 0, 1) at the hit.
- **Reprojection.** The hit's chrysalis-space point is mapped back through LAST frame's rotation (one 60 fps step) and the static camera. The heat stored there is read with `textureLoad(dataTextureC, clamped pixel, 0)`, so the glow stays on the glass while it turns.
- **Storage.**
  - A.a = −24 − heat (band (−25, −24]). That marks "ours" and carries the heat.
  - A.rgb = the trace-free display colour.
  - writeTexture gets the glow and keeps HEAD's alpha.
- **Cooling.** heatNow = max(heatHere, 0.82·heatPrev·sameSurf). The glow is (heatNow − heatHere), mixed in display space toward a cooling ramp (white → amber → red). sameSurf compares clean luma now vs prev.
- **Safety.**
  - Zero C or a foreign C (a ∉ (−25, −24]) carries no heat.
  - Gain is 0.82 < 1, so the glow stays bounded.

**Idea Card: dorsal heartbeat with reversal.**
- **Subject.** A pupa's dorsal vessel keeps pulsing, and the beat periodically REVERSES direction (a real pupal heartbeat behaviour).
- **Look.** A soft plasma-pink pulse train runs along the dorsal midline inside the inter-rib windows. Its travel direction flips every ~6 s.
- **Cost.** A few ALU ops in the hit block.

**§12.1.** Both ideas come from the chrysalis subject: glass sparks cooling and the pupal heartbeat. Formula admission: no saturated family; the cooling ramp is a hand ramp, not blackbody.
