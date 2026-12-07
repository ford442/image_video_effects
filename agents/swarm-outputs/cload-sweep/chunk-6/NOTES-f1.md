# NOTES f1 — chunk 6: honey-melt, gen-abyssal-geode-matrix

All renders are 256², at the JSON defaults, with mouse 0.5,0.5 up and audio 0.3,0.2,0.1 unless stated. Pixel figures are the share of pixels that differ by more than 4/255.

## honey-melt (A.a band (-85,-84], tag -84.5)

**Idea 5 (the read): set-back hysteresis.**
- A same-texel `textureLoad(dataTextureC, gid, 0)` of state. A = (held melt M, frame clock = time mod 8 s, 0, −84.5).
- M = max(melt_now, M_prev·exp(−dt/0.55 s)), in real time. M replaces the live melt in every melt-driven term, so a cell the pointer's heat left stays runny and re-sets.
- Validity: the tag must be in band and dt ≤ 0.5 s; otherwise M = live melt. No colour is reused.

**Idea 6: granulation on re-setting cells.**
- Where cooling = M − melt_now > 0, a pale sugar grain (hashed per 2×2 px, squared so it is sparse) is mixed in at up to 0.35, before ACES.
- First version: a pale wash over the whole trail. I made it sparser (grain²) and set the threshold to smoothstep(0.08, 0.45).

**A packing:** A is now state (it was a display copy that nothing read). writeTexture (ACES display, alpha = honey opacity) and depth are unchanged.

| Check | Result |
|---|---|
| HEAD vs NEW, still pointer | 0.0% (by design; melt depends only on the pointer) |
| Read isolated (NOFB vs FB), pointer sweep 0.2→0.8, 60 fps step (0.9 uv/s) | 50.3% px, meanL 0.546 → 0.566: runny trail plus grain behind the pointer |
| Same, 10 fps step (0.15 uv/s) | 5.2% px, meanL flat |
| Frame 1, zero C | = HEAD (0.0%) |
| Seeds at frame 3 (magenta; warm 0.8,0.4,0.1) | 0.0% |
| Forged own-tag seed (M = 1, clock 0) | accepted (in band, dt small): 50% at f3, 18.9% at f10, 0.0% at f20 (decays, no latch) |
| T600, loud audio, mouse down | meanL 0.536 → 0.536, NaN 0 |
| T600, loud audio, all sliders 1, pointer sweep | NaN 0, meanL 0.539 |
| Slider sweep min → max (128², 8 frames) | 79 / 99 / 49 / 80% px, no NaN; dead sliders PASS |
| Timing, paired median (copy control), load ~27 (noisy) | 256: 1.09 (1.13); 384: 1.41 (1.29), re-run 1.08 (1.28) |

## gen-abyssal-geode-matrix (A.a band (-86,-85], tag -85.5)

**Idea 6 (the read): fluorite phosphorescence.**
- A same-texel `textureLoad`, on hits only. A = (held vein excitation H, hit distance dO, clock, −85.5).
- H = max(E, H_prev·exp(−dt/0.18 s)), where E = vein·(0.55 + 0.9·treble).
- History is accepted only on the same surface: |dO_prev − dO| < 0.06 + 0.55·dt (the camera flies at 0.5 u/s).
- Only the deficit glows: smoothstep(0.1, 0.6, H − E)·absorb.g, screen-added blue-green at 0.5 after ACES, on writeTexture only.

**Rescue (of my own first version):**
- τ 0.35 s with a loose 0.15 surface gate gave 3–4 stepped striped copies beside the veins at the 10 fps step (34% px at 60 fps, meanL +0.028).
- τ 0.18 s, the tighter gate and a higher threshold leave one faint ghost line.

**Idea 7: marine snow.** Two hashed screen layers of soft flecks sinking at 0.010 and 0.018 uv/s, teal-white, scaled by the water in front of the hit (1 − exp(−0.15·dO)) and by mids. No fetches.

**A packing:** A is now state (it was a display copy that nothing read). writeTexture colour gains the afterglow and snow adds and is clamped to [0,1]; alpha and depth are unchanged.

| Check | Result |
|---|---|
| HEAD vs NEW (f40, 10 fps step) | 8.0% px, meanL 0.283 → 0.287 |
| Read isolated (NOFB vs FB) | 15.9% px at 60 fps (meanL 0.243 → 0.251); 7.3% at 10 fps (0.283 → 0.287) |
| Marine snow alone (HEAD vs NEW NOFB) | 0.7% px (faint by design) |
| Frame N vs N−1 | HEAD 79.9% → NEW 81.2% (the camera flies; no new strobe) |
| Frame 1 | HEAD vs NEW 1.1% (snow only); the read adds 0.0% |
| Seeds at frame 3 (magenta; blue-green 0.3,0.9,0.7; forged own tag 1,1,0,−85.5) | 0.0% each (the surface gate rejects the forged dO) |
| T600, loud audio, mouse down | meanL 0.313 → 0.323, NaN 0 (bounded: H ≤ 1.5, decay < 1) |
| Slider sweep min → max (128², 8 frames) | 0 / 99 / 100 / 99% px; Gravity Pull is 0 because HEAD only pulls with the mouse held. Dead sliders PASS |
| Timing, paired median (copy control), load ~27 (noisy) | 256: 1.22 (1.02), re-run 1.20 (1.10); 384: 1.13 (1.39) |

**Gates (both files):** precommit ✅, naga-wasm ✅, dead sliders PASS, extraBuffer PASS. rg `textureLoad(dataTextureC` count: 1 in each.

**JSON:** one description sentence each plus `"temporal"`; params are byte-exact.

**Open calls (not fixed):**
- honey-melt: the read and Idea 6 need pointer motion (0% with a still pointer). HEAD melts around the pointer whether or not the button is down, and uses `gid/resolution`, not pixel centres.
- geode: Gravity Pull only acts with the mouse held (HEAD). The fly-through camera (`time*0.5`) and the `time*0.2` fold spin are HEAD's.
- Both timings were taken at load ~27, so the coordinator should re-time.
