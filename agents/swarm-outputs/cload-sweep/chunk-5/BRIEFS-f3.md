# BRIEFS f3 — chunk 5: gen-neural-fractal-hdr, gen-stellar-mycelium-overdrive

Written before any WGSL. HEAD = origin/main 74a15b1 (`<S>/headsrc5/`).

## gen-neural-fractal-hdr (A.a band (-69,-68])

**Frame graph.**
- A per texel: raw HDR `hdrFinal` (rgb) + exposure (a). No ACES in A. writeTexture = ACES·exposure display RGB · vignette,
  alpha = exposure + 0.1. Depth = 0 everywhere.
- Nothing reads A: not in multipassRegistry, no nextShader into/out of it (coordinator triage at 74a15b1; grep confirms).
  C = previous frame's A in this slot, never read in HEAD.
- Generative (y flipped on screen). Very costly: 1 full + 12 half-iteration fractal evals per pixel.

**Idea card — Idea 6, refractory afterhyperpolarisation (THE READ).**
- Subject: Idea 4 sends a forward-pass wavefront through the Lyapunov levels. A neuron that just fired does not return to
  rest at once: it undershoots (afterhyperpolarisation, AHP) and stays refractory for a moment.
- Mechanism: hold the wavefront activation W = max(wave, W_prev · exp(-dt / 0.35 s)) in real time; the deficit
  W − wave (the part of the pulse that has just passed this pixel) is drawn as a cool, darkened refractory wake BEHIND the
  wavefront, in display space after ACES, on writeTexture only.
- A becomes state (nothing reads it): A = (W held, frame clock = time mod 8 s, exposure, tag −68 − 0.99·fract(...)) — no,
  simpler: A.a = −68.5 tag; A.r = W, A.g = clock, A.b = exposure. History valid only if A.a ∈ (−69,−68] and dt ≤ 0.5 s.
  Zero / foreign C → W_prev = 0 → frame 1 = HEAD look; no fade-in.
- Bounded: gain < 1, and the wake only darkens (max 40 %) — cannot run away. A static frame cannot smear (no colour reused).
- Formula admission: not SATURATED (idea-usage checked); domain-native (neuron refractory period).

**Idea card — Idea 7, synaptic sparks.**
- Where the forward-pass wavefront (Idea 4) crosses a Lyapunov iso-vein (Idea 3) the signal "fires a synapse": a small
  white-hot HDR spark at the vein × wave intersection. Product of two existing terms — no extra cost.

**§12.1:** read = state hold of a subject quantity (the wave), deficit-drawn; not a colour blend.

## gen-stellar-mycelium-overdrive (A.a band (-70,-69])

**Frame graph.**
- A per texel: ACES display RGBA (a = coverage/glow), identical to writeTexture; header says HEAD wrote nothing to A before
  2026-10-31. Nothing reads A (no registry entry, no chain). Depth = 1 − t/10 on hits (0 = near convention noted, HEAD).
- Generative, sphere-traced gyroid with time-varying fBm warp; energy pulses run along z (sin(10·z − 5·t·speed)).

**Idea card — Idea 5, phosphorescent pulse wake (THE READ).**
- Subject: the cyan energy pulses travelling the stardust hyphae. Stardust is phosphorescent: after a pulse passes, the
  strand keeps a faint green-white phosphorescence that fades in real time.
- Mechanism: P = max(pulseNow, P_prev · exp(-dt / 0.4 s)) per pixel, only on hits and only on the same surface
  (|depth − depth_prev| < 0.02, from A.b), deficit P − pulse drawn as an additive soft green tint after ACES,
  writeTexture only. A becomes state: (P held, clock mod 8 s, depth, tag −69.5).
- Zero / foreign C or a surface change → P_prev = 0 → HEAD look. Gain < 1. No colour reused → no smear.

**Idea card — Idea 6, cosmological redshift of far sheets.**
- Sheets deeper along the ray (t) shift toward red / lose blue, near ones stay blue-cyan: a cheap depth cue that is
  stellar-native. Multiplies the hit colour by mix(1, (1.15, 0.85, 0.7), smoothstep(3, 8, t)·0.6). Zero texture cost.
