# NOTES — chunk 12, fork f4 (SRC=img, defaults, mouse .5,.5,0, audio .3,.2,.1, 256², px >1/255 (>4/255))

## conv-guided-filter-depth — band (-211,-210], tag -210 - 0.99·fract(t/8)
- C read (Idea 4 "rack-focus pull with focus breathing"): `textureLoad(dataTextureC, vec2(0,0), 0)` — uniform focus point,
  exact first-order servo τ 0.15 s, valid only in band with 0 < dt ≤ 0.5 s (else snap → no fade-in). Breathing: uv scaled about
  the centre by 1 + 0.15·Δdepth(pointer − focus), clamped ±4 %; skipped when exactly 1. State only (A = focus.xy, 0, tag).
- Idea 5 "focus peaking": 2-tap luma gradient inside the aperture → mix toward warm white ×0.25, after ACES, writeTexture only.
- First version (per-texel held aperture) measured 0.0 % on img AND tex → replaced (see BRIEFS revision).
- HEAD vs NEW still pointer: img 0.7 % (0.5 %), meanL 0.517→0.517 (peaking only); tex source 46.6 % (32.7 %), meanAbs 0.018,
  meanL 0.500→0.518 — gratings are all edges, so peaking is broad there (report: > 3 % px on textured content).
- Read alone (NOFB), diagonal drag: img 60 fps 0.5 % (0.3 %), 10 fps 0.6 % (0.1 %) — weak, the synthetic depth along that path is
  nearly flat; fast horizontal flick across depth: 55.5 % (11.6 %); tex 60 fps 33.1 % (17.9 %), 10 fps 12.5 % (0.8 %).
- Frame N vs N-1 (still): 0.0 % HEAD and NEW. Frame 1 HvsN 0.7 % (peaking) → no fade-in.
- Seeds @f3 (pointer 0.3,0.6): magenta, warm, own-band stale-clock: 0.0 %. T0=600 + loud + pressed drag: nan 0, meanL 0.56 = HEAD.
- Sliders (min→max, >1/255 (>4/255)): 40.4 (3.8) / 0.8 (0.0) / 10.8 (0.4) / 4.8 (0.6) — Edge Sensitivity weak on HEAD too.
- Timing (load 16–28, noisy): 1.18 @256 (ctl 1.02), 1.02 @384 (ctl 1.06). Gates 4/4.
- Open calls: HEAD's pointer aperture is nearly inert on smooth photos (0.0 % px moving the pointer 0.2→0.8 on HEAD);
  radius is `i32(...(1 + bass·0.25))` so bass pops the kernel size in integer steps; `mouseDown` unused.

## parallax-shift — band (-212,-211], tag -211 - 0.99·fract(t/8)
- C read (Idea 5 "viewpoint inertia"): `textureLoad(dataTextureC, vec2(0,0), 0)` — uniform viewpoint, exact first-order lag
  τ 0.12 s, same validity test; A everywhere = (viewpoint.xy, 0, tag). Geometry only.
- Idea 6 "motion-parallax streak": per-frame viewpoint step × |layer depth − focus| × shift ×40 (cap 0.03 uv) added to HEAD's CoC
  smear vector + mix weight; no new fetches. Still pointer → streak 0 → bit-exact HEAD.
- HEAD vs NEW still pointer: 0.0 %. Frame 1: 0.0 %. N vs N-1 still: 0.0 % (HEAD also 0.0 %).
- Moving pointer (diagonal), read alone: 60 fps 36.8 % (15.8 %) meanL 0.376→0.379; 10 fps 29.1 % (13.1 %); streak alone at
  60 fps 29.2 % (13.1 %). Smooth, no stepped copies in the 10 fps PNG.
- Seeds @f3: magenta, warm, own-band stale-clock: 0.0 %. T0=600 + loud + pressed drag: nan 0, meanL 0.404 (HEAD 0.400).
- Sliders: 88.9 (54.0) / 79.3 (45.6) / 0.0 (0.0) / 100 (99.6). Edge Zoom (depthWeight) drives alpha only — 0 % RGB on HEAD too.
- Timing (load 16–28, noisy): 1.12 @256 (ctl 1.05), 1.03 @384 (ctl 1.05). Gates 4/4.
- Open calls: Edge Zoom slider name vs alpha-only effect; uv lacks the half-texel offset (HEAD).
