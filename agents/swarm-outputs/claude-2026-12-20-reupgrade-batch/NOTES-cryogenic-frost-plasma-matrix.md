# Notes: gen-cryogenic-frost-plasma-matrix re-upgrade (2026-12-20)

Card: `BRIEFS-cryogenic-frost-plasma-matrix.md`. Three ideas, no rescues. Saved params byte-exact; JSON only gained words in `description`. No new params: the uniform has only zoom_params.xyzw and all four are saved, so the ideas ride the existing sliders (Idea 7 on Fracture, Idea 8 on Fracture/Plasma Heat + clicks + bass, Idea 9 on Fog Thickness × Plasma Heat; Fog 0 removes the halo).

## Ideas in the diff
- 7 growth front: `growthFront()`; scales the hoarfrost (0.6..1.4×) and adds a glint band, 14 s cycle with sin(π·phase) envelope (no pop at the wrap).
- 8 thermal-shock filaments: `shockFilaments()` ridged noise, gated by ice/plasma seam proximity and stress = fracture·0.5 + bass·0.4 + shock·0.8; white-hot → cyan with radius.
- 9 22° halo: minimum deviation 2·asin(n/2) − 60° with per-channel Cauchy n (un-exaggerated B) ≈ 21.8°; asymmetric ring falloff; gain fog × (0.25 + 0.5 treble) × plasma heat.
- Floor: emissive clamped to [0,16] before ACES.

## Proof (SwiftShader minirender, 192 px, t = 6, defaults, audio 0.3/0.2/0.4)
HEAD meanL 0.134 → 0.153, nan 0, meanA 0.89 both. Halo ring clearly visible; filaments subtle at default. t = 600, max-ish sliders, audio 1/1/1: nan 0.

## Limits
Stills only, SwiftShader; motion of the front and real-GPU look not checked. No pixel-percentage ablations per idea.
