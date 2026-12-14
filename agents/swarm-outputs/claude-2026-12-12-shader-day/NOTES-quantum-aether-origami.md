# Notes: gen-quantum-aether-origami re-upgrade (2026-12-14)

Card: `BRIEFS-quantum-aether-origami.md`. Six rescues and three ideas; saved params byte-exact; the JSON only gained words in `description`.

## Rescues (verified on HEAD)
1. Sliders. Share of pixels moving by more than 2 % on HEAD: Fold Complexity 1 to 10 0.0, Crease Glow 1 to 5 0.0, Interference Shift 1 to 2 0.0, Audio Reactivity 1 to 2 (audio 0.6 / 0.5 / 0.5) 0.0. New, over the saved ranges: fold 94.7, crease 89.0, interference 74.0, audio reactivity 0 to 2 with audio 95.3.
2. Flat state. At the idle pointer HEAD has a black disc over 9.7 % of a square frame (centroid y 0.89 from the top). Cause: `flat_d = p.z` is -3 at the camera, t goes negative, fog = 1 - exp(-0.05 t) goes hugely negative, the colour clamps to black. New: `flat_d = -p.z`, normal toward the camera, shadow and AO faded out as the sheet flattens (they read the folded SDF).
3. Edge-glow wash. Default render, 160 px, t = 6: HEAD meanL 0.731 (flat pale yellow); with the emissive removed 0.523 (thin-film colour and dark creases); new 0.443.
4. Pointer. A pointer at screen-top 0.30, left 0.30: HEAD's hole centroid is at y 0.908 from the top; new flat patch centroid (x 0.370, y 0.362), clipped by the frame corner.
5. Click count as audio. Three clicks older than 3.5 s change 89.4 % of HEAD's pixels (audio_pulse = 1 + 3) and 0.0 % of the new render's.
6. Depth. `1 - t / 15` (near = 1) is now `t / 15`; the app's depth is 0 = near, as the other raymarchers write it.

## Ideas
- 5, crease signals: `pow(0.5 + 0.5 sin(phase), 10)` with `phase = dot(p, (0.62, 0.48, 0.62)) * 13 - 2.4 time + cell hash`, gated by the existing `creaseLine`, palette-coloured, `(1.1 + 0.6 crease) (1 + 0.6 treble)`.
- 6, unfold ring: radius 0.55 age, band `exp(-d^2 / 0.012) exp(-0.7 age)`, `fold_factor *= 1 - 0.95 band`, gold rim `0.6 band` in the emissive. Loop over at most 50 ripples before the march; y is `0.5 - rp.y`.
- 7, washi grain: two `vnoise` scales stretched along the surface tangent (4 x 34 and 9 x 72 per unit), each fading with the pixel footprint (`t / res.y`), `grain = 1 + 1.5 fibre` on the diffuse term.

## Proof (320 px, defaults 5 / 1.5 / 1 / 0.5, audio 0.3 / 0.3 / 0.2, 3 frames, t = 6.2, baseline = HEAD plus the six rescues; % changed by more than 2 % / more than 10 %)
- crease signals 8.8 / 3.8; washi grain 18.9 / 0.3; both 26.5 / 4.1 (1.01x brightness).
- unfold ring (160 px, click at (0.4, 0.4), age 1.0): 68.2 / 58.4. It is the largest effect on purpose; a 16:9 frame shows less of it.
- nan = 0 at t = 600 and 1200 with audio, max sliders (10 / 5 / 2 / 2) with audio 1, all-zero, three live clicks, a parked pointer.

## Cost (SwiftShader, interleaved, 96 px, 3 rounds, vs HEAD)
0.79x at the saved defaults (HEAD always ran 10 folds, new runs the 5 the slider says) and 0.92x with Fold Complexity set to 10. The ideas add no map() calls.

## Proof limits
SwiftShader only, stills; the signals' travel and the ring's spread were not watched. Real-GPU look not checked.

## Open, not changed
- The default look changes: HEAD's wash and its always-10 folds are gone, so the default is a teal thin-film sheet with larger facets. Set Fold Complexity to 10 for HEAD's fold depth.
- The idle pointer parks at the exact centre (0.5, 0.5); it is read as no pointer, so nobody can park the flat patch at exactly the centre.
- `shift = Interference Shift * time * 0.1` multiplies time by a slider (a rate slider): dragging it at a large t whirls the colours. Left as the slider's meaning.
