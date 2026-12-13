# Idea Card: gen-bioluminescent-aether-jellyfish-swarm (Christmas + Weeks on Fire shader day, 2026-12-13)

Batch: Claude (Sonnet 5.5), third round of single-file re-upgrades. Written before the WGSL edit.

```
SHADER: gen-bioluminescent-aether-jellyfish-swarm
IDENTITY (one sentence): a domain-repeated swarm of translucent jellyfish raymarched in dark aether, swimming by bell contraction,
  with GFP rim granules and a nerve-net light pulse down each tentacle.
KEEP VERBATIM: the five Ideas in the header (bell-contraction jet propulsion, stinger-tip glow, startle flash, aequorin->GFP margin
  photocytes, nerve-net conduction pulse), the SDF (bell, hollow, core, four tentacles), drift/wander (mids widens, never scales time),
  ACES, the temporal history, the alpha rule, the four saved params.
ADD (3 native ideas; all shading-side, so the 80-step march and the 6-tap normal cost nothing extra):
  6. Gastrovascular canals: 8 radial canals run from the apex over the bell to a ring canal on the margin (the circle the GFP granules
     already sit on, so they read as beads on the ring). Nutrient light flows apex-to-margin along the canals at a constant rate;
     the ring flares with each stroke's pacemaker fire.
  7. Nematocyst batteries: the tentacles carry bead-like stinging-cell clusters every ~0.13 units, dim at rest, flaring bead by bead
     as the nerve-net front passes (the front was a plain smear along a bare line).
  8. Atolla burglar-alarm pinwheel: five light arms spiral and rotate around the bell at a constant rate. Fired by the existing pointer
     startle and, new, by clicks (the shader never read ripples): the click is an arrival-gated wave across the swarm
     (9 units/s plus a per-jelly reaction lag), so near jellies light first.
FORBID on this file: new geometry in the SDF, a second march, new passes, changing the saved params' meaning.
A PACKING: unchanged (display RGBA, temporal colour history).
RESCUES (kept apart from the ideas):
  R1. Pointer y was mirrored: mouse_pos.y = -ndc.y * 5, but this shader's rd = (uv.x, -uv.y, -1) with generative row 0 at the screen
      bottom puts world -y at the screen top, so a pointer at the top pushed and flashed jellies at the bottom (measured on HEAD with
      the push removed: pointer at screen-top 0.15 puts the startle at 0.85, and 0.85 puts it at 0.18). mouse_pos.y = +ndc.y * 5.
      The same mapping places clicks.
CHECKED, not changed: time x audio (mids widens the wander, bass is an amplitude only), NaN (no pow of a signed base), the alpha rule.
NOT TAKEN, noted for Noah: (a) the world is upside down in the app: rd negates the vertical on the claim that screen rows grow downward,
  but generative presents row 0 at the screen bottom, so the bells sit below their tentacles on screen (tentacles rise above the
  bell). An orientation call, like alien-flora. (b) `t * propulsion_speed` multiplies time by a slider in the drift, so moving Propulsion Speed jumps every jelly;
  with no state to carry the phase this is note-only. (c) The pointer is compared with cell centres in the swirled (rotY) frame, so
  the push drifts off the cursor as the swarm turns; HEAD mapping, unchanged.
```
