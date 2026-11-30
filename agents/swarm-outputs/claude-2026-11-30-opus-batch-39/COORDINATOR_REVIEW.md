# opus/batch-39 — coordinator review (2026-11-30)

Theme: multipass families + missing mouse code. 11 IDs, families kept together.
Four forks (A tone-histogram pair + analog-film-degrade, B spectrogram pair + green-tracer,
C rd-on-video pass2/3 + hyperbolic-dreamweaver, D vortex pair). Cards in BRIEFS.md, details in NOTES.md.

## Engine fact that shaped the review (verified in src)

A Tier B chain (`multipass.nextShader`) runs **inside one slot** (`framePlan.ts` `compileChain`):
every step reads the slot's input as `readTexture`, `dataTextureC` is the *previous frame's* A
(no copy between steps), the last step's `writeTexture` wins, and every step sees the slot's
params. So "pass 2 reads pass 1" means one frame of latency through C. That is fine for the
spectrogram and vortex pairs (pass 2 never writes A).

## Per file

| ID | Verdict | Ideas pointable in WGSL | Pointer | Notes |
|---|---|---|---|---|
| tone-histogram | PASS | held dodge/burn toward the spot meter (range-weighted feather); soft-clipped stretch | yes (press) | off-canvas (-1,-1) meter rescue |
| tone-histogram-apply | PASS (edited) | tap-and-hold spot metering (integer-weighted histogram); grey-world tap-to-WB | yes (press) | Coordinator: WB was 25% when released → made **press-only** so the released grade is HEAD. Raw stats A packing kept. |
| spectrogram-displace-pass1 | PASS (edited) | zoom-FFT lens; harmonic cursor comb; click impulse column | yes | Coordinator: comb was 30% on hover (default mouse is mid-screen) → **press-only**. |
| spectrogram-displace-pass2 | PASS | band solo on press; zoom-aware bin ticks (shared `analysisY`) | yes | still no A write |
| green-tracer | PASS | light pen (held); storage-mode click freeze relaxing over 4 s | yes | JSON claimed mouse-driven before; now true |
| rd-on-video-pass2 | PASS, see open call 1 | young-growth tint from C.a; counter-stain objective (held) | yes (press) | **dead in app** (pre-existing) |
| rd-on-video-pass3 | PASS | microscope objective (held, field stop); agar sheen (+2 exact loads) | yes (press) | sheen cost not timed |
| vortex-pass1 | PASS | held fifth counter-rotating core; cursor pairing jet; semi-Lagrangian memory | yes (press) | memory change alters idle picture slightly |
| vortex-pass2 | PASS | dye needle from held pointer (4-step back-trace); warm/cool spin-sign hue split | yes (press) | hue split is always on (small default change) |
| hyperbolic-dreamweaver | PASS (edited) | Möbius drag to pointer; geodesic ripple fronts at constant hyperbolic speed | yes (hover) | Coordinator: off-canvas pointer (-1,-1) would clamp to |a|=0.85 and pin the disk to a corner whenever the mouse left the canvas → `a = 0` off-canvas. |
| analog-film-degrade | PASS | stalled-gate burn-through (held, sqrt growth, char/blister ring, lamp hole); 24 fps lamp flicker riding Fade | yes (press) | texel-centre rescue; flicker changes default look |

No spring / ripple / IQ overlay shared across files. Saved params byte-exact in all 11 JSONs.

## Open calls for the user

1. **rd-on-video-pass2 never reaches the screen** (pre-existing): pass 3's writeTexture
   overwrites it and A→C overwrites its B. Options: port pass 2's palette into pass 3,
   point pass 1's `nextShader` at pass 3, or convert the family to a Tier C graph.
   Also, pass 2/3 run with pass 1's sliders in the chain. Not fixed here.
2. **Default-look changes kept:** vortex-pass2 spin hue split, vortex-pass1 upstream memory,
   analog-film-degrade lamp flicker, rd-on-video-pass2 young-growth tint, rd-on-video-pass3 sheen.
3. **Hover drag** on hyperbolic-dreamweaver (the JSON always promised "mouse centers the dream").
4. analog-film-degrade burn age comes from the newest ripple, which the app only adds in
   interactive modes; otherwise the burn is a fixed mid-size under the cursor.
5. No SwiftShader cost timing or real-GPU visual QA was done.
