# NOTES — fork f4, chunk 10 (poly-art, mouse-chromatic-explosion)
Harness: 256², SRC=img, JSON defaults, mouse 0.5,0.5,0, audio 0.3,0.2,0.1 unless stated. MPATH = [[0.2,0.3,0],[0.8,0.7,0]].
Read alone = NEW vs same NEW with NOFB=1. Scratch: /tmp/claude-0/s/348013241724/scratchpad/c10f4/.

## poly-art — band (-171,-170]
- C read: Idea 5 "re-cut facet glint". `textureLoad(dataTextureC, pix, 0)` at the same texel. A = pure STATE: r = held glint 0..1,
  gb = Voronoi cell id (integers), a = -170 - 0.99*fract(t/8) (tag + clock). Event = valid C (band + dt ≤ 0.5 s) AND cell id
  changed, weighted 1 - smoothstep(0.05, 0.3, pointerDist) (the cleave is struck where the pointer works the lattice; without that
  weight the fisheye re-cut floods 60–80 % of the frame). held = max(event, prev·exp(-dt/0.15 s)). Glint drawn after ACES:
  + (1,0.97,0.9)·held·0.3·smoothstep(0.7,0.95,facetShade) (lit facets only). writeTexture = HEAD display colour + glint, alpha kept.
- Idea 6 "facet tumble": re-cut facet's shading normal tilted by hash·0.8·held, settles as held decays (state, pre-ACES — no C colour).
- HEAD vs NEW still pointer: 0.0 % (meanL 0.566 → 0.566) — both ideas are pointer-motion ideas (measured with MPATH).
- Read alone (MPATH): 60 fps step 28.4 % >1/255, 15.4 % >4/255, meanAbs 0.011; 10 fps step 15.9 % / 9.5 %, meanAbs 0.007.
  Glint alone (tumble off): 60 fps 11.5 % >4/255; 10 fps 6.9 %. Tumble alone (glint off): 60 fps 5.8 %; 10 fps 3.7 %.
  Sparkles localise around the pointer path (images pa_m0.66.png / pa_m4.0.png).
- Frame N vs N-1 (still): 0.0 % (same as HEAD). Frame 1 NEW = HEAD 0.0 %. HEAD deterministic (two runs 0.0 %).
- SEEDC=1,0,1,1 frame 3 (moving): 0.0 % vs unseeded. Own-band seed (0.9,3,5,-170.004): one-frame flash at frame 1 (whole frame,
  adversarial same-band C only), 0.0 % by frame 2/3/8.
- T0=600, audio 1,1,1, mouse down moving: nan 0, meanL 0.589 (bounded). Slider sweep (MPATH, 20 f): p0 85 %, p1 21 %, p2 70 %,
  p3 97 % px>4/255 — all live; nan 0 everywhere; dead-slider gate PASS.
- Timing (paired median NEW/HEAD, copy control): 256² 1.14 (ctl 1.00), 384² 1.10 (ctl 1.02) at load ~2. Earlier at load 20: 1.20/1.15 (noisy).
- Gates: precommit ✅, naga-wasm ✅, dead sliders PASS, audit:extrabuffer PASS → 4/4.

## mouse-chromatic-explosion — band (-172,-171]
- C read: Idea 3 "spectral comet trail". `textureLoad(dataTextureC, coord, 0)` same texel. A = STATE: r = held prism-light (the
  pointer glow exp(-d²·100)·prism·10, cut below 0.002), g = held wavelength 0..1 (430..680 nm), b = 0, a = -171 - 0.99*fract(t/8).
  held = max(now, prev·exp(-dt/0.25 s)) (valid band + dt ≤ 0.5 s); wavelength latches to now's spectrum-wheel wavelength where now
  dominates. Deficit (held - now)·0.5·depthFactor × spectrum(heldWave) drawn after ACES; still pointer → 0, photo never smeared.
  Work is branched to texels where the glow or a valid held value is non-zero (cost).
- Idea 4 "second-order spectrum ring": faint reversed (680→430 nm) annulus at r 0.22 (σ ~0.014) around the pointer, ∝ prismStrength,
  added pre-ACES with the halo (this frame's light, not C). Visible at defaults: 7.9 % px >4/255, meanAbs 0.003 (the whole HEAD→NEW
  diff at a still pointer: 10.0 % >1/255, meanL 0.327 → 0.330, meanA 0.873 unchanged).
- New helper visibleSpectrumRGB = branchless copy of wavelengthToRGB, verified identical (max err 0.0) on 420..700 nm; the branchy
  version cost ~+0.2x. Depth pass-through now reuses the `depth` already fetched (same texel/sampler, identical value) — cost only.
- Read alone (MPATH): 60 fps step 25.4 % >1/255, 16.0 % >4/255, meanAbs 0.005; 10 fps step with the same slow drag (0.2 u/s)
  1.5 % / 0.0 % (weak — the glow core is ~0.07 wide and moves 0.02 per 0.1 s); faster drag at 10 fps (10 f over 1 s) 20.0 % / 10.3 %.
  Trail is a spectral comet (green/yellow split by the wheel angle) — mc_read60_viz.png, mc_fast10_viz.png.
- Frame N vs N-1 still: 0.0 % (meanAbs 0.0002 = HEAD breathe). Moving 60 fps: 46.8 % >4/255 (pointer motion; HEAD moves too).
- Frame 1 read: 0.0 %. SEEDC magenta frame 3: 0.0 %. Own-band seed (1.2,0.5,0,-171.004): one-frame flash at frame 1, 0.0 % at frame 3.
- T0=600, audio 1,1,1, params 1,1,1,1, mouse down moving, ripple: nan 0, meanL 0.295 (HEAD 0.291) at 10 fps and 0.290 at 60 fps; read
  alone under that 2.5 % >1/255, 0 % >4/255 — bounded.
- Slider sweep (MPATH + ripple): p0 100 %, p1 100 %, p2 15.9 %, p3 93 % px>4/255; nan 0; dead-slider gate PASS.
- Timing: 256² 1.30 (ctl 0.99), 384² 1.27 (ctl 1.01) at load ~3; earlier versions 1.40–1.54 before the branch/branchless trims.
  Borderline — please re-time on a quiet box; the remaining cost is the per-texel C load + ring/trail math on a ~4 ms shader.
- Gates 4/4 (precommit ✅, naga-wasm ✅, dead sliders PASS, extrabuffer PASS).

## Open calls (not fixed)
- mouse-chromatic-explosion: `breathe = 1 + sin(time*1.2)…` multiplies the whole frame (HEAD); glow/halo colours are fixed, not
  spectral (HEAD). Depth-based alpha/attenuation treat depth 1 as far (consistent with engine depth 0 = near).
- poly-art: alpha = the seed sample's alpha (HEAD); fisheye re-scales the whole grid within r 0.5, so any pointer motion re-cuts a wide area (HEAD).
