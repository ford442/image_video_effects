# NOTES — chunk 9, fork f9 (kaleido-portal-interactive, digital-waves)

Harness: stock `agents/mr_render.mjs`, SRC=img, 256², defaults from chunk9-defs, mouse 0.5,0.5, audio 0.3,0.2,0.1. Moving pointer MPATH [[0.25,0.35],[0.75,0.65]] (fast) and [[0.4,0.45],[0.6,0.55]] (slow). Read alone = NEW vs NEW with NOFB=1.

## kaleido-portal-interactive
- rg `textureLoad(dataTextureC`: 1. A packing: (held lip glow, clock, 0, -160.5).
- HEAD vs NEW still: 28.0 % / 21.8 % px (>1/255 / >4/255), meanAbs 0.0088, meanL 0.528 → 0.520 — all throat shading (read alone still: 0.0 %).
- Read alone: fast drag 60 fps step 48.0 % / 31.3 %, meanAbs 0.021, meanL +0.020; slow drag 60 fps 21.3 % / 14.6 %, meanAbs 0.008; 10 fps step 5.6 % / 2.8 %. First version (τ 0.2 s, gain 0.5) washed a broad band near-white (68 %, meanL +0.073); trimmed to τ 0.1 s, gain 0.3.
- Frame N vs N−1: NEW 12.3 % / 0.4 % vs HEAD 12.2 % / 0.6 % (HEAD's rotation). Frame 1 vs HEAD = throat only.
- Seeds at frame 3 (vs unseeded): 1,0,1,1 / warm / -160.5 own band / -161.5 / -159.5 all 0.0 %. One early -159.5 run read 52.6 %; it did not reproduce on two re-runs (0.0 %) — treat as a harness glitch.
- Determinism: two NEW runs with a moving pointer 0.0 %.
- T0=600, loud 1,1,1, pressed moving pointer: no NaN, meanL 0.433 (HEAD 0.439).
- Sliders min→max: 90.4 / 30.5 / 28.8 / 82.9 % px.
- Timing (load ~20, noisy): 1.10 at 256² (copy control 1.17), 1.18 at 384² (control 0.95).
- Open calls: spring / spin state in extraBuffer[133..139] is zeroed every frame (spring never glides, click spin snaps back) — dead, deterministic, not fixed. The read is pointer-only.

## digital-waves
- rg `textureLoad(dataTextureC`: 3 (spring pos, spring vel, per-texel crest). A packing: texel (0,0) = (spring pos, clock, -161.5); (1,0) = (spring vel, clock, -161.5); others (held crest, clock, 0, -161.5).
- RESCUE proof: two identical HEAD runs with a moving pointer differ on 0.5 % px (the interaction zone); two NEW runs 0.0 %.
- HEAD vs NEW still: 17.5 % / 7.7 % px, meanAbs 0.0024, meanL 0.442 → 0.444; read alone still 16.7 % / 7.0 % (the phosphor afterglow behind the always-moving crests). Moving pointer 60 fps: read alone 28.7 % / 16.1 % (afterglow + bow wake); 10 fps step 19.1 % / 9.7 %, no stepped copies (crest band ≫ per-step travel).
- Frame N vs N−1: NEW 95.8 % vs HEAD 95.6 % (HEAD animates every frame). Frame 1 vs HEAD 0.0 %.
- Seeds at frame 3: magenta, warm, -160.5, -159.5: 0.0 %. A seed in its own band (-161.5) is accepted as own state (6.4 % at frame 3; the spring glides from the seeded position and the held crest decays); only this shader writes that band.
- T0=600, loud, pressed moving pointer: no NaN, meanL 0.472 (HEAD 0.469).
- Sliders: 100 / 98.8 / 98.4 / 99.8 % px.
- Timing (noisy): 1.21 at 256² (control 0.99), 1.29 at 384² (control 1.08).
- Open calls: none new beyond the rescue.

Gates (both): precommit PASS, naga-wasm PASS, dead sliders AUDIT PASS, extraBuffer AUDIT PASS.
