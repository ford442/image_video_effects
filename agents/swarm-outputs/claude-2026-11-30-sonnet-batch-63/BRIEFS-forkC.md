# BRIEFS — fork C (supernova-core, interactive_neural_swarm)

Written before any WGSL edit.

## SHADER: supernova-core

IDENTITY: a face-on expanding blast: nickel core, four cooling shock shells, RT fingers, a limb-brightened teal/red filament
shell, a sweeping blue pulsar beam, faint spectrum rays, premultiplied over transparency.

KEEP VERBATIM: Sedov r~t^0.4 and its 25 s epoch; four shells and chromatic split; RT fingers (19 periodic cells); reverse shock
(idea 3); light echoes (1); companion shadow cone (2); filament shell (4); pulsar lighthouse (5); convection cells, rim light,
rays, click rings, cobalt flare, fog, ACES + HEAD's gamma + dither, premultiplied alpha; slider roles; A = premultiplied display
RGBA (C unused).

Checklist: previous batch rescued seam / spring / mirrored pointer / dead ray audio / runaway radius. Re-checked in source: no new
rescue planned. Left as before: per-frame ray shimmer hash, gamma after ACES (present blit also applies pow 1/2.2), depth write
rises with ejecta density (opposite of 0 = near). Reported as open calls, not changed.

§12.1: (1) the kernel is a self-similar blast into a uniform medium; the next-better picture has a structured medium and clumpy
ejecta. (2) physics one step further: a progenitor leaves a pre-explosion equatorial ring that the shock lights up knot by knot
(SN 1987A); the densest ejecta clumps are decelerated less and punch ahead of the shock (Vela shrapnel). (3) `blastRadius` is
computed every pixel and nothing outside the shells reacts to its arrival except the echoes. (6) history unused, stays unused.

ADD:
6. Circumstellar string of pearls — a thin tilted ring of old stellar wind, faint until the existing forward shock reaches it, then
   hot spots ignite one by one (hashed inward-protrusion delay) around the ring. Stationary while everything else expands.
7. Ejecta bullets — a handful of dense clumps ahead of the forward shock, each with a parabolic bow shock opening backward and a
   thin trail to the shell. Visible while the shell is inside the frame (early in each epoch); later they leave the frame.

Formula admission: no §12.2 row. FORBID: more concentric screen-centred circles, new springs, pointer re-wiring.

## SHADER: interactive_neural_swarm

IDENTITY: a small web of neon neurons on a dark field, wired to near neighbours, spikes hopping along the wires, spines on the
somas, a stimulus ring around the pointer.

KEEP VERBATIM: hash placement constants and curl drift; N 20..40; CONNECTION_RADIUS and `connectionStrength` (uv topology);
threshold gate; four slider roles; `activationColor`; signal ring; click wavefronts; ideas 1–5; A = ACES display RGB + max
activation in A.a (C unused).

Rescue to prove on HEAD:
- R9 `maxActivation` is the same number on every pixel, and it is added into `signalField`, so empty background gets alpha ≈ 0.5
  and its depth is pulled toward the camera. Fix: use a per-pixel activation (activation × proximity). RGB unchanged by this.

§12.1: (1) the kernel is a proximity graph; the next-better graph shows how an edge comes to exist. (2) one step further: an axon
finds its partner with a growth cone and filopodia; a soma that fires sends the potential back out into its dendrites. (3)
`connectionStrength` throws away every near pair below the gate; `arrival` timing is not used by the spines. (6) C unread.

ADD:
6. Growth cones — pairs just outside wiring range (a hashed subset) extend wavy neurites toward each other with fan-shaped
   filopodia at the tips; reach grows as the distance closes, and the two tips meet where the threshold gate turns them into an
   axon.
7. Back-propagating action potential — after an excitatory spike lands on a soma (ideas 2/4 timing), a bright bead runs from the
   soma out to the tip of each dendritic spine (idea 3).

Formula admission: no §12.2 row. FORBID: moving neurons, new overlays, new springs, changing the connection gate.
