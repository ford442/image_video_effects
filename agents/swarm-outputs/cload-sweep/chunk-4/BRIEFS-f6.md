# BRIEFS f6 — chunk 4: temporal-feedback-zoom-tracer, gen-molten-planetary-core

## temporal-feedback-zoom-tracer (post-processing, image input)

**Frame graph.**
- Single pass, no chain (`multipassRegistry` has no entry).
- History: the shader already reads the **history ring** (binding 13). It reads age 1 and age 2 through the zoom/rotate/keystone warp (field lag) and meters age 1 for auto-exposure.
- The host copies the **presented output** (`blitReadTex`) into ring layer `historyHead` after the dispatch (`src/renderer/webgpu/frame.ts` ~222). So the ring is the warped recursion, the camera filming its monitor.
- writeTexture and A both get `(finalRGB, alpha)`: display colour, no ACES on the tunnel. A only feeds C, and **in HEAD C = ring age 1 exactly**, so a read of C as colour would duplicate the tunnel.
- The C read therefore must be **unwarped, same pixel**, and it must hold something the ring does not carry.

**Idea 9, THE READ: monitor phosphor persistence (per-channel lag, §12.9 I).**
- The monitor the camera films is a CRT. Its phosphors do not switch off with the beam: P22 red fades slowest, blue fastest.
- The read is `textureLoad(dataTextureC, coord)` at the same pixel. It is the previous *shown* colour (phosphor state) and is not the warped tunnel.
- `held = C.rgb · (0.88, 0.84, 0.74)` (per frame), gated by C's luma (smoothstep 0.45..0.8), so only bright strokes leave an afterglow.
- Then `shown = max(output, mix(output, held, gate))`.
- On static frames held·k < output everywhere, so there is no change.
- When a highlight leaves a pixel, the bezel flashes, click fronts, the spectral clock rings and the bright moving content leave a short warm comet tail. That is the deficit, never a whole-frame mix.
- A.rgb = shown (the phosphor state), A.a = −52 − 0.99·alpha (band (−53, −52]). A zero C or a foreign C (alpha ≥ 0 or a wrong band) → no hold.
- Loop gain: the ring path is ≤ 0.93 at the focus and the hold path is ≤ 0.88/frame, and the max of two sub-unit paths stays bounded.
- Decay is a per-frame k: A.rgb carries the state and an f16 tag cannot hold a clock. This is an open call.

**Idea 10: screen-door moiré.**
- The camera's sensor grid beats against the filmed monitor's pixel pitch.
- The phase difference between the warped (monitor) and unwarped (sensor) coordinates is `(warp − uv)·res/3`. Its cos in x and y gives slow skewed fringes that rotate and lean with the zoom, rotation and keystone.
- It darkens the warped history by up to ~6%. The recursion re-films it, so nested copies carry their own fringes.
- Cost: ALU only.

**Formula admission.** Neither idea is on the saturated list: a per-channel phosphor hold of the deficit, and a beat-frequency moiré.

**§12.1.** Subject: a video camera filming its own monitor.
- The temporal truth missing from HEAD is phosphor afterglow (the ring gives the camera's lag, not the screen's).
- The static truth is sensor/screen moiré.
- No rescues.

## gen-molten-planetary-core (generative)

**Frame graph.**
- Single pass, no chain, no texture reads in HEAD.
- writeTexture = A = `(ACES display col, alpha)`. Depth = nz.
- Nothing reads A, so C = last frame's A. Unused in HEAD.

**Idea 5, THE READ: quench cooling of re-sealed cracks.**
- When a treble hit or a P-wave front tears the lid, fresh lava wells into the cracks. When the shaking stops the crack does not go dark at once: the exposed melt quenches, going orange, then deep red, then crust.
- Held subject quantity: crack heat `H = max(heatNow, H_prev·0.93)`, with `heatNow = clamp(crack·(treble+quake)·0.7, 0, 1)`.
- It is stored in A.a band (−54, −53]: `A.a = −53 − 0.99·H`. The read is `textureLoad(dataTextureC, coord)` at the same pixel; the planet is static on screen unless the mouse is held.
- Draw only the deficit `d = H − heatNow`. It is a blackbody cooling tint `mix(deep red, orange, d)·d`, added after ACES to **writeTexture only**. A.rgb stays the clean HEAD display colour, so a wrong tap cannot validate itself.
- The fetch is gated to crack pixels on the sphere; a zero C or a foreign C → H_prev = 0.
- Per-frame k is an open call: no spare A channel once A.rgb stays clean.

**Idea 6: geodynamo dipole field lines.**
- A molten core is what drives a planetary dynamo. Outside the limb (space is black in HEAD), faint field lines of a dipole tilted ~10° from the spin (y) axis are drawn.
- Shell L = (r/R)/sin²θ, at log-spaced L shells (1.3 … ~2.6). The line width comes from the analytic gradient of log L.
- Mids brighten them. They fade with distance and vanish on the disc. They are visible at defaults and cost ALU only.

**Formula admission.** Neither idea is on the saturated list: a held scalar with a deficit glow (not a colour mix), and dipole shells.

**§12.1.** Subject: a planetary core.
- The temporal truth is quench cooling (crack heat outlives the hit).
- The static truth is the magnetic field the convection makes.
- No rescues.
