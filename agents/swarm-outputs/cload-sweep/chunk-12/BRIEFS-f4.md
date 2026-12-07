# BRIEFS — chunk 12, fork f4 (conv-guided-filter-depth, parallax-shift)

## Frame graph (both files)
- Single pass, image category. `grep` finds no nextShader / multipassRegistry entry. ink-dispersion-guided.json only *mentions*
  conv-guided-filter-depth in prose (idea credits); it does not chain into it.
- HEAD: A = writeTexture = ACES display RGBA (alpha = guided-filter confidence | advanced alpha); nothing reads A/C.
  Depth out = input depth pass-through (0 = near per engine facts). No extraBuffer use. HEAD deterministic (two runs 0.0%).

## conv-guided-filter-depth — band (-211,-210]
Idea Card — C read: **lens focus settle (rack-focus hysteresis)**
- Subject: a depth-guided DoF filter with a pointer "focus aperture" (smaller radius / lower ε near the pointer).
- Temporal truth: a real focus pull is not instant; glass that has just been in focus relaxes back to the defocused blur over
  a fraction of a second while the new spot snaps sharp. Held per-texel aperture h = max(now, prev·exp(−dt/0.2 s)); valid only
  with this file's A.a tag and 0 < dt ≤ 0.5 s, else h = now (no fade-in, foreign C ignored).
- Read: per-texel `textureLoad(dataTextureC, pixel, 0)`; A holds STATE (held aperture, 0, 0, tag+clock), never colour → nothing
  can smear. h drives radius and ε exactly as HEAD's mouseFactor did. Cost: one load on a ≤15×15×2-tap kernel → noise.
- Visible: a sharp wake behind a moving pointer; still pointer = HEAD.
Idea Card — other: **focus peaking**
- A camera viewfinder outlines in-focus edges. Inside the (held) aperture, the existing vertical luma gradient (lumaN − centre,
  already fetched) adds a faint warm-white edge highlight after ACES on writeTexture only. Gain small; reported % px.
§12.1: not a reskin (state hold drives the filter); bounded (max of decayed state ≤ 1); 0 extra fetches beyond the C load.
Formula admission: first-order exponential hold (not the SATURATED spring overlay); focus peaking = viewfinder-native.

## parallax-shift — band (-212,-211]
Idea Card — C read: **viewpoint inertia (head-motion lag)**
- Subject: depth layers shift around a pointer-defined viewpoint. A viewer's head (and a handheld parallax rig) cannot jump:
  the viewpoint follows the pointer with first-order lag τ 0.12 s, exact step v = m + (v₀ − m)·exp(−dt/τ).
- Read: single texel `textureLoad(dataTextureC, vec2(0,0), 0)` (uniform state); A everywhere = (view.xy, 0, tag+clock).
  Valid only in band with 0 < dt ≤ 0.5 s, else v = pointer (snap; no fade-in). Geometry only.
Idea Card — other: **motion-parallax streak**
- Off-plane layers move further than on-plane ones when the viewpoint moves; during the move they blur along their own
  parallax motion. The per-frame viewpoint step (v − v₀) × depthDiff × shift is added to HEAD's existing CoC smear vector
  (no new fetches). Still pointer → zero step → HEAD.
§12.1: geometric, bounded (lag converges; streak capped), zero new texture fetches beyond the single C texel.

## Revision (after first measurements) — conv-guided-filter-depth
The per-texel "lens focus settle" hold was measured at 0.0 % px (NOFB isolation, moving pointer, img and tex sources): HEAD's
aperture is a broad Gaussian (σ≈0.29 uv) that changes by far less per frame than any decay, so a held max never exceeds the live
value. Replaced (before any commit) by **rack-focus pull with focus breathing**: the focus point is uniform state at C(0,0), racked
to the pointer by an exact first-order servo (τ 0.15 s); while the pull travels between depths, magnification shifts by
0.15 × (depth at pointer − depth at the racked focus), clamped ±4 %, and settles back to 1 (bit-exact HEAD geometry) when focus
lands. Focus peaking now uses the 2-tap luma gradient (one extra fetch on a ≤225-tap kernel).
