// ═══════════════════════════════════════════════════════════════════
//  Murmuration Phantom
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-10, 2026-10-19, 2026-12-14, 2026-12-27
//  Ideas: banking agitation waves; marginal opacity; scale-free correlated turn; heading-defect eye;
//    fringe birds resolve (thin margin becomes individual starlings, P(bird) ∝ density);
//    flow-carried wake (C fetched at the curl-flow back-trace, trail streams with the flock);
//    roost pour (every ~90 s the flock drains in a twisting funnel down into a reed-bed roost
//    on the horizon, domain-native); flap-and-glide fringe birds (each resolved starling
//    alternates wings-out and wings-tucked on its own phase, domain-native);
//    flock shadow on the flooded field (the stored flock summed per column shades the wet ground
//    and low mist, music); dusk cooling (the earth's shadow and its pink belt rise behind the
//    roost, higher while the flock pours, music); wingtip streaks (paired vortex threads off
//    fringe birds on a hard bank, along their own heading: hold, click, bass)
//  Default look: the 2026-12-27 ideas wait for sound, a hold or a click; at rest nothing changes
//  A packing: ACES display RGBA in A (alpha = flock sky-coverage 1-T plus glint/scatter;
//    C.rgb read back as colour history, C.a inverted as approximate trail density), taken before
//    the 2026-12-27 layers so they never feed back; texel (0,0), hidden under the ground where
//    alpha is always 1, holds play (slewed loudness 0..1) as alpha = play + PLAY_BASE
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"
// zoom_params: .x = Flock Size, .y = Shape Morph, .z = Glint Intensity, .w = Cohesion

fn h2(p: vec2<f32>) -> f32 {
  let q = fract(p * vec2<f32>(0.1031, 0.1030));
  return fract(dot(q, q + vec2<f32>(33.33)));
}

fn h3(p: vec3<f32>) -> f32 {
  let q = fract(p * vec3<f32>(0.1031, 0.1030, 0.0973));
  return fract(dot(q, q.yxz + vec3<f32>(33.33)));
}

fn n2(p: vec2<f32>) -> f32 {
  let i = floor(p); let f = fract(p);
  let u = f * f * (3.0 - 2.0 * f);
  return mix(mix(h2(i), h2(i + vec2<f32>(1.0, 0.0)), u.x),
             mix(h2(i + vec2<f32>(0.0, 1.0)), h2(i + vec2<f32>(1.0, 1.0)), u.x), u.y);
}

fn n3(p: vec3<f32>) -> f32 {
  let i = floor(p); let f = fract(p);
  let u = f * f * (3.0 - 2.0 * f);
  return mix(mix(mix(h3(i + vec3<f32>(0.0, 0.0, 0.0)), h3(i + vec3<f32>(1.0, 0.0, 0.0)), u.x),
                 mix(h3(i + vec3<f32>(0.0, 1.0, 0.0)), h3(i + vec3<f32>(1.0, 1.0, 0.0)), u.x), u.y),
             mix(mix(h3(i + vec3<f32>(0.0, 0.0, 1.0)), h3(i + vec3<f32>(1.0, 0.0, 1.0)), u.x),
                 mix(h3(i + vec3<f32>(0.0, 1.0, 1.0)), h3(i + vec3<f32>(1.0, 1.0, 1.0)), u.x), u.y), u.z);
}

fn fbm2(p: vec2<f32>) -> f32 {
  var f = 0.0; var a = 0.5; var x = p;
  for(var i = 0; i < 4; i++) { f += a * n2(x); x *= 2.03; a *= 0.5; }
  return f;
}

fn fbm3(p: vec3<f32>) -> f32 {
  var f = 0.0; var a = 0.5; var x = p;
  for(var i = 0; i < 4; i++) { f += a * n3(x); x *= 2.03; a *= 0.5; }
  return f;
}

fn pot(p: vec2<f32>, t: f32) -> f32 {
  return n3(vec3<f32>(p, t * 0.1)) + 0.5 * n3(vec3<f32>(p * 2.0, -t * 0.15)) + 0.25 * n3(vec3<f32>(p * 4.0, t * 0.2));
}

