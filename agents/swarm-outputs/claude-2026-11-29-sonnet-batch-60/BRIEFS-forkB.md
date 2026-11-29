# BRIEFS — fork B (gen-magnetic-storm, tornado-vortex). Written before any WGSL edit.

## HEAD check (SwiftShader, scratch `<scratch>/b/`)
**Storm** (s_head.png, s_head_seam.png, 768x448):
- Pointer + clicks mirrored vertically in the app (generative present flips; HEAD maps mouse.y / ripple.y straight).
- atan2 seam: `fold` (fbm of theta*2) and `rays` (vnoise of theta*38) jump at theta = ±π: a hard horizontal line
  through the oval on the left of the pole.
- Treble "sparkle" is `hash12(uv + …)` on 0..1 uv: not sparkle, a fine diagonal hatch over every field line.
- Moiré near nulls at 384x224 is far weaker at 768x448: resolution behaviour of the HEAD band method, left alone.
**Tornado** (t_head_sweep.png): no tornado at any setting — a thin ring, sub-pixel dots and a white blob.
- R1 Rankine `select` arguments swapped: solid-body OUTSIDE the core (grows without bound), 1/r INSIDE (singular).
  That is the white blob under any off-centre pointer and the dot at default.
- R2 funnel wall measured as radial distance from screen centre while its width is a function of height → a closed
  ring. Ground dust (`smoothstep(0,-.25,uv.y)`, uv.y ∈ 0..1) can never be non-zero; `(uv.y+0.5)` likewise shows the
  author meant a side view: narrow at the ground, wide at cloud base, updraft up.
- R3 debris positions use the PIXEL's vTheta / lift / inflow, so each particle moves per pixel (smear / sparks).
- R4 `plasmaBuffer[1..2]` "FFT bins" are never written: dead audio path.
- R5 alpha ≈ 0.003 mean (layer is invisible when composited); Intensity 0 → `smoothstep(0,0,…)`, blank frame.
- R6 pointer + click y mirrored. R7 spiral / satellite phases are `time * vTheta(r)`: winding grows with t → noise.

## SHADER: gen-magnetic-storm
IDENTITY: a full-frame sheet of striped magnetic field lines swirling round a glowing pole with its auroral oval.
KEEP VERBATIM: curl-noise + dipole field, band_coord line drawing, ideas "Alfvén kinks; auroral oval; whistler
chorus; plasmapause step; reconnection flares; radiation-belt drift", click shock fronts, colours, vignette,
four param roles, alpha formula, depth, A = ACES display RGBA (C unread).
MECHANISM INTERROGATION
- t1: the "magnetosphere" is a dipole in noise with no outer boundary: field lines run to the frame edge forever.
- t2: a solar wind compresses a dipole into a magnetopause (Chapman–Ferraro / Shue shape) with a hot magnetosheath and
  bow shock ahead and Kelvin–Helmholtz waves on the flanks; a storm drives substorms — the oval breaks up and a
  surge travels westward from midnight while expanding poleward (Akasofu).
- t3: `pole_dist`, `rel` (angle to the pole) and the oval's `radial` / `aurora_gain` are already computed.
- t6: C unread; stays unread.
ADD
  7. Magnetopause + sheath: Shue boundary r0·(2/(1+cosθ))^0.58 facing screen-left, stand-off set by Storm Power and
     bass; KH billows growing downflank; field lines dim outside; turbulent sheath streaming antisunward; faint bow shock.
  8. Substorm breakup surge on the EXISTING oval: periodic (rate from Flow Speed) onset on the night side, bright
     head travelling round the oval, poleward bulge, curled folds, violet N2 fringe.
FORMULA ADMISSION: no §12.2 row; domain-native. Deletion test: remove both → HEAD storm; keep only them → an arc and
a bright patch with no field lines, not this effect.
RESCUE: pointer/click y; periodic theta noise (seam); sparkle becomes a per-pixel twinkle.
FORBID: springs, extra ripple overlays, new palette for the lines, starfields.
A PACKING: unchanged ACES display RGBA.

## SHADER: tornado-vortex
IDENTITY: a Rankine-vortex tornado — condensation funnel with a clear eye and breakdown swell, debris, lightning,
mouse probe, click satellite vortices.
KEEP VERBATIM: Rankine circulation/inflow/updraft constants, funnel width profile, ideas "clear eye; breakdown bulb",
debris golden-angle layout and count, OkLab funnel mix, SSS, satellite vortices, lightning + blackbody, fog, probe,
tone-map stack, four param roles, A = ACES display RGBA.
MECHANISM INTERROGATION
- t1: the funnel is one distance-to-wall band; a real condensation funnel is a thin rotating shell.
- t2: a high-swirl vortex breaks into several suction vortices orbiting inside the core near the ground.
- t3: `coreRadius`, `bulb`, funnel width and `vTheta` are computed and barely visible.
- t6: C unread; stays unread.
RESCUE: R1–R7 above (side view: radius = horizontal distance from the axis, height = row). Loud default change.
ADD
  3. Hollow-shell optics: limb-brightened optical depth through the wall, near-wall and far-wall spiral bands
     sliding in opposite screen directions (rotation sense becomes readable).
  4. Suction vortices: three thin helical sub-vortex ropes orbiting inside the core, bright in front, dim behind,
     confined to the lower half, strength from Intensity (swirl), mids brighten.
FORMULA ADMISSION: no §12.2 row; domain-native. Deletion test: remove both → the rescued HEAD funnel outline; keep
only them → no debris/eye/probe/lightning identity.
FORBID: springs, new weather (rain, cloud raymarch), palette swap.
A PACKING: unchanged ACES display RGBA.
