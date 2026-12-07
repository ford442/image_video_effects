# NOTES f10 — chunk 5: spec-importance-sampled-bokeh, galaxy (galaxy-sim)

All renders: 256², SRC=img, JSON defaults, mouse 0.5,0.5,0, audio 0.3,0.2,0.1 unless stated. Pixel figures are the share > 4/255.
Pointer-step tests use `agents/mr_render_c5f10.mjs`, a gitignored copy of mr_render.mjs whose MPATH is piecewise-linear over
all points (the stock harness only interpolates between the first two).

## spec-importance-sampled-bokeh (band (-83,-82])

**Idea 5 (THE READ): focus-motor slew.**
- Same-texel `textureLoad(dataTextureC, gid, 0)` of the lens state. A = (focus point xy, focal depth, -82 - 0.99·fract(t/8)):
  the band tag and the clock share A.a.
- The focus point eases to the pointer (τ 0.15 s) and the focal depth slews to the depth under it (τ 0.25 s), in real time.
  A pull across a depth edge racks through the scene instead of snapping.
- Invalid (zero / foreign / stale clock / out-of-range) C starts the lens at its target: frame 1 is HEAD.
- A is state, never colour: nothing can smear. writeTexture (ACES display + importance alpha) and depth are unchanged.

**Idea 6: longitudinal-colour bokeh fringing.** The outer zone of each defocused disc tints magenta in front of the focal
plane and green behind it (depth-signed, per-pixel tint scaled per tap by its rim zone). It replaced a first try at onion-ring
bokeh, which the importance normalisation averaged away (0.0% px).

| Check | Result |
|---|---|
| HEAD vs NEW @40 (all of it Idea 6) | 9.4%, meanL 0.658 → 0.658 |
| Read isolated, still pointer | 0.0% (by design) |
| Read isolated, pointer step, 10 frames after, 60 fps step | 92.8% (whole-frame focus still racking) |
| Read isolated, pointer step, 3 frames after, 10 fps step | 27.8% |
| Read isolated, continuous pointer move, 60 fps | 73.1% (lag) |
| Read isolated, 30 frames after a step at 10 fps | 0.0% (settled) |
| N vs N−1 (still pointer) | 0.0% (HEAD 0.0%) |
| Frame 1 vs HEAD | 9.4% (= Idea 6; the read adds 0) |
| SEEDC 1,0,1,1 / in-band stale 0.5,0.5,0.5,-82.3 / 0.5,0.5,0.5,1 at frame 3 | 0.0% vs zero C |
| T0=600, audio 1,1,1, mouse down | no NaN, meanL 0.701 → 0.702 |
| Sliders min → max | 69 / 32 / 100 / 82%, no NaN |
| Timing (paired median, HEAD-copy control in brackets) | 256²: 1.19 (1.05); 384²: 1.24 (1.05) and 1.34 (1.18) on a re-run (box loaded by 10 forks) |

## galaxy (definition galaxy-sim; band (-84,-83])

**Idea 5 (THE READ): star-formation afterglow behind the density wave.**
- Each arm is a density wave; the HII regions it triggers keep glowing H-alpha pink after the crest moves on.
- H = max(armMask, H_prev·exp(-dt/1.2 s)) is held in A.b, in real time; the clock shares A.a with the tag. Only the deficit
  H − armMask glows pink, added in display space after ACES and after the photo composite. Alpha stays trail-free: a first
  version added it before the alpha test, which composited the darker galaxy over the photo.
- Reprojected for the pointer parallax: A.rg stores the centre offset. If it changed by more than half a texel, C is loaded at
  coord + 0.5·(offPrev − offNow)·res (clamped), so the glow moves with the galaxy. A moving pointer leaves no ghost arms (checked).
- A changes from raw fields (density, armDensity, starBright, alpha) to state. Nothing reads it: no registry entry, no chain.
- A per-cell hash modulation drew 16-cell blocks and was removed.

**Idea 6: central stellar bar.** An exp(-(x⁴ + y²)) bar 0.36 × 0.075 that turns with the arm pattern and breathes with it.
Old yellow light, behind the dust lanes. Alone it moves 6.8% px.

| Check | Result |
|---|---|
| HEAD vs NEW @40 | 41.6%, meanL 0.343 → 0.363 |
| Read isolated, 60 fps step (tEnd 0.66) | 10.4%, meanL 0.351 → 0.357 (trail still building, τ 1.2 s) |
| Read isolated, 10 fps step (tEnd 4.0) | 37.5%, meanL 0.348 → 0.363 (soft pink band trailing each arm) |
| Read isolated, moving pointer, 10 fps | 33.8%; the trail follows the moved galaxy |
| N vs N−1 | 24.1% (HEAD 18.4%): the trail turns with the arms, meanL steady |
| Frame 1, read isolated | 0.0% |
| SEEDC magenta / in-band stale 0,0,1,-83.5 / pink 1,0.4,0.6,1 at frame 3 | 0.0% vs zero C |
| T0=600, audio 1,1,1, mouse down | no NaN, meanL 0.343 → 0.374 (bounded; loud bass spins the arms faster, so more trail) |
| Sliders min → max | 54 / 60 / 66 / 32%, no NaN |
| Timing (paired median, control in brackets) | 256²: 1.19 (0.96); 384²: 1.38 (1.05) and 1.52 (1.29) on a re-run. NEW/control ≈ 1.18–1.3 |

## Gates (both files)
Precommit ✅, naga-wasm ✅, dead sliders AUDIT PASS, extrabuffer AUDIT PASS. Each JSON gets one description sentence plus
`temporal`; params are byte-exact.

## Open calls (not fixed)
- galaxy cost: HEAD is very cheap (16 ms per frame), so the one extra fetch plus the bar shows up as 1.2–1.4x on a loaded box.
  Needs a quiet-box re-time; if it is over, cut the bar to a Gaussian or gate the fetch.
- galaxy: silence reverses time (HEAD), which flips the arms' direction, so the trail jumps to the other side. One-off, and it fades.
- galaxy header says "Category: generative", but the definition is artistic (HEAD).
- bokeh: the read is invisible with a still pointer, by design.
- bokeh: HEAD's per-tap hash jitter puts faint stripes inside bright discs; visible in the fringing diff.