fn curl(p: vec2<f32>, t: f32) -> vec2<f32> {
  let e = 0.008;
  let ddx = (pot(p + vec2<f32>(e, 0.0), t) - pot(p - vec2<f32>(e, 0.0), t)) / (2.0 * e);
  let ddy = (pot(p + vec2<f32>(0.0, e), t) - pot(p - vec2<f32>(0.0, e), t)) / (2.0 * e);
  return vec2<f32>(ddy, -ddx);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// ═══ CHUNK: hue-preserve-clamp (from AGENTS.md) ═══
fn huePreserveClamp(c: vec3<f32>, maxLum: f32) -> vec3<f32> {
  let l = dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
  return c * min(1.0, maxLum / max(l, 1e-4));
}

// ═══ CHUNK: ign-dither (from AGENTS.md) ═══
fn ign(p: vec2<f32>) -> f32 {
  return fract(52.9829189 * fract(dot(p, vec2<f32>(0.06711056, 0.00583715))));
}


// Marginal opacity: optical depth saturates toward TAU_MARGINAL (T ≈ 0.18..0.3
// at the core) instead of going fully black — starling flocks self-organise
// so light still passes through (Pearce et al. 2014).
const TAU_MARGINAL: f32 = 1.35;
const TAU_KNEE: f32 = 0.15;

fn flockOpticalDepth(d: f32, tauMax: f32) -> f32 {
  let dd = max(d, 0.0);
  return tauMax * dd / (dd + TAU_KNEE);
}

// Approximate inverse of coverage = 1 - exp(-flockOpticalDepth(d)) for feedback
fn densityFromCoverage(cov: f32, tauMax: f32) -> f32 {
  let tau = -log(max(1.0 - clamp(cov, 0.0, 0.999), 1e-3));
  let tn = min(tau / tauMax, 0.95);
  return TAU_KNEE * tn / (1.0 - tn);
}

// A.a of texel (0,0) is play + PLAY_BASE, so -2..-1: no display alpha, no other shader's data.
const PLAY_BASE: f32 = -2.0;

// Banking agitation wave: birds tilting in sequence expose wings broadside
// (dark) or edge-on (light); the wave propagates outward from the predator.
fn bankingWave(distToPredator: f32, t: f32, agitation: f32) -> f32 {
  let front = sin(distToPredator * 18.0 - t * 6.0);
  let band = smoothstep(-0.2, 0.9, front);
  return mix(1.0, mix(0.35, 1.25, band), clamp(agitation, 0.0, 1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let res = u.config.zw;
  if(f32(global_id.x) >= res.x || f32(global_id.y) >= res.y) { return; }
  let coord = vec2<i32>(global_id.xy);
  let dims = vec2<i32>(textureDimensions(dataTextureC));
  let uv = (vec2<f32>(global_id.xy) - 0.5 * res) / res.y;
  let t = u.config.x;
  let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);
  let flockSize = mix(0.3, 1.2, u.zoom_params.x);
  let shapeMorph = clamp(u.zoom_params.y + mids * 0.15, 0.0, 1.0);
  let glintIntensity = u.zoom_params.z;
  let cohesion = u.zoom_params.w;
  let held = clamp(u.zoom_config.w, 0.0, 1.0);
  // Music gate: loudness slewed across frames (up in ~0.6 s, down in ~3 s, back to exactly 0).
  let gateState = textureLoad(dataTextureC, vec2<i32>(0), 0).a - PLAY_BASE;
  let playPrev = select(0.0, gateState, gateState >= 0.0 && gateState <= 1.0);
  let loud = clamp((bass + mids + treble) * 1.2, 0.0, 1.0);
  let play = clamp(playPrev + clamp(loud - playPrev, -0.006, 0.03), 0.0, 1.0);
  let mouse = (genPointerUv() - 0.5) * vec2<f32>(res.x / res.y, 1.0);
  var center = vec2<f32>(sin(t * 0.2) * 0.3, cos(t * 0.15) * 0.2);
  let mDist = length(uv - mouse);
  // Predator disturbance: hovering pushes the flock, holding is a stoop (stronger, wider)
  center += normalize(uv - mouse + vec2<f32>(0.001)) * exp(-mDist * mix(4.0, 2.5, held)) * (0.5 + held * 0.35);
  var scatter = 0.0;
  var waveSeed = 0.0;
  let rc = min(u32(u.config.y), 50u);
  for(var i = 0u; i < rc; i++) {
    let rp = u.ripples[i];
    let elapsed = t - rp.z;
    if(elapsed > 0.0 && elapsed < 2.0) {
      let rd = length(uv - (genRippleUv(i) - 0.5) * vec2<f32>(res.x / res.y, 1.0));
      scatter += exp(-rd * 8.0) * sin(elapsed * 10.0) * exp(-elapsed * 2.0);
      waveSeed = max(waveSeed, exp(-elapsed * 1.5));
    }
  }
  var p = (uv - center) / flockSize;
  // Idea: scale-free correlation — one long-wavelength turn shared across the flock.
  p += curl(p * 0.42 + vec2<f32>(3.2, 1.4), t * 0.45) * (0.10 + cohesion * 0.28);
  let curlLocal = curl(p, t);
  let flow = curlLocal * 0.4;
  p += flow;
  p += curl(p * 1.7 + vec2<f32>(1.0), t * 0.8) * 0.2;
  let phi = 1.6180339887;
  let angle = atan2(p.y, p.x);
  let radius = length(p);
  let spiral = sin(angle * phi + radius * 8.0 - t * 0.5) * 0.5 + 0.5;
  let sphere = radius - 0.5;
  let torus = length(vec2<f32>(radius - 0.35, p.y * 0.3)) - 0.2;
  let wave = abs(p.y - sin(p.x * 4.0 + t * 0.3) * 0.25) - 0.12;
  let s1 = mix(sphere, torus, smoothstep(0.0, 0.33, shapeMorph));
  let s2 = mix(s1, wave, smoothstep(0.33, 0.66, shapeMorph));
  let shape = mix(s2, fbm2(p * 2.0 + t * 0.1) * 0.4 - 0.15, smoothstep(0.66, 1.0, shapeMorph));
  let mask = smoothstep(0.15, -0.05, shape) * spiral;
  let n1 = fbm3(vec3<f32>(p * 3.0, t * 0.2));
  let n2 = fbm3(vec3<f32>(p * 6.0 + flow * 3.0, t * 0.15));
  var density = (n1 * 0.7 + n2 * 0.3) * mask * cohesion * (1.0 + bass * 0.5);

  // ── Idea 1: banking agitation waves radiating from the predator ──
  // Always faintly present near the predator; a held stoop or a click drives full waves.
  let agitation = (0.25 + held * 0.75 + waveSeed * 0.6 + bass * 0.2) * exp(-mDist * 1.2) * smoothstep(0.0, 0.05, mask);
  let bank = bankingWave(mDist, t, agitation);
  density *= bank;

  // Idea: heading defect — a clear eye where flock vorticity changes sign.
  let curlX = curl(p + vec2<f32>(0.06, 0.0), t);
  let curlY = curl(p + vec2<f32>(0.0, 0.06), t);
  let vort = (curlY.y - curlLocal.y) / 0.06 - (curlX.x - curlLocal.x) / 0.06;
  let eye = exp(-vort * vort * 9.0) * mask * smoothstep(0.62, 0.18, radius);
  density *= 1.0 - eye * (0.55 + cohesion * 0.35);

  // ── Idea 7: roost pour ──
  // At dusk a murmuration ends by pouring into its roost: the underside of the
  // flock drains in a narrowing, twisting funnel down to the reed bed. A slow
  // fixed-rate cycle (~90 s) opens the pour; bass deepens it. The funnel runs
  // from the flock centre to the horizon, its streaks stream downward, and the
  // flock thins while it drains.
  let horizonY = -0.44;
  let pour = smoothstep(0.45, 0.85, 0.5 + 0.5 * sin(t * 0.07 + 1.0)) * (0.85 + bass * 0.3);
  let funnelS = (center.y - uv.y) / max(center.y - horizonY, 0.05);
  let funnelX = uv.x - center.x - sin(funnelS * 3.4 + t * 0.6) * 0.05 * funnelS;
  let funnelW = mix(0.17, 0.022, pow(clamp(funnelS, 0.0, 1.0), 0.7)) * flockSize;
  let funnelMask = smoothstep(funnelW, funnelW * 0.25, abs(funnelX)) * step(0.0, funnelS) * step(funnelS, 1.0);
  let funnelStreak = fbm2(vec2<f32>(funnelX * 22.0 / flockSize, funnelS * 5.0 + t * 1.3));
  let funnel = funnelMask * pour * smoothstep(0.3, 0.75, funnelStreak) * (1.0 - funnelS * 0.35) * cohesion;
  density = density * (1.0 - pour * 0.3) + funnel * 0.55;

  // ── Idea 5: fringe birds resolve into individual starlings ──
  // The density is a continuum, but a flock is a point process: only where
  // birds overlap does it read as smoke. In the thin margin the field is
  // swapped for bird specks on a jittered flock-space grid, each present with
  // probability ∝ density, so the edge breaks into single starlings while the
  // core stays continuous. The grid rides p, so birds travel with the flow.
  let birdGrid = p * 72.0;
  let birdCell = floor(birdGrid);
  let birdJit = vec2<f32>(h2(birdCell + vec2<f32>(7.1, 3.3)), h2(birdCell + vec2<f32>(19.3, 11.7)));
  let birdOff = fract(birdGrid) - (vec2<f32>(0.2) + birdJit * 0.6);
  // Slightly wider than tall: wings out, seen from below.
  // ── Idea 8: flap-and-glide ── each bird beats on its own phase: wings out
  // (wide, flat speck) gives way to wings tucked (small, round) in short bursts.
  let flapPhase = h2(birdCell + vec2<f32>(5.1, 27.3));
  let flap = smoothstep(0.2, 0.8, 0.5 + 0.5 * sin(t * 7.0 + flapPhase * 6.2832))
           * step(0.35, fract(t * 0.6 + flapPhase));
  let birdD = length(birdOff * mix(vec2<f32>(0.75, 1.6), vec2<f32>(1.35, 1.35), flap));
  let birdHere = step(h2(birdCell + vec2<f32>(3.7, 41.9)), clamp(density * 3.0, 0.0, 1.0));
  let bird = birdHere * smoothstep(0.2, 0.06, birdD);

  // ── Idea 11: wingtip streaks ──
  // On a hard bank the air condenses off the wingtips. Birds near the predator, in the
  // bright (broadside) half of the banking band, pull two short threads backwards along
  // their own heading. The bird grid is reused, so every pair of threads has its starling.
  let hardBank = clamp(held * 0.85 + waveSeed * 0.8 + bass * play * 0.55, 0.0, 1.0) * smoothstep(0.75, 0.12, mDist)
               * smoothstep(0.1, 0.9, sin(mDist * 18.0 - t * 6.0));
  var streak = 0.0;
  if (hardBank > 0.01 && density > 0.001) {
    let heading = curlLocal / max(length(curlLocal), 1e-4);
    let threadW = max(0.07, 60.0 / (res.y * flockSize));
    for (var si = 0; si < 4; si++) {
      let sCell = floor(birdGrid + heading * f32(si) * 0.6);
      let sJit = vec2<f32>(h2(sCell + vec2<f32>(7.1, 3.3)), h2(sCell + vec2<f32>(19.3, 11.7)));
      // A share of the birds that are drawn here, never all of them.
      let sHere = step(h2(sCell + vec2<f32>(3.7, 41.9)), clamp(density * 3.0, 0.0, 1.0) * 0.3);
      let back = sCell + vec2<f32>(0.2) + sJit * 0.6 - birdGrid;
      let along = dot(back, heading);
      let across = abs(back.x * heading.y - back.y * heading.x);
      let tipGap = (across - 0.26) / threadW;
      streak = max(streak, sHere * exp(-tipGap * tipGap) * smoothstep(0.0, 0.15, along) * (1.0 - smoothstep(0.5, 1.8, along)));
    }
    // Thin air only: inside the smooth core the threads would merge into haze.
    streak *= hardBank * smoothstep(0.0, 0.05, max(mask, funnelMask * pour)) * (1.0 - smoothstep(0.12, 0.35, density));
  }
  let fringe = smoothstep(0.0, 0.03, density) * (1.0 - smoothstep(0.07, 0.28, density)) * smoothstep(0.0, 0.05, max(mask, funnelMask * pour));
  density = mix(density, max(density * 0.3, bird * 0.5), fringe);

  let ex = 0.01;
  let dx = fbm3(vec3<f32>((p + vec2<f32>(ex, 0.0)) * 3.0, t * 0.2)) * mask -
           fbm3(vec3<f32>((p - vec2<f32>(ex, 0.0)) * 3.0, t * 0.2)) * mask;
  // Edge-on birds on the light side of a banking band catch the low sun
  let edge = abs(dx) * 25.0 * treble * glintIntensity * (1.0 + max(bank - 1.0, 0.0) * 2.0);
  let indigo = vec3<f32>(0.098, 0.098, 0.439);
  let violet = vec3<f32>(0.541, 0.169, 0.886);
  let sunset = vec3<f32>(1.0, 0.271, 0.0);
  let silver = vec3<f32>(0.753, 0.753, 0.753);
  // Rescue: the twilight gradient was only drawn under the flock, so empty sky
  // was flat indigo. It now grades from sunset at the horizon to indigo overhead.
  let skyY = uv.y / 0.5;
  let twilightSky = mix(sunset * 0.55 + violet * 0.15, indigo * 0.8, smoothstep(-1.0, 1.0, skyY));
  var col = mix(mix(indigo, twilightSky, 0.6), violet, clamp(density * 2.0, 0.0, 1.0));
  col = mix(col, sunset, smoothstep(0.4, 0.9, density + edge * 0.5));
  col += silver * edge * (1.0 + treble);
  col += violet * smoothstep(0.3, 0.8, density) * 0.3;
  let shadow = 1.0 - smoothstep(0.0, 0.5, density);
  col = mix(col, col * vec3<f32>(0.6, 0.7, 1.0), shadow * 0.5);
  col += vec3<f32>(0.8, 0.7, 0.9) * scatter * 0.5;

  // ═══ trail-accumulation — exact load of previous A (display RGBA) ═══
  let tauMax = TAU_MARGINAL * mix(0.8, 1.4, cohesion);
  // ── Idea 6: flow-carried wake ──
  // The smoke a flock leaves rides the same air the birds steer in. C (colour
  // history + C.a trail density) is fetched at the curl-flow back-trace
  // (semi-Lagrangian, exact integer load, ≤3 px/frame) instead of in place.
  let wakeShift = clamp(flow * flockSize * res.y * 0.008, vec2<f32>(-3.0), vec2<f32>(3.0));
  let wakeCoord = coord - vec2<i32>(round(wakeShift));
  let wakeTexel = clamp(wakeCoord, vec2<i32>(0), dims - vec2<i32>(1));
  var prevTrail = textureLoad(dataTextureC, wakeTexel, 0);
  if (all(wakeTexel == vec2<i32>(0))) { prevTrail.a = 1.0; }   // the gate texel; its alpha is the ground's
  let prevDensity = densityFromCoverage(prevTrail.a, tauMax);
  let trailDecay = 0.93 - bass * 0.04;
  let trailDensity = max(density, prevDensity * trailDecay);
  col = mix(col, prevTrail.rgb * 0.92, 0.05 + bass * 0.01);

  // ── Idea 2: marginal opacity — sky transmits through the saturated flock ──
  let tau = flockOpticalDepth(trailDensity, tauMax);
  let transmit = exp(-tau);
  let silhouette = vec3<f32>(0.03, 0.025, 0.06);
  // Birds absorb (dark silhouettes); the transmitted fraction keeps sky glow alive in the core
  let flockLayer = mix(col, silhouette + twilightSky * transmit, (1.0 - transmit) * 0.45);
  col = mix(col, flockLayer, smoothstep(0.0, 0.1, trailDensity));

  // Idea 7: the reed bed the flock pours into, a dark band along the horizon
  // with a warm sunset rim on the plume heads; the funnel lands in it.
  let reedX = uv.x * 160.0;
  let reedH = 0.02 + 0.05 * fbm2(vec2<f32>(reedX * 0.08, 3.1)) + 0.018 * h2(vec2<f32>(floor(reedX), 9.0));
  let reedSway = sin(t * 0.9 + floor(reedX) * 0.37) * 0.003;
  let reedTop = horizonY + reedH + reedSway;
  let reedStem = smoothstep(0.42, 0.18, abs(fract(reedX) - 0.5));
  let reed = max(step(uv.y, horizonY + 0.012), step(uv.y, reedTop) * reedStem);
  let reedRim = exp(-abs(uv.y - reedTop) * 260.0) * reedStem * (1.0 - step(uv.y, horizonY + 0.012));
  col = mix(col, vec3<f32>(0.025, 0.02, 0.035), reed);
  col += sunset * reedRim * 0.35;

  let caStr = 0.003 * (1.0 + bass) + density * 0.001;
  col = vec3<f32>(col.r + caStr, col.g, col.b - caStr * 0.5);

  var outCol = acesToneMap(huePreserveClamp(max(col, vec3<f32>(0.0)) * 1.2, 2.5));
  outCol += (ign(vec2<f32>(coord)) - 0.5) / 255.0;
  outCol = clamp(outCol, vec3<f32>(0.0), vec3<f32>(1.0));
  // Semantic alpha: flock sky-coverage (1 - T), plus glints and click scatter
  let coverage = 1.0 - transmit;
  let a = clamp(max(coverage + (edge * 0.8 + abs(scatter) * 0.3) * transmit, reed), 0.0, 1.0);
  let finalColor = vec4<f32>(outCol, a);

  // ── Display-only layers: music, hold and click. They are left out of A. ──
  var shown = finalColor;
  if (play > 0.0 || streak > 0.0) {
    var lit = col;
    let up = uv.y - horizonY;
    let clearSky = transmit * (1.0 - reed);

    // ── Idea 10: dusk cooling ──
    // The earth's shadow rises opposite the sunset: slate blue on the horizon with the pink
    // belt of Venus along its top. It stands highest behind the roost, and climbs with the pour.
    let shadowTop = (0.09 + 0.16 * pour) * (0.55 + 0.45 * exp(-pow((uv.x - center.x) * 1.3, 2.0)));
    let earthShadow = 1.0 - smoothstep(shadowTop * 0.45, shadowTop * 1.25, up);
    let belt = exp(-pow((up - shadowTop * 1.35) / (shadowTop * 0.45), 2.0));
    let cooling = play * clearSky * (0.5 + 0.3 * pour);
    lit = mix(lit, vec3<f32>(0.075, 0.1, 0.25), earthShadow * cooling);
    lit = mix(lit, vec3<f32>(0.62, 0.27, 0.36), belt * cooling * 0.3);

    // ── Idea 9: shadow on the flooded field ──
    // Column sum of last frame's flock coverage, from above the reeds to the top of the sky.
    if (up < 0.16) {
      var column = 0.0;
      var weights = 0.0;
      // Wide and soft: every row is read at its own offset, so no single column shows an edge.
      for (var ci = 0; ci < 7; ci++) {
        for (var cj = 0; cj < 6; cj++) {
          let side = (f32(ci) - 3.0 + f32(cj) / 6.0 - 0.42) * 0.04;
          let weight = exp(-side * side * 130.0);
          let at = vec2<f32>(uv.x + side, -0.2 + f32((cj * 5 + ci * 2) % 12) * 0.058);
          let cc = clamp(vec2<i32>(at * res.y + 0.5 * res), vec2<i32>(0), dims - vec2<i32>(1));
          column += clamp(textureLoad(dataTextureC, cc, 0).a, 0.0, 1.0) * weight;
          weights += weight;
        }
      }
      let shade = smoothstep(0.12, 0.6, column / weights);
      // Wet ground: a dim, rippled piece of sky below the reeds, dark where the flock is overhead.
      let ground = 1.0 - smoothstep(horizonY + 0.004, horizonY + 0.014, uv.y);
      let nearness = clamp((horizonY - uv.y) / 0.06, 0.0, 1.0);
      let ripple = 0.5 + 0.5 * sin(uv.y * 900.0 / (1.0 + nearness * 2.0) + sin(uv.x * 23.0 + t * 0.7) * 2.2);
      let water = mix(vec3<f32>(0.2, 0.09, 0.12), vec3<f32>(0.055, 0.06, 0.17), nearness) * (0.7 + 0.3 * ripple);
      lit += water * ground * play * (1.0 - shade * 0.8);
      // The same shadow in the thin mist standing over the reeds.
      let mist = exp(-max(up, 0.0) * 22.0) * (1.0 - ground);
      lit += vec3<f32>(0.1, 0.075, 0.115) * mist * (1.0 - reed) * play * (1.0 - shade);
      lit *= 1.0 - mist * shade * play * 0.45;
    }
    lit += vec3<f32>(0.85, 0.8, 0.95) * streak * 0.7 * (1.0 - reed);

    var litOut = acesToneMap(huePreserveClamp(max(lit, vec3<f32>(0.0)) * 1.2, 2.5));
    litOut = clamp(litOut + (ign(vec2<f32>(coord)) - 0.5) / 255.0, vec3<f32>(0.0), vec3<f32>(1.0));
    shown = vec4<f32>(litOut, clamp(max(a, streak * 0.6), 0.0, 1.0));
  }
  var stored = finalColor;
  if (all(coord == vec2<i32>(0))) { stored.a = play + PLAY_BASE; }
  textureStore(writeTexture, coord, shown);
  textureStore(dataTextureA, coord, stored);
  textureStore(writeDepthTexture, coord, vec4<f32>(density * 0.5, 0.0, 0.0, 0.0));
}
