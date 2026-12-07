# BRIEFS — chunk 7 fork f8

## gen-abyssal-ferrofluid-singularity (band (-119,-118])
Frame graph: single pass raymarched ferrofluid ball. HEAD A = ACES display RGBA (cover alpha 0.55–1 hit, 0.18–0.3 miss); depth = dO/MAX_DIST.
Nothing chains in/out (not in multipassRegistry, no nextShader). C = previous A in this slot; nothing else reads A.
Idea Card 5 — draining film on retreating spikes (C read, per texel): hold tip strength (curvature tipLight), real-time decay
tau 0.15 s; draw only held − now as a thin teal wet-film glint, display space after ACES. Native: ferrofluid wets the surface
where a spike withdrew. Idea Card 6 — remanent spike field (C read at (0,0)): bass that raises spikes is held, tau 0.45 s
(magnetic hysteresis / viscous relaxation). New A = state (heldTip, heldBass, clock mod 8, tag -118.5). Domain-native, no saturated formula.

## paper-cutout (band (-120,-119])
Frame graph: single pass image effect. HEAD A = copy of writeTexture (ACES display RGBA, layer alpha). No chain.
Idea Card 8 — pressed dent memory (C read): click rings press the stack; the press is held (max) and relaxes tau 1.2 s; the
deficit shades a dent (+ small depth recess). Read gated on rippleCount > 0, so a still photo without clicks is untouched.
Idea Card 9 — lamp pool: pointer lamp falloff 0.94..1.06 gain, gaussian in aspect-corrected distance. New A = state
(heldPress, clock, 0, tag -119.5).
