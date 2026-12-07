# BRIEFS — fork f6 (opus/cload-sweep-2)

## gen-celestial-nanite-swarm-nebula
FRAME GRAPH: single pass. A = writeTexture = ACES display RGB + alpha (nebula coverage + dust opacity over the void).
HEAD never reads C. Depth = 1 - firstHitT/10 (near = 1; HEAD convention, not touched). No nextShader / multipass
(grep: only its own JSON). Static camera; the swarm drifts through it, flashes in Kuramoto waves.
IDENTITY: volumetric Voronoi nanite nebula — cyan nanites with Kuramoto sync flashes, magenta links, gold lattice, face dust.
KEEP VERBATIM: all 11 header ideas, march, Kuramoto closed form, params roles (Swarm Density / Constellation Link / Wind Speed /
Geometric Order), A packing.
ADD:
 12. Sync-flash afterimage (THE READ, §12.9 I per-channel lag) — a Kuramoto cohort flashes in a sweeping wave; the flash is a
     hot white-cyan core that fades in a beat. Same-pixel `textureLoad(dataTextureC, coord, 0)` (static camera; the swarm drifts
     slowly), only bright cyan/white history counts (b ≥ r + margin, luma above a floor), held as
     `max(now, C·(0.70, 0.88, 0.93))` in display space after ACES, capped at `now·1.6 + 0.04` (lead cap → a foreign C cannot
     paint the frame; gain < 1, bounded). The sweeping wave leaves a short blue-shifted wake.
     AMENDED AT BUILD: the max-hold never beat the slow 60 fps flash fall (0 % px) and the pale bluish nebula passed the hue
     gate almost everywhere → shipped as a falling-edge-only per-channel lag: mix(now, max(C, now), (0.60, 0.82, 0.92)·w),
     w = fading(prevL − nowL in 0.004..0.03) · lead gate (drop if > 0.03..0.06) · cyan(b − r).
 13. Beacon-star occultation — the HG idea already hides a beacon star behind the swarm (beaconDir); show its disc + a soft
     halo along that direction, extinguished by the march's own transmittance (dust sheets drift across and occult it). The
     silver-lining dust then has a visible source. Bass brightens it (rides the existing beacon gain).
FORBID: generic trails over the whole nebula, spring cursor, ripple rings, IQ palette.
A PACKING: ACES display RGBA + semantic alpha (unchanged); C read back as display colour.
RESCUES: none found (HEAD render: nan 0, meanL 0.581).
§12.1: tactic 1 (subject's own mechanism — the flash has a decay), tactic 2 (hidden element made visible). Formula: §12.9 I
per-channel lag (not saturated). Beacon = domain-native, no row.

## gen-quantum-mycelium
FRAME GRAPH: single pass. A = writeTexture = ACES display RGB + alpha (thread coverage / spores / septa / sheath, ≥ 0.04).
HEAD never reads C. Depth = 1 - t/maxT on hits (near = 1), else the input depth. No chain. Camera flies at 2 u/s
(ro.z = -2·time, looking +z → the network recedes); pointer offsets the camera.
IDENTITY: raymarched folded hyphal network — fleshy SSS threads with septa, clamp hooks, bridges, streaming granules,
compartment-stepped cyan pulse.
KEEP VERBATIM: all 10 header ideas, the SDF fold, march, params roles (Network Density / Growth Chaos / Pulse Speed /
Edge Softness), A packing.
ADD:
 11. Luciferin afterglow (THE READ) — fungal bioluminescence (Mycena, Panellus) glows green and fades over seconds. When a
     compartment's pulse steps on, its light lingers: C fetched where this hit point sat in last frame's camera
     (camera was 2/60 u further +z), clamped, `textureLoad`. Only green-cyan history counts (g ≫ r), per-channel lag
     (0.78, 0.93, 0.88), max() with now, capped at `now·2 + 0.03` (lead cap), hits only. Display space.
 12. Dikaryon nuclei — clamp connections exist to keep paired nuclei together; a pair of violet nuclei drifts slowly inside
     each septal compartment, glowing through the translucent wall (SSS weighted), brighter in the lit compartment.
FORBID: generic full-frame trails (camera flies: no same-pixel smear), springs, ripple rings.
A PACKING: ACES display RGBA (unchanged); C read back as display colour.
RESCUES (added after the HEAD render, see NOTES-f6): (R1) fbm summed raw hash33 = white noise → the Growth Chaos warp
     speckled the whole frame since file creation; replaced with a 3-octave smooth sine fbm. (R2) camera flew into the
     threads (flat frames at t ≈ 3.2, 4.6, 8, 10, 15): 0.9-unit camera bubble carved out of the SDF.
AMENDED AT BUILD (see NOTES-f6): read lag (0.80, 0.94, 0.90), cap now·1.8 + 0.04, gate smoothstep(0.03, 0.12); nuclei as two
     off-axis Gaussian dots on opposite flanks (a radial falloff washed the whole surface).
§12.1: tactic 1 (bioluminescence decay of the existing glow), tactic 3 (biology: dikaryotic hyphae — what the clamp hooks are
for). Formula: §12.9 I per-channel lag; nuclei domain-native.
