# BRIEFS f7 — chunk 6: gen-magnetic-field-warp, gen-cymatic-void-glass-geode

## gen-magnetic-field-warp (band (-97,-96])

**Frame graph.**
- A = ACES display RGBA, a straight copy of writeTexture.
- Nothing reads A or C: no entry in multipassRegistry, no nextShader, and no chain in shader_definitions.
- Alpha is the radiated field energy; depth is the source depth modulated by energy and emission.
- The shader samples readTexture (an image effect filed as generative), so renders use SRC=img.
- C is the previous frame's A in the same slot; C is never read today.

**Idea 5 (the C read): synchrotron cooling afterglow.**
- Electrons that radiated in a strong field keep glowing after the field moves on. They lose energy (synchrotron cooling), so their critical frequency drops and the glow reddens as it fades.
- Hold E = max(emissivity, E_prev·exp(−dt/τ)) and ν = the ν_c at which E was set, in real time. A stores (E, ν_c held, clock, tag); it is state, not colour.
- Only the deficit (E − emissivity now) is drawn, after ACES on writeTexture only. Its colour is synchrotronColor(ν_held·fade), so the fading glow reddens.
- Scaled by Plasma Mix, like the live synchrotron term.
- Shows wherever the field weakens: behind the moving dipole, in curl-noise drift, and after Alfvén ripples.
- Zero or foreign C (tag outside (−97,−96] or a stale clock) gives E_prev = 0, so frame 1 matches HEAD.
- **Idea card:** subject = the synchrotron plasma itself; signal = emissivity history; native physics = radiative cooling time; failure modes = smear (none: state, not colour), strobe (none: continuous decay), runaway (gain < 1).

**Idea 6: Faraday rotation.**
- Linearly polarised light crossing magnetised plasma has its polarisation plane rotated by RM·λ². Red rotates more than blue, so the cos² polariser fringes separate into colour.
- Per-channel offset of the polariser angle ∝ bNorm·λ² (λ ≈ 0.65, 0.53, 0.45 μm).
- Free: no fetch.

**Formula admission:** the synchrotron cooling and Faraday terms are domain-native (radio astronomy). There is no generic blur or mix with C.

## gen-cymatic-void-glass-geode (band (-98,-97])

**Frame graph.**
- HEAD writes no A ("no A write"). Nothing reads A or C, and there is no chain.
- writeTexture = ACES(gamma(col)), alpha 1. Depth = 1 − d/MAX_DIST on a hit.
- Generative mode (y-flip).
- A header comment mentions dataTextureC only as a historical RESCUE; there is no read.

**Idea 3 (the C read): Chladni sand drift lag.**
- Sand on a Chladni plate takes time to migrate when the nodal pattern shifts. As the standing wave's phase drifts (waveT = time·Speed), the old nodal lines keep a fading ridge of sand for a moment before it is shaken off to the new nodes.
- A = (held sand S, surface distance d, clock, tag). S = max(nodal, S_prev·exp(−dt/0.35 s)), accepted only on the same surface (|d − d_prev| < 0.03).
- Only the deficit (S − nodal) is drawn: a pale sand tint mixed in display space after ACES, on writeTexture only.
- Zero or foreign C gives S_prev = 0.

**Idea 4: agate growth banding.**
- Geodes fill with concentric chalcedony bands.
- Thin bands at fract(orb·k) modulate the iridescent glass, using the orbit trap the shader already has. No extra map() calls.

**Formula admission:** both ideas are domain-native (cymatics and mineralogy). The read holds a subject quantity and draws only its deficit.
