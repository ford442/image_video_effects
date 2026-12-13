// ═══════════════════════════════════════════════════════════════════════════════
//  gen-wof-deadpan-pizza-freeze
//
//  Category: generative
//  Created: 2026-12-13
//
//  A freeze-frame hold. The plate — a bound picture, or a deadpan delivery
//  guy with a pizza box — is snapped at the start of each 10 s segment and
//  held. Porch light, orbiting ticks, and a hit flash keep moving around it.
//  Hold near 0 recaptures every frame, with a small drift. Face Radius
//  defaults to 0; while the pointer is down the ellipse follows it.
//
//  A packing (pre-ACES): rgb is the held plate. a is 1 once that pixel has
//  been captured. Pixel (0,0) is the face centre (xy) and an init flag (z),
//  not plate colour. Spectacle is not stored.
//  Clicks and the segment hit use _wof.wgsl. The clock is time / 10s.
// ═══════════════════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_wof.wgsl"

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn luma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

// Deadpan delivery: cap, blank face, box. p is y = 0 at the top. pose shifts him.
fn plate(p: vec2<f32>, pose: f32) -> vec3<f32> {
  var col = mix(vec3<f32>(0.015, 0.02, 0.045), vec3<f32>(0.06, 0.035, 0.028), smoothstep(0.35, 0.9, p.y));
  if (p.y > 0.74) {
    let slab = smoothstep(0.02, 0.0, abs(fract(p.x * 6.0) - 0.5) - 0.46);
    col = vec3<f32>(0.09, 0.085, 0.08) * (0.85 + 0.15 * slab);
  }
  let hx = 0.48 + pose;
  let leg = step(0.74, p.y) * step(p.y, 0.93) * step(abs(abs(p.x - hx) - 0.03), 0.012);
  col = mix(col, vec3<f32>(0.03, 0.03, 0.04), leg);
  let body = step(abs(p.x - hx), 0.065) * step(0.42, p.y) * step(p.y, 0.76);
  col = mix(col, vec3<f32>(0.1, 0.11, 0.14), body);
  let head = smoothstep(0.058, 0.042, length((p - vec2<f32>(hx, 0.33)) * vec2<f32>(1.0, 1.2)));
  col = mix(col, vec3<f32>(0.62, 0.42, 0.32), head);
  let cap = step(abs(p.x - hx), 0.062) * step(0.25, p.y) * step(p.y, 0.31);
  let brim = step(abs(p.x - hx + 0.02), 0.07) * step(abs(p.y - 0.31), 0.008);
  col = mix(col, vec3<f32>(0.07, 0.07, 0.09), max(cap, brim));
  let eye = step(abs(p.y - 0.335), 0.004) * step(abs(abs(p.x - hx) - 0.018), 0.01);
  col = mix(col, vec3<f32>(0.08, 0.05, 0.04), eye);
  let box = step(abs(p.x - hx), 0.1) * step(0.5, p.y) * step(p.y, 0.66);
  col = mix(col, vec3<f32>(0.78, 0.58, 0.3), box);
  let slot = step(abs(p.x - hx), 0.055) * step(abs(p.y - 0.57), 0.007);
  col = mix(col, vec3<f32>(1.5, 0.75, 0.28), slot);
  return col;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  let dimsI = vec2<i32>(dims);
  let coord = vec2<i32>(gid.xy);
  if (any(coord >= dimsI)) { return; }

  let dimsF = vec2<f32>(dims);
  let suv = (vec2<f32>(coord) + 0.5) / dimsF;
  let t = u.config.x;
  let hold = u.zoom_params.x;
  let spectacle = u.zoom_params.y;
  let decay = u.zoom_params.z;
  let faceRadius = u.zoom_params.w;
  let bass = plasmaBuffer[0].x;
  let mouse = u.zoom_config.yz;
  let down = u.zoom_config.w > 0.5;

  var srcSum = 0.0;
  for (var i = 0; i < 5; i++) {
    let o = vec2<f32>(0.2 + 0.15 * f32(i), 0.3 + 0.1 * f32(i));
    srcSum += dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0));
  }
  let hasSource = srcSum > 0.02;
  // y = 0 at the top, in both presentation modes.
  let screen = vec2<f32>(suv.x, select(1.0 - suv.y, suv.y, hasSource));

  let phase = segmentPhase(t, SEGMENT_10S, 0.0);
  let hit = max(
    dropFromClicks(t, 0.03, mix(0.18, 1.35, decay)),
    segmentDrop(phase, 0.68, SEGMENT_10S, 0.04, mix(0.2, 0.9, decay)),
  );

  let prev = textureLoad(dataTextureC, coord, 0);
  let mark = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  var faceC = vec2<f32>(0.48, 0.33);
  if (mark.z > 0.5) { faceC = mark.xy; }
  if (down) { faceC = mouse; }

  let pose = (1.0 - hold) * 0.14 * sin(t * 0.7);
  let drift = (1.0 - hold) * 0.045 * sin(t * 0.4);
  var live: vec3<f32>;
  if (hasSource) {
    let uv = clamp(suv + vec2<f32>(drift, 0.0), vec2<f32>(0.0), vec2<f32>(1.0));
    live = textureSampleLevel(readTexture, u_sampler, uv, 0.0).rgb;
  } else {
    live = plate(screen - vec2<f32>(pose, 0.0), pose);
  }

  let refresh = prev.a < 0.5 || hold < 0.42 || phase < 0.02;
  var base: vec3<f32>;
  if (coord.x == 0 && coord.y == 0) {
    base = live;
  } else if (refresh) {
    base = live;
  } else {
    base = prev.rgb;
  }

  let faceR = faceRadius * 0.4;
  let guard = faceGuardMask(screen, FaceGuard(faceC, vec2<f32>(faceR, faceR * 1.25), 0.03));

  let lamp = vec2<f32>(0.78, 0.18);
  let swing = 0.5 + 0.5 * sin(t * 0.55);
  let ld = length((screen - lamp) * vec2<f32>(1.0, 1.3));
  var fx = vec3<f32>(1.15, 0.52, 0.18) * exp(-ld * (3.2 + swing)) * (0.22 + 0.12 * swing + bass * 0.18);

  let around = screen - vec2<f32>(0.48, 0.5);
  let spin = atan2(around.y, around.x) + t * 0.45;
  let ring = smoothstep(0.018, 0.0, abs(length(around * vec2<f32>(1.15, 0.9)) - 0.26));
  let tick = smoothstep(0.22, 0.05, abs(fract(spin / 1.5707963) - 0.5));
  fx += vec3<f32>(0.25, 0.95, 1.15) * ring * tick * (0.35 + hit);

  let moteR = mix(0.0035, 0.01, decay);
  for (var m = 0; m < 5; m++) {
    let fm = f32(m);
    let ang = t * 0.4 + fm * 1.2566;
    let c = vec2<f32>(0.48, 0.5) + vec2<f32>(cos(ang), sin(ang) * 0.72) * (0.2 + 0.03 * sin(t * 0.3 + fm));
    let md = length(screen - c);
    fx += vec3<f32>(0.45, 1.05, 1.2) * exp(-md * md / max(moteR * moteR, 1e-8));
  }

  if (hit > 0.08) {
    let arm = screen - vec2<f32>(0.48, 0.58);
    let ray = exp(-abs(atan2(arm.y, arm.x)) * 6.0) * exp(-length(arm) * 2.2);
    fx += vec3<f32>(0.4, 1.2, 1.4) * ray * hit;
  }

  var col = base + fx * spectacle * guard;
  if (faceR > 0.004) {
    let ed = length((screen - faceC) / vec2<f32>(faceR, faceR * 1.25));
    col += vec3<f32>(0.55, 0.75, 0.8) * smoothstep(0.07, 0.0, abs(ed - 1.0)) * 0.3;
  }

  col = clamp(col, vec3<f32>(0.0), vec3<f32>(8.0));
  let alpha = clamp(0.25 + 0.75 * max(luma(base), luma(fx) * guard), 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(acesToneMap(col), alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(0.4 + 0.35 * luma(base), 0.0, 0.0, 0.0));

  var state = vec4<f32>(base, 1.0);
  if (coord.x == 0 && coord.y == 0) {
    state = vec4<f32>(faceC, 1.0, 0.0);
  }
  textureStore(dataTextureA, coord, state);
}
