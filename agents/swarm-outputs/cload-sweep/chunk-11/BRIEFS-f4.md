# BRIEFS — chunk 11, fork f4 (quantum-superposition, gen-stardust-nebula)

## quantum-superposition — band (-191,-190]
Frame graph: single pass, image effect. writeTexture = acesToneMap(ACES(raw)) (double tone map on HEAD — open call),
alpha = coherence (1 − glitch·(0.25+0.3·bass)). A = single-ACES display RGB + same alpha; nothing reads A (no C read,
not in multipassRegistry, no nextShader chain: `grep -rn quantum-superposition shader_definitions src/renderer/multipassRegistry.ts`
→ only its own JSON). Depth = pass-through. C = previous frame's A of this slot.
HEAD determinism: two identical runs 0.0 %. No extraBuffer use.

Idea Card 4 — **Quantum Zeno trail** (C read). Observation suppresses decoherence; a recently observed region stays
collapsed for a moment after the observer (pointer) leaves. A.r holds observation O = 1 − effectiveStability, decayed in real
time: held = max(O_now, O_prev·exp(−dt/0.35 s)), valid only for tag band (-191,-190] and 0 ≤ dt ≤ 0.5 s. The glitch test and
displacement use stability' = 1 − held (≤ HEAD's), so the clean, observed photo trails behind a moving pointer. State only,
no colour reused → cannot smear; a still pointer gives held = O_now → identical to HEAD.
Read: `textureLoad(dataTextureC, coord, 0)` same texel. A packing: (held O, 0, 0, −190 − 0.99·fract(t/8)) — tag and clock share A.a.

Idea Card 5 — **Interference cross-term**. In the glitch blocks the two eigenstates are mixed linearly on HEAD; a superposition
observed as intensity has the cross term 2·√(w(1−w))·√(I₁I₂)·cos φ. Add it with φ = block phase, gain 0.7, so
superposed blocks show bright/dark interference beats instead of a plain cross-fade. Glitch blocks only (visible at defaults:
chaos 0.7).

§12.1: subject = observation-collapsed glitch field; the read's quantity (observation) is the shader's own stability field;
domain-native (Zeno effect, Born cross term). Formula admission: idea-usage shows no SATURATED row for zeno / interference.

## gen-stardust-nebula — band (-192,-191]
Frame graph: single pass generative. writeTexture = acesToneMap(aces(col)·1.1) (double tone map — open call), alpha = luma
coverage, depth = gas density. A = same as writeTexture; nothing reads A. Not chained (only its own JSON). C = previous A.
HEAD static at defaults (frame N vs N−1 0.0 %): drift term is tiny; bass, treble and pressed-pointer shift move it.

Idea Card 3 — **Flare stars** (other idea). A quarter of the proto-stars are flare stars (UV-Ceti type): each fires every
~3 s at its own phase with a fast-rise / exponential decay (τ 0.15 s) light curve and briefly ionizes a small halo of gas
around it. Visible at defaults; makes the field live.

Idea Card 4 — **Recombination afterglow** (C read). Ionized hydrogen glows in Hα as it recombines, which takes longer than
the ionizing flash: A.r holds the ionization I = Hα emission + flare-halo ionization, held = max(I_now, I_prev·exp(−dt/0.5 s)),
valid only in band (-192,-191] with dt ≤ 0.5 s. Only the deficit (held − now) is drawn, in Hα crimson, after ACES, on
writeTexture only. So after every flare a crimson recombination halo lingers; gas moved by bass / a pressed pointer leaves
crimson trails. A packing: (held I, 0, 0, tag −191 − 0.99·fract(t/8)); writeTexture keeps HEAD's colour/alpha/depth.
A was HEAD's display colour, read by nothing.

§12.1: subject = emission nebula; both ideas are astrophysical (flare stars, Hα recombination). Ledger: none SATURATED.
