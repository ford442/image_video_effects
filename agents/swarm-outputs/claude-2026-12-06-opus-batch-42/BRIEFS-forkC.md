# BRIEFS — fork C (written before WGSL)

## gen-cybernetic-plasma-orchid-nexus
FRAME GRAPH: single pass, no chain (grep shader_definitions: own JSON only). A = ACES display RGB (col after acesToneMap),
a = 1 on geometry hit, else halo coverage clamp(maxrgb*1.2, .05, 1). writeTexture = same. Depth = hit ? 1 - t/12 : 0
(HEAD convention; note: inverse of the app's 0=near — open call, not touched). C: never read at HEAD.
IDENTITY: raymarched plasma core inside a spinning ring of iridescent petals with a labellum, column, pollinia; violet glow.
KEEP VERBATIM: map(), all Ideas: items, params, alpha semantics, depth formula, A packing.
ADD:
 1. Plasma afterglow (THE READ): exact textureLoad(dataTextureC, coord) in display space; only the part of last frame
    that is brighter than this frame (max(prev - col, 0)) survives, decayed ~0.86/frame and pulled toward the core's
    violet glow hue — the spinning core/halo leave short phosphor comet-tails behind their rotation. Gain < 1 and
    output ≤ max(prev, col): no runaway; zero C = no-op; another slot's picture fades in ~0.3 s.
 2. Pollen dust shed from the pollinia: a few sparse golden motes released from the column tip (projected to screen from
    flower space), drifting world-down and fading over ~2.5 s; bass raises the release brightness. Native: pollinia are
    pollen masses; the file already pulses them on bass.
FORBID: generic full-frame blur trails, spring cursor, ripple rings.
RESCUES: none found (open call: depth near/far inverted vs app convention).
A PACKING: unchanged (ACES display RGBA).

## interactive_neural_swarm
FRAME GRAPH: single pass, no chain. A = ACES display rgb *after vignette*, a = frame-wide maxActivation (stats, not alpha).
writeTexture = same rgb, a = coverage. Depth from proximity field mixed with input depth. C never read at HEAD.
IDENTITY: hash-placed drifting neurons with myelinated axons, spikes, spines, growth cones on a dark field.
KEEP VERBATIM: topology, all Ideas: items, params, A packing (A.a = maxActivation), alpha/depth formulas.
ADD:
 1. Calcium-indicator afterglow (THE READ, GCaMP imaging): exact textureLoad(dataTextureC, coord); whatever was brighter
    last frame than now (a spike that moved on, a drifting soma) decays ~0.9/frame and is re-tinted toward GCaMP green —
    the network leaves the slow green fluorescence of calcium imaging behind its fast spikes. Display space, bounded.
 2. Astrocyte calcium waves: slow faint teal waves expanding from a few hashed astrocyte sites through the background
    mist (glia between neurons), period ~6 s each, bass widens them. Stateless.
FORBID: ripple shockwave overlay (clicks already have one; waves are slow, faint, and background-only).
RESCUES: none found.
A PACKING: unchanged.
