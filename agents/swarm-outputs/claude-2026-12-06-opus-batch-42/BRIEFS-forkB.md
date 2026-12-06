# BRIEFS — fork B (written before WGSL)

## gen-sentient-aether-plasma-nebula-moth
FRAME GRAPH: single pass, no chain (grep shader_definitions: only its own JSON). A = ACES display RGBA (same as writeTexture);
alpha = semantic coverage (0.8 void floor .. 0.97 hit, 0.84 hyaline pane). Depth = geometry (1 - t/MAX on hit, 0 on miss).
HEAD never reads C. C = last frame's display A.
IDENTITY: a raymarched cyan/violet saturniid moth beating its wings in a plasma storm.
KEEP VERBATIM: every header Ideas item, the SDF, camera/orbit, storm/wake/tracks loop, params roles.
ADD:
 1. Shed scale-dust afterglow (THE READ) — a moth sheds wing scales as it beats: on void pixels the previous display
    frame is kept as a dusty, decaying afterimage of the wing stroke: `max(cur, C.rgb * k * dust)` in display space,
    k = 0.72 + 0.16*TimeRift (the rift slider literally lets past frames leak), `dust` is a fixed per-texel grain so the
    afterimage fades as specks, gated to dark void pixels so the bright storm/moth body never smears. Gain < 1 → bounded;
    zero C → max(cur, 0) = cur (no fade-in).
 2. Imbricated scale rows — wings are tiled with overlapping scales: rows along the span, alternate rows offset, each scale
    with a bright distal tip and a structural-colour sheen that shifts with view angle (wings only, under the existing
    vein/eyespot layers). Treble glints the tips.
FORBID: full-frame mix(cur,prev), spring cursor, ripples, IQ palette.
RESCUES: none attempted. Noted only: depth is 1=near on hit / 0 on miss (app convention 0=near) — open call, not changed.
A PACKING: ACES display RGBA (unchanged).

## gen-prismatic-cyber-auroral-manta-swarm
FRAME GRAPH: single pass, no chain. A = ACES + pow(1/2.2) display RGBA; alpha = max(manta coverage, aurora opacity) + breach.
Depth = 1 - t/20 on hit. HEAD never reads C.
IDENTITY: a formation of glassy countershaded mantas gliding through a volumetric indigo/cyan aurora.
KEEP VERBATIM: all header Ideas, map/sdf_manta, aurora volume loop, param roles, gamma line (see open call).
ADD:
 1. Dinoflagellate wake glow (THE READ, §12.9 I per-channel lag) — water the mantas just swept keeps glowing: on aurora
    (non-manta) pixels, previous display colour decays per channel (cyan/green linger, red dies first) and is max-blended
    under the current frame where the current frame is dark. Bounded (k<1), zero-C safe.
 2. Terminal mouth gape — the wide manta mouth between the cephalic lobes: a dark slot along the leading edge with the
    filter plates glowing faintly inside, gaping wider with the existing feed (audio) signal.
RESCUES: 1. Orientation in Generative mode: `rd.y = -uv.y` assumes rows grow downward; gen mode presents row 0 at the
    bottom, so the formation is upside down (lit from below on screen) and the click breach rings appear mirrored in y.
    Fix rd.y = uv.y and breach uses 1 - uv01.y. Changes the default picture (vertical flip) — flagged.
OPEN CALLS (not changed): `time = config.x * (0.2 + speed)` jumps when Speed moves; in-shader pow(1/2.2) after ACES is a
    second gamma encode (§3b) — fixing either changes the look/slider; left for the user.
A PACKING: display RGBA (unchanged).
