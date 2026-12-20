# Notes — 2026-12-13 drop hit kit + chronos crystal labyrinth

SwiftShader via `scripts/shader-minirender.mjs`. Not a real-GPU QA. PNG rows are storage order; a `gen-*` presents row 0 at the bottom.

## gen-drop-hit-kit

Helper: `public/shaders/_wof.wgsl` (already on main, bundled). The kit keeps bass, hit time, and phase in A(0,0) / A(1,0), tag -81.5, because `_wof` is stateless. Decay arguments are tripled so `_wof`'s `exp(-3t/decay)` matches the tuned tail. No `extraBuffer` envelope.

Default params `0.26, 0.44, 0, 0.85` → decay ~0.48 s, clip ~10 s, full kit, impact 0.85. The downbeat is phase 0.62 (t ≈ 6.18 s).

| Frame | nan | meanL | stdL | meanA | What it is |
|---|---|---|---|---|---|
| Build, t ≈ 1.6–1.9 s, 160² | 0 | 0.256 | 0.231 | 0.744 | Porch, cyan rail, countdown ring, ticks filling in. No hit yet. |
| Attack, t ≈ 6.30 s, 160² | 0 | 0.273 | 0.265 | 0.831 | Flash, shock line, small ring. Ticks are gone. |
| Tail, t ≈ 6.60 s (age ~0.4 s), 160² | 0 | 0.255 | 0.235 | 0.773 | Cyan ring, eight cyan/magenta shards, magenta ember under the hit. |
| Same tail on `SRC=img`, 160² | 0 | 0.583 | 0.153 | 0.773 | The synthetic photo shows through the ring and shards. |
| Click at (0.28, 0.66), age 0.1 s, during the build | 0 | 0.349 | 0.263 | 0.814 | The burst is off-center. The countdown stays at the middle. |
| T0=600, 128², 0.4 s | 0 | 0.287 | 0.245 | 0.744 | Finite. Phase matches the start of a segment (build, no hit). |

Slider sweep at the tail window, 128², percent of left-panel pixels moved (channel-sum > 12):

| Slider | Ends | Moved |
|---|---|---|
| Hit Decay 0 vs 1 | short ring vs long shards and ember | 72% |
| Clip Length 0 vs 1 | 6 s vs 15 s, so this window is a different phase of the segment | 92% |
| Kit Focus 0 vs 1 | full set vs afterglow solo | 65% |
| Impact 0 vs 0.85 | porch only vs the hit | 80% |

Silence adds nothing. Treble is a bounded angle on the shards; bass widens the ring by a pixel or two. Neither multiplies `u.config.x`.

Naga precommit passed. Dead-slider audit on this stem: 0 new. The partial audit rewrote `reports/dead_sliders_audit.json` and `.md`; both were restored.

## gen-chronos-crystal-labyrinth

HEAD at defaults `1.2, 0.5, 2, 1`, 160², 8 frames, tEnd 2 s: nan 0, meanL 0.662, stdL 0.207, meanA 0.482, frameMs 34. A folded blue-violet crystal, bright center, dark corridor corners.

Edit before the z-repeat, same inputs: nan 0, meanL 0.675, stdL 0.208, meanA 0.494, frameMs 35. 35% of pixels moved. The diff sits on the facet edges and the corridor valleys, not a new shape.

`mazeP` (z mirrored every 16) against that edit, same inputs: 1.5% of pixels moved, meanL 0.683, frameMs 44. The crystal the early flight hits is inside |z| < 8, where the mirror is the identity.

T0=600 before the mirror: nan 0, meanL 0.035, stdL 0.012. The flight has left the single fold; the frame is the background. After the mirror: nan 0, meanL 0.583, stdL 0.245, meanA 0.437, frameMs 64. Still the same crystal maze. A seam from the mirror is visible. The camera rate is still `time * 0.5`.

Slider sweep, 96², tEnd 1.2 s, same threshold:

| Slider | Moved |
|---|---|
| Dispersion 0.5 vs 3 | 65% |
| Gravity 0 vs 2, pointer down | 87% (the well is off while the pointer is up; that was already true) |
| Fractal Fold 1 vs 5 | 100% |
| Glow 0 vs 3 | 94% |

Fault clock: at silence the sine is `time * 0.7`, matching the old formula. Mids are a phase offset, not a rate.

Naga precommit passed. Dead-slider audit: 0 new. Saved param ids, names, defaults, and ranges are unchanged. A packing is unchanged.

## Not done

Real-GPU visual QA. `npm run upgrades:record` was not run; there is no commit yet. Catalog lists were not regenerated (CI does that). The queue has no item for this day plan, so nothing was claimed.
