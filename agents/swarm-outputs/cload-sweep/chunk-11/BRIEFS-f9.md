# BRIEFS — f9 (chunk 11): gen-symbiotic-neuro-lattice, bayer-dither-interactive

## Frame graph
- gen-symbiotic-neuro-lattice (generative, single pass): A = ACES display RGBA (= writeTexture), alpha 0.22 bg / 0.7+0.25·fire on
  hit, depth = d0/MAX_DIST (1 = miss). Reads no textures. No chain: `grep` finds only its own JSON; not in multipassRegistry.
  C = previous A in the same slot; nothing else reads A.
- bayer-dither-interactive (image, single pass): A = ACES display RGBA (= writeTexture), alpha = influence/scanline/dither
  confidence mix, depth = input depth + 0.05·influence. No chain, not in multipassRegistry. No extraBuffer use.

## Idea cards
### neuro-lattice — Idea 3 "synaptic afterglow" (C read)
- Subject: a firing neuron's glow does not stop with the wave; the membrane's emission decays (like the calcium-indicator
  trace in imaging). Hold the firing emission (fire² on hit) per texel in A.r, decay exp(-dt/0.15 s) in real time (clock in A.g,
  tag A.a = -200.5, valid only in band (-201,-200] and dt ≤ 0.5 s). Draw ONLY the deficit (held − now) in the synapse cyan,
  after ACES, writeTexture only. As the camera flies, fired nodes leave short cyan streaks along their own screen motion.
- Read: same-texel `textureLoad(dataTextureC, coord, 0)`. A becomes pure state; writeTexture keeps display RGBA/alpha.
### neuro-lattice — Idea 4 "refractory undershoot"
- After a spike, the membrane hyperpolarises below rest: on the falling half of the firing wave (cos phase < 0) the node body
  dims (≤ 22 %) toward a cooler tone. Analytic, from map()'s phase; no extra fetches.
### bayer-dither — Idea 3 "lens resolution settle" (C read)
- The pointer zone coarsens pixels (pixelScale) and turns on error diffusion / CA / halo. As the pointer moves away, the zone
  re-resolves back to fine dither over τ 0.25 s instead of snapping: held influence (state) in A.r = max(now, prev·exp(-dt/τ)),
  clock A.g, tag A.a = -201.5 (band (-202,-201]). Read per texel `textureLoad(dataTextureC, coord, 0)`. It is geometry/state,
  never colour → a still photo / still pointer is bit-identical to HEAD. Alpha follows the effective influence (same
  semantics: alpha tracks the lens zone).

## §12.1
- Native? yes: decay of neural emission; hyperpolarisation; resolution re-settle of a pixel lens. Not generic blur.
- Formula admission: none of these are SATURATED rows (no fresnel / beer-lambert / spring / flare-ghosts).
- Cost: neuro-lattice is a 100-step ray march → one load is noise. bayer-dither is cheap: one per-texel load (+~0.15–0.25x).
