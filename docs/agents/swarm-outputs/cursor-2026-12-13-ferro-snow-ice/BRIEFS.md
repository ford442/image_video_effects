# Cursor — 2026-12-13 ferrofluid, neon snow, ice lattice

Cards before the WGSL edits. Existing Ideas stay. Saved slider ids, names, defaults, and ranges stay. SwiftShader only.

## gen-magnetic-ferrofluid

SHADER: gen-magnetic-ferrofluid
IDENTITY: a black metallic ferrofluid mass, Rosensweig spikes, softbox glints.
KEEP VERBATIM: the sphere mass, spike displacement, Rosensweig lattice, labyrinth fingers while held, Rayleigh l=2/l=3, softbox, secondary peak split, magnetite chains, click shells, the four sliders. Oscillation Speed default 1 still advances as `time * 1`.
RESCUES: the pointer spring in extraBuffer[133..138] is cleared every frame, so the orbit already used the raw pointer. The writes go. Oscillation Speed multiplied absolute time in the SDF and again on the labyrinth shade. Default 1 is unchanged: `time + (speed - 1) * 2.2`.
ADD:
  1. Magnetic stress field — Maxwell stress on the hit: tension where the normal is across the applied field, compression where it lies along the field.
  2. Spike-neck rings — a bright waist around each Rosensweig peak, where the spike is pulled out of the surface.
FORBID: another lattice inside the march, a new metal, extraBuffer state.
A PACKING: ACES display RGBA (unchanged).

## gen-neon-snowfall

SHADER: gen-neon-snowfall
IDENTITY: neon flakes falling in three depths, plates and dendrites, a snowbank at the bottom.
KEEP VERBATIM: Nakaya plate/dendrite, habit fall speed, flutter glint, riming, gusts, eddy, bokeh, prismatic glint, snowbank, the four sliders. Fall Speed default 0.42 still falls at `mix(0.08, 2.0, 0.42)`.
RESCUES: the bass envelope in extraBuffer[133] does not survive the frame. Silence uses bass directly. Fall Speed no longer multiplies absolute time; the default rate stays and the slider is a bounded shift. Treble no longer scales the twinkle clock (`time * 8 + treble * 5`).
ADD:
  1. Nakaya columns — a short prism in the mid-habit band between plates and dendrites.
  2. Neon beam — a horizontal lamp the flakes flare through.
FORBID: replacing the crystal drawing, a new particle system.
A PACKING: ACES display RGBA (unchanged).

## gen-ice-crystal-lattice

SHADER: gen-ice-crystal-lattice
IDENTITY: a hexagonal frost web with dendrite arms, hopper steps, and birefringent plates.
KEEP VERBATIM: the three lattice directions, dendrites, plate habit, hoarfrost displacement, melt pooling, hopper terraces, birefringence, nucleation, fracture waves, the four sliders. Growth Speed default 0.45 still fronts at `mix(0.08, 0.55, 0.45)`.
RESCUES: Growth Speed multiplied absolute time inside the front. Default rate stays; the slider and bass are a phase.
ADD:
  1. Tyndall figures — a hexagonal cavity in each plate, stuck to the cell, dark centre and bright rim.
  2. Basal growth spiral — one spiral on the plate, distinct from the concentric hopper steps.
FORBID: another birefringence formula, retuning the hopper steps.
A PACKING: raw HDR in A; ACES on writeTexture (unchanged).
