# NOTES — fork E

## gen-vitreous-quantum-lotus-singularity
Kept verbatim: SDF/march/dispersion/rig and all ten earlier ideas; params untouched.
Ideas in the diff:
 - Idea 11 uranium-glass phosphorescence (THE READ): `textureLoad(dataTextureC, pixel, 0).a` decoded as `fract(a)` only when
   8 <= a < 12; E = max(src, 0.9*E_prev), src from the idea-8 `piped` term; green afterglow added on petals.
 - Idea 12 photon-ring reflections: reflected ray's impact parameter about the core vs 1.3·rs → violet arc on petals.
A packing: raw fields — rgb = normal*0.5+0.5 (unchanged), a = 8 + matTag + 0.999*afterglow on hits, 0 in void (was matTag*0.25;
nothing read it). Zero C / foreign C → a < 8 → no history.
Renders (256², 30 f, defaults): HEAD vs NEW 17.6 % px moved (>2/255), meanL 0.238 → 0.253; ablation: glow 17.5 %, ring 10.9 %.
1-frame (zero C) render fine; T0=600 + loud audio + glow 3: no NaN, meanL 0.203. Timing 256/6: 1.10x min (HEAD-copy control 1.09x).
Open call: in-shader `pow(col, 1/2.2)` after ACES is a second gamma encode (§3b); left as is (removing it darkens the look).
Gates: precommit gate ✅, naga-wasm ✅, dead sliders PASS, extrabuffer PASS. JSON: description + `temporal`.

## gen-kimi-nebula (gen_kimi_nebula.wgsl)
Kept verbatim: all header ideas, palette, stars, jets, alpha recipe, params.
Ideas in the diff:
 - Rayleigh-Taylor fingering: `Rs = RsSmooth * (1.08 - 0.32*finger)`, finger = noise on unit direction (seam-free), slow time.
 - Fossil H II recombination afterglow (THE READ): C display RGB (exact textureLoad, clamped 0..1) × (0.965, 0.90, 0.88) per
   frame, `max(display, fossil)` only in gas outside the current bubble and off stars. Display-space mix, gain < 1.
Rescue: midsDrift / trebleDrift were `time * audio` (time already slider-scaled). Proof at T0=600: mids 0.2 → 0.6 moved 73 %
of pixels (42 % >8/255) on HEAD; bounded offsets now: 57 % / 17 %. Silence picture unchanged by the rescue.
A packing: ACES display RGBA (unchanged).
Renders: silence HEAD vs NEW 35 % px moved, meanL 0.588 → 0.587 (fingering). Pointer dragged 0.3 → 0.7: fossil on/off 14.5 %
moved, pink rim traces left behind the moving bubble. 1-frame zero-C fine. Timing 256/6: 0.83x min (control 0.78x) — noise.
Gates: precommit ✅, naga-wasm ✅, dead sliders PASS, extrabuffer PASS. JSON: description appended (temporal already tagged).
