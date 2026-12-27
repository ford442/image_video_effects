# Idea Cards: further pass on four Dec 14 fractal shaders

Date: 2026-12-27. Written after reading and rendering `main` at f0f36a0, before any WGSL edit.
Contract: `docs/SHADER_UPGRADE_BATCH.md`. Dec 14 notes: `agents/swarm-outputs/claude-2026-12-12-shader-day/`.

- `gen-buddhabrot-aura`
- `gen-audiovisual-mandelbulb-raymarcher`
- `gen-neural-fractal` (the companion `gen-neural-fractal-hdr` is not touched)
- `gen-prismatic-crystal-growth`

No overlap with ford442/image_video_effects#1974 or ford442/image_video_effects#1975, which also landed today.

## Shared constraints

- **Params:** `zoom_params` is one `vec4` and the engine has no fifth lane. All four are in use in every
  file, so an appended param could not reach the shader. None is added; saved params stay byte-exact.
- **Default look:** as in the other second passes, "defaults to zero" is an input that is zero in a still
  preset. Every idea is multiplied by music, the held pointer or a click. In silence, with nothing held
  and no click, colour, alpha and depth must be byte-identical to `main` at any slider setting. With
  music playing a saved preset does look richer than on `main`; no slider turns that off.
- **Music gate:** saturating, `x / (x + k)`. No state, exactly 0 in silence, and ideas do not blink with
  every beat.
- **State:** none added. A keeps its packing in all four. No new `extraBuffer` use: the engine zeroes
  `[133..255]` every frame, so the mandelbulb's old spring stays inert and nothing new reads it.
- **Pointer and clicks:** through `genPointerUv()` / `genRippleUv()`. The Dec 14 flips written by hand
  are the same formula and move to the helpers without changing a pixel.
- **Time:** no audio, pointer or slider value multiplies absolute time.
- **Tone:** new light is clamped before the ACES curve.

`main` renders (480x270; silent, music, held, click) show four intact pictures. No rescues.

## Cards

```
SHADER: gen-buddhabrot-aura
HEAD RENDER: a pale Mandelbrot body with an ice-white filament on a plum field, a probe orbit crossing it
IDENTITY: the set these orbits sample, glowing in its own aura while single orbits are traced over it
KEEP VERBATIM: Nebulabrot channels, anti-Buddhabrot dust, orbit spine, escape-argument streaks, cardioid,
  period-2 and period-3 limbs, dwell isochrones, smooth escape, probe orbit, boundary filament, interior
  period tint, Dec 14 pan / click / parked-pointer fixes, params Orbit Threshold / Density Scale / Mouse
  Zoom / Aura Intensity
INTERROGATION: what hides on the filament? Copies of the whole set. What is special at the neck? Escape
  there takes pi / eps steps. What is far outside? A field with exact coordinates.
ADD:
  1. Satellite minibrots (mids) - the real island copies on the filament, each at its true nucleus with
     its true size and turn, get their own small cardioid limb and period-2 disk in gold and blue. They
     light in order of period, so they are picked out one after another
  2. The pinch (bass, hold) - light is squeezed where cardioid and period-2 disk touch at c = -3/4. Above
     and below it, rungs stand in the gap at heights eps = pi / N, where escape takes N steps, and close up
     toward the contact
  3. Dust lanes (treble) - far outside, thin dark lanes with sparse grains follow the equipotentials of
     the set, in its own external coordinates, so they bend round the body and turn slowly
  4. Landing ring (click) - the click sends one equipotential inward, brightest at the click's external
     angle. It takes the shape of the coast as it falls and flares the filament when it lands
FORBID: a star field, a second probe, recolouring the interior, more click kicks
A PACKING: unchanged (ACES display RGBA)
```

```
SHADER: gen-audiovisual-mandelbulb-raymarcher
HEAD RENDER: a green, strongly lit bulb with cyan engraving, magenta and yellow silhouette halo
IDENTITY: a fast-morphing Mandelbulb whose surface is engraved by its own escape count and traps
KEEP VERBATIM: escape strata, soft shadow and AO, trap halo, cusp glints, dispersion, ring traps, lobe
  shafts, crevice embers, pointer lantern, strata wave, Dec 14 pointer / click / parked / depth fixes,
  the inert spring lines, params Iterations / Escape Radius / Glow / Video Blend
INTERROGATION: the frame sits near the top of the tone curve, so more light only washes it out. What
  shows form on a bright body? The edge of night, holes, and a seam.
ADD:
  1. Terminator (bass) - where the key light grazes a lobe a narrow warm line runs, and the surface just
     past it falls into cool shade, so every lobe reads as a small lit globe
  2. Micro-pitting (mids) - the deepest creases are pitted: small round pits fixed to the bulb, dark
     inside with an ember-lit lip on one side. Open lobes stay smooth
  3. Counter-rim (hold; faint with treble) - a thin cool line on the silhouette on the side away from the
     lantern, on the surface and as a hairline just off it
  4. Sutures (click) - a power-n bulb has n - 1 lobes round its axis. After a click the seams between
     them open from pole to pole behind a moving front, bright at the front and dark after it, then close
FORBID: more fill light, a new palette, extraBuffer state, changes to the distance estimator
A PACKING: unchanged (linear HDR scene colour, alpha)
```

