# NOTES — chunk 7, fork f2

Harness: SwiftShader, 256², SRC=img, JSON defaults. Load average 24–29 throughout (10 forks), so every timing is NOISY.

## encaustic-wax-blackbody — band (-107,-106]
- C read, Idea 7 — **residual-heat melt wake**:
  - Per-texel `textureLoad(dataTextureC, coord, 0)`.
  - A is now STATE: (held heat, clock mod 8 s, 0, -106.5).
  - held = max(now, prev·exp(-dt/0.45 s)), valid only when dt ≤ 0.5 s and the tag is in band.
  - The deficit (held − now) adds a blackbody ember (ACES-mapped, additive, clamped) to writeTexture only.
- Idea 8 — **re-solidification crust front**: a pale matte line where the residual crosses 0.06–0.2.
- Rescues: none. A changed from colour to state (nothing else reads A). writeTexture alpha and depth are unchanged.
- Diff vs HEAD, static pointer (defaults, 60 fps step, 40 frames): 0.0 % px. A still photo is identical to HEAD.
- Read alone (NOFB vs FB), pointer path (0.3,0.4)→(0.7,0.6):
  - 60 fps step: 26.8 % px >1/255, meanL 0.334→0.351. Ember wake plus crust outline behind the pool.
  - 10 fps step: 4.2 % px. A short crust crescent; no stepped copies.
- Frame N vs N-1, static, 10 fps: 0.0 %.
- Seeds:
  - SEEDC magenta, warm 0.8,0.4,0.1 and in-band tag -106.5 with a foreign clock: 0.0 % vs zero-C at frame 3.
  - Frame 1 is HEAD-identical (no fade-in).
- T0=600, loud 1,1,1, mouse down plus path: nan 0, meanL 0.341. Bounded (max of a decayed value ≤ 1).
- Slider sweep min→max: p1 91 %, p2 100 %, p3 95 %, p4 99.9 % px. Dead-slider gate PASS.
- Timing, paired median NEW/HEAD (control):
  - 256²: 1.16 (1.03).
  - 384²: 1.14 (0.69).
  - The control swings, so these are noisy.
- Gates: precommit ✅, naga-wasm ✅, dead sliders PASS, extraBuffer PASS. rg `textureLoad(dataTextureC` = 1.

## tone-histogram — band (-108,-107]
- Chain check: tone-histogram-apply lists `prevShader: "tone-histogram"`, but nothing in src reads prevShader at runtime. It is
  not in multipassRegistry and no nextShader points at it, so this file is standalone with its own A/C.
- C read, Idea 9 — **spot-meter needle ballistics**:
  - Single texel `textureLoad(dataTextureC, vec2<i32>(0,0), 0)`.
  - A is now uniform STATE: (needle luma, clock, 0, -107.5).
  - needle = mix(reading, prev, exp(-dt/0.22 s)), valid only when dt ≤ 0.5 s and the tag is in band.
  - The needle feeds the stretch reference and the dodge/burn stops.
- Idea 10 — **emulsion halation**: a warm red fringe on the darker side of highlights. It reuses the four coarseMean taps (max
  luma), so there are no new fetches.
- Diff vs HEAD at defaults (static pointer): img 1.5 % px (halation only; the needle equals the reading); tex 9.2 % px.
- Read alone (NOFB vs FB), pointer path (0.2,0.3)→(0.8,0.7):
  - 60 fps step: 83 % px, meanL 0.515→0.592.
  - 10 fps step: 81 % px >1/255 (66 % >4/255), meanL 0.571→0.592.
  - Expected: it is a GLOBAL meter glide, i.e. a flat-window full-frame difference while the needle lags a fast-moving pointer.
    It is zero once the pointer rests (static FB vs NOFB 0.0 %). This is a full-frame effect by design (the meter is global).
- Frame N vs N-1, static: 79.9 % — the HEAD hash grain (time-varying), not the read (FB vs NOFB static = 0.0 %).
- Seeds:
  - SEEDC magenta, 0.3,0.4,0.1 and in-band tag with a foreign clock: 0.0 % at frames 1 and 3.
  - Off-canvas pointer: no NaN.
- T0=600, loud, pressed path: nan 0, meanL 0.612.
- Slider sweep: p1 99 %, p2 20 %, p3 33 %, p4 99 % px. Dead-slider gate PASS.
- Timing, paired median (control):
  - 256²: 1.65 (1.35), then re-run 1.11 (0.91).
  - 384²: 0.76 (1.04).
  - The added work is one texel load plus 4 max ops; the numbers are noise.
- Gates: precommit ✅, naga-wasm ✅, dead sliders PASS, extraBuffer PASS. rg = 1.

## Open calls (not fixed)
- encaustic: blackbody `radiance` pow(t/6.5,4) times `thermalIntensity` is then ACES'd and mixed in display space (HEAD's own HDR
  path); no double gamma was found.
- tone-histogram: the grain hash uses time*0.01 (continuously varying, frame-rate independent); no open call.
