# sonnet/batch-60 — coordinator review (2026-11-29)

Branch `sonnet/batch-60`, worktree `/root/iv-sonnet-batch-60`. All ten were 2nd+ pass.
All renders and timings are SwiftShader. **No real-GPU visual QA.**

## Verdicts (renders HEAD vs new; timing HEAD / HEAD-copy / new on a load ~4-6 box)

| id | verdict | meanL HEAD → new (t=4, 384x224) | cost vs HEAD |
|---|---|---|---|
| gen-cyber-organic-void-mycelium-pulsar | pass, near the cap | .115 → .137 | ~1.22-1.32× |
| gen-radiant-quantum-crystalline-forge | pass after coordinator cost trim; loud default change (rescue) | .313 → .246 | ~1.2-1.3× (was 1.4-1.5×) |
| gen-magnetic-storm | pass | .350 → .344 | ~1.07-1.22× |
| tornado-vortex | pass after review round; **new picture** (HEAD never drew a funnel) | .067 → .095 | ~1.0-1.1× |
| crystal-mosaic | pass after review round (ideas now quiet) | .409 → .401 | ~1.15-1.2× (one run 1.33) |
| tesseract-fold | pass | .324 → .332 | ~1.15× |
| crystal-illuminator | pass after review round (star facets faint) | .307 → .311 | ~1.1-1.2× |
| crystal-refraction | pass | .369 → .357 | ~1.1-1.15× |
| spec-quaternion-julia | pass; loud default change on the body (rescue) | .007 → .008 | ~1.1-1.2× |
| temporal-frequency-decomposition | pass after review round | .248 → .247 | ~1.0-1.06× |

## Review round (what was sent back)
- tornado-vortex: crossing near/far bands read as a woven diamond net → noise-warped streaks on one slant, dim far wall.
- crystal-mosaic: rotated contour tiles left near-black corner holes → rotation dropped, thin came-tone joint along the
  contour; gold tint read as orange blotches → only within the cursor lamp's reach.
- crystal-illuminator: pavilion triangles turned the photo to confetti (93 % px) → about halved, softened (54 % px).
- temporal-frequency-decomposition: Eulerian magnification left a stuck pixel and a long dashed trail through the output
  ring → dropped, replaced by a dim-only per-channel spectrum tint; glow drive ceiling added (rescue).
- Forge cost: spark loop trimmed by the coordinator (see NOTES, fork A).

## Open calls for the user
1. Default looks change loudly from rescues on forge (weld seams painted ~80 % of the body cream), tornado (no funnel
   was ever drawn) and quaternion julia (smooth cyan/yellow lobes were march overshoot).
2. temporal-frequency-decomposition is calmer than HEAD on motion and at high Glow; Glow saturates above ~.47 at full
   audio; Base Blend 0 is black on both (needs an engine input ring).
3. Pulsar: vertical twist seam with cut tubes remains, and the lattice shows upside down in Generative mode (same class
   as the earlier magmatic/abyssal call).
4. Quaternion julia is still tiny at default Zoom; the outer equipotential ring may read as a target ring.
5. crystal-mosaic gold/contour joints and the illuminator star facets are subtle at defaults; contour joints are ragged.
6. Tornado funnel is narrow on 16:9 and runs off the top edge; lightning is still HEAD's centred flash.
7. Rescues also change: refraction stone darker inside (Thickness had no RGB effect), storm pointer/seam, tesseract
   detail seams and the removed early exit, forge pointer position.

## Gates (final tree)
- `npm run verify:shaders:fix`: 11/11 · `npm run verify:toolchain-foundation`: 13/13 · `npm run build`: ok ·
  `npm run verify:clean-tree`: clean (search index unchanged by these definition edits)
- `npm run test:ci`: 2124 passed, 1 skipped, 1 failed — `WgslDraftSection` "a typed error shows naga's diagnostic";
  7/7 when the file runs alone; the batch touches nothing under `src/`.
- Extreme-input sweep after all revisions (min/max sliders, held pointer, ripples, loud audio, t=0 / t=300):
  0 NaN, 0 validation errors.
- Saved `params` identical on all ten. JSON: descriptions; `mouse-driven` / `upgraded-rgba` / `audio-reactive` tags
  where true; `x-meta.upgrade.params` added to the pulsar and crystal-refraction.
- `upgrades:record --ids=…`: 10 recorded. Thumbnails are stale until refreshed on a GPU machine.
