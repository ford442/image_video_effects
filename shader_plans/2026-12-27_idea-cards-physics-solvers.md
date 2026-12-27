# Idea Cards: further pass on three multipass physics shaders

Date: 2026-12-27. Written after reading all nine passes and rendering `main` at f0f36a06, before any
WGSL edit. Contract: `docs/SHADER_UPGRADE_BATCH.md`.

- `gen-navier-stokes-ink` (advect -> pressure x12 -> display)
- `gen-von-karman-vortex` (advect -> pressure x16 -> display)
- `gen-verlet-cloth-wind` (integrate -> constrain x10 -> display)

## Shared constraints

- **Params:** `zoom_params` is one `vec4` and the engine has no fifth lane. All four are in use in every
  file, so an appended param could not reach the shader. None is added; saved params stay byte-exact.
- **Default look:** the stand-in for "a new param that defaults to zero" is an input that is zero at rest.
  Every idea is driven by an audio band or a click. With silence and no click, each picture and each
  stored field must be bit-identical to `main`, wherever the pointer is and whether or not it is held.
  With music, a saved preset does look richer than on `main`; no slider turns that off.
- **Solver:** the graphs, the pressure passes and every existing term stay as they are. A new force is one
  added term, divergence-free where the flow is incompressible.
- **State:** in `dataTextureA` only, read with `textureLoad` from `dataTextureC`. Ink and wake have no free
  channel, so their ideas are stateless or act through the existing velocity. No `extraBuffer`: the engine
  clears it every frame.
- **Pointer and clicks:** new reads go through `genPointerUv()` / `genRippleUv()`.
- **Time:** no audio, slider or pointer value multiplies absolute time in the new code.
- **Tone:** new light is clamped before the ACES curve. Alpha keeps its meaning.

HEAD renders (SwiftShader, 512x288, default params, silent and with music): no non-finite pixels, nothing
blank, no rescue needed. One note for the wake: the header lists "traveling streamline dye packets" and
"obstacle shear-layer ribbons" from the analytic version. In the solved version the shear layers are the
tinted vorticity sheets, and there is no separate dye packet. Card 4 below brings packets back.

## Cards

```
SHADER: gen-navier-stokes-ink
IDENTITY: ink beads sinking and curling in a backlit glass tank, with vortex tubes and a faceted corona
KEEP VERBATIM: advection, viscosity, confinement, Boussinesq sinking, Marangoni skim, bass drip feeder,
  12 Jacobi iterations in solid walls, projection, pressure caustics, coffee-ring rim, backlit tank,
  tubes and corona, click bead and splash, params Injection / Viscosity / Dispersion / Vorticity
INTERROGATION: what does a real tank of ink show that this one does not? Layers where two strengths of ink
  rest on each other, a free surface that moves, and a floor that holds the fluid back.
ADD:
  1. Density sheets (mids) - where stronger ink rests under weaker ink the boundary is stable, and it is
     drawn as a stack of hairlines along lines of equal density: a dark line with a pale one above it, as
     light bends through the step. Overturning ink, heavy over light, gets none
  2. Surface ripples (click) - a click sends two wave packets along the water line. They reflect off the
     side walls and never leave the tank. The bright water line rises and falls with them, crests throw
     short rays into the water, and the water near the surface rocks the ink below it
  3. Floor streaks (bass) - in the thin slow layer on the floor, sediment is combed into streaks along the
     solved velocity. They creep the way the water goes and vanish where it stands still
FORBID: recolouring the ink, a second click ring across the tank, a new buoyancy rule, glow over the tank
A PACKING: unchanged (vel.xy px/frame, ink density, pressure)
```

