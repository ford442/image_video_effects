# Cursor — 2026-12-14 fireworks four

Cards before the WGSL edits. Existing Ideas stay. Saved slider ids, names, defaults, and ranges stay. SwiftShader only.

## gen-fireworks-comet-trail

SHADER: gen-fireworks-comet-trail
IDENTITY: a comet shell — bright head, blue ion tail, sagging dust trail.
KEEP VERBATIM: launch cycle, ion tail, dust sag, coma, disconnection kink, nucleus jets, bow shock, the four sliders.
RESCUES: bass scaled the launch clock (`time * (0.7 + bass * 0.1)`). Silence stays `time * 0.7`; bass is a phase.
ADD:
  1. Sodium tail — a short yellow streak between the ion tail and the dust tail.
  2. Dust striae — a few parallel bands beside the dust trail, the synchronic bands of a real comet.
FORBID: a new shell type, extraBuffer state.
A PACKING: ACES display RGBA (unchanged).

## gen-fireworks-crossette

SHADER: gen-fireworks-crossette
IDENTITY: a rising star that forks into four cracking arms.
KEEP VERBATIM: the four-way fork, X flash, comet sheath, stagger, broken core, axis ghost, the four sliders.
RESCUES: none. Split delay is a duration on the shell age, not a clock on absolute time.
ADD:
  1. Pistil — a tight, slower burst of a second colour at the fork, inside the four arms.
  2. Charcoal stem — a short dark trail the parent leaves before it cracks.
FORBID: a fifth arm, replacing the cross.
A PACKING: ACES display RGBA (unchanged).

## gen-fireworks-horse-tail

SHADER: gen-fireworks-horse-tail
IDENTITY: a brocade of long golden streamers falling almost straight.
KEEP VERBATIM: pinch then parallel rain, tip spark-out, swish, dock knot, running sheen, tip ember, drag fall, the four sliders. Fall Speed stays a gravity on the shell's own age.
RESCUES: none. Fall is integrated over the shell age, which resets each burst.
ADD:
  1. Willow droop — the last part of each streamer curls down harder than the shaft.
  2. Fuse sparks — a few gold sparks peel off the rising rocket before the burst.
FORBID: turning it into a chrysanthemum.
A PACKING: ACES display RGBA (unchanged).

## gen-fireworks-kamuro-gold

SHADER: gen-fireworks-kamuro-gold
IDENTITY: a slow gold glitter cloud that hangs, then falls and cools.
KEEP VERBATIM: per-glitter twinkle, hang plateau, dross fission, charcoal, cloud sag, fine-mesh hang, the four sliders.
RESCUES: none. Fall and hang act on the shell age.
ADD:
  1. Willow threads — a few long dim strands under the cloud, slower than the glitter.
  2. Leaf flash — a narrow tumble spike on each flake, sharper than the existing twinkle.
FORBID: a new burst shape, a full-frame strobe.
A PACKING: ACES display RGBA (unchanged).
