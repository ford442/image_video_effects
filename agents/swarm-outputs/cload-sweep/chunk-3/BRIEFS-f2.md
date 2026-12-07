# BRIEFS — fork f2 (opus/cload-sweep-3): infinite-zoom, gen-acoustic-obsidian-resonator

## infinite-zoom (distortion, image input)

### Frame graph
- **A stores** `vec4(acesToneMap(rgb), finalAlpha)`, which equals writeTexture exactly. So A is ACES display RGBA.
- **Alpha** is HEAD's physics alpha (0.4–1, from iterations and lattice). The present pass ignores it.
- **Depth** is readDepth mixed with the cycle wave.
- **Chaining:** single pass. The only other file that mentions it, infinite-zoom-lens.json, is a separate shader, not a chain. Nothing reads its A.
- **C** is the previous frame's A in the same slot.

### Idea card 1 — THE READ: Möbius flow streaks (long-exposure of the etched lattice)
- **Subject.** The etched hex lattice, the isometric circle and the annulus seam are lines that the Möbius flow carries across the picture as the zoom runs. A long exposure of a moving grid draws the flow lines.
- **Storage.** This frame's line strength E = etch line (unweighted) + 0.5·isoRing is stored in A.a in band (-23,-22]: `A.a = -22 - E`, with E clamped to 0..0.99.
- **Read.**
  - One clamped `textureLoad(dataTextureC, pixel, 0)`, same pixel.
  - Held = E_prev × 0.8.
  - The streak is the deficit (held − E_now)⁺, so a resting line adds nothing.
  - It is added in display space after ACES as a silver tint into writeTexture only. A keeps the trace-free colour (chunk-2 lesson).
- **Guards.**
  - Gain < 1, so it cannot run away.
  - A zero C, a foreign C (a ≥ 0) or another band reads E = 0.
  - A still photo with Zoom Speed 0 does not move the lines, so it gets no streak.
- **Formula family:** history deficit (§12.9 I motion-masked history of the effect's own overlay layer). Not a saturated row.

### Idea card 2: Möbius fixed points (source and sink)
- **Maths.** The per-iteration map f(z) = (az+b)/(cz+d) has two fixed points, the roots of cz² + (d−a)z − b = 0. At the attracting one, |f′| = |det|/|cz+d|² < 1; the other one repels.
- **Drawing.** Both are marked in screen coordinates (z0 = (uv−0.5)·4) as small rings with a core: a warm sink and a cool source. They move with the pointer pole and with time, and they are where the flow streaks converge and diverge.
- **Cost.** About 40 ALU per pixel (one complex sqrt and two divides), constant per frame.
- **Family:** Möbius classification (L family, hyperbolic geometry). Not saturated.

### §12.1
- **Visible at defaults?** Yes: lines move at Zoom Speed 0.5.
- **Static photo sharp?** The read touches only the line layer. The photo is never blended with history.

## gen-acoustic-obsidian-resonator (generative, raymarched)

### Frame graph
- **A** = writeTexture = `vec4(acesToneMap(col), alpha)`: ACES display RGB plus a semantic coverage alpha (0.4–1 on hits, core luminance off hits).
- **Depth** = t/50.
- **Chaining:** single pass. Nothing reads its A, as the header says.

### Idea card 1 — THE READ: resonant ring-down (acoustic Q decay)
- **Subject.** A struck resonator does not stop when the drive stops. Its stored energy decays as e^{−πf t/Q}. HEAD's gold emissive (bass × cheap-march glow) and the molten cores follow the drive instantly.
- **Storage.** The excitation E_now = clamp(luma(gold emissive + core), 0, 0.99) is stored in A.a, band (-23,-22].
- **Read.**
  - Same-pixel `textureLoad(dataTextureC, pixel, 0)`: the camera dolly moves about 0.016 units per frame against geometry 5–50 units away.
  - E_ring = max(E_now, E_prev × 0.9).
  - The deficit (E_ring − E_now) adds a gold ring-down glow in display space to writeTexture only. A keeps the trace-free colour.
  - When bass drops, or a gold region slides away, the gold rings down over about 0.15 s instead of snapping off.
- **Guards.**
  - Only on hits, on both frames.
  - Gain < 1, so it cannot run away.
  - A zero or foreign C reads E = 0.
- **Family:** exponential ring-down / Q-factor (acoustic, native). Not saturated.

### Idea card 2: snowflake obsidian spherulites
- **Subject.** White cristobalite spherulites grow as radiating fibrous rosettes in obsidian ("snowflake obsidian").
- **Drawing.** On the flat outer faces (the same plate parameterisation as the Chladni figures), a hashed lattice of spots, each a 6-fibre radial rosette, greyish-white, dimmed by the gloss.
- **Cost.** Face pixels only. atan2 only inside a spot.
- **Family:** native mineralogy. Not saturated.

### §12.1
- **Visible at defaults?**
  - Spherulites: yes.
  - Ring-down: shows at the edges of moving gold regions, and under changing bass. The constant-audio harness shows only the motion part, which is reported honestly.
