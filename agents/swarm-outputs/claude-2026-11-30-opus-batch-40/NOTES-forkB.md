# NOTES — fork B (opus/batch-40)

## gen-biomechanical-hive-julia
- Idea 4 peristaltic contraction rings: travelling band sin(0.9 z − t·(0.8+1.6·pulse))^8 subtracted from the chitin
  distance; depth cell·(0.16 + 0.12·bass). Bass read once per invocation into `var<private> g_squeezeAmp` (reading
  plasmaBuffer inside map() cost ~1.4x). Isolated: ~30% px moved at t=20.
- Idea 5 membrane translucency: one inward map() probe (h = 0.15 cell), transmit = e^(−3·thick) − e^(−3), core hue
  blended toward amber, gain 4 + 3·mids. Isolated: ~50% px moved at t=20 (low-level magenta blister glow).
- Rescue (no Upgraded bump on its own): camera rides the cell axis, so it sits inside end-cap chitin / the Julia core
  for part of every cell; HEAD frame went flat (t=300 meanL 0.005 black, t=600 uniform core colour). Near-clip loop
  (≤32 steps) exits the solid before marching. Proof: no-rescue vs rescue = 0.0% at t=6, 100% at t=300
  (0.005 → 0.121). t=600 still renders a dark near-wall frame (camera right at the core centre then facing a cap) —
  not blank-uniform, but dark; geometry choice, flagged.
- Diff vs HEAD at defaults: t=6 20.7% (meanL 0.115→0.125), t=20 38.6% (0.131→0.139). Audio (1,1,1) vs silence 33.7%.
- Timing (mr_ab 384, 12 cycles): min 1.12, p25 1.12, paired-median 1.28 (box shared/noisy; HEAD-vs-copy control 1.07).
- A packing unchanged: ACES display RGBA (C unused); depth t/100.

## astral-kaleidoscope-morph
- Idea 3 mirror-seam hairlines: seamPx = min(a, seg/2 − a)·r·H; dark core (≤1.2 px, ×0.4) + bright lip at 2.2 px,
  faded near the centre; bass lifts the lip 0.18 → 0.53. Applied to finalCol AFTER the feedback store (fixed glass does
  not trail; first try inside feedback smeared lips into scribbles). Isolated: 19.5%.
- Idea 4 top-hat glints: topHat luma above mix(0.18, 0.12, treble) adds a near-white glint before the feedback max
  (short trails). Isolated: 6.3% at silence; audio (1,1,1) vs silence 43.7% (meanL 0.294 → 0.350, not clipped).
- Diff vs HEAD at defaults: 24.9% (meanL 0.277 → 0.294). No rescues.
- Timing: min 1.05, p25 1.06 (paired-median 1.21, noisy box).
- A packing unchanged: feedback colour + luma in A, read as C colour.

## Gates
precommit 2/2, naga-wasm 2/2, dead sliders PASS both, audit:extrabuffer PASS. JSON: description appended +
`audio-reactive` feature; params untouched. Gate runs touched reports/* (left for coordinator).
