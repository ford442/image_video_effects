# BRIEFS — chunk 9, fork f8 (cursor-aura-explosion, mouse-polarized-light-field)

## Frame graph
| file | A per texel (HEAD) | ACES | alpha | depth | chain |
|---|---|---|---|---|---|
| cursor-aura-explosion | ACES display RGBA (same as writeTexture) | yes, display | aura/ring coverage (mask, dispersion, ring, sundog) | passthrough of readDepth | none: not in multipassRegistry, no nextShader into it, C never read |
| mouse-polarized-light-field | ACES display RGB + alpha = polarization phase fract | yes, display | polarization phase | passthrough | none (same checks) |

C = previous frame's A in the same slot. Nothing else reads A, so A may hold pure state.

## cursor-aura-explosion — band (-159,-158], tag -158.5
**Idea Card 5 — retinal afterimage of the bow (C read).** The ring is a bright saturated spectral band; where it has just been
(the breathing radius moves it every frame, a moving cursor moves it more), the eye holds a dim COMPLEMENTARY ghost.
Hold the raw ring strength per texel (max(now, held·exp(-dt/0.3 s))) and its hue; draw only the deficit (held − now) after
ACES as (1 − ringColour(heldHue)), gain ~0.4·intensity mix. State, not colour → nothing smears; deficit only → no fade-in.
A packing: (heldRing, heldHue, clock = time mod 8, -158.5). Validity: tag in band and 0 < dt ≤ 0.5 s.
**Idea Card 6 — droplet corona around the core.** Fraunhofer corona from cloud droplets: tight coloured rings around the
bright core, red outermost (radius ∝ λ), fading with order. Display-space additive, small, gated by bowGate.
§12.1: subject-native (atmospheric optics family already in file: bows, Alexander band, sundogs); not SATURATED.

## mouse-polarized-light-field — band (-160,-159], tag -159.5
**Idea Card 5 — liquid-crystal switching lag (C read).** A polarization modulator (LC cell) cannot switch instantly: the
retardation each texel shows eases toward the pointer-set target with τ ≈ 0.18 s, so fringes flow and settle after a move
instead of jumping. Per-texel held retardation in A.r (state); invalid/foreign C snaps to target. Still pointer → converges
to HEAD exactly.
A packing: (heldRetardation, clock, 0, -159.5); writeTexture keeps display + alpha = phase.
**Idea Card 6 — Michel-Lévy high-order white.** Beyond ~4th order the interference colours of a thick plate wash toward a
pale "high-order white": the dispersed-fringe term loses contrast as order grows (order = retardation·fringeDensity/2π).
Gentle; changes default picture where retardation is large (far from pointer).
Formula admission: michel-levy (4 uses), no SATURATED rows used.
