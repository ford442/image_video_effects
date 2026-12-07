# NOTES — chunk 14, fork f3

## color-blindness (band (-249,-248], single texel (0,0))
- C read: **seam wipe wake** — `textureLoad(dataTextureC, vec2<i32>(0, 0), 0)`; texel (0,0) of A holds r = held seam x,
  g = clock (t mod 8 s), a = tag -248 - 0.99*fract(t/8). Held x chases the pointer, exact exp(-dt/0.12 s), valid only with tag in
  band and dt <= 0.5 s. The swept strip between held and live seam ramps from the new view (at the held edge) to the old one (at the
  live seam) — continuous on both sides — plus a faint ghost divider at the held x. Uniform branch: zero work while the seam is still.
  All other A texels = HEAD display RGBA (ACES); writeTexture unchanged in layout; depth passthrough unchanged.
- Other idea: **lost-colour fringe** — 0.03 uv band on the simulated side of the seam adds back max(original - simulated, 0) × 1.2.
  Alone at defaults: 2.3 % px >1/255, 0.7 % >4/255 (narrow band).
- Pointer-only read (nothing moves at defaults; mids seam is audio-only and inert): NOFB-isolated read at defaults 0.0 %.
  MPATH 0.2→0.8 across: 60 fps step (40 fr, 0.66 s) 9.2 % px >1/255, 7.3 % >4/255; 10 fps step (4.0 s) 1.5 % / 1.2 %.
- HEAD vs NEW defaults: 2.3 % / 0.7 %, meanL 0.494→0.494. Frame N vs N-1 at rest: 0.0 %.
- Zero-C / SEEDC=1,0,1,1: frame 1 and 3 identical to zero-C (0.0 %). Own-format seed with a stale clock: 0.0 %. Own-format seed
  with a clock that happens to match (0.1,0.1,0,-248.5): a wake from x=0.1 at frame 1 (10 % px >4/255), 1.5 % at frame 3, 0.7 % at
  frame 5, gone within ~0.7 s (τ 0.12 s) — accepted, cannot latch.
- T0=600 loud 1,1,1 (all params 1, and a seam sweep with down): nan 0, meanL 0.48–0.50, stable.
- Timing (noisy, load ~4): 256² paired median 1.20–1.54 over runs (16-round: 1.20/1.24/1.45), 384² 1.21–1.42; control 0.96–1.07.
  HEAD is a ~3.5 ms pass; a bare C(0,0) fetch alone measured 0.96–1.26 (the chunk-2 "first fetch" floor). AT RISK — please re-time.
  If trimming is needed, drop the ghost divider first.
- Slider sweep (NEW): p1 49.6 %, p2 49.6 %, p3 49.5 %, p4 29.4 % px. Dead-slider gate PASS.
- Open calls: none new (the "Unused" p4 name is HEAD's; not touched).

## light-leaks (band (-250,-249], per texel)
- C read: **emulsion fog memory** — `textureLoad(dataTextureC, coord, 0)`; A is now pure STATE per texel: r = held leak exposure
  (0..2, the native leak field), g = clock, b = 0, a = tag -249 - 0.99*fract(t/8). Lag follower held = now + (prev - now)·exp(-dt/0.5 s),
  valid only in band and dt <= 0.5 s. Deficit (held − now, clamp 0..1) drawn as a red-shifted fog (mix(leakColor, (1,.28,.08), .6)),
  screen-added AFTER ACES on writeTexture only. No colour history → a still photo cannot smear. writeTexture = HEAD display RGBA
  layout (alpha unchanged); depth passthrough unchanged. (A max()-hold first version showed 0 %: the per-step decay outran the slow
  drift; the lag follower shows it.)
- Other idea: **perforation beads** in leakField (so halation sees them): outer ~0.09 uv of the rebate streak modulated
  0.88..1.12 by a 14-hole sprocket pattern along the edge. Alone at defaults: 5.6 % px >1/255, 1.9 % >4/255, meanL unchanged.
- NOFB-isolated read: defaults (drift speed 0.2) 1.7 % px >1/255, 0 % >4/255 at 10 fps; 2.4 % / 0 % at 60 fps — weak at defaults
  (slow drift). Drift speed 1: 5.3 %/0.7 % (10 fps), 14.6 %/1.9 % (60 fps). MPATH sweep (rebate streak flips edges, mouse blob moves):
  36.7 %/10.6 % (10 fps), 55.4 %/41.7 % (60 fps), max Δ 0.26 — the old edge's streak fades as red fog (looked at; no washes, no
  stepped copies).
- HEAD vs NEW defaults: 6.2 % / 1.9 %, meanL 0.593→0.594. Frame N vs N-1: 5.2 % >1/255 (HEAD 5.1 %: native drift), 0 % >4/255.
- Zero-C / SEEDC 1,0,1,1 and warm 0.8,0.4,0.1,1 and own-format stale-clock seed: 0.0 % at frames 1 and 3.
- T0=600 loud 1,1,1 (all params 1; and pointer corner + down): nan 0, meanL 0.88 / 0.59, stable (bounded lag, gain < 1).
- Timing (load ~5): 256² paired median 1.20 (control 0.95); 384² 1.11 (control 1.06).
- Slider sweep (NEW): p1 75.0 %, p2 73.8 %, p3 100 %, p4 56.4 % px. Dead-slider gate PASS.
- Open calls: none new.

## Gates
Both: wgsl_precommit_gate PASS (naga skipped by that script; verify-naga-wasm PASS), dead sliders PASS, audit:extrabuffer PASS.
rg `textureLoad(dataTextureC`: color-blindness 1, light-leaks 1.
Incident: I briefly overwrote `<S>/headsrc14/{color-blindness,light-leaks}.wgsl` with the NEW files by a stray cp; restored at once
from `git show HEAD:` and confirmed byte-identical to the `copy-` controls (all timings above ran after the restore).
