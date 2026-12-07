# NOTES f3 — chunk 6: chroma-vortex, alucinate-hdr

All renders at 256², SRC=img, JSON defaults, mouse 0.5,0.5,0, audio 0.3,0.2,0.1 unless stated. Pixel figures are % px > 4/255.

## chroma-vortex (band (-89,-88], tag -88.5)

**Idea 5 — vortex core dye streaks (THE READ).**
- An exact same-texel `textureLoad(dataTextureC, coord, 0)`.
- Per texel, the tight core coverage of the 3 vortices (smoothstep(0.25·radius → 0) × weight) is held as Q = max(core, Q_prev·exp(−dt/0.8 s)), in real time (clock in A.g, valid only if dt ≤ 0.5 s and the tag is in band).
- Only the deficit Q − core is drawn: a spectral dye mix (≤ 0.7) in display space after ACES, on writeTexture only.
- The orbiting dipole moves all the time, so streaks trail its cores at defaults. The mouse vortex streaks when the pointer moves.

**Idea 6 — low-pressure eye.** Each core darkens by up to 22% × weight in a small Gaussian eye. No extra fetch.

**A packing:** A was pre-ACES colour that nothing read; it is now state: (Q, clock, 0, −88.5). writeTexture alpha and depth are unchanged.

**Tuning:** the first gain (0.55, threshold 0.5) gave 1.7% / 2.4% isolated. Raised to 0.7 and threshold 0.4.

| Measurement | Result |
|---|---|
| HEAD vs NEW at f40 | 4.1%, meanL 0.292 → 0.293 |
| Frame 1 vs HEAD | 0.9% (the eyes only; the read adds 0) |
| Isolated read (NOFB), 60 fps step | 2.1%, meanL flat |
| Isolated read (NOFB), 10 fps step | 3.2%, meanL flat |
| Frame N vs N−1, HEAD → NEW | 9.1% → 9.9% (the dipole orbits; the streak moves with it) |

At the 10 fps step the streak shows as a soft wedge behind each orbiting core.

**Safety and stability:**
- Magenta seed vs no seed at frame 3: 0.0%. Warm seed: 0.0%.
- T0=600, audio 1,1,1, mouse down: NaN 0, meanL 0.292 → 0.293.
- Slider sweep min → max: 59.7 / 35.0 / 99.1 / 81.9%, no NaN.

**Timing (paired median; HEAD-copy control in brackets), unreliable at load 24–28:** 256² 1.17 (1.18) and 1.04 (0.75); 384² 1.39 (1.46) and 1.32 (1.35). NEW tracks the control; the extra work is one load and a few ALU ops against HEAD's up to 15 taps.

## alucinate-hdr (band (-90,-89], tag -89.5)

**Idea 5 — peak-hold markers (THE READ).**
- Bar i's state lives in A texel (i, 0): (held peak H, clock, hold timer T, −89.5).
- A pixel near bar i does `textureLoad(dataTextureC, (i, 0), 0)`, an offset coord. The fetch is gated to |uv.x − barX| < 0.04 and to the state texels.
- Every pixel recomputes the same H and T from the same inputs.
  - If now ≥ H, then H = now and T = 0.
  - Otherwise T += dt, and once T > 0.6 s, H falls at 0.35/s, in real time.
- The segment containing H lights in a bright tint of the band colour, only when H is more than half a segment above the bar. A first version lit a stray segment at steady state; fixed.
- All other A texels keep HEAD's HDR + overexposure.

**Idea 6 — unlit LED segments.** The dark segments above each bar, up to full scale, glow at 6% of the band colour.

**Results:**

| Measurement | Result |
|---|---|
| HEAD vs NEW at f40 | 5.8%, all Idea 6; meanL 0.259 → 0.261 |
| Isolated read, stock harness (constant audio) | 0.0% (by design: no falling bar) |
| Isolated read, BEAT=1.0 bass envelope (`agents/mr_render_f2.mjs`), 60 fps and 10 fps steps | 0.3% px: two peak segments mirrored about the centre line, visible above the falling bass bars |
| Frame N vs N−1, HEAD → NEW | 0.9% → 1.0% |
| Frame 1 vs HEAD | 5.8% (Idea 6 only) |

**Safety and stability:**
- Magenta seed: 0.0%. An in-band seed with a stale clock: 0.0%.
- T0=600 with loud audio: NaN 0, meanL 0.539 = HEAD.
- Slider sweep: 13.2 / 35.7 / 100 / 12.8%, no NaN.

**Timing (paired median; control in brackets), unreliable at load ~28:** 256² 1.41 (1.08) and 1.51 (1.46); 384² 1.27 (0.88) and 1.30 (1.09). I gated the fetch to the bars after the first run. HEAD has 19 taps; the new work is ≤ 1 load and a few ALU ops per pixel. Needs a quiet-box re-time.

## Gates (both files)
precommit ✅, naga-wasm ✅, dead sliders AUDIT PASS, extrabuffer AUDIT PASS. rg `textureLoad(dataTextureC`: 1 each.
JSON: one description sentence each, plus `"temporal"`. Params are byte-exact.

## Open calls (not fixed)
- **alucinate-hdr:**
  - It samples at texel corners (uv = gid/res).
  - Its depth texture is fetched twice (HEAD).
  - The peak-hold read only shows with changing audio. The stock harness is constant, so the read is 0% there.
- **chroma-vortex:** src/app/constants/shaderDefaults.ts carries different defaults (0.35, 0.55, 0.45, 0.50) from the JSON (HEAD; not touched).
