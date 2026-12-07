# NOTES — fork f4 (opus/cload-sweep-1)

## gen-astral-plasma-accretion-forge
Kept verbatim: all 9 header ideas, geodesic march, params roles, A packing (ACES display RGBA), depth (near = 1).
In the diff:
- Idea 10 orbital cooling tails (THE READ): unbent view ray ∩ disk plane → point turned back along the orbit by
  Ω(r)·(0.004 + 0.012·spin)·window(r) (Ω ∝ r^-1.5, same law as Idea 2) → reprojected with the camera basis (cam_rot captured
  in both mouse branches) → exact clamped textureLoad(dataTextureC). Rays missing the plane read C in place. Display space:
  held = C·(0.92, 0.72, 0.52) (reddens as it cools) × gates: luma 0.03..0.15, blackbody order R ≥ G ≥ B (drops foreign/
  magenta/grey history at once), off photon ring, off shadow, on disk coverage. out = max(now, held).
  First versions: luma gate 0.12..0.35 + coverage 0.25 → only 0.2 % visible; a "warm (R > B)" gate let a magenta seed latch
  ~0.5 s (R decays slower than B) → replaced by the blackbody-order gate.
- Idea 11 ISCO hot-spot: Gaussian spot at r = 1.0 on the bent ray's midplane crossing (same block as Idea 9, so it is lensed),
  Keplerian-ish phase time·(0.35 + 1.2·spin), quasi-periodic breathing (two incommensurate sines, ~7 s), bass lifts it.
  r = 1.12 was hidden inside the torus; r = 1.0, gain 6 reads as a warm-white knot with a red tail.
Renders 256²: harness 40 fr / 4 s: HEAD→NEW 1.4 % px (>1/255), meanL 0.061 → 0.062. 60 fps-equivalent (60 fr / 1 s, T0 = 3):
hot spot alone 0.7 %, tails alone 0.6 %, total 1.2 % — honest but small (disk is dim at defaults; app gamma brightens it).
Frame N vs N-1: 19.7 % px (disk motion), no strobe. Zero C (1 frame): normal picture. SEEDC magenta: 0.0 % at frame 1.
SEEDC warm orange (0.8, 0.5, 0.3 — passes the blackbody gate): 10 % px at frame 6, 0.8 % at frame 12 (fades in ~0.2 s,
only over the disk). T0 = 600 + audio 1,1,1: meanL 0.202 vs HEAD 0.199; all sliders at max, 60 frames: 0.284 vs 0.283 —
no runaway, nan 0. Slider sweeps: 24 / 26 / 99.9 / 100 % px.
Timing (256², 14×4, interleaved): paired median 1.16 (min 1.13, p25 1.15), HEAD-copy control 0.98.
Gates: precommit 1/1, naga-wasm 1/1, dead sliders 0, extraBuffer new violations 0. rg C-load count 1.
JSON: description sentence + "temporal".

## gen-stellar-plasma-ouroboros
Kept verbatim: all 8 header ideas, march, palettes, params roles, A packing, depth.
In the diff:
- Idea 9 annealing-glass afterglow (THE READ): exact textureLoad(dataTextureC, id.xy) (static camera), glass hits only;
  held = C·(0.985, 0.95, 0.88) × amber gate (R − B 0..0.08) × lead gate (history may run at most ~0.12–0.32 ahead of the
  present per channel, so a foreign picture / a plate that swung away is dropped at once). out = max(now, held), display space.
  First try (k 0.93/0.80/0.62, no lead gate) was invisible at 60 fps (the bolus envelope falls < 5 %/frame); the slow k is only
  safe with the lead gate.
- Idea 10 coronal loops: half-circle flux tubes in each plate sector's (r, z) plane spanning one ring cell (seam to seam),
  outside the shell, lit by bolusAt(p.z) — accumulated per march step (exp(-d·(14 + 10·treble)) tube), faded within t < 7 of
  the lens (grazing loops near the camera read as streaks). Reads as gold prominence fringes along the coil silhouette and the
  inner curl.
Renders 256² 40 fr / 4 s: HEAD→NEW 16.4 % px (>1/255), 10.3 % (>4/255), meanL 0.358 → 0.363 (loops 9.7 %, afterglow 7.2 % at
harness step; at 60 fps-equivalent 150 fr / 2.5 s the afterglow is 3.4 % — red trails behind passing seam light). Frame N vs
N-1 99 % (coil sways), no strobe. Zero-C first frame normal; SEEDC magenta and warm orange: 0.0 / 0.2 % at frame 1. T0 = 600 +
loud: meanL 0.514 vs HEAD 0.511, nan 0. Slider sweeps: 41 / 100 / 95 / 100 % px.
Timing (256², 8×4): paired median 1.14 (min 1.05, p25 0.99), control 1.03.
Gates: precommit 1/1, naga-wasm 1/1, dead sliders 0, extraBuffer 0 new. rg C-load count 1.
JSON: description sentence + "temporal".
Open call (left): time = config.x · Time Warp · 0.2 (time × slider phase jump); afterglow decay is per frame (frame-rate dependent).