```
SHADER: gen-neural-fractal
HEAD RENDER: a pale lilac field with lens-shaped somata, thin gold dendrites and a few sepia stained cells
IDENTITY: a fractal grown by activation functions, read as nerve tissue under a microscope
KEEP VERBATIM: growth cones, firing-rate glow, inhibitory surround, Hebbian memory, Ranvier nodes,
  boutons, layer tint, Golgi stain, backprop sweep, Dec 14 pointer / click fixes, params Zoom Level /
  Color Cycling / Iteration Depth / Mutation Factor
INTERROGATION: the field is pale, so light alone does not read; tissue is seen by its stain. What wraps
  an axon? What crosses a synapse? What does tissue do straight after it fires? Nothing, for a while.
ADD:
  1. Myelin sheath (mids) - between two Ranvier nodes the dendrite becomes a wrapped tube: cream along the
     middle, dark thin walls, open at the nodes. A soft highlight slides along each segment
  2. Vesicle release (treble, click) - round vesicles leave the bouton, cross the cleft one by one and
     fade as they fuse on the soma, on staggered clocks
  3. Soma halo (bass) - when the branch at a soma fires, a faint ring opens round that soma, light inside
     and slightly darker outside so that it shows on the pale field
  4. Refractory wake (click) - behind the stimulus ring the tissue goes quiet: cooler and dimmer, with its
     firing glow held down, and it recovers from the middle outward
FORBID: lightning, a darker global grade, touching gen-neural-fractal-hdr
A PACKING: unchanged (ACES display RGBA)
```

```
SHADER: gen-prismatic-crystal-growth
HEAD RENDER: a lattice of many-coloured facets over a dark ground with a dotted prismatic carpet
IDENTITY: a growing lattice of prismatic crystals above a caustic carpet
KEEP VERBATIM: Cauchy fire, zoning, hopper recess, twin notch, bevel glints, Beer-Lambert absorption,
  caustic carpet, Ostwald breathing, pleochroism, inclusion flecks, Dec 14 material / click / pointer /
  bass / smoothstep rescues, params Growth Rate / Crystal Density / Prism Intensity / Caustic Strength
INTERROGATION: crystals split along planes; grounds collect dust; growth leaves a crust; stressed glass
  shows colour between polarisers.
ADD:
  1. Cleavage flash (treble) - each crystal holds one family of parallel cleavage planes in its own frame.
     When the crystal turns so that they mirror the light, the plane under the facet flashes as a whole,
     broken by the straight steps where the cleavage jumps a layer
  2. Settled dust (mids) - fine dust lies on the ground in soft drifts, dulls the carpet where it is deep,
     and single grains catch the light. It lies thinner under the crystals that shelter the ground
  3. Growth rim (bass) - where a crystal meets the ground, a thin mineral crust in that crystal's colour
     follows the contact line, with fainter outer rings from earlier growth
  4. Stress fringes (click) - the click sends a strain front through the lattice. Crystals it passes show
     photoelastic colour fringes that slide and relax back to clear
FORBID: new crystals, moving the camera or the light, fog, a brighter ground overall
A PACKING: unchanged (ACES display RGBA)
```

## As built

All sixteen ideas are in the files. Grep "Second pass" and the idea names.

| Shader | At rest vs `main` | Frame time at rest / music / music + hold + 4 clicks |
|---|---|---|
| gen-buddhabrot-aura | byte-identical | 1.10x / 1.19x / 1.19x |
| gen-audiovisual-mandelbulb-raymarcher | byte-identical | 1.01x / 1.11x / 0.99x |
| gen-neural-fractal | byte-identical | 0.97x / 1.03x / 1.00x |
| gen-prismatic-crystal-growth | byte-identical | 1.12x / 1.15x / 1.40x |

- "Byte-identical" covers colour, alpha and depth in 17 silent setups per shader: six start times from 0 to
  6000 s, each slider at its min and max, pointer moved, pointer off the canvas, and `rgba16float` state.
  After music, a hold and a click followed by 6 s of quiet the picture is `main`'s again (the Buddhabrot's
  feedback trail differs by at most 6e-8).
- Frame times are from SwiftShader at 384x216, best of two medians, so differences of about 10 % are noise.
- Audio at 3.0 with 50 clicks, sliders at min and max, t = 0 and t = 600, a tall frame and `rgba16float`
  state: no non-finite pixels.
- Largest frame-to-frame step in mean luma with moving audio and a click, `main` to edit: Buddhabrot 0.0025 to
  0.0051, mandelbulb 0.0111 to 0.0094, neural 0.0216 to 0.0202, crystal 0.0932 to 0.0898. No strobing added.

Changed from the cards:

- The music gate is per band (`x / (x + k)`), not one shared `play`, so each idea follows its own band.
- Minibrots: only the largest is a few pixels wide in the default view, so each is drawn at its true place and
  turn but never under 11 pixels. The field steps back under it, or it would drown in the white filament.
- Sheath, vesicles and halo use dark outlines. On the pale field, added light alone could not be seen.
- The soma halo runs on its own steady beat. The file's `firing` value is near zero in most views, so it only
  strengthens the ring.
- Stress fringes tint the crystal's own colour. A full interference colour turned the lattice white.
- Growth rims appear only at crystals that come through the ground, tested on the crystal's own axis.
- The upgrade ledger was left alone on purpose. Real-GPU visual QA and thumbnails are still to do.
