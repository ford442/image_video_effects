# sonnet/batch-63 — coordinator review (2026-11-30)

Branch `sonnet/batch-63`, worktree `/root/iv-sonnet-batch-63`, from origin/main c062124f. All ten were 2nd+ pass.
All renders and timings are SwiftShader. **No real-GPU visual QA.**

## Verdicts
meanL: 768x432 (swarm, ferrofluid 512x288), t = 9, JSON defaults, mouse centre, audio .3/.2/.1 (images: thumbnail scene).
Cost is new / HEAD from the coordinator's re-timing with an identical-copy control (load ~3-5; controls ~0.8-1.1).

| id | verdict | meanL HEAD → new | cost | formula rows |
|---|---|---|---|---|
| gen-sentient-aether-plasma-nebula-moth | pass after review round; **orientation flipped** | .106 → .106 | ~1.0× | domain-native |
| parallax_depth_layers | pass after two rounds + coordinator tune; **subtle** | .387 → .387 | ~1.1× | domain-native |
| gen-alien-flora-ecosystem | pass; **orientation flipped** | .150 → .150 | ~1.1× | domain-native |
| gen-kimi-nebula | pass after review round; pointer y fixed | .574 → .575 | ~1.1-1.2× | domain-native |
| supernova-core | pass | .209 → .224 | ~1.25-1.3× (cap) | domain-native |
| interactive_neural_swarm | pass after review round; idea 7 now subtle | .068 → .070 | ~1.25-1.3× (cap) | domain-native |
| gen-hyperdimensional-bismuth-lattice | pass after review round | .155 → .157 | ~1.3× (cap) | domain-native |
| gen-auroral-ferrofluid-monolith | pass after review round | .310 → .311 | ~1.1× | domain-native |
| gen-biomechanical-neural-mycelium | pass | .146 → .149 | ~1.0-1.15× (on top of batch-58's ~1.28×) | domain-native |
| gemstone-fractures | pass; **loud default change from an idea** | .451 → .458 | ~1.15× | §12.2F Snell + native |

## Review rounds
- parallax: lamp-lit dust read as round white dots in rows → reworked → measured ~+0.3× cost for ~0.3% of pixels → removed and
  replaced with ripple glass → the first ripple (62 rad, .0085) tore card edges into ragged double lines → coordinator tuned to
  30 rad, .0065 (glass alone 3.23% of pixels >4/255).
- moth: storm tracks read as repeated coloured V glyphs → clustered, varied, tapered decays.
- Kimi: Herbig-Haro jets read as ruled line art with twin crescents → axis wander, mottling, ragged unequal bows, dust.
- swarm: back-propagating beads read as cream ornaments → own-hue tapered streaks (now 0.33-0.42% of pixels).
- bismuth: decant bead read as a detached button → smooth shading, soft edge, thinning neck.
- ferrofluid: droplets read as pasted glass marbles → pillar material, coverage AA, aurora veil; 9 → 7 loops.

## Orientation, checked in the running app
Dev server on this worktree, `?renderer=worker&testMode=1`, Generative input, `setGenerator` with HEAD (route-served) and new
source, `captureCanvasScreenshot`:
- alien flora HEAD: caps hang below their stems with the ground overhead. New: upright.
- nebula moth HEAD: eyespot (hind) wings on top. New: antennae up, hindwings below.
- Kimi nebula, pointer at (0.30, 0.22 from top): HEAD draws the ionized bubble at lower left (mirrored). New: under the pointer.
`GENERATIVE_BLIT_WGSL = makeBlitWGSL(false)` shows storage row 0 at the screen bottom. In an image-input slot chain the other
blit is used, so the two flips and the Kimi pointer change read the other way there.

## Open calls for the user
1. Loud default changes: flora and moth are flipped (rescues); gemstone's pavilion facets move ~97% of pixels (an idea; lower
   the `0.30` shift and `0.17` gain if too much).
2. Behaviour changes from other rescues: bismuth Iridescence 0 and 1 now differ (saved presets away from 0.5 shift hue);
   swarm default alpha .565 → .237 (visible only when stacked in a slot chain); ferrofluid breakup bands no longer jump with
   bass at long times; Kimi faint stars no longer re-roll every frame (their positions differ).
3. Subtle: parallax ripple glass shows mostly on contours, is always on, and its motion was not watched; parallax walls 2.7%;
   swarm idea 7 under 0.5% of pixels; bismuth decant bead partly hidden behind nearer facets.
4. Taste: ferrofluid droplets can still read as separate floating objects and fade behind heavy aurora; mycelium collars are bold
   stripes on near strands at Network Density 1.
5. At the cost cap: supernova, neural swarm, bismuth (some rounds read 1.34-1.48× on SwiftShader).
6. Left unfixed (HEAD behaviour): moth pointer x mirrored, camera flips past overhead, Time Rift near 1.0 tears wings; Kimi
   corner-pointer swirl smears gas; flora held-pointer nurture misses the ground under the cursor; supernova depth rises with
   ejecta density, gamma applied after ACES, rays flicker; swarm mist shows 24x24 blocks and growth cones swap to axons in one
   frame; bismuth Complexity slider weak.

## Gates (final tree)
- `npm run verify:shaders:fix`: 11/11 (no `src/contracts` changes) · `npm run build`: ok · `npm run verify:toolchain-foundation`: 13/13
- `npm run test:ci` at load ~25 (another session rendering): 2115 passed, 10 failed, 1 skipped; the six failing files rerun
  with `--testTimeout=60000 --no-file-parallelism`: 117/117 passed
- Extreme-input sweep (min / max sliders, held pointer, ripples, loud audio, t = 0 / 300 / 3600): 40/40 runs, 0 NaN, 0
  validation errors
- Saved `params` identical on all ten; only `description` changed in each definition
- `upgrades:record --ids=…` run for the ten. Thumbnails are stale until refreshed on a GPU machine.
## Committed tree (after merging origin/main 4e1350a6: #1755 and #1757)
- Only `public/shader-search-index.json` conflicted: main's copy plus our changed entry, then `npm run gen` (1419/1419
  embeddings reused). Upgrade ledger auto-merged; every entry matches its owning side.
- `npm run build` + `npm run verify:clean-tree`: pass · `verify:shaders` (no --fix): 11/11 · `verify:toolchain-foundation`: 13/13
- `npm run test:ci` on a quiet box: 233 files, 2125 passed, 1 skipped

These notes are gitignored and were committed with `git add -f`.
