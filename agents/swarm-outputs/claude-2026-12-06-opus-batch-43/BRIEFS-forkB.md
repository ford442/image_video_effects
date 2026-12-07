# BRIEFS — fork B

## Frame graphs (both: no nextShader/multipass refs; grep shader_definitions finds only own JSON)
- tortoise: A = ACES display RGB (acesToneMap after exposure), a = semantic (body coverage 0.8..1 / bubble rim / sea glow density 0.12..1). Depth = 1 - t/20 on hit (near = HIGH: inverse of app 0=near; geometry, left as is → open call). C = last frame's A = display colour.
- mycelium: A = ACES display RGB, a = fogged-hit coverage + glowLum*0.6. Depth 1 - t/20 on hit. Camera flies +z at 0.5 u/s: whole frame moves, so any C read must be gated to bright emissive only.

## gen-prismatic-cyber-chrono-void-tortoise
Idea Card
- Idea 9 (C read) "dinoflagellate afterglow": real dinoflagellate flashes decay over ~0.3-1 s. In the sea (non-hit) only, out = max(cur, prev * 0.86 * blueMask(prev)), blueMask = saturate((prev.b - prev.r) * 4) — §12.9 I chroma-preserving decay, motion-masked by max(): static abyss is unchanged (cur >= decayed prev), moving wake sparks / plankton lanes / motes leave short blue tails. Display space, after aces. Gain 0.86 < 1, no feedback into HDR. Zero C → max(cur,0)=cur. Foreign C (slot switch): only blue-dominant pixels persist, gone in ~25 frames.
- Idea 10 "hour chime": each time the carapace clock hand passes an hour pip (12 per sweep) the seams and the struck pip flare and decay (exp of phase since last hour). Native to the existing clock-hand / pips; stateless.
§12.1: (1) subject = chrono tortoise, sea of bioluminescence → afterglow of the bioluminescence is the physical persistence; (2) motion already exists (wake puffs, sparks, lanes) → trail along own motion; (3) clock already ticks → it chimes; (6) not a generic overlay. Formula rows: §12.9 I chroma-preserving decay (1 row).

## gen-biomechanical-neural-mycelium
- Idea 10 (C read) "refractory afterdischarge": a neuron that just fired stays faintly lit while refractory. Only bright emissive display pixels (packets, calcium flash, synapse flare, amber apices: lum(prev) > 0.45) persist: out = max(cur, prev * 0.8 * smoothstep(0.45,0.75,lum(prev))). With the forward-flying camera this yields short comet tails on bright pulses only; dim lattice never smears. Bounded (0.8), display space, zero-C safe, foreign C fades in ~20 frames.
- Idea 11 "spore drift": world-fixed depth planes of drifting spores (3 parallax layers, cell-hash gated glowing dots, occluded by the hit distance, fog-faded) — the mycelium's own fruiting output floating in the tunnel; treble twinkles them.
§12.1: (1) neuron refractory afterglow is native to the "neural" half; (2) motion = camera flight + packets → tails along it; (3) spores native to the "mycelium" half; (6) no generic overlays. Formula rows: §12.9 I (phosphor/decay) 1 row.
