# NOTES f1 — chunk 5: gen-ethereal-chrono-flora-loom, hybrid-sdf-plasma

All renders: 256², JSON defaults, mouse 0.5,0.5,0, audio 0.3,0.2,0.1. "Read" = NOFB=1 vs feedback (isolates the C read).

## gen-ethereal-chrono-flora-loom (band (-65,-64], tag -64.5)
- **Changed from BRIEFS (two failed designs):**
  - Held weft-arc glow: weftGlow peaks at 0.012 per pixel, so the read was 0.0% at both steps.
  - Held shuttle-bead footprint (ray closest approach): the bead covers ~0.05% px and is mostly hidden by the orb/stems; 0.0–0.1%.
- **Idea 9, phosphorescent petal afterglow (THE READ).** The shuttle lamp (HEAD's inverse-square §12.2F light) photo-charges
  the luminescent petals, stems and heddle ring it passes; they keep a green-white glow after it leaves.
  - Charge now = (lamp·lampDif·0.8)² on hits (squared so only the lit patch charges).
  - Q = max(now, Q_prev·exp(-dt/1.0 s)), real time from a clock in A.g; same-surface gate |t − t_prev| < 0.12 (stored in A.b)
    so the twisting petals don't drag charge across silhouettes.
  - Only the deficit Q − now is drawn: mix toward (0.35,1,0.62) by ≤ 0.75, after ACES, writeTexture only.
  - A = (Q, clock mod 8 s, ray t (−1 on miss), −64.5) = state. writeTexture packing/alpha and depth unchanged.
- **Idea 10, plain-weave cloth on the clock tube.** The clock "face" is a radius-2 tube that fills the background; it now
  shows soft warp (cool)/weft (warm) floats, clamp(sin(24·angle)·sin(20·z)·2.5), fixed to the twisting cloth. A hard sign()
  checker crawled; the soft one is anti-aliased.
- **Measurements:**
  - HEAD vs NEW @40: 17.6% px (meanL 0.640 → 0.638), almost all the weave.
  - Read isolated, depends on the shuttle's 18 s z traverse (T0 sweep, 60 / 10 fps step):
    T0=0: 1.9% / 0.1%; T0=3: 0.2% / 0.5%; T0=7: 0.9% / 3.8%; T0=11: 4.8% / 5.1%; T0=15: 2.6% / 0.3%.
    Weak while the shuttle is at the far end of the loom (lamp ≤ 0.2 there).
  - Frame N vs N−1: 60 fps 46.8 → 54.4%, 10 fps 76.4 → 88.7%. All of it is the weave moving with the twist (the same
    shader without the weave: 76.4%, = HEAD; NOFB: 88.7%, so the read adds nothing). Motion, not strobe.
  - Zero C frame 1 = HEAD + weave (17.9%); magenta seed f3 = no seed (0.0%); own-band seed (0.9,0,8,−64.5) at f6: 0.1%.
  - T0=600 loud 1,1,1 + mouse: NaN 0, meanL 0.685 → 0.684.
  - Sliders 0.1→5 / 0→5 / 0→5: 100% px, no NaN. Color Shift 0→1: 0.0% — HEAD's palette period is 1, so the endpoints are
    identical (HEAD behaviour, open call).
- **Timing (paired median, 8×4, copy control):** 256² 1.13 (1.06), 384² 0.89 (0.97).
- **Gates:** precommit ✅, naga-wasm ✅, dead sliders PASS, extrabuffer PASS.
- **Open calls (HEAD):** Color Shift endpoints identical; the shuttle bead is mostly inside the orb (radius 0.9 < 1); the
  weft arc (weftGlow) is too faint to see.

## hybrid-sdf-plasma (band (-66,-65], tag -65.5)
- Frame graph: HEAD did not write dataTextureA at all; now A = (held key coverage H, clock mod 8 s, 0, −65.5) = state.
  writeTexture (display rgb ≤ 1, alpha = ink coverage) and depth (= ink alpha) unchanged in meaning.
- **Idea 10, form-roller ink memory (THE READ).** Key-plate coverage K = max(dotCov·0.8, lineWeight·inkDensity).
  H = max(K, H_prev·exp(-dt/0.15 s)); ghost = clamp((H − K)·0.55·(0.3+inkDensity), 0, 0.6) darkens toward key ink;
  ink_alpha ≥ ghost·0.5. A still photo prints identical sheets → exactly HEAD.
- **Idea 11, ink-fountain key zones.** 14 vertical zones, fixed density ×(1 ± 0.15·(0.5+inkDensity)) on dots and line.
- **Measurements:**
  - HEAD vs NEW @40: 8.5% px > 4 (47% > 1), meanL 0.315 → 0.316 — the key zones (faint banding).
  - Read isolated, still photo: 0.0%. Moving white disc (f4 harness DISC=0.3,0.5): 2.1% at 60 fps (72 fr/1.2 s), 1.5% at
    10 fps (12 fr/1.2 s): a short dark ghost of the dot pattern behind the disc's edge.
  - Frame N vs N−1: 0.0% (HEAD 0.0%). Zero C frame 1 = HEAD + zones; magenta seed 0.0%; own-band seed 0.0% by f6.
  - T0=600 loud: NaN 0, meanL 0.317 = HEAD.
  - Sliders 0→1: 54 / 84 / 95 / 47% px, no NaN.
- **Timing:** 256² 1.16 (1.00), 384² 1.04 (0.72 — noisy control).
- **Gates:** precommit ✅, naga-wasm ✅, dead sliders PASS, extrabuffer PASS.
- **Open calls:** the read needs a changing picture (video / pointer vignette); the JSON's param descriptions are stale
  (they describe a plasma raymarcher: "plasma detail", "raymarching step count") — HEAD, not fixed.
