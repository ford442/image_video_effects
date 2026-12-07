# BRIEFS — fork f2 (opus/cload-sweep-1)

## complex-exponent-warp
FRAME GRAPH: single pass, image input (readTexture), no chain (grep: only its own JSON). A = ACES display RGB + alpha
(coverage falloff with |z^w| · bass, + depth·0.2), identical to writeTexture. Depth = source depth passthrough. HEAD never
reads C. C = last frame's A = display colour.
HEAD render (256², SRC=img, defaults and mouse 0.7,0.35 held): nan 0, meanL 0.42 / 0.33; tiled mirrored lattice with grid,
bevels, Newton tint. No defect found in the checklist (atan2 cut already crossfaded, exp clamped, cover floored).
SHADER: complex-exponent-warp
IDENTITY: a photo pushed through z ↦ z^w (mouse exponent) with mirrored repeat, conformal grid and phase-portrait relief.
KEEP VERBATIM: Ideas 1–7 (sheet crossfade, conformal LOD/brightness, mirrored repeat, grid, dispersion, relief, bevel), param roles
(Scale / Spiral / Exponent Spread / UV Warp), Julia/Newton/cardioid overlays, A packing.
ADD:
 8. Iterated-map echo (THE READ) — complex dynamics is iteration of the map. The previous output is read back at this pixel's own
    mapped coordinate: `textureLoad(dataTextureC, clamp(uvOut·res), 0)` for both Riemann sheets (crossfaded by the same sheetW,
    so the cut stays hidden). C(f(x)) = src(f(f(x))): each frame shows a faint z^(w²) second iterate, and while the exponent /
    FBM warp move, the echo lags one frame behind (a ghost of the previous map state). Mixed in display space after ACES with
    gain k = 0.36·UV Warp (0.18 at default, ≤ 0.36 → geometric, bounded), × validity smoothstep on C alpha (zero C = no-op, so no
    fade-in; a foreign C decays as k^n). Not a same-pixel blur: still photo stays sharp, the echo is a re-mapped copy.
 9. Domain-colouring phase hue at the branch point — the classic phase-portrait colour wheel (hue = arg z^w) tints the region
    around the branch point z = 0, fading out with |z| (Ideas 4/6 draw the phase portrait's grid and relief; this is its hue).
    Per-sheet, crossfaded by sheetW (seamless at the cut). Cheap: one hue per sheet.
FORBID: generic same-pixel trails, spring cursor, ripple rings, IQ palette.
A PACKING: ACES display RGBA (unchanged; C now read back as display colour).
Formula admission: no §12 row (domain-native: iteration, domain colouring). §12.9 I not used.
RESCUES: none.

## gen-cyber-organic-void-mycelium-pulsar
FRAME GRAPH: single pass, generative. A = ACES display RGB + alpha (0.04 void / 0.7 hit + bloom/pulse/beam/fall glows), same
as writeTexture. Depth = 1 − t/MAX_DIST on hits, 0 void (HEAD convention, near = 1; open call from earlier batches, left).
HEAD never reads C. No chain.
HEAD render (256², 40 fr, defaults 1,1.5,0.5,0.8): nan 0, meanL 0.23; lattice of obsidian hyphae with green node glow and cyan
pulsar shafts. Camera drifts slowly backwards ((1,0,−2)·t vs view (−1,0,2)): 0.037 units/frame at 60 fps.
SHADER: gen-cyber-organic-void-mycelium-pulsar
IDENTITY: an endless obsidian fungal lattice with bioluminescent junctions, each spinning a pulsar beam.
KEEP VERBATIM: all header ideas (root fans, electroplaque rings, Schlick sheen, Rayleigh fog, dipole beams, action potential,
septal plates, spore fall), march, camera, params roles (Density/Spore Glow/Twist/Fog).
ADD:
 9. Pulsar sweep phosphor (THE READ) — a pulsar is a lighthouse; its swept beam is seen as a pulse that lingers on the screen like a
    radar sweep on a P7 phosphor. `prev = textureLoad(dataTextureC, coord, 0)`; only cyan/green emitted light is held
    (hot = luma gate, hue gate b,g ≫ r so the dim violet obsidian never holds), per-channel lag k = (0.62, 0.84, 0.88) (red dies
    first → trail cools toward blue), `col = max(col, prev·k·mask)` in display space. max() can never darken the current frame,
    gain < 1 → bounded, zero C → no-op, a foreign C decays geometrically. A static pixel: prev ≈ col → no change (no smear).
10. Spitzenkörper tip glow — the growing apex of every hypha carries the Spitzenkörper, a dense vesicle body that lights the tip.
    The three root-fan branches (Idea 3) end in glowing apices: the closest approach of the march to the tips is tracked in
    map() (same twisted frame) and drawn as a pale gold halo that brightens as each tip "extends" (per-cell phase), × Spore Glow.
FORBID: generic full-frame trails, spring cursor, ripple rings, IQ palette.
A PACKING: ACES display RGBA (unchanged; C read back as display colour).
Formula admission: §12.9 I per-channel lag (0 files use it) for Idea 9; Idea 10 domain-native, no row.
RESCUES: none.
