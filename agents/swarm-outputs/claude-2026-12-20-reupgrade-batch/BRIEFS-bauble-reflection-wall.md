# Idea Card: gen-bauble-reflection-wall (2026-12-20, written before the WGSL edit)

HEAD render (SwiftShader, 384 px, t = 4, defaults): meanL 0.072 stand-in / 0.251 over a photo, nan 0, frameMs 71 / 87. Picture is healthy; §3b checklist found no defect (pointer is in `scr` space, audio terms are bounded offsets, hashes are not per-frame, alpha is semantic). RESCUES: none.

```
SHADER: gen-bauble-reflection-wall
IDENTITY (one sentence): a staggered wall of hanging glass baubles, each a convex mirror holding its own fisheye of the picture, silvered / tinted / frosted, with a window glint, a fire glint, turning glitter marks and a pendulum swing the pointer and clicks push around.
KEEP VERBATIM: 4 saved params and roles (Baubles = count/size, Mirror = tinted→silvered, Swing = amplitude, Glitter = marks + sparkle); brick lattice + 3x2 neighbour search; sphere-map reflection with the position offset; rim → backdrop mix; Fresnel / silver / frosted / lambert mix; KEY and FIRE glints; glitter bands, dots, stripes turning with theta; pendulum + mids second swing + pointer nudge/push + click knock; threads, caps, shadow, bounce; depth; semantic alpha; emissive clamped to 8 before ACES; no-picture room + velvet fallback.
MECHANISM INTERROGATION:
  tactic 2 (physics one step further): a convex mirror ball in a wall of other balls reflects its neighbours at the rim, not only the wall; and a room full of fairy lights is reflected as a scatter of tiny bright points on every ball.
  tactic 5 (device artifacts): a bauble shop names four finishes: silvered, tinted, frosted, and the aurora / AB iridescent coat. The file has the first three.
  tactic 3 (promote an intermediate): `nz` (the view cosine), `refl` and `qr` (the swing-rotated frame) are already computed and thrown away after the glints.
  tactic 6: the file does not read C, and the audio claim is only bass bounce, a mids second swing and treble glitter.
ADD (4 native ideas):
  1. Aurora thin-film glaze (§12.2F thin-film phase) — about one ball in four wears the iridescent AB coat: interference colour from the view cosine `nz` and a film thickness that flows across the swing-rotated frame `qr`, so the hue slides as the ball turns on its thread. Gated by Mirror (it is a silvered coat), absent on frosted balls. Admission note: thin-film is saturated (35 files) so it is used ONCE here, because the iridescent finish is a real bauble product and nothing else completes the finish set; no other optical row is used on this file.
  2. Neighbour inter-reflection — at the rim the mirror shows the neighbouring balls beside it: the rim colour picks up the tint of the lattice neighbour in the reflected direction (the same hash that tints that ball), before the existing rim → backdrop blend. Domain-native, no §12 row.
  3. Fairy-light bokeh glints — a string of fairy lights in the room shows as small coloured points with a soft bokeh halo on every ball, at hashed positions in reflected-direction space, sliding as the ball swings (they shift with the centre offset the env lookup already uses), twinkling with time and treble, scaled by Glitter. Domain-native.
  4. Harmonic shimmer along the rows (§12.9K band-to-scale mapping) — a travelling shimmer on the reflections whose fundamental runs along each row at the mids level and whose octave (finer, brighter) rides the treble; rows alternate direction. Zero in silence, a bounded amplitude, constant phase rate.
FORBID on this file: new springs or extraBuffer state, extra ripple rings (the knock already exists), IQ palettes, Cauchy / Beer-Lambert / lens-flare rows, a second sway system, anything that changes the swing, the lattice, or the Baubles / Mirror / Swing / Glitter roles.
A PACKING: display RGBA, not read back (unchanged).
PARAMS: no new params. The uniform only exposes zoom_params.xyzw and all four are saved, so there is no slot to append to. Idea 1 rides Mirror, idea 3 rides Glitter, idea 4 rides audio (zero in silence), idea 2 is structural (a few percent of the rim).
```
