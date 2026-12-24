# NOTES — 2026-12-24 re-upgrade batch

Render proof: SwiftShader, the `scripts/lib/minirenderCore.mjs` core in a scratch harness that adds
16:9 targets, audio / pointer keyframes and clicks at fixed start times. JSON default params,
t up to 3 s and `T0=600`, up to 1024x576. HEAD and edit were rendered with the same inputs.

No param was appended: all four `zoom_params` slots are in use in every file and the engine
passes only four. Each idea is driven by an input that is zero in the default frame. The default
frame (silence, button up, no click) was compared with HEAD as raw float32.

| File | Default frame vs HEAD | frameMs HEAD → edit, default (256 px, 60-90 frames) |
|---|---|---|
| music-box-cylinder | byte-identical (t 1.5, T0 600) | 15 → 24 |
| cryo-forge-quenching | byte-identical (T0 3.2 through the plunge, T0 600) | 23 → 31 |
| candlelit-hearth-embers | max difference 3.3e-4, in the bottom-left corner (rescue below); elsewhere rounding only | 43 → 55 |
| clockwork-nutcracker-orrery | byte-identical (t 1, T0 600) | 42 → 52 |

frameMs is a CPU renderer. Removing any one new block from the music box or the cryo-forge gave back
only 1 to 4 ms, so no single block is responsible. On a GPU the idle branches should be skipped,
but that was not measured.

All inputs at once (audio 1.8 on all bands, two clicks, a held drag; T0 0 and 600): no
non-finite pixels in any file.

## gen-music-box-cylinder
- Kept verbatim: angle integration, pins, ring, audio thresholds, shading, ripples, light, swirl.
- Ideas in the diff:
  1. Hand crank — `// ── Idea 1` block (`k0`, `crank`, `crankFold`, `bend`), `rotNew`, the
     `after != before` pluck, the crank arm drawn before the bearings.
  2. Harmonic blur — `// ── Idea 2` block (`edge`, `fan`, `node`, `glide`), `mbMode2`, `drive`.
  3. Highlight-lit snow dust — `// ── Idea 3` lines (`catchAmt`, `sheet`) and `flare` in the motes.
  4. Arpeggio — `// ── Idea 4` loop in the tine pass (`runAge`, `away`).
- Seen: dragging down turns the brass and plucks tines in runs; driven tines show two bright
  outer edges and a still bar near the tip; a click lights tines outward from the strike.
- The crank arm sits right of the bearing, so it is off screen when the canvas is about square.
- Source for idea 2: Euler-Bernoulli cantilever, second root 4.6941, node at 0.783 of the length.

## gen-cryo-forge-quenching
- Kept verbatim: heat field and rates, temper colours, crack network, steam, bath, cycle, jet, shock.
- Ideas in the diff:
  1. Leidenfrost jacket — `// ── Idea 1` block (`skinT`, `film`), `1.0 - 0.82 * film` in the
     quench, the jacket and bead drawing before the chain.
  2. Oxide bands — `// ── Idea 2` block in the ornament shading, `cryOxide`. Thin-film phase
     (§12.2F, SATURATED): admitted because temper colours are thin-film interference in oxide.
  3. Quench tongs — `// ── Idea 3` block (`grabbing`, `off`, `carried`), the tongs drawing.
  4. Crack burst — `// ── Idea 4` loop, `cryStar`, `leak` / `strike` in the shading.
- Seen: bass keeps the ornament molten longer inside a rippling silver sheath; mids show
  concentric bands closing in on the hot core; the tongs dip it in the first second and it
  returns to its cycle about a second and a half after release.
- Changed for held input only: a hold on the cap or the 0.09 of chain above it now grips the
  ornament instead of firing the jet there.
- The state texel now holds the tongs offset, so `cryPrev` steps over it on all four taps (HEAD
  covered two; past the corner the other two clamped onto it).
- Slider sweep: Frost moves 0.3 % of pixels at 192 px over the plunge. HEAD's mapping, unchanged.

## gen-candlelit-hearth-embers
- Kept verbatim: solver, cooling, smoke, cracks, sparks, needles, click shower, gust, firelight.
- Ideas in the diff:
  1. Coal bed — `// ── Idea 1` (`coalFall`), the brick edge bounce, `heLumps` and the bed drawing.
  2. Resin pops — `pops` onset block, `// ── Idea 2` heat puff, the flash and spark loop.
  3. Bellows swirl — `// ── Idea 3` (`dipole`), `blow` / `puff`.
  4. Log poke — `jolt`, `stir`, `la`, and the `// ── Idea 4` ember flakes.
- Seen: bass 0.9 glows the hearth red and lights the brick rows' edges; a treble step throws a
  star flash and sparks off the log; holding splits the flames into a mushroom pair.
- Rescue: at the bottom-left corner HEAD's field reads could land on the state texel, and the
  pointer's y fed a trace of heat and smoke there. Field reads now step over texels (0..3,0).
- Onsets need a rise of 0.14 from one frame to the next, so a slow swell does not pop.

## gen-clockwork-nutcracker-orrery
- Kept verbatim: `orrMap`, ratios, tick, friction, bass kick, torque, orbit, chime ring, dust.
- Ideas in the diff:
  1. Ruby bearings — `orrRuby`, `// ── Idea 1` block.
  2. Vernier rings — `orrTick`, `// ── Idea 2` block (`outer`, `innerT`, `meet`, `gild`).
  3. Mainspring — `// ── Idea 3` (`wind`, `paid`), the coil drawing before the dust.
  4. Chime cascade — `// ── Idea 4` loop (`ringing`, `hubRing`).
- Seen: mids set faceted red stones in the hubs; treble engraves a gold scale on the red rim; a
  hold coils a steel spring behind the spokes; a click runs light along the drive gear to the mesh.
- The cascade is timed to follow HEAD's chime ring, which whitens the pinion for the first second.
- Vernier: 72 turning lines against 73 fixed ones, so the meeting point sweeps 72 times faster
  than the gear.
- Packing: texel (0,0).w was the tick fraction, written and never read; it now holds the wind.

## Pointer orientation probe
cryo-forge: pointer correct, ripple correct. hearth: ripple correct, pointer inconclusive (the
fluid carries the response away). music box and orrery: no local response (their input acts on
the whole mechanism). Placement was also checked in the renders.

## Not done
- Real-GPU visual QA at full size and frame rate: external.
- Thumbnails: marked stale by `upgrades:record`, refreshed on a GPU machine.
