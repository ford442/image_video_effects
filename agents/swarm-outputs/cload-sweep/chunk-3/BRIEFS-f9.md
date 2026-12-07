# BRIEFS — fork f9 (chunk 3): gen-bismuth-quantum-reef, audio-reactive-pyramid

## gen-bismuth-quantum-reef (generative, single pass)

**Frame graph.**
- A = raw (normal.xyz, depth = d/100; 1 = miss). It is not colour. HEAD writes it "to the required textures" and nothing reads it.
- `grep` finds no chain in `multipassRegistry` or `shader_definitions`.
- C = last frame's A in the same slot, i.e. last frame's normal and depth.
- writeTexture = ACES display RGB; alpha = hit coverage (0.82–1.0), or 0.9 on background.
- Depth = d/100 (0 = near).
- The packing is kept exactly. The read uses the native fields (normal and depth), never colour.

**Idea card 4 — swept-facet glint (THE READ, §12.9 I motion-masked history).**
- **Subject:** bismuth hopper crystals tumble (`rot2D(t·0.2)`, `rot2D(t·0.3)`). A mirror-flat terrace flashes when its normal sweeps through the half-vector. A single per-frame sample misses the flash whenever the sweep jumps over the mirror angle between frames. A real eye or camera integrates the specular over the shutter.
- **Mechanism:**
  - Reproject the hit point into last frame's camera. The camera dollies +z at 2 u/s; assume one 60 fps step.
  - `textureLoad(dataTextureC, pix, 0)` → (nPrev, depthPrev).
  - Accept it only if |nPrev| ≈ 1 and depthPrev matches the reprojected distance (same surface; disocclusion gate).
  - Evaluate the specular at the mid-sweep normal normalize(n + nPrev) and at nPrev. Shown specular = max(spec(n), spec(mid), spec(nPrev)) × fresnel.
- **Properties:**
  - No colour feedback, because A stores geometry only. So it cannot run away, strobe or smear.
  - A static scene has nPrev = n, so it is identical to HEAD.
  - With a zero C, |nPrev| = 0 → rejected → identical to HEAD from frame 1.
  - A foreign C (colour) fails the unit-normal and depth tests.
- **Formula admission:** reprojection plus a "shutter-integrated specular" (a K-like history lookup). Not saturated.

**Idea card 5 — fresh-growth silver terrace (subject-native, §12.2E).**
- Bismuth's rainbow is an oxide film that thickens with age. Each crystal's hopper grows one terrace at a time, and the freshly laid terrace is bare silver metal before it tarnishes.
- One step index per crystal (a hashed phase plus time; a 6 s cycle) is "fresh":
  - its oxide hue is replaced by bright silver with a stronger specular;
  - the step just behind it carries a thin straw/gold first-oxide tint.
- Stateless, cheap: it reuses `stepIdx` and `cell.r`.

Answers (§12.1): visible at defaults (rotation is always on); not a blur; packing unchanged; cost is one load plus about 3 extra pow/spec evaluations on hits only.

## audio-reactive-pyramid (post-processing, single pass, image)

**Frame graph.**
- A = display RGBA: the enhanced photo, clamped to 0..1, with the source alpha. writeTexture is identical. No ACES.
- Depth is passed through. There is no chain.
- C = last frame's display.

**Idea card 4 — sharpening release envelope (THE READ, §12.9 I neighbourhood-clamped history).**
- **Subject:** an audio-driven detail enhancer. The added detail follows the FFT band energy frame to frame, so a beat makes the detail snap on and off (pumping). Audio dynamics processors use instant attack and an exponential release.
- **Mechanism:**
  - addedNow = display − original.
  - addedPrev = clamp(C, lo, hi) − original, where lo/hi is the anti-halo envelope of THIS frame (neighbourhood clamp).
  - Per channel, if addedPrev has the same sign as addedNow and |k·addedPrev| > |addedNow|, use k·addedPrev. k = 0.85/frame, about 0.1 s.
- **Gates:**
  - Motion: |luma(C − display)| < 0.06, since a sharpening delta never exceeds the envelope (≤ ~0.06).
  - C.a > 0.5: a zero C is rejected.
- **Properties:**
  - A static photo with steady audio gives addedNow constant, so max(|a|, 0.85|a|) = a — identical to HEAD.
  - Bounded: k < 1 and the result is clamped to the envelope.
  - Shown only when the band energy falls. The harness has zero FFT bins, so it is proved with a harness copy that pulses the bins.

**Idea card 5 — contrast-adaptive fine gain (CAS-style).**
- Already-crisp edges (fine-band |luma| large relative to the local range hi−lo) get less of the fine boost, and soft edges get more.
- w = mix(1.25, 0.55, smoothstep(0.15, 0.6, fineMag / (range + 0.02))), multiplying gainFine.
- Visible at defaults through the silence floor.

Formula admission: history-envelope (1 use); contrast-adaptive sharpening is domain-native. Neither is saturated.
