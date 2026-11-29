# NOTES — fork D (gemstone-fractures, gen-live-studio-tab)

All pictures and timings are SwiftShader compute. No real-GPU or visual QA.

## gemstone-fractures

- Ideas (code comments `Idea 7`, `Idea 8`):
  - 7 hexagonal growth colour zoning, §12.2F Beer–Lambert: per-channel `exp(-k·zone·path)` in the crystal frame, on the silk's three axes, on a subset of shards.
  - 8 birefringent facet doubling: one extra tap along the projected c-axis with the other pleochroic tint, weighted by purity and a per-shard inclination.
- Kept: Voronoi/spin/sampling kernel, six earlier ideas, params and roles, transmission alpha, depth, ACES, A = display RGBA. `cellFracture/purity/pathLength` moved up (same expressions).
- Rescue: `m_dist`/`second_dist` start 8.0 (was 1.0). HEAD 768×448 defaults: F1 stuck on 0.10–0.23 % px, F2 on 6.1–6.3 %, edgeDist wrong on 5.7–6.0 %; the pale ownerless patches visible in HEAD at facet-size 0 / low-purity renders are gone. Rescue alone changes 0.8 % px (>2/255).
- Build differs from first draft: zoning was far too strong (op-art stripes) and was cut back; doubling split raised slightly.
- Diff vs HEAD: 384×224 t=4: 65.7 % px >2/255, 14.5 % >8/255, meanL .462→.459, meanA .496→.496. 768×448: 82.9 % >2/255, 28.8 % >8/255. Ablation at 768×448: idea 7 changes 15 % px >8/255, idea 8 14.5 %.
- Timing 512², interleaved: 1.07–1.09× (min), 1.04–1.13× (paired median).
- NaN 0 across slider extremes, held mouse, t = 4–23.

## gen-live-studio-tab

- ACES (user flag): HEAD had none despite `upgraded-rgba`. Now HDR emission (tally, lit VU segments, scope phosphor, border glow) → `aces()` → screen composite `col += (1-col)·aces(emit)`; dropout flash is HDR + `aces()` on the torn cells. Programme video is never tone-mapped.
- Source-pixel drift (768×448 thumbnail scene, scanline 0, glitch 0, audio 0, clean region x 100–600, y 100–270; 8-bit levels):

| variant | mean vs source | mean vs HEAD | luma of source>0.85 px (source .964) | luma of source<0.15 px (.147) |
|---|---|---|---|---|
| HEAD | 15.27 | — | .831 | .126 |
| NEW (emission-only) | 14.22 | 1.05 (red only: restored preview grade; G,B = 0.000) | .836 | .127 |
| whole-frame ACES on NEW | 17.27 | 23.32 | .681 | .181 |
| HEAD + whole-frame ACES | 17.28 | — | — | — |

- Ideas (`Idea 4`, `Idea 5`): programme waveform monitor (20 rows per column, 0/50/100 IRE graticule); programme vectorscope (24 samples, serpentine traces, six 75 % target boxes, 123° skin line, Scope Scale = vector gain). Verified: flat 0.1 / 0.5 / 0.9 sources trace at those IRE levels.
- Rescues (proofs in BRIEFS-forkD.md):
  - R1 scanline now drops R/G/B equally (.0190/.0188/.0185; HEAD 0/.0187/0).
  - R2 treble meter on screen (treble 0→1 changes 1722 px at x 734–747; HEAD 0 px).
  - R3 dark bezels under tally/VU/scopes (opacity follows Overlay Opacity): on a 0.9 flat source HEAD shows none of them.
  - R4 vectorscope radius `min(.12·aspect,.165)`, centre y .19: fully on screen.
- Visible default change: bezels, three VU meters moved inward, both scopes carry new traces.
- Kept: params, LIVE glyphs, timecode, lower third, tear logic, audio waveform and rose, safe lines, crosshair, status strip, 5 % C ghost, vignette, alpha, depth, A = col×0.95.
- JSON: `features` was `[]`, now audio-reactive, mouse-driven, temporal-feedback, upgraded-rgba; description appended.
- Diff vs HEAD (384×224 baseline): 65.4 % px >2/255 (mostly the +3 lv red restore), 13.3 % >8/255, meanL .285→.269, meanA .419→.408.
- Timing 512² interleaved, final: paired median 1.17–1.25×, p25 1.19–1.31×, min 1.17–1.47× (box load 6.7–7.7; re-time on a quiet box). Trimmed from 24 rows / 36 samples, which read ~1.26×.
- NaN 0 (sliders 0/1, bright/dark, glitch 1 with full audio, square frame).

## Open calls
1. Generative input mode presents Y-flipped (`GENERATIVE_BLIT_WGSL`), so this overlay (authored for video input, orientation set in opus/batch-23) reads upside down if used as a generator. No uniform tells the shader the mode; not changed.
2. `src/components/LiveStudioTab.tsx` does not load this shader; it is only a catalog entry that overlays whatever is in `readTexture`.
3. LIVE glyphs still read roughly "LI!E" (HEAD letterforms, kept).

## Gates
precommit 2/2, naga-wasm 2/2, audit_dead_sliders 0 new, audit:extrabuffer pass. Audit runs rewrote `reports/*` (coordinator to restore).
