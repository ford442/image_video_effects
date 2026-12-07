# BRIEFS — fork f9 (opus/cload-sweep-2): crystal-mosaic, gen-koch-snowflake-storm

## crystal-mosaic
FRAME GRAPH: single pass, image input (readTexture photo + depth). A = writeTexture = ACES display RGB + alpha
(0.85 + border/luma/bass/core/source terms, ≈0.9–1.0). HEAD never reads C. Depth = source depth passed through.
`grep -rn crystal-mosaic shader_definitions src/renderer/multipassRegistry.ts`: only its own JSON (crystal-refraction's description
mentions it as a sibling, no chain). C = previous frame's A in the same slot.
HEAD render (256², defaults, SRC=img): clean square-ish tessera grid over the photo, came, chamfers, bubbles; no NaN, meanL 0.500;
T0=600 + loud: meanL 0.530, no NaN. No defects found (earlier rescues already landed).

SHADER: crystal-mosaic
IDENTITY: the photo re-set as hand-laid glass tesserae with lead came, chamfered refraction and a cursor lamp that flashes pieces.
KEEP VERBATIM: all header ideas (crease, came, chamfer refraction + dispersion, lamp-lit chamfers, hand-set jitter, tilted bed +
  gold leaf flash, andamento cuts, seed bubble, mortar lip), param roles (Density/Rotation/Chromatic Edge/Mouse Influence), alpha.
ADD:
 1. Lingering glints (THE READ) — a tessera whose slope meets the lamp's half-vector flashes; as the lamp sweeps on, the pieces it
    passed keep a fading flash, so the sweep leaves a trail of glittering tesserae (how a Byzantine apse shimmers as the light moves).
    The per-tile flash energy is a scalar state carried in A.a as −(energy) − 1e-4 (writeTexture alpha unchanged); next frame
    `textureLoad(dataTextureC, coord, 0).a < 0` ⇒ ours, held = 0.86 × prev energy, shown = max(now, held). Same pixel always lies in
    the same tile (grid from uv), so the state is per tile. Static lamp: held < now ⇒ no change (still photo stays sharp). Zero C /
    another effect's C (a ≥ 0) ⇒ 0. Gain 0.86 < 1, bounded.
 2. Came shadows under the cursor lamp — the lead came stands proud of the glass: on the side of each tile facing away from the lamp,
    the came casts a short soft shadow onto the tessera, its length growing as the lamp gets lower (farther); rides Mouse Influence
    and the lamp reach, like the other lamp ideas.
FORBID: generic trails over the photo, ripple rings, IQ palette, thin-film (saturated).
A PACKING: rgb = ACES display RGB (= writeTexture rgb); A.a = −(held glint energy) − 1e-4 (C.a < 0 marks this shader's own state);
  writeTexture alpha unchanged.
§12 admission: domain-native, no §12 row (12.9 I per-channel lag not used). Formula usage avoided (no Fresnel/thin-film rows added).

## gen-koch-snowflake-storm
FRAME GRAPH: single pass, generative. A = writeTexture = ACES display RGBA (alpha = ice coverage + glow + halo + snow, ≥ 0.02).
HEAD never reads C. Depth = 1 − edge·0.8 (near = 1 at flake edges; HEAD behaviour). Only its own JSON references it.
HEAD render: three Koch flakes with 22° halos + sun dogs over a dark storm sky with parallax snow; meanL 0.337, meanA 0.125,
no NaN; T0=600 + loud: meanL 0.645 (thundersnow flash), no NaN. No new defects.
Motion is slow (orbit 0.08 rad/s, flutter ±0.35 rad, snow ~0.2 px/frame), so a same-pixel afterglow would be invisible.

SHADER: gen-koch-snowflake-storm
IDENTITY: recursive Koch snowflakes with ice halos tumbling through a dark snowstorm.
KEEP VERBATIM: all 7 header ideas, sdf, offspring, halo/parhelia, snowfall, etch, flash, params roles, ACES once.
ADD:
 8. Spindrift plumes (THE READ) — wind strips ice crystals off the flake edges and blows them downwind as glittering plumes, like
    spindrift off a ridge. The plume is a density scalar carried in A.a as −(density) − 1e-4 (writeTexture alpha unchanged): each
    frame the density is read from C ONE WIND STEP UPWIND (two clamped textureLoads averaged, ~1.5 px/frame; storm wind = steady
    westerly sheared by the existing turbulence warp, Turbulence scales speed), ×0.93, and max'ed with the source (edge glow of the
    flakes this frame). Shown as a faint icy-white haze over the sky (not inside the bodies). Zero / foreign C (a ≥ 0) ⇒ 0.
    Bounded: gain 0.93 < 1, source ≤ 1.
 9. Tumbling-plate glints — each flake is a hexagonal ice plate; when its flutter angle swings through the angle that mirrors the
    storm light to the eye, the whole plate flashes (a smooth Gaussian in the spin angle, ~0.5 s, never a per-frame hash; < 3 Hz).
    Each flake has its own mirror angle, so the flashes come one flake at a time.
FORBID: generic trails / full-frame persistence, spring cursor, ripple rings, IQ palette.
A PACKING: rgb = ACES display RGB (= writeTexture rgb); A.a = −(spindrift density) − 1e-4.
§12 admission: domain-native (spindrift, specular plate glint); no §12 row.
