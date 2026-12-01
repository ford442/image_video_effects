# NOTES — fork D (opus/batch-40)

Renders: 384x384, SRC=img thumbnail-scene, defaults 0.5x4, mouse (0.5,0.5,0), 20 frames. Scratch: <S>/d/.

## vortex-warp-coupled
- Idea 4 Rankine funnel depression: h = -D*Omega*(1-r/R)^2, slope refracts toward the core + shades the wall (light
  upper-left). Bass: D*(1+0.9*bass). Alone: 15.1% px moved at defaults.
- Idea 5 azimuthal streamline smear: 4 jittered taps back along the rotation arc, arc = clamp(totalAngle*0.5, ±0.45)
  *(1+0.8*mid). Alone: 2.9% at defaults (arc is small at default twist; strong at high Twist/Strength).
  First version (uncapped arc) gave discrete ghost plates at max twist -> capped + stratified jitter (now fine grain).
- Audio: plasmaBuffer[0].xy (bass, mids) clamped [0,1]; 14.8% px moved silence vs bass=mid=1. No time*audio phase.
- A packing unchanged (vel.xy, curl, dens + track texels (0,0)/(1,0)). No rescues.
- HEAD -> NEW defaults: 15.4% px, meanL 0.345 -> 0.343. T0=600 max params + audio: no NaN.
- Timing 12 rounds: NEW/HEAD min 1.16, p25 1.12 (HEAD-copy control 1.11 / 0.85) -> within cap.
- Note: file has no ACES and no upgraded-rgba tag; left as HEAD (not this batch's floor).

## spectral-bleed-confine
- Idea 3 wall-pressure chromatic fringe: R sampled up its own gradient, B down its own, by rho_c*min(2.5*diffRadius*
  (1+0.8*mid), 4) texels, weighted by edgeMask; G is reference. Alone: 18.4% px at defaults. First try (all channels
  down-gradient) darkened meanL by 1.1% -> switched to R/B opposite signs (mean-neutral).
- Idea 4 kink/sausage beading: glow *= 1 + (0.55+0.35*bass)*aniso*cos(dot(px,tng)*0.45 - 1.3t); mean-1 so the
  energy-moving halo stays energy-neutral; gated by tensor coherence (incoherent texture -> speckle otherwise).
  Alone: 19.8% px at defaults.
- Audio: silence vs 1,1,1: 21.9% px moved.
- A packing unchanged (ACES display RGBA + semantic alpha; C exact).
- HEAD -> NEW defaults: 21.1% px, meanL 0.446 -> 0.447. T0=600 max params + held + full audio: no NaN; some
  residual cyan/red speckle on the thin white bars (fringe across 4px stripes) — extreme settings only. Open call.
- Timing 4 rounds: NEW 1394 ms vs HEAD-copy 1426 ms (HEAD 1967 noisy) -> ~1.0x.

Gates (both): wgsl_precommit_gate OK, naga-wasm OK, dead-slider AUDIT PASS, audit:extrabuffer PASS.
JSON: description appended, `audio-reactive` added to features; params untouched.
