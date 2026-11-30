# BRIEFS — fork A (gen-sentient-aether-plasma-nebula-moth, parallax_depth_layers)

Written before any WGSL edit. Later changes are recorded in `NOTES-forkA.md`.

## SHADER: gen-sentient-aether-plasma-nebula-moth

IDENTITY: a flapping saturniid seen from above in a dark plasma storm — lilac veined wings with eyespots and cilia, cyan body.

KEEP VERBATIM: body ellipsoid, antenna cone radii and sway, wing membrane + billow, venation, eyespots + deimatic flash,
cilia fringe, flap-reversal wake, hemolymph bead, pectinate rami paint, camera position / orbit, four slider roles, A = ACES
display RGBA.

HEAD findings (rescues):
- R1 upside down in Generative mode: `uv.y = -uv.y` puts world up at storage row 0, which the app presents at the BOTTOM
  (head +z lands at the bottom of the screen). Same mistake / fix as batch-57 bismuth and ferrofluid. Pointer world offset
  becomes upright with it.
- R2 antennae hang under the body: `rot2d` applied to the sample point rotates the cone the opposite way, so both shafts
  converge at x≈0 below the thorax. Removing them changes 0.08 % of pixels.
- R3 batch-60 pectinate rami are invisible (0.000 % of pixels): hidden by R2, and `g_rami` is read after the `map(p + l*0.2)`
  subsurface probe has overwritten it.
- Finding (fixed by idea 3, not as a rescue): Quantum Storm Intensity is nearly dead (0→2 moves 0.17 % of pixels).

§12.1 interrogation
- t1 (what does the real device have?): saturniids (Attacus, Rothschildia) have scale-free glassy windows in each forewing;
  the abdomen is segmented into tergites and the thorax carries a dense pile.
- t2 (which primitive is bare?): the body is one smooth cyan ellipsoid.
- t3 (what does the name promise that is not drawn?): "violently decaying quantum-particle storm" — no particle, no decay.
- t6 (which slider has nothing to show?): Storm Intensity.

ADD (continuing the numbering after the existing six):
- Idea 7 — hyaline forewing windows: one triangular scale-less pane per forewing; the storm behind shows through it, ringed
  dark then pale as on the real moth, with a glass sheen; alpha drops toward the open-storm floor inside it.
- Idea 8 — storm decay vertices: cloud-chamber tracks in the storm; each particle flies, then forks into two daughter tracks
  that fade. Density and brightness follow Storm Intensity (0 = none).
- Idea 9 — tergite abdomen and thoracic pile: segment bands with glowing intersegmental membrane on the abdomen, fine streaked
  fur on the thorax.
Formulae: none from §12.2.
FORBID: springs, ripples, a second eyespot system, IQ palette, replacing the wing SDF.
A PACKING: ACES display RGBA (unchanged, C unread).

## SHADER: parallax_depth_layers

IDENTITY: the photo rebuilt as five depth slices that dolly around the cursor, with occlusion, rack focus, haze, mist panes
and a head lamp.

KEEP VERBATIM: all 8 listed ideas and both rescues, slider roles, 5-slice composite, two-phase crossfade, ACES, A mirror,
extraBuffer[10] spin.

§12.1 interrogation
- t1: a multiplane rostrum has side lamps and cut art on glass; light is shadowed by the cels in front of it; each cut card
  has an edge that the lens sees in perspective toward its vanishing point.
- t2: the mist panes are flat tints; the lamp (ideas 6, 8) lights card rims but never the air.
- t3: "layers with parallax" — the slices have no thickness.
- t6: Fog changes only a flat haze and flat mist.

ADD:
- Idea 9 — ripple glass under the top level (final; replaces two rejected prototypes: lamp shafts, then pane dust): a creeping
  sheet of ridged glass bends the sample position of every cel below the nearest one, in screen space (before the dolly
  divide). Three sines per pixel, no extra taps. No slider; independent of Fog.
- Idea 10 — cut-card side walls: beside each near silhouette, on the side facing the dolly's vanishing point, show the card's
  edge face in perspective (thickness grows with distance from the vanishing point, two-tone laminate).
Formula admission: none (no §12.2 row used by this file after the dust was removed).
FORBID: new sliders, springs, ripples, generic flare ghosts, extra blur.
A PACKING: display RGBA mirror (unchanged, C unread).
