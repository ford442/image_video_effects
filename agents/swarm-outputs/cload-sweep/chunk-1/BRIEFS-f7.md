# BRIEFS — fork f7 (opus/cload-sweep-1)

## gen-fractal-neuro-mycelium-lattice
FRAME GRAPH: single pass. A = ACES display RGB (acesToneMap) + alpha (0.04 void … 1 on firing hits); identical to writeTexture.
Depth = 1 - dO/maxDist on hits (near = 1, HEAD convention, open call), 0 on miss. HEAD never reads C. No chain
(grep: only its own JSON; not in multipassRegistry). C = last frame's display A.
Motion: the camera flies forward along -z at 2·time·FlowSpeed (1 unit/s at defaults) toward the screen centre → the lattice
looms outward from the vanishing point; spikes/flashes are the emissive (green/yellow/amber) parts on blue fibres.
SHADER: gen-fractal-neuro-mycelium-lattice
IDENTITY: fly-through of a blue beaded Voronoi nerve lattice with saltatory spikes, amber somas and firing knots.
KEEP VERBATIM: all header Ideas (bouton halo, helical twist, myelin beading, refractory tail, runners, synapse flash, saltatory
  conduction, anastomosis knots), march/map, params roles (Density/Flow/Glow/Audio), A packing.
ADD:
  1. Looming spike afterglow (THE READ) — flashes of a firing node/knot persist on the retina while we fly past, so each
     emissive event leaves a short streak flowing outward from the vanishing point. C is read at the looming-advected coord
     (pixel pulled toward the screen centre by the per-frame flight scale, clamped), only its emissive (warm/green, not blue)
     bright part is held: out = max(now, C·k·mask), k < 1 per channel (green/amber linger, blue goes first). Display space.
     Static frame (Flow 0): advection 0 and max(now, k·now)=now → no smear. Zero/foreign C: mask on hue → magenta/blue rejected.
  2. Volley field-potential haze — a compound action potential travelling along the bundle is seen as a faint teal-green
     haze in the extracellular space around fibres, sweeping along the flight axis with the conduction clock; integrated in the
     existing march (edge proximity × volley wave of z), no extra map calls.
FORBID: full-frame trails, IQ palettes, ripple rings, calcium waves (batch-42 neural swarm owns them).
A PACKING: ACES display RGBA (C now read back as display colour).
§12.1: tactic 1 (subject: what a firing nerve does in time) + 2 (camera motion already defines the flow field).
Formula admission: §12.9 I per-channel lag (unsaturated) for the hold; idea 2 domain-native, no row.
RESCUES: none found (HEAD nan 0, meanL 0.221).

## tornado-vortex
FRAME GRAPH: single pass. A = ACES display RGB + dither + depthFade, alpha = coverage + bloom weight; same as writeTexture.
Depth = condensation/shell/debris coverage relief. HEAD never reads C. No chain. Generative: storage row 0 = ground (screen
bottom), h = uv.y. PNG shows ground at top (unflipped).
SHADER: tornado-vortex
IDENTITY: side view of a rotating condensation funnel (Rankine vortex) with debris, dust skirt, suction ropes, lightning.
KEEP VERBATIM: all header Ideas (clear eye, breakdown bulb, hollow-shell optics, suction vortices), Rankine wiring, sliders, packing.
ADD:
  5. Wall-cloud base — the funnel pendant from a lowered, rotating wall cloud: a dark cloud deck across the top of the frame
     whose striations turn with the same `spin` phase and that the funnel flares into. HEAD has the funnel widen toward a
     cloud base that is never drawn (empty navy sky).
  6. Lofted-debris wake (THE READ) — debris and the dust skirt are carried up by the updraft; each grain leaves a short
     rising smear. C read one updraft step below (row id.y-1, clamped), only its warm dust/debris-coloured part (r > b) held:
     out = max(now, C·k), k ≈ 0.84 per channel with blue decaying first (browns). Restricted to the debris box near the
     funnel foot. Cool funnel/sky/lightning-white and foreign magenta are rejected by the hue mask; max() cannot darken.
FORBID: generic trails over the funnel/sky, ripple rings (clicks already own satellites), IQ palettes.
A PACKING: ACES display RGBA (C now read back as display colour).
§12.1: tactic 1 (meteorology: wall cloud, lofted debris).  Formula: §12.9 I per-channel lag for the hold; idea 5 domain-native.
RESCUES: none found at defaults.
