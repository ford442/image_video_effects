# Idea Card: gen-bioluminescent-abyss (Christmas + Weeks on Fire shader day, 2026-12-13)

Batch: Claude (Sonnet 5.5), third round of single-file re-upgrades (abyss, aether-jellyfish-swarm, audio-reactive-aurora-ribbons, prismatic-bismuth-lattice). Written before the WGSL edit.

```
SHADER: gen-bioluminescent-abyss
IDENTITY (one sentence): a 160-step raymarch through a dark deep-sea vent field of swaying tube worms with glowing crowns,
  black-smoker plumes, bacterial mats and a mouse spotlight.
KEEP VERBATIM: map() geometry and domain repetition, the plume crown, chemosynthetic mats, arrival-gated click relay, black-smoker
  plumes, tip-light pools, marine SSS / alpha, the camera, ACES, the A packing, the four saved params.
ADD (2 native ideas; the march is the cost, both are shading-side):
  7. Marine snow: drifting detritus lit by the water's own glow. A world-fixed lattice of flakes that sinks along world -y (not screen
     down), so it parallaxes with the camera and stays correct if the vertical orientation is ever changed. 14 depth slices, tested by
     exact ray-to-flake distance, so flakes have perspective size; occluded by whatever the ray hits.
  8. Peristaltic light pulses: a luminous wave climbs each segmented tube from base to crown at a constant rate, lighting the tube's
     growth rings one segment at a time (the body was an unlit dark red), and the crown flares as it arrives.
FORBID on this file: new geometry in map(), a second march, new passes, changing the saved params' meaning.
A PACKING: unchanged (ACES display RGBA, rgb trail + alpha trail).
RESCUES (kept apart from the ideas):
  R1. Bass is documented as "harsh / deep currents (more sway)" and seasonHarsh = bass * 0.55 is computed, but never used: the sway
      ignored the music. The sway gain is shared by map() and wormFrame() (they must stay in sync) and rises with bass by the declared
      0.55. An amplitude, not a phase, so there is no time x audio. Silent audio is bit-identical.
CHECKED, not changed: NaN risk (pow bases are clamped), the persistence decode, the clickField ripple age.
NOT TAKEN, noted for Noah: (a) the world is upside down in the app: rd = forward + right * uv.x - up * uv.y negates the vertical on
  the claim that screen rows grow downward, but generative mode presents row 0 at the screen bottom, so the seabed hangs overhead and
  the worms point down. An orientation call (as alien-flora). (b) dataTextureA stores the temporal trail but the output writes the
  instantaneous `display * a`, so the persistence loop is never shown; presenting it would change the look. (c) The spotlight maps the
  pointer into world axes that do not rotate with the camera yaw, so it does not follow the cursor on screen (HEAD mapping, unchanged).
```
