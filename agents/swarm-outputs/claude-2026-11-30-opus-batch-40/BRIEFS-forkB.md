# BRIEFS — fork B (opus/batch-40)

## SHADER: gen-biomechanical-hive-julia
IDENTITY: camera flying down a hex-cell chitin hive tunnel, each cell holding a glowing quaternion-Julia organism.
KEEP VERBATIM: hex-prism repeat map, ribs/fbm/breathing walls, quaternion Julia DE core, orbit-trap veins (Idea 1),
step-count AO (Idea 2), core bioluminescence on chitin (Idea 3), camera, param roles, ACES on display.
ADD:
  4. Peristaltic contraction rings — a constriction band travels down the tunnel (z) and squeezes the chitin walls
     inward; bass deepens the squeeze (bounded amplitude, phase from time only). Why: a biomechanical tube moves
     matter by peristalsis; the walls already "breathe" with sin(time+z), this is the travelling muscular version.
  5. Membrane translucency — one inward probe of map() along -n measures how thin the chitin is under the hit; thin
     membrane transmits the cell core's light (core hue, back-lit), mids raise transmission (bounded). Why: chitin is
     translucent; the core light (Idea 3) currently only reflects off the surface.
FORBID: ripple rings, spring cursor, IQ palette swap, new creature/fractal, any change to the Julia iteration.
A PACKING: ACES display RGBA (C unused); depth = t/100 (unchanged).
§12.1: T1 kernel — the "breathing" term is a standing wave; next approximation is a travelling wave. T2 physics — light
from a core inside a translucent shell transmits through thin regions (SSS by thickness). T3 promote — map() distance
inside the wall = thickness. T6 history — C unused; none.
Formula admission: none from §12.2 (both are domain-native); Beer–Lambert-shaped exp(-k·thickness) for transmission.
Audio: plasmaBuffer[0].x bass → squeeze depth; .y mids → transmission gain; both clamp(…,0,1), no time*audio.

## SHADER: astral-kaleidoscope-morph
IDENTITY: depth-aware spiralling mirror kaleidoscope with morphological erosion/dilation halos and trails.
KEEP VERBATIM: polar fold, spiral, r_pulse, chromatic sep, HSL grade, disc morphology, radial line SE (2026-11 Idea 1),
gradient-driven lateral chroma (Idea 2), feedback packing, param roles.
ADD:
  3. Mirror-seam hairlines — at the fold seams (folded angle a → 0 or segAng/2) a real mirror kaleidoscope shows the
     mirrors' edges: a thin dark joint with a bright reflected lip beside it. Bass brightens the lip (bounded).
     Why: the seams are the instrument's own structure; today the fold is invisible.
  4. Top-hat glints — the top-hat transform (color − erosion) is computed and only fed into alpha; promote it to
     visible sparkle: peaks above a threshold add a white-ish glint in RGB; treble lowers the threshold (more peaks
     qualify, bounded). Why: header says "top-hat isolates bright peaks for sparkling highlights" — make it true.
FORBID: generic ripple/spring, new palette, rewiring the held constants, changing A packing.
A PACKING: feedback colour + luma in A (read back as C colour) — unchanged; ideas applied before the feedback max.
§12.1: T1 kernel — n/a; T2 physics — mirror edges are the first artifact of a physical kaleidoscope; T3 promote —
folded angle `a` and `topHat` already computed; T6 history — glints enter feedback so they leave short trails.
Formula admission: none from §12.2.
Audio: plasmaBuffer[0].x bass → lip brightness, .z treble → glint threshold; clamped [0,1].
