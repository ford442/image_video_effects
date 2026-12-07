# BRIEFS — chunk 2, fork f1

## gen-neon-lotus
FRAME GRAPH: single pass, 2-D (no march). A = ACES display RGBA = writeTexture (alpha = petal/pod coverage·0.75 + glow + luma),
depth = dome (1 − 0.6 r, beads proud; near = 1, HEAD convention). HEAD never reads C. Not in any chain/multipass
(grep: only its own JSON). C = last frame's display picture.
HEAD render (256², defaults, t=4): small half-closed blossom (nyctinasty) on the pad with mercury drops; meanL 0.129, no NaN; T0=600+loud 0.183.
IDENTITY: neon lotus blossom with rolling water beads on a lily pad.
KEEP VERBATIM: all 9 header ideas, petal SDF, whorls, params roles (Petal Count / Bloom / Speed / Glow Scale), packing.
ADD:
 10. Bead glint wake (THE READ) — the lotus effect makes beads roll down the midline and fly off the tips; their specular glint
     is the brightest moving thing on the flower. Exact same-pixel `textureLoad(dataTextureC)`: cool-white history (min channel
     high, b ≥ r) is held ×0.82/frame with max() in display space, only on petals (coverage), so each rolling bead (and the sweeping
     wet Fresnel margins) drags a short glint comet. Lead gate drops history far brighter than this frame (foreign C / slot switch).
     Zero C → no-op. Domain-native, §12.9 I flavour (chroma-preserving hold), no §12.2 row.
 11. Receptacle thermogenesis — Nelumbo heats its receptacle (to ~30–35 °C) and does it hardest while the flower is closed at night,
     to keep pollinating beetles warm. A warm infrared-ish amber bloom around the pod, scaled by how closed the nyctinastic petals
     are, breathing slowly (stateless, < 0.2 Hz), seeping through the petal bases. Domain-native.
FORBID: generic full-frame trails, IQ palette swaps, spring cursor, new ripple overlays (click rings are already native).
A PACKING: ACES display RGBA (unchanged; C now read back as display colour).
RESCUES: none seen on HEAD.
§12.1: (1) subject research: lotus effect, nyctinasty, thermogenic Nelumbo; (2) mechanism already present: beads + nyctinasty;
(3) the read extends the bead motion; (6) cost: one textureLoad + one exp.
Formula admission: no §12 rows used (domain-native).

## gen-quantum-resonance-lattice
FRAME GRAPH: single pass ray march, 3 dispersed channels. A = ACES display RGBA = writeTexture; alpha 0.15 + luma·0.8 (+sheets),
≤ 0.98; depth = 1 − t/60 (near = 1, HEAD convention). HEAD never reads C. No chain. Camera flies +z at Travel Speed·5 u/s
(10 u/s at defaults) along a fixed (x,y), looking straight down +z (rd = normalize(uv, 1)).
HEAD render: dense dispersed octahedra, meanL 0.209, no NaN; T0=600+loud 0.495, no NaN.
IDENTITY: flying through a vibrating lattice of octahedral quantum nodes with halos, sheets, eigenstate faces and edge currents.
KEEP VERBATIM: all 8 header ideas, march, dispersion, params roles (Spacing / Amplitude / Travel Speed / Chaos), packing.
ADD:
 9. Spontaneous-emission flashes — each excited node now and then decays radiatively: a hashed per-node emission event (period
    5–9 s per node, fast rise 0.06 s, exp decay ~0.45 s) brightens that node's faces toward white-hot in its own ambient hue.
    Local (single nodes), stateless, bass raises the rate's brightness. Domain-native.
 10. Radiative-decay afterglow (THE READ, §12.9 I per-channel lag) — light emitted by a node does not stop at once: last frame's
    picture is read where this hit point sat in last frame's camera (looming reprojection: camera moved +z by camSpeed/60, so
    uvPrev = rel.xy/(rel.z + dz)), clamped, and held ×(0.86, 0.80, 0.70) per frame with max() in display space — red (lower
    energy, longer-lived line) lingers, blue decays first — only on hits, gated to bright history and by a lead gate. Flashes and
    edge-current packets leave decaying tails as they loom past. Zero C → no-op.
FORBID: generic trails over the whole frame, new mouse well, IQ palette.
A PACKING: ACES display RGBA (unchanged; C read as display colour).
RESCUES: none seen.
§12.1: (1) spontaneous emission / line lifetimes; (2) existing eigenstate & currents; (3) reprojection uses the file's own camera;
(6) cost: one textureLoad per pixel, flash in hit shading only.
Formula admission: §12.9 I per-channel lag (1 row). Not saturated.
