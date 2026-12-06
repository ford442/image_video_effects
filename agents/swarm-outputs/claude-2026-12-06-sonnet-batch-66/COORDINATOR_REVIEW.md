# COORDINATOR REVIEW — sonnet/batch-66 (seven shaders, 2026-12-06)

Worktree `/root/iv-sonnet-batch-66`, branch `sonnet/batch-66` from origin/main d982e0ef (#1776). Cards: `BRIEFS-fork{A,B,C}.md`,
`BRIEFS-coordinator.md` (with its amendment). Notes: `NOTES-fork{A,B,C}.md`, `NOTES-coordinator.md`. Nothing is committed or pushed.
Every file is a 2nd or 3rd pass: the header ideas were KEPT VERBATIM and the new ideas appended. Saved `params` are byte-identical in all
seven JSON files (the only JSON change is `description`, one line each). No spring, no ripple overlay, no IQ palette added to any file.

## Pass / fail per file against the card (§9 checklist)
| file | new ideas (all findable in the WGSL, marked `── Idea n`) | §12 row | rescues | verdict |
|---|---|---|---|---|
| edge-glow-mouse-em | 5 iron-filing field lines (LIC along the radial field line); 6 Gauss-flux edge weighting | LIC (H, 1 file in the batch); flux is domain-native | pointer velocity was a racy zeroed extraBuffer (now A texels (0,0)/(1,0), the `block-distort-em` scheme); streamline hash re-rolled per frame; atan2 seam; magnetic term unbounded; texel centre | pass |
| chroma-threads-gabor | 3 ply twist on a lit cord; 4 weft weight follows the tone | none (domain-native) | none applied; Gabor luma leak flagged as an open call | pass |
| ascii-decode | 4 stream tail with in-place glyph mutation; 5 decode scramble halo | none (domain-native) | head over a highlight erased its glyph (6 -> 0 wrap) | pass |
| quantized-ripples | 3 cel-lit crest bands (slope of the ring sum); 4 touch dimple | none (domain-native) | grain hash re-rolled every frame (27 % of pixels per 16 ms); Touch Texture 0 still jittered; texel centre | pass, one open call (busier picture) |
| chronos-brush-explosion | 3 meltwater meniscus; 4 freeze depth under dwell | D surface tension; C dwell pressure | aspect-skewed prism; premultiplied (dark) rim; dead R/B channels in the tail; texel centre | pass, A packing note (coverage may exceed 1) |
| cursor-aura-explosion | 3 secondary bow with Alexander's dark band; 4 sundogs | none (domain-native) | aspect-skewed prism; texel centre | pass |
| impasto-swirl | 3 linen weave through thin paint; 4 cast shadow of raised paint; 5 Kubelka–Munk pigment mix | KM (H, used by 0 other files) | stored paint was display-graded and compounded through C (neon primaries by ~300 frames); swirl aspect; texel centre; Canvas Texture label made true | pass |

De-dup (§12.4): no §12.2 / §12.9 row is on more than one file; none of the saturated rows (Cauchy, Beer–Lambert, ghosts, Fresnel, inverse-square,
curvature, AO, thin-film, twist, orbit trap) was used as a new idea. The twins (chronos, aura) got different ideas. Diff size: 28–104 lines per
WGSL file, dominated by the ideas; the `reports/` and ledger changes are the only non-shader edits besides lists and the search index.

## Gates (run by the coordinator on the working tree, 2026-12-06)
- Per file: `wgsl_precommit_gate` 7/7, naga-wasm 7/7 valid, dead sliders 0 new, extraBuffer 0 violations.
- `npm run verify:shaders:fix`: all 11 shader gates pass.
- `npm run test:ci`: 238 files, 2215 passed, 1 skipped. The first run printed "2 errors" from `Controls.test.tsx` (async teardown); the file passes alone
  on both this tree and the untouched batch-65 tree, and a second full run had none: flaky, not from this batch.
- `npm run build` exit 0; it regenerated `public/shader-search-index.json` (must be committed with the batch). `verify:toolchain-foundation` 13/13.
- `upgrades:record --ids=<seven>` logged seven `upgraded` entries in `reports/shader-upgrade-ledger.json`. Other `reports/*` churn was restored.
- NOT run: `verify:clean-tree` (needs the committed tree), real-GPU visual QA.

## Cost (SwiftShader, 384x384 `mr_ab`, 4 alternating rounds, HEAD-copy control; the box still had load 9–15, so treat as +-0.1)
Median NEW / HEAD (min, p25): edge-glow 1.22 / 1.33, ascii-decode 1.06 / 1.25, quantized-ripples 1.27 / 1.27, chronos 1.09 / 1.11, aura 1.09 / 1.05,
chroma-threads 1.08 / 1.03, impasto 1.26 / 1.16; control 0.91–1.09. `frameMs` from the render tool on a quieter box: edge-glow 15 -> 18, ascii 11 -> 14,
quantized-ripples 15 -> 18, aura 15 -> 15, chroma-threads 178 -> 164, impasto 99-125 (noisy). edge-glow sits at the 1.3x cap; re-time on a real GPU.

## What the renders show (viewed by the coordinator, HEAD vs NEW side by side)
edge-glow: radial iron-filing filaments fan out from the cursor where HEAD shows TV static. quantized-ripples: concentric ring bands where HEAD shows only
speckle. ascii-decode: a small local change (tails in the rain columns, flipping glyphs in a ring round the decode window). chronos: cleaner stroke edge,
no dark pockets. aura: a faint second ring and two white sundogs on the ring at the left and right points. chroma-threads: round, shaded cords whose weight
follows the photo's tone. impasto: stable at 40 / 300 / 900 frames where HEAD is neon primaries by 300.

## OPEN CALLS for the user (look-changing; the minimum was done)
1. impasto-swirl default picture: HEAD washes out and then saturates over seconds; the edit stays the photo. This is the rescue, not a taste call. The swirl
   shape also changes on wide frames (aspect fix; the revert is three lines). Smudge Strength still moves under 1 % of pixels (it only acts inside the brush
   disc over a smooth photo; same at HEAD).
2. cursor-aura / chronos: the aspect fix rebuilds the prism swirl on circles, so 32 % / 18 % of pixels move on a 16:9 frame. Separately, HEAD's prism offset is
   huge (R and B come from ~370 px away at 384 wide, so the aura interior is a channel scramble, not a fringe); left alone. chronos coverage may now exceed 1
   (freeze depth, cap 4): every reader clamps; only `dataTextureA` carries it.
3. edge-glow-mouse-em: a parked pointer no longer shows the hue and leading-edge "confetti" (it was a bug), so the default frame is calmer there and 57 % of
   pixels move overall, mostly the static becoming stable filings. The pointer track costs two A texels (same as `block-distort-em`).
4. chroma-threads-gabor: the "Gabor" kernel is not zero-mean (a flat grey source still gives a constant orientation of pi/4), so the header idea "grain-following
   nudge" is a constant diagonal shift and the palette follows luma. Fixing it removes the pastel wash that is the HEAD look. Not done.
5. quantized-ripples: with clicks the picture is 65 % different from HEAD (27 % of that is the grain now being a frozen, different realisation); the bands
   (`cel * 0.17`) and the dimple (`pitW` 0.9) are easy to halve if it reads too busy. The header's "1/sqrt(2) phase speed" is really 0.354 c; left (KEEP VERBATIM).
6. ascii-decode: Matrix Speed multiplies absolute time (a speed slider that is the documented role; no stateless fix), left.
7. Thumbnails of all seven are marked stale by the ledger; refresh on a GPU machine.