```
SHADER: gen-von-karman-vortex
IDENTITY: straight neon streaklines rolling up into an alternating warm / cool street behind a cylinder
KEEP VERBATIM: inflow, obstacle under the pointer, Strouhal heave (frequency, phase and amplitude),
  16 Jacobi iterations, projection, inflow-label streaklines, signed-vorticity tint, cylinder skin, speed
  halo, params Flow Speed / Vortex Separation / Vortex Spacing / Colour Hue
INTERROGATION: what do wake photographs show past the first few eddies? The street does not stay regular:
  eddies of one row pair up and the whole wake wanders. What does a wind-tunnel plot draw round a cylinder?
  Its pressure, as lobes.
ADD:
  1. Vortex pairing (mids) - far downstream the flow is nudged at half the shedding frequency, the
     subharmonic that makes neighbours of one row orbit and merge. A filament in the colour of the row
     bridges two eddies of the same sign as they close up
  2. Pressure lobes (bass) - the solved surface pressure drawn as the textbook polar plot: a warm lobe
     where the stream stops against the nose, cool suction lobes at the shoulders, swinging from side to
     side as eddies leave
  3. Wake meander (treble) - the far wake sways slowly, one swing in about 14 s, more the further it is
     from the cylinder. The force is zero near the cylinder, so shedding keeps its frequency
  4. Dye port (click) - a click opens a port upstream at that height. A short packet of dye rides the
     streaklines that entered there, reaches the cylinder and is folded into the street
FORBID: any change to the heave or the near wake, analytic vortices, a trail buffer, splash rings
A PACKING: unchanged (vel.xy px/frame, pressure, inflow label)
```

```
SHADER: gen-verlet-cloth-wind
IDENTITY: a plum silk curtain on rings, 48x48 Verlet particles, billowing in a gust front in a dark room
KEEP VERBATIM: Verlet step, gravity, gust front, hem lead, bass gust wave, constraint pass, curtain rings,
  grab, tear, re-knit, silk shading and lining, thread sheen, fold occlusion, slack drape, params Wind /
  Weight / Stiffness / Sheen
INTERROGATION: what is on an old curtain, and how is it made? Dust, and seams. What does one fold do to
  the next? It takes its wind.
ADD:
  1. Dust off a hard gust (bass, click) - when the gust wave hits hard, puffs of dust jump from the cloth
     where it hit, drift, spread, sink and thin out in the light. A click beats the curtain: the cloth
     takes a dent that runs out through the threads, and dust leaves that spot
  2. Stitched seams (mids) - the curtain is three panels, joined under two of its rings. Twin rows of
     topstitching run down each join, catching light only where the thread lies across it, with small
     puckers between the stitches
  3. Wind shadow (bass) - a deep fold takes the gust from the cloth just behind it. The sheltered strip
     gets less of the gust's push and is drawn as a cool, quiet shade on that side only
FORBID: a print or pattern on the silk, dust in still air, a second fold occlusion, changing the constraints
A PACKING: lattice corner (0..95, 0..47) unchanged. Rows 48-50 (unused at HEAD): row 48 texel k = dust puff
  k (pos.xyz, life 1..0), row 49 = (vel.xyz, seed), row 50 texel 0 = (live puffs, 0, 0, marker)
```

## As built

All ten ideas are in the files; grep "Idea:" and the "Ideas (2026-12-27)" line of each header. The three
constrain / pressure passes are untouched.

| Shader | Where each idea lives |
|---|---|
| ink | 1 `sheet` block in the display pass; 2 `surfaceWave` in both advect (orbital flow) and display (water line, rays); 3 `floorStreak` |
| wake | 1 `pair` in `farPsi` (advect) and the `bridge` block (display); 2 the `cp` block; 3 `sway` in `farPsi`; 4 the `dye` block |
| cloth | 1 `dustStep` / `throwFrom` and the click push (integrate), the puff loop (display); 2 the `thread` block; 3 `shelter` (integrate) and `lee` (display) |

- **Default look:** 30 snapshots on SwiftShader (five setups per shader: defaults, moving and held pointer,
  sliders at 0 and at 1, start times 0 / 600 / 3000 s, `rgba16float` state). Colour, alpha, depth and stored
  state are bit-identical to `main`; the only exception is the new dust rows of the cloth, whose marker is
  written at rest.
- **Wake solver:** with music and a small, fast cylinder, shedding stays at 0.01328 cycles per frame on both
  builds up to 2.5 diameters behind the cylinder. The share of cross-stream motion near half that frequency
  goes from 0.5 % on `main` to 46 % at 18 diameters, which is the pairing. The wake centre swings over
  44 px instead of 29 px at 16 diameters.
- **One thing moved from the cards:** the pairing force has to run at half the shedding frequency, which
  depends on Flow Speed and cylinder size. Its phase therefore jumps while one of those sliders is dragged,
  as the heave on `main` does. The force is weak, so the eddies do not jump. Audio does not shift the phase.
- **Cost:** on SwiftShader, 512x288, with music and one click, a frame takes about 1.1x (ink), 1.5x (wake)
  and 1.4x (cloth) as long as on `main`. No real GPU has been measured.
