# NOTES f7 — chunk 6: gen-magnetic-field-warp, gen-cymatic-void-glass-geode

All renders are 256². Pixel figures are px > 4/255.

## gen-magnetic-field-warp (band (-97,-96], tag -96.5; SRC=img, because it samples readTexture)

**Idea 5, synchrotron cooling afterglow (the read).**
- Exact same-texel `textureLoad(dataTextureC, coords, 0)`.
- A is now state: (held field emissivity E, held ν_c, clock = time mod 8 s, -96.5).
- E = max(j_now, E_prev·exp(-dt/0.5 s)), with j = bNorm^1.75, in real time. ν_c is held with E and cools ×0.6 as the hold decays.
- Only the thresholded deficit, smoothstep(0.04, 0.35, E − j)·E, glows as synchrotronColor(0.7·ν_held), so it reddens. It is added after ACES on writeTexture only and scaled by Plasma Mix.

**Rescue (first design).**
- Holding the full beamed and polarised emission washed the frame: the read changed 84% px at 60 fps and meanL went 0.755 → 0.836.
- The gyration-phase beaming flickers every frame, so a max-hold of it builds a haze.
- Holding the slow field emissivity bNorm^1.75 instead fixed it.

**Idea 6, Faraday rotation.**
- The polariser angle is offset per channel by bNorm·1.4·λ²/λ_g² (1.504, 1, 0.721), so the cos² fringes split into colour where B is strong.
- It touches every pixel the synchrotron term reaches: frame 1 HEAD vs NEW is 99.9% px, but meanAbs is 0.055 and meanL is flat (0.730 → 0.732).

**Results.**

| Check | Result |
|---|---|
| HEAD vs NEW at f40 | 100% px (Faraday), meanL 0.755 → 0.756 |
| Read alone (NOFB), pointer sweep [0.2,0.3] → [0.8,0.7] | 18.8% at 60 fps (meanL 0.742 → 0.766); 8.8% at 10 fps |
| Read alone, still pointer | 1.2% at 60 fps; 0.7% at 10 fps (curl drift) |
| Frame N vs N−1 | HEAD 90.1%, NEW 92.3% (HEAD already changes every frame: gyration, beaming) |
| Magenta seed vs no seed at f3 | 0.0% |
| T600, loud audio, mouse down | NaN 0, meanL 0.723 → 0.725 |
| Sliders 0,0,0,0 / 1,1,1,1 | no NaN |
| Timing (paired median, HEAD copy in brackets), load 3.5 | 1.09 (1.00) at 256; 1.07 (0.97) at 384 |

## gen-cymatic-void-glass-geode (band (-98,-97], tag -97.5; generative)

HEAD wrote no A. The only mention of dataTextureC was in a RESCUE comment.

**Idea 3, resonant ring-down (the read).**
- `textureLoad(dataTextureC, (0,0), 0)`: the state is uniform, so one texel is read.
- E = max(bass, E_prev·exp(-dt/0.7 s)), in real time. E replaces bass in the cymatic displacement (audio_mod, through a `var<private> ringE` read by map()) and in the nodal-line brightness.
- A beat keeps the relief swollen and the sand lines lit while it rings down, instead of snapping flat. With steady bass, E = bass, which is exactly HEAD.
- Zero, foreign or stale C gives E = bass now.

**Two designs failed first.**
1. **Chladni sand drift lag** (held nodal coverage, same-surface gate): 0.0–0.1% px.
   - The camera starts inside the folded space, so hit distances are near 0; I switched the gate to an absolute tolerance, then loosened it as far as 0.1, and the read stayed at 0.1%.
   - On stable surfaces the nodal field barely moves frame to frame. The ungated 15% was pure cross-surface smear where the fold geometry jumps.
2. **Triboluminescent fracture sparks** (a surface-jump speed from C's hit distance): the jumps are not seams but whole blobs (19% px per frame) in the chaotic sectors. Even the tightened version changed 51% px at 60 fps, with meanL +0.08. That is noise flashing, so I dropped it.

**Idea 4, agate growth banding.** Thin milky chalcedony bands at fract(orb·14), using the orbit trap the shader already has (no extra map() calls).

**Results.**

| Check | Result |
|---|---|
| HEAD vs NEW at f40, stock audio | 2.5% px (agate), meanL 0.773 → 0.775 |
| Read alone, stock harness | 0%, as expected: bass is constant |
| Read alone with `agents/mr_render_c6f7.mjs` (BEAT period 0.5 s, bass 1) | 84.2% at 60 fps (tEnd 0.66); 85.3% at 10 fps mid-decay (tEnd 4.3; tEnd 4.0 lands on a beat, so 0%) |
| Read alone, BEAT 2 s | 37.5% at 10 fps |
| Frame N vs N−1 | HEAD 91.6%, NEW 90.6% |
| Frame 1 HEAD vs NEW | 0.0% |
| Magenta seed vs no seed at f3 | 0.0% |
| T600, loud audio | NaN 0, meanL 0.819 → 0.819 |
| Sliders 5,5,5,1 / 0.1,0.1,0,0 | no NaN |
| Timing (paired median, HEAD copy in brackets) | 1.02 (1.00) at 256; 1.07 (1.11) at 384 |

The read's large pixel figures come from the cymatic amplitude reshaping this chaotic geometry; meanL changes by ≤ 0.06.

## Gates

precommit 2/2, naga-wasm 2/2, dead sliders and extraBuffer PASS. rg `textureLoad(dataTextureC` gives 1 for each file. Each JSON gets one description sentence plus `temporal`; params are byte-exact. The gates rewrote files under reports/ and I left them.

## Open calls (HEAD behaviour, not fixed)

- **Geode:**
  - Double gamma (pow 0.4545 before ACES, then the present blit).
  - The camera starts inside the folded fractal (hit distance about 0).
  - About 91% of pixels change every frame (fold rotation), which is HEAD's chaotic look.
- **magnetic-field-warp:** filed as generative but samples readTexture (an image effect).
- **BRIEFS-f7.md** describes the original sand-drift plan for the geode; these notes record the change.
