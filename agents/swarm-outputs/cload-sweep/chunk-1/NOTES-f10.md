# NOTES — fork f10 (opus/cload-sweep-1)

## gen-biomechanical-hive-julia
Kept verbatim: all 5 header ideas, march + near clip, sliders, alpha recipe, depth t/100, ACES display packing.
coreHue moved out of the hit branch (same formula; needed by the afterglow) — no picture change.
- Idea 6 luciferin afterglow (THE READ): textureLoad(dataTextureC, reprojected texel) — hit point projected into last frame's
  camera (2 u/s × 1/60 s back on z, same yaw/pitch, exact right/up/forward basis), clamped. Only C luma counts (smoothstep
  0.18..0.5 hot gate), re-tinted in the cell's core hue; adds only the luma DEFICIT (0.95·C luma − now luma), so it never
  tints static bright areas; applied only on core-surface pixels (mat 2). Display space. First try (0.93/0.97, all pixels)
  dragged purple glow streaks over walls at low frame rate + pointer yaw (T0=600, params 1, mouse 0.9,0.2): restricted to the
  core and 0.95 → that case now matches HEAD (meanL 0.026 vs 0.026).
- Idea 7 haemolymph feed lines: groove mask from the rib phase (sin(local_p.z·10) > 0.55 = recessed groove) × inward-travelling
  pulse train in |local_p.z|/cell_size at constant rate; amber mixed 30 % with core hue; emission (AO/fog weighted).
Renders 256², 40 fr t=6 (harness dt 0.15 s): HEAD meanL 0.127 → 0.170 (sap dominates). At app-like dt (T0=5.33, 40 fr over
0.667 s): sap alone 4 % px; afterglow alone 1–3 % px (vein/morph trails on the core; registered, no wall smear) — weak, honest.
Frame N vs N-1 at app dt: glow trails only on the core. Zero C: no-op. SEEDC magenta: frame 1 core-tinted lift (+0.01 meanL),
frame 2 identical to zero-C start. T0=600 + 1,1,1: no NaN, meanL 0.089 (HEAD 0.077; sap). Sliders 100/99/97/11 % px.
Timing 256/8×4 (box shared by 10 forks): NEW paired-median 1.46 vs HEAD-copy control 1.45 → NEW ≈ copy; coordinator to re-time.
Gates: precommit 1/1, naga-wasm, dead sliders PASS, extraBuffer PASS. JSON: description sentence (temporal already listed).
Open calls: afterglow reprojection assumes 60 fps (no dt uniform); decay per frame (frame-rate bound). Pitch from mouse.y
not flipped for generative mode (HEAD; not verified, left).

## spec-cooperative-edge-linking (image-input)
Kept verbatim: all 7 header ideas, union-find, hysteresis, colour modes, params; A diagnostic field unchanged.
- Idea 8 event-camera contour events (THE READ): prev = textureLoad(dataTextureC, gid) read AS THE FIELD (x gradMag, z kept edge).
  ON (kept now, not last frame, gradMag rose > 0.25·thr) warm; OFF (edge last frame, not now, gradMag fell) cool ghost.
  Static photo: 0 % px change (identical to HEAD). Foreign-C guard: z must be exactly 0/1 and y·256 a whole id < 256, and an
  OFF pixel must not sit in a filled "edge" region (C edge 3 px away in all 4 directions) → SEEDC 1,0,1,1 and 0.2,0.5,1,1:
  0 % px vs HEAD on frame 1. Zero C: frame-1 warm flash on edges only (1.6 % px), frame 2 identical to HEAD. No feedback loop
  (A unchanged) → cannot run away. Moving source (private harness SHIFT=1/3 px per frame): 1.4 / 2.8 % px — warm leading
  edges, cool trailing ghosts on the moving discs.
- Idea 9 junction nodes: crossing number ≥ 3 around the 8-ring on strong interior edge pixels; complementary hue node.
  Visible on branching textures (SRC=tex: 1.4 % px), none on the smooth two-disc scene (no branches there).
T0=600 + 1,1,1 + held pointer + moving source: no NaN, meanL 0.418 (HEAD 0.407).
Sliders 50/2.4/79/2.4 % px (p1/p3 low as at HEAD: Link Radius / Edge Glow act on edges only — not changed).
Timing 256/8×4 SRC=img (box loaded): NEW paired-median 1.13 (min 1.33, p25 1.07); HEAD-copy control in the same run (see report). Gates: precommit 1/1, naga-wasm, dead sliders PASS, extraBuffer PASS.
JSON: description sentence + "temporal" feature.
Private harness: agents/mr_render_f10.mjs = mr_render.mjs + SHIFT (source translated SHIFT px per frame).
