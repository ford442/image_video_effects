# NOTES — fork B (gen-magnetic-storm, tornado-vortex)

SwiftShader only. No real-GPU visual QA. "px" = % pixels differing > 2/255 in rgb at 384x224, defaults,
audio .3/.2/.1. Gen outputs judged flipped vertically. Scratch `<scratch>/b/` (`s_ab.png`, `s_surge.png`,
`pt.png`, `final.png`, `final2.png`, `t_head_sweep.png`).

## gen-magnetic-storm
**Kept verbatim:** curl + dipole field, band_coord line drawing, ideas 1–6, click shock fronts, colours,
vignette, four param roles, alpha formula, depth. **A packing:** ACES display RGBA, C unread.
**Added**
- Idea 7 Shue magnetopause: boundary facing screen-left, stand-off `mix(1.16,0.86,power) - bass*0.07`, KH billows,
  field lines dimmed outside, current sheet, streaming sheath, bow shock. Alone moves 23.1 / 24.6 % px (t = 4 / 11).
- Idea 8 substorm breakup surge on the existing oval (rate from Flow Speed; onset env, poleward bulge, curls, violet
  border). Alone moves 5.6 / 5.1 % px. Cyclic: strength varies with time (weak near the end of each ~9 s cycle).
**Rescues (proved on HEAD)**
- Pointer + click y mirrored: pointer (.25,.15) put the HEAD pole at the bottom-left; now top-left.
- atan2 seam: hard horizontal step left of the pole (oval fold/ray noise). Now periodic angular noise; plus
  `atan2(y+1e-5, x)` removes a one-row line on the pole row seen on SwiftShader.
- Treble "sparkle" rendered as a diagonal hatch; now sparse per-pixel twinkle.
- Side effect of the periodic noise: the oval's fold shape differs from HEAD; fold fbm trimmed 5→3 octaves (+mean).
**Numbers:** HEAD→new 40.0 / 42.5 % px, meanL .350→.344, .330→.323. Sliders p1..p4 min→max: 91.2 / 94.1 / 76.4 / 94.5 %
(HEAD 93.3 / 95.5 / 77.9 / 95.4; measured before the final optimisation). NaN 0 incl. all-0 / all-1, held, ripples, t=300.
**Cost:** 256², two 24-cycle rounds: min 1.28 / 1.15, p25 1.26 / 1.08, paired 1.13 / 1.19 (HEAD-copy control
0.98–1.13) → about 1.15x.

## tornado-vortex
**Kept:** Rankine circulation constant, radial inflow / updraft (inflow formula kept; particle lift simplified to
`0.2*intensity*dh`), funnel width profile, ideas 1–2, golden-angle debris layout/count, OkLab funnel mix, SSS,
satellite vortices, lightning + blackbody, fog, probe, tone-map stack, param roles. **A packing:** ACES display RGBA.
**Rescues (proved on HEAD — LOUD default change, see sheet `t_head_sweep.png`: HEAD showed a ring, dots and a white blob)**
- R1 Rankine `select` swapped (linear outside the core, singular inside).
- R2 funnel was a screen-centred ring: now side view (radius = |x - axis|, height = row; `(uv.y+0.5)` → height).
  Ground dust could never be non-zero; revived as a smooth skirt (not the HEAD per-pixel hash strobe), amount also
  rides Debris.
- R3 debris moved per pixel; each particle now placed from its own height/radius, drawn streaked and larger
  (Debris slider was 0.0 % px, now 7.0 %).
- R4 `plasmaBuffer[1..2]` never written → upper FFT bins `extraBuffer[69..125]` (read-only). `binSum` removed from the
  flash clock multiplier (it would jump the clock with audio).
- R5 alpha .003 → .054 mean (coverage of wall/shell/ropes/debris/dust); Intensity 0 no longer blank (faint cone).
- R6 pointer + click y mirrored. Probe brightness now from wind speed at the probe (dark in the eye, so the idle
  centre pointer draws nothing).
- R7 spiral / satellite phases no longer `time * vTheta(r)`.
**Added**
- Idea 3 hollow-shell optics (limb-brightened optical depth; near-wall turbulent streaks on one slant, noise-warped
  spacing/width, ragged wall; soft dim far-wall billows drifting the opposite way): 11.3 % px (t=4).
  Review round: the first version (two crossing sine band sets) read as a regular argyle net. Replaced with
  anisotropic value noise; opacity now follows the streaks; limb angle eased (`asin` clamped ±0.94) to remove a
  dashed aliasing line. Checked at 768x448 flipped, t = 4 / 9 / 17 / 301 (max sliders, loud audio) plus 3x+ crops:
  no lattice visible. The only crossing lines are the Idea 4 ropes against the shell slant in the lower third.
- Idea 4 three suction-vortex ropes in the lower half: 2.7 / 2.8 % px of the whole frame.
**Numbers:** HEAD→new 19.8 % px, meanL .067→.095, meanA .003→.053. Sliders min→max: Intensity 21.6, Spin 16.9,
Debris 7.0 (HEAD 6.8 / 0.9 / 0.0); Lightning is a random strobe (0 % on non-flash frames at HEAD and new); with the
flash value forced to 0.9 it moves 21.0 % px. NaN 0 incl. extremes, held, ripples, t=300.
**Cost:** first build ~1.5x; after gating (OkLab mixes, noise, skirt, ropes, debris box, cheaper particle loop) and
the review rework, six rounds (256² and 192²), load 7–13, noisy: p25 1.30 / 0.82 / 1.31 / 0.98 / 1.23 / 1.04, paired
median 0.86–1.06, min 0.70–1.58 (control min 0.67–1.10) → about 1.0–1.3x.

## Formula rows used
None from §12.2; all domain-native.

## Open calls
1. Tornado default is a different picture (a funnel instead of a ring). The law's "same picture" cannot hold: HEAD never
   drew a tornado. Please confirm.
2. Tornado lightning is still HEAD's screen-centred radial flash with a pinwheel centre; at high Lightning + loud treble
   it covers the middle of the funnel.
3. Both files (and HEAD) multiply absolute time by audio-modulated rates (storm `t*flow_speed`; tornado flash clock
   `time*treble*8`): live audio can make phases jump after long runs. Left alone in storm; tornado debris clock fixed.
4. Storm Line Density near max is dense moiré (identical at HEAD).
5. Tornado funnel is narrow on 16:9 (HEAD width constants) and runs off the top edge; no cloud base added.

## Gates
precommit 2/2, naga-wasm 2/2, dead sliders 0 new (2/2), extraBuffer audit 0 new.
JSON: description sentence appended on both; `mouse-driven` added to tornado features; params / x-meta untouched.
