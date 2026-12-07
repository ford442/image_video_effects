# BRIEFS f7 — chunk 5: astral-kaleidoscope-julia, luma-slice-interactive

## Frame graph (both)
- Neither id appears in `src/renderer/multipassRegistry.ts` or as anyone's `nextShader` (grep at 74a15b1). Standalone, single pass.
- C = this slot's own A from the previous frame.

### astral-kaleidoscope-julia
- A (HEAD): raw HDR colour + hit alpha (1 hit / skim-or-0.5 miss). No reader. writeTexture = ACES display RGB, alpha = mix(0.7,1,luma)*alpha.
- Depth: pass-through of readDepthTexture. Image effect (reads the photo for Schlick reflection and the background).
- NEW A: state, not colour — (held filament glow G 0..1, frame clock = time mod 8 s, 0, tag -76.5 in (-77,-76]). writeTexture unchanged in packing.

### luma-slice-interactive
- A (HEAD): ACES display RGBA (copy of writeTexture), C never read. Depth pass-through. Image effect, mouse + audio.
- NEW A: (held leak exposure F 0..1, frame clock, 0, tag -77.5 in (-78,-77]). writeTexture unchanged in packing (display RGB, slice-coverage alpha).

## Idea cards

### astral-kaleidoscope-julia
- **Idea 5 — filament afterglow (THE READ).** The skim filament / Julia surface glows where the ray grazes or hits the set. The
  mirrors turn (0.25 rad/s), the camera orbits and the set morphs, so lit filaments sweep across the frame. A glowing filament that
  moves off a pixel keeps a short fading afterglow (like a glow-discharge filament). G = max(g_now, G_prev·exp(-dt/0.12 s)), g_now =
  skim on a miss, 0.6+0.4·spec on a hit; only the deficit (G − g_now), thresholded, is added in display space after ACES as the
  filament hue, on writeTexture only. Same-texel `textureLoad(dataTextureC, coord, 0)`. Tag + dt ≤ 0.5 s validity, else G = g_now.
  Still frame → no deficit; zero/foreign C → no trail; gain < 1.
- **Idea 6 — reflection-order dimming.** A kaleidoscope wedge n sectors away from the primary is seen after n mirror reflections;
  each front-surface mirror returns ~93 % with a faint green-glass cast, so the image dims and greens sector by sector around the
  fan. Mirror reflectance R^n (not path absorption). No texture fetch.
- Formula admission: no SATURATED family (afterglow hold; R^n reflectance, not Beer-Lambert path absorption).

### luma-slice-interactive
- **Idea 7 — leak fogging (THE READ).** The rebate light leak (HEAD idea) is light hitting the emulsion through an opened seam;
  where it has shone, the film is fogged a warm orange that is carried away as the strips keep sliding. F = max(leak_now,
  F_prev·exp(-dt/0.25 s)); the deficit (F − leak_now) is drawn as a warm fog lift in display space after ACES, writeTexture only.
  Same-texel read; tag + dt validity. A still frame (no slide) has F = leak_now → nothing.
- **Idea 8 — torn paper fibre edge.** A torn strip shows its white paper core along the tear: a 1–2 px band at the top of each
  strip (the ragged seam, Idea 3) is lifted toward paper white with hashed fibre breaks, scaled by how far the strips are torn
  (intensity). No texture fetch.
- Formula admission: none SATURATED.

## §12.1 answers
- Subject-native: filament glow persistence (glow discharge) and mirror reflectance per order for a mirror fan; film fogging by the
  leak and torn paper fibres for torn photo strips.
- Cost: kaleidoscope already marches 48 steps × 12 iterations — one load is free. luma-slice: ~19 samples HEAD; +1 load.
