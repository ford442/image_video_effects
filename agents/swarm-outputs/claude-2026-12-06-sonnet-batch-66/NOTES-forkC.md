# NOTES — fork C (chronos-brush-explosion, cursor-aura-explosion)

Harness: `agents/mr_wide_batch66_forkC.mjs` (copy of mr_wide with `MDOWNN` = frames with the button held), 384x224, JSON default
params, `SRC=img` thumbnail scene. Stroke cases: `during` = 30 frames, button held all the way, pointer 0.2 -> 0.6;
`after` = 50 frames, button held for the first 30, pointer 0.2 -> 0.8 (20 frames after release). Scratch: `<S>/c/`.
"diff %" = share of pixels whose rgb moved by more than 6/255 (rgb panel).

## chronos-brush-explosion
KEPT VERBATIM: brush mask and gating, Decay rate, rim thaw, rim prism share, three prism taps, ripple shock block, exact C loads,
`mix(live, frozen, smoothstep(a))`, edge saturation, spectral glow, semantic alpha, depth pass-through, raw freeze RGBA in A.
A PACKING: raw freeze RGBA (rgb frozen photo, a coverage); a may now exceed 1 (freeze depth, cap 4); every reader clamps or
smoothsteps it. ACES on writeTexture only.
IDEAS (findable by `// ── Idea n`):
  - Idea 3 meltwater meniscus: coverage slope (4 exact C loads of `.a`, central difference) offsets the frozen AND live taps, scaled by
    Prism Strength (`prismStrength * 0.024`, height-unit slope, aspect-corrected). §12.2D surface tension row (6 files). Off-vs-on:
    2.4 % (`during`) / 1.5 % (`after`) of pixels: lines along the stroke border (it is subtle; the first coefficient 0.0105 was half this).
  - Idea 4 freeze depth under dwell: `coverNow + soft^2 * 0.12 * (4 - coverNow)`. §12.2C dwell pressure row (13 files). Held click
    (stationary, 40 frames) then release, decay 0.5: coverage at the centre HEAD 0.94 -> 0.24 after 12 frames; new 2.78 -> 1.50 after
    12 frames, 0.72 after 24 (HEAD 0.09). Off-vs-on in the moving stroke: 5.95 % / 3.95 % of pixels. Slow strokes taper, flicks stay thin.
RESCUES (proofs in BRIEFS-forkC.md P1-P4):
  R1 aspect skew of `prismDisplace`; R2 premultiplied rim (stored rgb 0.86-0.97 of live where a < 0.9); R3 texel-centre uv;
  R4 dead R/B channel from frozen taps outside the stroke (20-25 % of the tail on HEAD).
DEFAULT PICTURE: HEAD vs new at defaults, stroke `during` 18.1 % of pixels, `after` 14.9 %; meanL 0.426 -> 0.427 / 0.428 -> 0.424;
  no stroke (mouse up, nothing frozen) 11.1 % (texel centre alone), meanL 0.429 -> 0.426. nan 0 in every run, T0=600 stable.
SLIDERS (stroke `after`, min / max vs default, diff %): Brush Size 6.5 / 12.2, Decay 5.8 / 5.8, Prism Strength 5.4 / 4.5,
  Dispersion 5.0 / 4.0 (all live; one small stroke occupies a small part of the frame). Dead-slider audit PASS.
TIMING: the box was loaded by three other forks; HEAD-vs-HEAD-copy control read 0.69 (min) / 0.84 (p25), so the ratios are noise:
  new vs HEAD min 0.64, p25 1.38, paired median 1.17 (button held, 256 px). Cost added: 4 C loads and a few ALU ops. Coordinator to re-time.
GATES: wgsl_precommit_gate 1/1, verify-naga-wasm pass, audit_dead_sliders PASS, audit:extrabuffer PASS (0 violations).
OPEN CALLS: (a) R4 + R1 + R2 change the stroke look a lot: the dark blue/green pockets are gone and the band reads as a violet prism;
  (b) the frozen/live difference is invisible on a static still (frozen == live); only the prism and the two new ideas show there.

## cursor-aura-explosion
KEPT VERBATIM: breathing radius, mask, limb dispersion, three taps, ripple block, edge high-pass, mix/saturation, cosine-palette ring,
core spends the photo + violet glow, alpha structure, depth pass-through, A = ACES display RGBA (C unread).
IDEAS:
  - Idea 3 secondary bow with Alexander's dark band: ring at 1.24 R, reversed hue order, `intensity * 0.7`; photo darkened by
    `0.30 * mix(0.4, 1, intensity)` between the bows. Domain-native (rainbow optics), no §12.2 claim. Off-vs-on: 4.1 % of pixels.
  - Idea 4 sundogs: white core on the ring at the two horizontal points, tail outward, red -> blue-white, width widening with distance.
    Domain-native (ice-halo parhelia), no §12.2 claim. Off-vs-on: 7.7 % of pixels. Both gated off as Radius reaches 0.
RESCUES: R1 aspect skew of `prismDisplace` (HEAD: offset at 30/150/210/330 degrees around the ring was RADIAL (370, 216) px instead of
  tangential; |R-B| 371.7-428.4 px, 1.15x spread; square frame isotropic); R3 texel centre.
DEFAULT PICTURE: HEAD vs new 28.0 % of pixels at 384x224 with the first (weaker) sundog values, 32.4 % final; 34.6 % at 224x224;
  meanL 0.436 -> 0.440 (wide), 0.444 -> 0.450 (square). Rescue-only (aspect + texel centre, no ideas) vs HEAD: 23.2 % (wide).
  ideas on vs rescue-only: 11.4 %. nan 0, T0=600 stable.
SLIDERS (default vs min / max, diff %): Radius 24.3 / 65.1, Intensity 23.9 / 23.5, Prism Strength 14.9 / 12.2, Dispersion 14.2 / 10.6.
TIMING: new vs HEAD min 0.94, p25 1.03, paired median 1.03 (256 px); control (HEAD vs copy) 0.96 / 0.81 / 0.67, i.e. noise. Cost added: a few exp/smoothstep.
GATES: wgsl_precommit_gate 1/1, verify-naga-wasm pass, audit_dead_sliders PASS, audit:extrabuffer PASS.
OPEN CALLS: the prism deflection is `k / dist` with k up to 0.12 x 3 = 0.36: at the default ring the R and B taps come from about half a
  frame away (|R-B| about 370 px at 384 wide), so the interior is a channel scramble, not a small chromatic shift. That is HEAD's
  scale; I left it. A smaller `k` (or a cap on the deflection) would be the fix if the intended look is a fringe.
OUTSIDE SCOPE, not changed: the ripple shock `dir` is a corrected-space direction added as a uv offset (a mild skew) in both files.

## Formula names (for COORDINATOR_REVIEW)
chronos: meltwater meniscus (§12.2D surface tension), freeze depth under dwell (§12.2C dwell pressure). aura: secondary bow + Alexander's
band (domain-native), sundogs (domain-native). No §12.2 row on both files; no saturated row used.
