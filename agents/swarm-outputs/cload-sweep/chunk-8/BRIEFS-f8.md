# BRIEFS — chunk 8, fork f8 (gravity-well, chromatic-swirl)

## gravity-well — band (-139,-138]
Frame graph: single pass, image effect. writeTexture = ACES display RGBA (alpha = coverage max(bg.a, disk/ring/shadow));
depth = background depth, shadow → 1. A (HEAD) = lensing telemetry (deflection/3, rings, diskMask, shadow), not read by anything
(no chain: the four other JSONs naming "gravity-well" list it in `related`/tags only; not in multipassRegistry). C unread at HEAD.

Idea Card 5 — **orbital hot-spot afterglow** (C read). The Keplerian streaks are hot spots orbiting the hole; gas they leave behind
cools instead of vanishing. A.r holds the disk+halo emission heat in display units (1−exp(−L)); held = max(now, prev·exp(−dt/0.3 s));
the deficit (held − now) is added after ACES as a cooler 2600 K blackbody glow, outside the shadow. Visible at defaults (streaks
move every frame), also as a cooling wake when the pointer drags the hole.
Idea Card 6 — **photon-ring ring-down** (same read, A.b). Photons trapped near the photon sphere leak out late, so after a bass
flare the photon ring stays lit and decays (held bass, τ 0.5 s, uniform: every texel computes the same value). Drawn after ACES
on the photon ring only. Beat-driven: 0 % under constant audio.
§12.1: subject-native (accretion physics); bounded (max/decay, gain < 1); zero C = HEAD; foreign C rejected by tag + clock.
A packing NEW: (heldHeat, clock = time mod 8 s, heldBass, tag −138.5).

## chromatic-swirl — band (-140,-139]
Frame graph: single pass, image effect. writeTexture = ACES display RGBA (alpha = wavelength-weighted transmission); depth =
source depth + dist·0.05. A (HEAD) = telemetry (dist/r, angle/12, aberration, alpha), read by nothing; no chain.

Idea Card 3 — **vortex spin-down wake** (C read). A stirred fluid keeps turning after the stirrer moves on. A.r holds the swirl angle
per texel; held = the larger-magnitude of the STATIC twist (now, prev·exp(−dt/0.5 s)); the Animate spin is added on top; the image is sampled with the held angle, so the region the
pointer left keeps twisting and relaxes, and a click release spins down instead of snapping. Geometry from state, no extra fetch.
Still pointer: held = now → identical to HEAD.
Idea Card 4 — **spin-down scatter haze**: where the fluid is still spinning down (|held| − |now|), the turbid medium in-scatters a
faint λ⁻⁴ blue haze (reuses the file's Rayleigh tint), drawn after ACES.
A packing NEW: (heldAngle, clock, 0, tag −139.5).
