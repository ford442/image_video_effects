# NOTES f2 — chunk 5: spec-hypercube-projection, blueprint-reveal-guided

All renders are 256², SRC=img, at JSON defaults, mouse 0.5,0.5 and audio 0.3,0.2,0.1, unless stated otherwise.
The measurement script is `<S>/c5f2/m.sh`. Each pixel figure is the share of pixels that differ by more than 4/255.

## spec-hypercube-projection (band (-67,-66], tag -66.5)

**Idea 3: vector-scope phosphor trails (the read).**
- A holds state: (held edge intensity G, clock = time mod 8 s, 0, −66.5).
- G = max(glow·depthFade, G_prev·exp(−dt/0.12 s)), using an exact same-texel `textureLoad`.
- The deficit is drawn as a green phosphor add in display space, on writeTexture only. writeTexture alpha and depth are unchanged.
- The fetch is gated to the cube's projected bounding box ± 0.2, added for cost; elsewhere G = now.

**Idea 4: w = 0 cross-section beads.** The root of w(h) along the nearest edge gets a warm bead, using two floats kept in the edge loop.

**Results.**

| Check | Result |
|---|---|
| HEAD vs NEW at frame 40 | 1.5% px, meanL 0.503 → 0.504 |
| Isolated read (NOFB vs FB) | 1.5% at 60 fps, 1.2% at 10 fps |
| Beads alone (NOFB, NEW vs HEAD, t = 1 / 2.5 / 4 / 6) | 0.5 / 0.5 / 0.3 / 0.5% |
| Frame N vs N−1 | HEAD 5.7% → NEW 5.9%, no strobe |
| Frame 1 (zero C) vs HEAD | 0.2% (beads only) |
| Magenta seed and in-palette seed (0.3,1,0.6,1), vs no seed at frame 3 | 0.0% |
| T0 = 600, mouse down, audio 1,1,1 | NaN 0, meanL 0.502 → 0.502 |
| Slider sweep, min → max | 10.4 / 10.5 / 12.8 / 9.6%, no NaN; dead-slider audit PASS |
| Timing (20×4 rounds, control in brackets) | 1.20 (0.99) at 256, 1.13 (0.98) at 384 |

- The trails follow every edge in the rotation direction and are smooth at both steps, with no stepped copies (checked on an ×6 diff image).
- Before gating the fetch, timing was 1.12–1.26 with a noisy control of 1.06–1.18.

## blueprint-reveal-guided (band (-68,-67], tag -67.5)

**Idea 5: cyanotype after-print (the read).**
- A holds state: (held reveal R, clock, guided-filter confidence, −67.5).
- R = max(reveal, R_prev·exp(−dt/0.35 s)).
- The deficit prints the current guided luma in a Prussian-blue → paper palette, mixed in at deficit·0.75. No history colour is reused.
- HEAD's A.rgb (the guided colour) was unread and is now dropped.

**Idea 6: sheet fold creases.** A furrow with a lit lip at the horizontal half and the vertical thirds, applied pre-ACES on the ground only.

**Results.**

| Check | Result |
|---|---|
| HEAD vs NEW at frame 40, still pointer | 1.7% px (all creases), meanL 0.470 → 0.470 |
| Isolated read, still pointer | 0.0% at 60 and 10 fps; a still photo is exactly HEAD apart from the creases |
| Isolated read, moving pointer (MPATH 0.2 → 0.8 over 40 frames) | 37.5% at the 60 fps step (lens crosses in 0.66 s); 2.8% at the 10 fps step (same path over 4 s, slower) |
| Frame N vs N−1 (still) | 0% → 0% |
| Seeds | 0.0% |
| T0 = 600, loud | NaN 0, meanL 0.489 → 0.489 |
| Slider sweep, min → max | 45.2 / 14.0 / 98.4 / 60.0%, no NaN; dead-slider audit PASS |
| Timing (10×4 rounds) | 1.03 (0.90) at 256, 1.01 (0.94) at 384 |

- The 37.5% trails show as a pale cyanotype print behind the lens. It reads mostly paper-white because the test photo is bright.

## Gates and JSON

**Gates:** precommit 2/2, naga-wasm 2/2, dead sliders PASS, extraBuffer PASS. reports/ is left for the coordinator.

**JSON:** one description sentence each, plus `"temporal"` in features. Params are byte-exact.

## Open calls (HEAD behaviour, not fixed)
- **hypercube:** `time*rotSpeed` jumps when a rotation slider moves.
- **hypercube:** the bead and the trail use the nearest edge only, so they clip at vertices where another edge is nearer.
- **blueprint:** the read is invisible with a still pointer (by design).
- **blueprint:** `guidedRadius` is a constant (`mix(2,5,0.5)`).
- **blueprint:** the alpha is unused by the present blit.
