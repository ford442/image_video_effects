# BRIEFS — fork E (written before WGSL)

## gen-vitreous-quantum-lotus-singularity

FRAME GRAPH (HEAD @ d982e0ef): single slot, no nextShader / multipass (grep of shader_definitions: only its own JSON).
writeTexture = display RGB (ACES then an in-shader `pow(1/2.2)`), alpha = luma*0.7 + 0.05 void / 0.45 hit.
Depth = 1 - dO/MAX_DIST (geometry). A = raw fields `(normal*0.5+0.5, matTag*0.25)`; nobody reads C (no textureLoad of
dataTextureC anywhere). A is NOT display colour, so a C read must decode fields, not colour.

HEAD render (384², 40 f, defaults): twelve-ish torn iridescent glass petals, violet core with carpel pits, gold stamens,
navy void. No NaN; meanL 0.237.

IDENTITY: a slowly turning glass lotus with thin-film petals, gold stamens, around a violet singularity core.
KEEP VERBATIM: every header idea (torsion bands … anthocyanin rim), the SDF, march, dispersion, 3-point rig, params.
ADD:
 1. Uranium-glass phosphorescence (THE READ) — the light packets piped through the petals (idea 8) are absorbed and
    re-emitted as a green afterglow that decays over ~0.5 s, so each outgoing packet leaves a fading wake in the glass.
    Native: the petals are glass that already pipes the core's light. State: one scalar afterglow E per texel packed into
    A.a as `8 + matTag + 0.999*E` (matTag still recoverable by floor; normals in rgb unchanged). Read with exact
    textureLoad; C.a < 8 (zero C on first frame, another effect after a slot switch) → E_prev = 0, so no latching.
    E = max(src, E_prev*0.9) on petals only (0 elsewhere), bounded [0,1): no runaway.
 2. Photon-ring reflections in the inner petal faces — the glass is a mirror too: reflect the view ray at the petal
    hit and measure its closest approach to the core; rays grazing the photon sphere (b ≈ 1.3·rs) pick up the core's
    violet ring. Petals facing the core show a thin violet arc. Native: a glass flower around a singularity.
RESCUES: none taken. Open call: in-shader `pow(col, 1/2.2)` after ACES is a second gamma encode (§3b); removing it would
darken the whole established look, so not touched — flagged.
FORBID: generic display-colour trails (A is not colour), spring cursor, ripples, IQ palette.
A PACKING: raw fields — rgb = normal*0.5+0.5, a = 8 + matTag + 0.999*afterglow (hit) / 0 (void).

## gen-kimi-nebula (public/shaders/gen_kimi_nebula.wgsl)

FRAME GRAPH: single slot, no chains. writeTexture == A == ACES display RGBA; alpha = emission/column/star coverage
(0.02..1). Depth = mix(input depth, gas depth). Reads readTexture (previous layer, 15 % through dust) + depth. No C read.

HEAD render (defaults): purple gas, Strömgren bubble at centre with radial streamers, two HH jets, spiky stars. meanL 0.60.

IDENTITY: a purple emission nebula ionized by a pointer-held O-star, stars and jets.
KEEP VERBATIM: all header ideas, palette, sliders, star system, alpha recipe.
ADD:
 1. Fossil H II recombination afterglow (THE READ) — gas the star has left behind stays lit while it recombines:
    [OIII] (blue-green) dies first, H-alpha red lingers (per-channel decay, §12.9 I "per-channel lag", justified by
    recombination times). Read C (display space, exact textureLoad), multiply by (0.965,0.90,0.88), keep `max(cur, fossil)`
    only in gas outside the current ionized bubble. Mixed in display space → no compounded ACES. Gain < 1, so a foreign
    picture after a slot switch decays in < 1 s.
 2. Rayleigh–Taylor fingering of the ionization front — the Strömgren wall breaks into pillars/fingers: Rs is modulated
    by noise sampled on the unit direction (seam-free), slow in time, so the H-alpha shell, [SII] front, PDR skin and
    bow shock all crenellate together. Visible at defaults.
RESCUES: midsDrift / trebleDrift multiply scaled absolute time by audio (§3b #6): at T0=600 a mids change jumps the gas by
tens of noise units. Replace with bounded offsets `time*0 + mids*k` (silence picture byte-identical).
FORBID: echoes of the supernova light-echo idea (fork D), generic full-frame blur trails, ripple stamp.
A PACKING: ACES display RGBA in A (unchanged).
