# NOTES — fork B (spatio-temporal-3d-conv, hyb-chromatic-circuit). SwiftShader only; no real-GPU or visual-QA claim.
Harness copies: `agents/mr_hist_forkB.mjs` (engine `repeat` u_sampler; env LAMP, LAMPOFF, NOISE, DUMP/RAWDIR), `agents/mr_wide_forkB.mjs`.

## spatio-temporal-3d-conv
Changes: ACES on display RGB + exact per-tap inverse (user request); idea 5 overdrive limiter (§12.2A anti-halo, sharpen mode);
idea 6 light painting (motion blur, domain-native); rescues R1, R2; kernel weights computed once (value-identical).
A packing: ACES display RGBA = writeTexture; ring = own display output, decoded on read. Params byte-exact. `upgraded-rgba` restored.

ACES regrade: 1.0→0.80, 0.5→0.62, 0.05→0.044. meanL (128², frame 39, audio .3/.2/.1) HEAD→new-without-ideas:
NR .2954→.4154, MB .3126→.4384, sharpen .2891→.4051.
Invariant |new(ideas+R2 off) − ACES(HEAD+R1)|, max rgb over moving frames: D=8 NR 1.7e-5, MB 1.9e-7, sharpen 7.9e-5 (alpha ≤1.3e-6);
D=1 ≤1.8e-7; D=4 ≤2.7e-5. Static 200 frames: NR 6.6e-6, MB 2.0e-7, sharpen 6.5e-4 (p99.9 6.4e-5), meanL flat (.4569/.4586/.4545).
(D=4 and static-200 ran before the kernel-once and idea-6 edits, neither of which changes the ideas-off output; D=8, D=1 re-run on the
final file.) The reference is HEAD+R1 because HEAD's edge ring wraps: against raw HEAD the border differs by up to .073.

Rescues, proved on HEAD:
- R1 `repeat` sampler + clamp to [0,1] blended opposite edges: static 60 frames, HEAD repeat vs clamp sampler, border ring mean .040 /
  max .071, two texels in .0004. Fixed by half-texel clamp.
- R2 NR normalised a near-zero weight sum to full trust: at Strength 1 the period-4 blinker latched dark with ghost streaks (seen in
  render). Gate saturate(2·accumW). Default NR with noise .12: changes 4.2 % px (max .182); error vs a clean reference there .029→.007.
  This DOES change the default picture (on top of ACES).

Ideas, % px moved by disabling each (256², moving fixture unless said):
- 5 overdrive limiter: 14.0 % >2/255 (4.9 % >.05, max .37); static .28 % (max .047).
- 6 light painting: moving 5.2 % (max .04); moving lamp 10.0 % (5.3 % >.05, max .18); loud audio 6.8 % (max .16); static .09 % (max .013).
  At Strength 1 + bass 1, lamp removed at frame 24: it fades slowly, max difference .41 at f28 → .25 at f69 (95 % trail weight).
- NEITHER IDEA SHOWS IN THE DEFAULT MODE (Mode 0, denoise). An NR idea (motion-gated spatial fallback) was tried and dropped: faint,
  and it increased error against a clean reference. A rear-curtain flash was tried and dropped (speckle).

vs HEAD: ~100 % of px (ACES); meanL (256², frame 29) .314→.431 NR, .322→.446 MB, .315→.427 sharpen.
Sliders (128², 0→1, % px >2/255) NR p1 23 / p2 2.9 / p4 9.0 (HEAD 29 / 6.8 / 15); noisy static NR p2 2.1, p4 20 (HEAD 3.2, 25) — less
reach because part of HEAD's swing was the R2 latch. MB p1 50 / p2 23 / p4 89. Sharpen 18 / 16 / 16. Mode 0→1: 16. (MB sweep ran
before the final idea-6 edit.) NaN 0 at extremes (MB at strength 1 starts translucent, meanA .32 at frame 23, alpha maths unchanged).
Timing (mr_ab_hist 256², interleaved, HEAD-copy control .95–1.16): ≈1.3× HEAD — AT the cap; single-round ratios 1.2–1.7. Cause: the
required per-tap decode (a variant without it ran 1.05–1.17×). Inverse rewritten in a cheaper exact form (float32 error 1.8e-5).
Unverified: a downstream slot's output in the ring would be decoded as if it were ACES (engine copies the FINAL frame).

