# BRIEFS f5 — chunk 4: anisotropic-kuwahara-nlm, gen-bismuth-citadel-crystal

## anisotropic-kuwahara-nlm (advanced-hybrid, image input)

**Frame graph.**
- Single pass. No chain: `multipassRegistry` has no entry, and only its own JSON references the id.
- writeTexture: painterly display colour, already in 0..1 (no ACES; clamped) plus an importance alpha.
- A is written by HEAD as the raw flow field `(flow.xy, |flow|, 0)`. Nothing reads it; the next frame sees it as C.
- Depth is passed through.
- C is last frame's A, so it holds a **flow field (data), not colour**. Rule (b): read it as a flow field.

**Idea 3, THE READ: wet-paint stroke relaxation (stroke-direction hysteresis).**
- Painterly video needs temporally coherent brush strokes. Here the stroke direction comes from the structure tensor, the cursor vortex and the click ripples.
- C.xy is last frame's stroke field. It is axis-aligned and sign-free, so it is flipped to agree with this frame's flow. It is held with k = 0.8: flowUsed = mix(flowNow, flowPrev, 0.8).
- Result: strokes the cursor swirls relax back to the image's own structure over ~0.3 s, like wet paint. They do not snap back.
- On a still photo with a still cursor the field converges to HEAD's flow, so the read changes nothing and no colour is ever carried.
- Validity: A.w = −50.5 (band (−51, −50]). A zero C, or another effect's C, falls back to flowNow.

**Idea 4: canvas tooth through thin paint.**
- A linen plain-weave pattern (two crossed thread sines, slightly irregular) darkens and lightens luminance by up to ±3%.
- It shows only where the paint is thin: low NLM importance, meaning flat, self-similar regions.
- Native to a painting. It is visible at defaults and costs a few ALU ops.

**Formula admission.** Neither idea is on the saturated list: flow hysteresis and a weave pattern.

**§12.1.** Subject: painted canvas.
- The temporal truth is brush coherence and wet-paint relaxation.
- The static truth is that canvas weave shows through thin paint.
- No rescues needed.

## gen-bismuth-citadel-crystal (advanced-hybrid, generative)

**Frame graph.**
- Single pass, no chain.
- writeTexture: ACES display RGB, alpha = metal coverage. Depth = t / maxDist.
- **HEAD never writes dataTextureA** (the header's "ACES display RGBA" refers to writeTexture), so the A packing is free.
- C will be last frame's A, written by NEW.

**Idea 4, THE READ: torch tempering.**
- Bismuth and steel are coloured by heat-tinting in air: a hotter, longer-held surface grows a thicker oxide film, which steps through gold, purple, blue and green.
- HEAD's mouse light rides 2 units above the rising camera (`mouseLightPos.y = ro.y + 2`). It becomes a torch: faces near it gain exposure E.
- History: E per surface pixel, held in A.r.
  - **Exact reprojection.** It goes through last frame's camera, `ro_prev.y = 2 · speed · time_prev`, with time_prev stored in A.g. The camera basis is constant, so this is frame-rate independent.
  - **Disocclusion gate.** A.b stores last frame's ray distance, and the history is dropped when it disagrees.
  - **Decay in real time:** E = E_prev · exp(−dt / 3 s) + heat · dt · 1.6, clamped to ≤ 1. A real-time decay, not a per-frame k.
- E thickens the oxide film (`filmNm += 260 · E`), so the passed terraces keep a tempered colour band trailing below the torch.
- Validity: A.a = −51.5 (band (−52, −51]). The read changes HDR state (film thickness), not colour, and never feeds C colour back.

**Idea 5: hopper growth striations.**
- Bismuth hopper treads carry fine parallel growth lines.
- Thin darker lines run at 1/8 of the tread pitch on the oxide, along the folded-space height.
- Cheap, and visible at defaults.

**§12.1.** Subject: a bismuth crystal citadel.
- The temporal truth is oxide growth with heat (tempering).
- The static truth is growth striations.
- No rescues.
