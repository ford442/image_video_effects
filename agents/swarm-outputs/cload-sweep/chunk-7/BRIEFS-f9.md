# BRIEFS — chunk 7, fork f9 (chroma-shift-grid, mouse-voronoi-mosaic)

## Frame graph
Both: single-pass image effects (interactive-mouse). `grep -rn <id> shader_definitions src/renderer/multipassRegistry.ts`: only
their own JSON; not in multipassRegistry, no nextShader into/out of them. C = previous frame's A in the same slot.
HEAD writes A = writeTexture = ACES display RGBA (alpha: grid = distortion strength × cell activity; mosaic = pane
transmission, opaque on the lead). Depth: pass-through (0 = near), untouched. Nothing else reads A, so A becomes pure
STATE (chunk-4 lesson); writeTexture keeps HEAD's rgb/alpha semantics exactly, apart from the new ideas.

New A layouts (state only, never colour):
- chroma-shift-grid: A = (held pointer wake, frame clock = time mod 8 s, held press, tag −120.5 ∈ band (−121,−120]).
- mouse-voronoi-mosaic: A = (held lead coverage, frame clock = time mod 8 s, solder heat, tag −121.5 ∈ band (−122,−121]).
History valid only if C.a is in the file's band and 0 ≤ dt ≤ 0.5 s; else the held values reset to "now" (no ghost, no heat,
no fade-in). Decay is real time, exp(−dt/τ).

## Idea Cards
### chroma-shift-grid
- **Idea 8 — pointer wake (lens memory)** [C read, per texel]. Cells the pointer has crossed keep their raised lens + chroma
  gain and let it relax: wake = max(pointerNow, held·exp(−dt/0.45 s)); the HEAD `pointer` term in lens k and chroma gain uses the
  wake. Native: the pointer-local gain is the effect's own interaction; a glass sheet springs back with a lag.
  Visible only while the pointer moves (MPATH). Bounded: wake ≤ 1, gain < 1 per step.
- **Idea 9 — finger-press dimple**: while the mouse is down, the cells near the pointer bow the other way (barrel instead of
  pincushion: lens k is pulled negative by press·pointer). The press eases in and out through C (A.b, τ 0.12 s) so it does
  not snap. Visible only with mouse down.
§12.1: no new params, sliders keep their meaning; the default (pointer still, not pressed) picture is unchanged → no static
smear possible (state, not colour). Formula admission: no SATURATED idea (pointer wake / press dimple are domain-native).

### mouse-voronoi-mosaic
- **Idea 8 — ghost came** [C read, per texel]. When a click re-cuts the panes, the old lead line does not vanish in one frame:
  A.r holds the raw lead coverage (max(leadNow, held·exp(−dt/0.35 s))); the deficit (held − now) is drawn as a fading dark
  seam (scaled by Glass Opacity like the real lead). Lead depends only on the ripple positions (not on the spinning pane
  contents), so a still frame / unchanged tessellation draws nothing.
- **Idea 9 — hot solder**: the opposite edge of the same read — a seam that just appeared (leadNow − held > 0) is fresh
  solder: heat = max(newSeam, heat·exp(−dt/0.5 s)) held in A.b, drawn as a dim amber→red glow on the lead that cools.
  First frame / invalid C: held = now → no false heat.
Both visible only when the ripple set changes (a click); measured with a harness copy that adds a ripple mid-run
(`agents/mr_render_c7f9.mjs`, RIPBIRTH=1: third ripple field = birth time after T0).
Formula admission: no SATURATED idea; came/solder are domain-native stained-glass ideas.

Open calls seen on HEAD (not fixed): mosaic with no clicks spins the whole frame about the top-left corner (cellCenter
(0,0), elapsed = time) and has no lead; pointer y uses storage rows (image effects, fine).