## hyb-chromatic-circuit (revision 2, after coordinator review of the renders; supersedes the first circuit numbers)
Ideas (domain-native, no §12.2 row): 3 directed nets; 4 ground pour under solder mask; 5 series AC-coupling chip capacitors.
Revision: idea 4's per-cell moat + hatch (read as hex blocks / mesh, muddied the photo) replaced by a distance field to the real
copper (own traces, six neighbour-ring traces, populated pads), clearance .31 lattice units, flat green cast + thin lip. Idea 5's
black-bodied resistor (read as dirt at 1x) replaced by a tan capacitor with silver end caps, fillet, lit shoulder and contact
shadow, squared to the trace in pixels; selector now fract(sum²·29.7) <= .12.
Looked at HEAD vs new at 1x and 3x, defaults and loud audio; pour shape also checked as an amplified (new − pour off) image, and
Density 0 / 1. No hex-cell outline from the pour. Loud frames still show hex-shaped tint steps: HEAD's per-cell chroma offset and
glow hue (visible on the HEAD side too).
Pour contrast vs first version (defaults): mean |diff| on touched px .071 → .036, std of luma diff .021 → .011, px >.05 24.4 → 2.4 %.
It reaches more pixels (30 → 43 %) because it now runs up to the nets instead of filling only empty cells.
Field continuity (GPU readback, Trace Width .4 and 1): 0 steps larger than the pixel pitch among values < .40.
Chip placement (numpy): share .12; next collinear chip given a chip .09–.13; runs of three .0008–.0022 (independent ≈.0017). The
linear selector had .0039 on the 60° diagonal.
Own footprint at defaults (768×432, t=4 / 17, % px >2/255): idea 3 11.7 / 13.0; idea 4 42.6 / 42.6 (max .089); idea 5 1.8 / 1.8
(max .77).
Rescues, proved on HEAD:
- R1 upward neighbour ids floored into the row below → half traces: GPU trace-mask readback 25 of 317 drawn edges one-sided → 0 of 297.
  Changes which traces exist (26.6 % px >.05 against the same file without the fix).
- R2 packet clock = absolute time × live treble: t=100, treble .10→.11 moved 19.4 % px → 0.00 %. Treble now stretches the packet.
- R3 offset taps wrapped on the `repeat` sampler: repeat vs clamp, 57.6 % of the 3-px border band differed → 0.
Net checks: numpy float32, 12 902 nets consistent from both ends; GPU 297 edges, 0 with both ends in the same role (run before
revision 2; the direction code is unchanged).
Packet steps across trace midpoints 4.6 % → 0.7 % (inspected remainder = comet peak between samples).
A packing: ACES display RGBA (unchanged, C unread). Params byte-exact.
vs HEAD: defaults 77.5 % px (29.4 % >.05, was 48 %), meanL .510→.500; loud audio/other sliders 82.3 %, .514→.507.
Sliders 0→1: p1 95.5, p2 65.7, p3 77.3, p4 98.5 %. Extremes finite, no blank/saturated frame.
Timing (mr_ab 512², 6 rounds, HEAD-copy control .91–1.05): ≈1.3× HEAD, AT the cap: pooled min 1.28, per-round medians of min /
p25 / paired 1.31 / 1.29 / 1.33 (single rounds 1.20–1.47). To pay for the pour, its trace distance sits outside the loop and the
chip shadow is computed in the chip's own frame.
HEAD's stretched hex lattice and shared A/B cell ids are left as they were.

Gates (both): wgsl precommit PASS, naga-wasm PASS, dead sliders 0 new, audit:extrabuffer PASS.
