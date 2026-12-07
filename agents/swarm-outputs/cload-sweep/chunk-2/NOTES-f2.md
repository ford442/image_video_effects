# NOTES — fork f2 (opus/cload-sweep-2)

## hyb-chromatic-circuit (image)
- Idea 8 (THE READ): an RC discharge tail behind each packet. The line charge is a scalar kept in A.a = −charge − 1e-4.
  - Exact same-pixel `textureLoad(dataTextureC, coord, 0)`. C.a < 0 is own history; anything else is 0.
  - Update: charge = max(packet, 0.975·prev)·onCopper. The tail (charge − packet) is added in the net colour, before ACES, only on copper and outside drill holes.
  - Deviation from the brief: the display-space luma-excess version moved 0 % px. Packets crawl, so their per-frame luma drop (≤0.023) sits under any visible ×k decay, and ACES compresses the bump. So the state moved to a pre-ACES scalar.
- Idea 9: thermal-relief spokes. About one ground via in three gets four 45° spokes across the clearance into the pour. They are masked off traces, the annulus and the hole.
- Results:
  - Read alone (NEW vs NOFB, 60 fps step, 90 fr): 3.9 % px >4/255 at defaults, 4.5 % at grid 0.1.
  - HEAD vs NEW: 9.8 % px; meanL 0.555 → 0.559.
  - Drill holes are unchanged (diff map is zero there).
- Zero C and magenta seed: 0.0 % px vs zero C. An own-range seed (a = −0.9): 11.7 % px for one frame, then a 0.975 decay.
- T600, loud 1,1,1, pointer down: meanL 0.565, no NaN. Sliders all-0 / all-1: meanL 0.504 / 0.632.
- Timing at 256², SRC=img: NEW 1.36 vs control copy 1.40 (ratio(min)). Same as HEAD.
- A.a now differs from the writeTexture alpha (A.rgb is identical). No chain consumer reads it.

## gen-chrono-kinetic-fractal-engine (generative)
- Idea 9 (THE READ): pallet-strike afterglow. The strike heat is a scalar in A.a = −heat − 1e-4.
  - Exact same-pixel C read. Update: heat = max(escapement_glow, 0.9·prev).
  - The ember (heat − strikeNow) cools from amber to dull red and is added before ACES.
  - Deviation from the brief (warm display-colour hold): changed for the same reason as the circuit, and it also cannot hold foreign warm pictures.
- Idea 10: perlage graining. Two staggered grids of circular brushing on the last gear layer's local xz (object-locked). It modulates `diff` by ±16 %.
- Results (T0=5, 60 fps step, 40 fr):
  - Read alone: 2.2 % px >4/255.
  - HEAD vs NEW: 24.4 % px (mostly perlage); meanL 0.542 → 0.543.
- Zero C and magenta seed: 0.0 % px. An own-range seed (−0.9) lights the whole frame for one frame, then a 0.9 decay of about 0.4 s.
- T600, loud, pointer down: meanL 0.388, no NaN. Sliders 0 / 1: meanL 0.393 / 0.577.
- Timing at 128²: NEW 1.27 vs control copy 1.27 (ratio(min)).

## Gates
- wgsl_precommit 2/2 and naga-wasm 2/2 valid; dead-sliders PASS; extrabuffer PASS.
- Note: the gate scripts rewrote `reports/*.json|md` in the shared checkout. f2 did not edit them by hand; the coordinator should restore them.

## Open calls (not fixed)
- Both decays are per frame, so they depend on frame rate.
- chrono depth is inverted (near = 1).
- chrono `t = time * Kinetic Speed` makes a time×slider jump.
- chrono HEAD camera-inside-geometry flat-pink pop at t≈3.9–4.05 s.
- Both shaders: A.a ≠ writeTexture alpha (negative-alpha history).
