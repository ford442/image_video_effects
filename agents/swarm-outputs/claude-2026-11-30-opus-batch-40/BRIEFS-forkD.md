# BRIEFS — fork D (opus/batch-40)

## vortex-warp-coupled
IDENTITY: cursor-centred twirl of the photo coupled to a viscous dye/velocity field (dye tint, specular, meniscus lens).
KEEP VERBATIM: Ideas 1–3 (vorticity confinement, dye meniscus lens, cursor-motion dye wake + flow carry), the twirl maths,
param roles, cursor-track texels, A packing.
ADD:
 4. Rankine funnel depression — a real free-surface vortex dips in its core (pressure drop ~ rotation^2). Surface height
    h(r) = -D*Omega*(1-r/R)^2 inside the warp radius; its radial slope refracts the sample toward the core and shades the
    funnel wall (light from upper-left). AUDIO: bass deepens the funnel, D*(1 + 0.9*bass), bass clamped [0,1].
 5. Azimuthal streamline smear — rotating flow smears the picture along its own streamlines: 4 extra taps along the
    rotation direction, arc length ~ local angular deflection (totalAngle). AUDIO: mids lengthen the arc (x(1+0.8*mid)),
    bounded, no time*audio phase.
§12.1: T1 kernel — single tap -> streamline-integrated tap (idea 5). T2 physics — a vortex depresses its free surface (4).
T3 promote intermediate — totalAngle / percent already computed and thrown away after the rotation (both ideas).
T6 history — C read as fields; no new state needed (packing unchanged).
Formula admission: none from §12.2 (domain-native). FORBID: ripple rings, spring cursor, palettes.
A PACKING: unchanged raw sim (vel.xy, curl, dens) + track texels.
HEAD defects checked: plasmaBuffer unread (audio claim absent — will add); no ACES (file not tagged upgraded-rgba; leaving
display path untouched, outColor max(.,0)); strength default 0 is by design ((x-0.5)*10).

## spectral-bleed-confine
IDENTITY: per-channel anisotropic colour bleed at edges, walled in by the other channels, with a pulsing reflection rim.
KEEP VERBATIM: Ideas 1–2 (Di Zenzo tangent tensor, energy-moving halo), rescues, Sobel/diffuse kernels, params, A = ACES
display RGBA + semantic alpha, C exact.
ADD:
 3. Wall-pressure chromatic fringe — the mass the wall rejects (rho_c) pushes that channel back across the edge: each
    channel is re-sampled one fringe-width along the edge normal (sign by its own gradient), width ~ rho_c, so confined
    bands separate into thin R/G/B fringes. AUDIO: mids widen the fringe (x(1+0.8*mid)).
 4. Kink/sausage beading of the rim — a magnetically confined column is unstable: the rim glow is modulated along the edge
    tangent, 0.5+0.5*cos(k*s - 1.3*t), s = pixel position projected on the tangent, so the halo beads and crawls. AUDIO:
    bass raises the bead contrast (bounded mix). Fixed phase rate — no time*audio.
§12.1: T2 physics — confined plasma (the file's own metaphor) shows pressure fringes and kink instability. T3 promote —
rho and tng are already computed. T7 direction — the beads travel along the tangent only.
Formula admission: none from §12.2 needed. FORBID: generic ripple/palette overlays.
A PACKING: unchanged (ACES display RGBA + semantic alpha).
