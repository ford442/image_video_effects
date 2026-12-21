# Pointer-orientation probe: calibration

Output of `node scripts/pointer-orientation-probe.mjs --calibrate --gpu=node` on 2026-12-20, the first pass of
the generative pointer-flip work. The rule it checks is
[Pointer and ripple orientation](../docs/BINDING_CONTRACT.md#pointer-and-ripple-orientation); the cases are in
[`scripts/fixtures/pointer_orientation/calibration.json`](../scripts/fixtures/pointer_orientation/calibration.json).

**Result: 16 of 16 expectations met.** Every known-bad parent reads `mirrored` and every fixed version reads
`correct`, for the pointer and, where the shader reads `u.ripples`, for a click. The two automata that read no
ripples read `no local response` for the click, as expected.

- **Renderer.** This run used Dawn (the `webgpu` npm package) on mesa lavapipe, because the cloud machine that
  made it cannot download Playwright's Chromium. The default `--gpu=swiftshader` runs the same render function
  (`scripts/lib/minirenderCore.mjs`) inside SwiftShader Chromium, as `shader-minirender.mjs` does; re-run
  `npm run probe:pointer:calibrate` there to confirm.
- **Weak verdicts.** The dipole parent's pointer and both crystal-lattice versions' pointers move the whole
  frame (a field source, a growth attractor), so neither disc stands out; they pass on the lean of both probes
  plus the row-centroid shift. `--t0=0` turns crystal-lattice into `no local response`.
- **Robustness.** The same 16 pass at `--size=96 --frames=12` and `--size=192 --frames=24`.
- **Negative controls.** Seven `gen-*` files that read neither the pointer nor `u.ripples`
  (bioluminescent-reaction-diffusion, cyber-terminal, hyperbolic-tree, klein-bottle-walk, strange-field-flow,
  string-theory-structure, temporal-motion-smear) all read `no local response` for both.
- **Known false `mirrored`.** `gen-glass-origami-flock` reads `mirrored` though its code is right: a pressed
  pointer scatters the cranes, and they flee to the far side. Its file has a flip-like line, which is why the
  report counts them; a `mirrored` verdict on such a file needs a code read before anyone changes it.

Parent and fixed commits: 2a07eb13 → 2df6f0da (dipole), 314b6399 (field lines), 3a45ac00 (soap film);
774fe18b → 98f7c3d2 (#1904, four cellular automata). `synthetic-*` are two 20-line fixtures that draw a dot at
the pointer and a ring per click, raw and through `_gen_pointer.wgsl`.

| Shader | Pointer | Ripple | Flip-like lines | Probes (share = correct disc / both discs; loc = disc vs rest of frame; v = row centroid) |
|---|---|---|---|---|
| synthetic-dot-and-ring @ parent synthetic-raw.wgsl (expect pointer mirrored, ripple mirrored: pass) | mirrored | mirrored | 0 | pointer: top mirrored (share 0, loc 420781.41, v 0.2); bottom mirrored (share 0, loc 420781.41, v 0.8)<br>ripple: top mirrored (share 0, loc 200495.23, v 0.2); bottom mirrored (share 0, loc 200495.23, v 0.8) |
| synthetic-dot-and-ring @ fixed synthetic-helper.wgsl (expect pointer correct, ripple correct: pass) | correct | correct | 5 | pointer: top correct (share 1, loc 420781.41, v 0.8); bottom correct (share 1, loc 420781.41, v 0.2)<br>ripple: top correct (share 1, loc 200495.23, v 0.8); bottom correct (share 1, loc 200495.23, v 0.2) |
| gen-magnetic-dipole-field @ parent 2a07eb13 (expect pointer mirrored, ripple mirrored: pass) | mirrored (weak) | mirrored | 0 | pointer: top global (share 0.322, loc 1.44, v 0.4246); bottom global (share 0.1985, loc 1.69, v 0.6097)<br>ripple: top mirrored (share 0, loc 88.86, v 0.2089); bottom mirrored (share 0, loc 64.18, v 0.8439) |
| gen-magnetic-dipole-field @ fixed 2df6f0da (expect pointer correct, ripple correct: pass) | correct | correct | 2 | pointer: top correct (share 0.9185, loc 2.92, v 0.6935); bottom correct (share 0.9096, loc 2.97, v 0.3179)<br>ripple: top correct (share 1, loc 47.11, v 0.812); bottom correct (share 1, loc 56.96, v 0.2028) |
| gen-magnetic-field-lines @ parent 2a07eb13 (expect pointer mirrored, ripple mirrored: pass) | mirrored | mirrored | 0 | pointer: top mirrored (share 0.0641, loc 9.6, v 0.251); bottom mirrored (share 0.0713, loc 8.02, v 0.7493)<br>ripple: top mirrored (share 0, loc 764.37, v 0.1829); bottom mirrored (share 0, loc 902.46, v 0.8257) |
| gen-magnetic-field-lines @ fixed 314b6399 (expect pointer correct, ripple correct: pass) | correct | correct | 2 | pointer: top correct (share 0.9301, loc 8.3, v 0.7501); bottom correct (share 0.9359, loc 9.64, v 0.251)<br>ripple: top correct (share 1, loc 918.44, v 0.8267); bottom correct (share 1, loc 759.94, v 0.1829) |
| gen-minimal-surface-soap-iridescence @ parent 2a07eb13 (expect pointer mirrored, ripple mirrored: pass) | mirrored | mirrored | 1 | pointer: top mirrored (share 0.0279, loc 2.31, v 0.3213); bottom mirrored (share 0.0007, loc 7.59, v 0.7473)<br>ripple: top mirrored (share 0, loc 17753.78, v 0.1993); bottom mirrored (share 0, loc 10219.78, v 0.8002) |
| gen-minimal-surface-soap-iridescence @ fixed 3a45ac00 (expect pointer correct, ripple correct: pass) | correct | correct | 4 | pointer: top correct (share 0.9993, loc 7.72, v 0.7643); bottom correct (share 0.9722, loc 2.51, v 0.3086)<br>ripple: top correct (share 1, loc 25924.73, v 0.7985); bottom correct (share 1, loc 13370.39, v 0.2005) |
| gen-cellular-automata-tapestry @ parent 774fe18b (expect pointer mirrored, ripple no local response: pass) | mirrored | no local response | 0 | pointer: top mirrored (share 0, loc 67632.5, v 0.2053); bottom mirrored (share 0, loc 67301.08, v 0.8022)<br>ripple: top no response (share 0.5, loc 0, v -); bottom no response (share 0.5, loc 0, v -) |
| gen-cellular-automata-tapestry @ fixed 98f7c3d2 (expect pointer correct, ripple no local response: pass) | correct | no local response | 1 | pointer: top correct (share 1, loc 67301.08, v 0.8022); bottom correct (share 1, loc 67632.5, v 0.2053)<br>ripple: top no response (share 0.5, loc 0, v -); bottom no response (share 0.5, loc 0, v -) |
| gen-conway-game-of-life @ parent 774fe18b (expect pointer mirrored, ripple no local response: pass) | mirrored | no local response | 2 | pointer: top mirrored (share 0, loc 28712.55, v 0.2022); bottom mirrored (share 0, loc 31834.79, v 0.8032)<br>ripple: top no response (share 0.5, loc 0, v -); bottom no response (share 0.5, loc 0, v -) |
| gen-conway-game-of-life @ fixed 98f7c3d2 (expect pointer correct, ripple no local response: pass) | correct | no local response | 3 | pointer: top correct (share 1, loc 19615.66, v 0.8017); bottom correct (share 1, loc 17887.86, v 0.1966)<br>ripple: top no response (share 0.5, loc 0, v -); bottom no response (share 0.5, loc 0, v -) |
| gen-crystal-lattice-growth @ parent 774fe18b (expect pointer mirrored, ripple mirrored: pass) | mirrored (weak) | mirrored | 0 | pointer: top global (share 0.2586, loc 1.15, v 0.4207); bottom global (share 0.3182, loc 1.44, v 0.5594)<br>ripple: top mirrored (share 0, loc 17391.61, v 0.203); bottom mirrored (share 0, loc 18842.61, v 0.7985) |
| gen-crystal-lattice-growth @ fixed 98f7c3d2 (expect pointer correct, ripple correct: pass) | correct (weak) | correct | 2 | pointer: top global (share 0.6893, loc 1.42, v 0.5611); bottom global (share 0.7458, loc 1.13, v 0.4192)<br>ripple: top correct (share 1, loc 19667.46, v 0.7978); bottom correct (share 1, loc 18252.23, v 0.2018) |
| gen-multi-scale-evolutionary-cellular-gardens @ parent 774fe18b (expect pointer mirrored, ripple mirrored: pass) | mirrored | mirrored | 0 | pointer: top mirrored (share 0, loc 15235.68, v 0.2059); bottom mirrored (share 0, loc 4695.48, v 0.7961)<br>ripple: top mirrored (share 0, loc 141860.75, v 0.2046); bottom mirrored (share 0, loc 137481.51, v 0.7946) |
| gen-multi-scale-evolutionary-cellular-gardens @ fixed 98f7c3d2 (expect pointer correct, ripple correct: pass) | correct | correct | 2 | pointer: top correct (share 1, loc 6573.08, v 0.7962); bottom correct (share 1, loc 21194.25, v 0.2058)<br>ripple: top correct (share 1, loc 156683.23, v 0.7958); bottom correct (share 1, loc 169195.58, v 0.2046) |
