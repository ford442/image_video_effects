# chunk-2 / f1 notes — gen-neon-lotus, gen-quantum-resonance-lattice (2026-12-07)

## gen-neon-lotus
- Idea 10 bead glint wake (C read): exact `textureLoad(dataTextureC, clamp(coord), 0)`; display-space; gated to bright cool water light (bead/pond coverage), held = prev*(0.86,0.89,0.92), lead gate kills wakes brighter than current by >0.35 L. max(display, mix()) so it only adds.
- Idea 11 receptacle thermogenesis: warm gaussian at r=0 scaled by closedness, slow breathe (0.9 rad/s).
- Packing unchanged (ACES display RGBA). No rescues. Params byte-exact.
- NEW vs HEAD (60 fps step, t=4, defaults): 5.4% px>1/255, 3.3% >4/255, meanL 0.129→0.130 (thermogenesis).
- Read alone: 0% at defaults (scene static at 60 fps — correct, no smearing); mouse drag 2.6% px.
- Seeds: zero-C no fade-in; magenta/warm 0 effect; white seed lingers 32.8%→12.9% px at f6 (meanAbs 0.007), converging. OPEN.
- T600 loud: 0.183 = HEAD, no NaN. Timing paired median 0.97 (control 1.00). Sliders 17/40/19/18% px.
- Gates: precommit, naga-wasm, dead-sliders, extrabuffer pass; rg count 1.

## gen-quantum-resonance-lattice
- Idea 9 spontaneous-emission flashes: per-cell hash period 5–9 s, 60 ms rise, exp(-2.2 s) decay, bass-boosted, fogged out past t≈14–30.
- Idea 10 radiative-decay afterglow (C read): hit point looming-reprojected for camera +z by camSpeed/60, exact textureLoad at reprojected pixel; per-channel lag held = prev*(0.86,0.80,0.70) (§12.9 I); brightness + lead gate; display space, max(col, mix()).
- Packing unchanged. No rescues. Params byte-exact.
- NEW vs HEAD: 42.9% px, meanL 0.330→0.369 (flash alone →0.362). Read alone 12.1% px.
- Seeds magenta/white/warm: 40/22/41% f1, ~9% f3, ≤0.5% f6. Zero-C: no fade-in.
- T600 loud: 0.552 vs HEAD 0.495, bounded, no NaN. Timing ~1.08 (noisy at load 30 — coordinator please re-time). Sliders ~99–100%.
- Gates pass; rg count 1; extraBuffer AUDIT PASS.

## Open calls (not fixed, HEAD behaviour)
- Lattice reprojection assumes 60 fps (dz = camSpeed/60); frame-rate-dependent decay in both C reads.
- Inverted depth (near = 1) in both files.
- Lotus wake invisible at defaults (static scene) — visible only under drag/bass/click.
- reports/ restored with git checkout after gates.
