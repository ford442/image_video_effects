# BRIEFS f2: gen-sentient-bismuth-hypercrystal, anamorphic-flare (chunk 4)

## gen-sentient-bismuth-hypercrystal (generative)

**Frame graph.**
- A = ACES display RGBA; alpha = semantic coverage; depth = 1 − dO/MAX (hit) or 0.
- Single pass, no chain (multipassRegistry: none). C = this slot's previous A.
- HEAD's "TAA" mixes `readTexture` (the generative source, not the previous frame) by 0.8·src.a. With the harness's black source it does nothing. Left as is (open call).

**Idea Card: Idea 3, fresh-cleave oxidation (THE READ).**
- Bismuth's colours are an oxide film that grows on freshly exposed metal: fresh bismuth is pinkish silver, the film thickens through straw/gold, then purple and blue.
- Oxide age O ∈ [0,1] lives in A.a:
  - hit: A.a = −44 − 0.9·O, band [−44.9, −44];
  - background: A.a = −44.95.
- Read: one same-pixel clamped `textureLoad(dataTextureC)`.
  - A surface pixel that was OUR background last frame is fresh (O = 0).
  - Otherwise O = min(O_prev + 0.07, 1).
  - A zero or foreign C reads as O = 1, which is HEAD's look, so there is no flash on start or slot switch.
- Look: film thickness scales with (0.25 + 0.75·O), and the fresh surface mixes toward metallic silver.
- State only (a scalar). C colour never feeds HDR.
- Bounded: O ∈ [0,1].
- Shows on the advancing silhouettes as the hypercrystal pulses, rotates and grows: a silver growth front that blooms into colour within about 0.2 s at 60 fps.

**Idea Card: Idea 4, synaptic ledge pulse ("sentient").**
- Light runs outward along the hopper terraces, ring by ring: exp(−10·fract(0.6t − 0.22·ring)).
- Bass raises its amplitude, not its speed, so there are no time×slider jumps.

**§12.1.** Subject-native: oxidation of fresh bismuth is the physical origin of its colours. Not a generic blend. Cost: one load plus a few ALU ops.

## anamorphic-flare (interactive-mouse, image)

**Frame graph.** A = ACES display RGBA (same as writeTexture). Single pass, no chain. C = previous A.

**Idea Card: Idea 6, sensor image lag (THE READ).**
- Cinema sensors (and tube cameras even more) keep a decaying residual where a very bright highlight just was. A moving flare drags a short ghost of itself.
- Flare energy F = 1 − exp(−L(flare)) lives in A.a: −45 − 0.99·F, band (−46, −45]. A.rgb stays the lag-free display colour.
- Read: same pixel. held = 0.6·F_prev; lag = max(held − F, 0).
- Drawn in display space after ACES, to writeTexture only, as a blue-white residual.
- A still flare gives lag 0, so a still photo is untouched. A zero or foreign C adds nothing.
- Gain < 1, and A never contains the lag, so it can't run away.

**Idea Card: Idea 7, veiling-glare black lift.**
- The flare's total power scatters inside the barrel and lifts the shadows frame-wide (veiling glare index).
- A uniform veil proportional to intensity × gate, added before ACES.

**Formula admission.** Max-hold / deficit and the veil are domain-native (image lag; veiling glare, §12.2F). No saturated rows used.
