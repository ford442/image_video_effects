# Notes: gen-bioluminescent-aether-jellyfish-swarm re-upgrade (2026-12-13)

Card: `BRIEFS-bioluminescent-aether-jellyfish-swarm.md`.

## Kept verbatim
The five Ideas already in the header, the SDF (bell, hollow, core, four tentacles), drift/wander, ACES, the temporal history, the alpha rule, the four saved params (byte-exact; the JSON only gained words in `description`).

## Ideas in the diff (all shading-side; the 80-step march and the normal taps are unchanged)
- 6, gastrovascular canals: 8 radial canals (`canalD`, arc distance to the nearest of 8 azimuth sectors) from the apex to a ring canal on the margin circle the GFP granules already sit on; nutrient light flows apex-to-margin at a constant rate (`time * 0.4`, per-jelly offset); the ring flares with the existing `fire`.
- 7, nematocyst batteries: beads every ~0.13 units along each tentacle (`cos(lp.y * 48 + cellH * 2pi)^8`), dim at rest, flaring bead by bead with the existing nerve `pulse`.
- 8, Atolla alarm pinwheel: five arms spiralling at a constant 5 rad/s around the bell. Fired by the pointer startle (existing) and by clicks: an arrival-gated wave (9 units/s plus `cellH * 0.3` s lag, `exp(-wd * 0.06)` falloff, 5 s life). `SceneSample` gained `cc` (the cell centre) for this; the shared azimuth `az` replaces the granule's inline `atan2` (bit-identical).

## Rescue in the diff
- R1: pointer y was mirrored. `mouse_pos.y = -ndc.y * 5` became `+ndc.y * 5`. Measured on HEAD with the push removed so only the flash differs: a pointer at screen-top 0.15 puts the startle at 0.848 and one at 0.85 puts it at 0.181. After: 0.183 and 0.846.
  With the ideas off the edit is bit-identical to HEAD at pointer y = 0.5 with audio on (max difference 0.00000 at t = 4 and t = 600), so nothing else moved.

## Sliders (JSON min to max, 160 px, 4 frames, % of pixels moving more than 2 %)
swarm_density 100.0, propulsion_speed 96.1, bioluminescence_intensity 90.0, tentacle_length 51.4. (Density, speed and intensity change the whole swarm, so these say "alive", not "isolated".)

## Footprints against the rescue-only baseline (384 px, pointer parked away, % of pixels changed by more than 2 % / more than 10 %)
t = 4: canals 13.96 / 1.08, beads 18.90 / 1.96, all three 31.60 / 3.76. t = 11: canals 10.81 / 0.83, beads 12.82 / 1.19, all 23.41 / 2.30.
Alarm needs the pointer or a click: a click 1.0 s old changes 23.41 / 9.48 % (peak 115 of 255). A click at screen-top 0.2 puts the alarm centroid at 0.41 and one at 0.8 at 0.63 (the correct side; pulled toward the centre because only a few jellies are lit at a young wave age).

## Cost
Interleaved SwiftShader timing at 192 px, 5 rounds, median per-round ratio 1.04 x HEAD.

## Proof limits
SwiftShader only, stills. The pinwheel's rotation, the canal flow and the bead flare are constant-rate by construction and were not watched. The pointer-driven alarm was not isolated from the push in a still (the push moves the same jellies), only the click-driven one was.
nan = 0 at t = 600 with audio and a held pointer, at all sliders high with audio 1, at near-zero sliders, and with three clicks at different ages. Real-GPU look not checked.

## Open, not changed
See the card: the world is upside down in the app (tentacles rise above the bell on screen; `rd = (uv.x, -uv.y, -1)`); `t * propulsion_speed` in the drift multiplies time by a slider (note-only without state); the pointer is compared with cell centres in the swirled frame, so the push drifts off the cursor as the swarm turns.
