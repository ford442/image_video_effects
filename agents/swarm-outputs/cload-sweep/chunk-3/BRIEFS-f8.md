# BRIEFS — fork f8 (opus/cload-sweep-3): spatio-temporal-3d-conv, hyperbolic-dreamweaver-julia

## spatio-temporal-3d-conv (post-processing, image input; default mode = Denoise)
Frame graph: one compute pass. A = writeTexture = ACES(result) display RGBA (alpha = input alpha / ring alpha mix).
The history ring (binding 13, up to 8 layers) is filled by the renderer copying **writeTexture** after the pass
(`copy:writeTex>historyTex`), so the ring holds this shader's display outputs, decoded with aces_inverse on read.
A is only the A→C feedback source (C currently unread, so the renderer skips that copy). Depth: passthrough of readDepth.
Not a pass of any chain (multipassRegistry: none). C = last frame's A in the same slot.
Note: ring age 1 == last output, but every ring tap is 3×3 Gaussian-convolved and weighted by a global-ish similarity;
C is the exact, unfiltered last output at this texel — that is what the read uses.

Idea Card 7 — THE READ: **neighbourhood-clamped recursive history (TAA-style, §12.9 I), Denoise mode.**
Real-time video denoisers (and TAA) keep one recursive history frame and clamp it to the live 3×3 colour envelope
before blending: noise below the local spread is averaged over many frames (IIR, beyond the ring's 2–7-frame FIR),
while anything that moved falls outside the envelope and is clamped away (no ghost). Implementation: after ACES,
`hist = clamp(C.rgb, aces(live.lo), aces(live.hi))`, `display = mix(display, hist, 0.5·strength)`; only when C.a is this
shader's tag (A.a = −34.25, band (−34.5,−34]; writeTexture keeps the real alpha, so the ring is untouched).
Zero C / foreign C: tag fails → no-op (no fade-in). Static photo: C ≈ output, inside envelope → ≈ no change. Gain < 1, convex.
Display space (rule b). Formula family: neighbourhood clamp (§12.9 I) — not saturated.

Idea Card 8: **range-weighted (cross-bilateral) live taps, Denoise mode.** The spatial half of a spatio-temporal
denoiser should not blur across edges: each live 3×3 tap's Gaussian weight is multiplied by exp(−|tap−centre|²/2σr²)
(σr = 0.12), so the photo's edges survive the 3×3 while flat areas still average. Denoise only (sharpen's residual and
motion blur keep HEAD's Gaussian so the ring/live kernels match there). Visible on a still photo at defaults.

§12.1: the read is native (recursive history is how real video NR works); nothing saturated; no new params.

## hyperbolic-dreamweaver-julia (advanced-hybrid, image input)
Frame graph: one compute pass. A = writeTexture = ACES display RGBA (alpha = body coverage / fog / halo). C unread.
Depth = readDepth scaled by the hyperbolic LOD term. Not a chain pass. C = last frame's A.
HEAD at 60 fps: frame-to-frame change is almost all sub-pixel **shimmer** on the body (orbit-trap threads and the
crumbled surface alias as the c-orbit morphs and the camera rotates; 1.9 % px >4/255 per frame at 60 fps, 6.4 % at 10 fps).

Idea Card 7 — THE READ: **temporal resolve of the Julia skin (hit-validated history).** The body turns ≈0.1 rad/s
(sub-pixel per frame) while its fine skin detail aliases; a raymarcher's native fix is a recursive surface history.
Where this ray hits the body and C.a carries this shader's "hit" tag (A.a = −34.75; band (−34.9,−34.6)), the display
colour is blended with C: `mix(display, C.rgb, 0.45)` — halves the shimmer amplitude; the tag keeps background, fog,
halo, zero C and foreign C out. Fast orbits (mouse) leave at most a few-frame trail inside the body (0.45^n). Display
space after ACES. writeTexture keeps the real alpha.

Idea Card 8: **hyperbolic distance contours.** Circles equally spaced in hyperbolic distance (every 0.35) around the
drifting disk centre (`hyperbolicDist(translated)`), so they crowd toward the rim exactly as the metric does and drift
with the disk's isometry (Möbius images of circles stay circles, non-concentric). Faint palette lines in the background
only; faded where the rings get denser than ~6 px (anti-alias). Family: hyperbolic (13 files, not saturated).
