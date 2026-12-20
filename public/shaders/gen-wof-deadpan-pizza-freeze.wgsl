// ═══════════════════════════════════════════════════════════════════════════════
//  gen-wof-deadpan-pizza-freeze
//
//  Category: generative
//  Features: hybrid, audio-reactive, mouse-driven, click-reactive, temporal, upgraded-rgba
//  Created: 2026-12-13
//  Upgraded: 2026-12-20
//  Ideas: held plate snapped each 10 s segment; porch light, orbiting ticks,
//         motes and a hit flash around it; slit-scan laser pass that lets a
//         strip of live footage through the freeze; ice fractures that run
//         out from the subject on the hit, with shard slide on the held
//         plate (display only); comic snap flash with speed lines and a
//         shock ring; audio background chaos kept off the subject
//
//  A freeze-frame hold. The plate — a bound picture, or a deadpan delivery
//  guy with a pizza box — is snapped at the start of each 10 s segment and
//  held. Porch light, orbiting ticks, and a hit flash keep moving around it.
//  Hold near 0 recaptures every frame, with a small drift. Face Radius
//  defaults to 0; while the pointer is down the ellipse follows it.
//
//  Second pass (2026-12-20). Once per segment a neon laser scans down the
//  held frame; a thin slit around it shows the live frame, so on moving
//  footage a strip of time runs across the freeze. On the hit (segment drop
//  or click) cracks run out from the subject along jittered radial lines and
//  the shards between them slide a few texels on the displayed plate, a
//  cold flash pops with speed lines and a shock ring. While music plays,
//  streaks race across the background, kept off the subject, so the world
//  moves and he does not. All of it is multiplied by Spectacle and the face
//  guard, and none of it is stored.
//
//  A packing (pre-ACES): rgb is the held plate. a is 1 once that pixel has
//  been captured. Pixel (0,0) is the face centre (xy) and an init flag (z),
//  not plate colour. Spectacle is not stored. The shard slide only changes
//  what is displayed: A always stores the undisplaced plate.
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

const PZ_TAU: f32 = 6.2831853;

fn pzHash(x: f32) -> f32 {
  return fract(sin(x * 12.9898 + 4.1414) * 43758.5453);
}

// Idea 2: ice fractures round the subject. Twelve cracks run out along jittered
// radial lines that kink like a crystal (a triangle wave of the radius, never a
// sine wobble; each line is its own function of the radius, so the
// field is continuous across the atan2 cut). Returns (arc distance to the nearest
// crack in screen heights, index 0..11 of the shard that the point lies in).
fn pzCracks(a: vec2<f32>) -> vec2<f32> {
  let n = 12.0;
  let r = length(a);
  let wa = (atan2(a.y, a.x) + 3.14159265) / PZ_TAU * n;
  let k0 = floor(wa);
  var best = 1.0e3;
  var wedge = k0 - 1.0;
  for (var i = 0; i < 2; i++) {
    let k = k0 + f32(i);
    let km = k - n * floor(k / n);
    let kink = (abs(fract(r * 7.0 + km * 0.37) - 0.5) - 0.25) * 0.28;
    let pos = k + (pzHash(km) - 0.5) * 0.7 + kink;
    best = min(best, abs(wa - pos));
    wedge = select(wedge, k, wa >= pos);
  }
  let wm = wedge - n * floor(wedge / n);
  return vec2<f32>(best * PZ_TAU / n * r, wm);
}

// Idea 4: neon streaks racing along horizontal lanes. Constant rate, so audio
// only sets how much of it shows. Returns the streak colour.
fn pzStreaks(s: vec2<f32>, lanes: f32, speed: f32, len: f32, t: f32, seed: f32) -> vec3<f32> {
  let lane = floor(s.y * lanes);
  let h = pzHash(lane + seed);
  let dir = select(-1.0, 1.0, h > 0.5);
  let x = fract(s.x * 0.8 + dir * t * speed * (0.6 + 0.8 * h) + h * 7.0);
  let along = smoothstep(len, 0.0, x) * smoothstep(0.0, 0.015, x);
  let ly = (fract(s.y * lanes) - 0.5) / 0.09;
  let across = exp(-ly * ly);
  let on = step(0.55, pzHash(lane * 1.7 + seed));
  let hue = 0.3 + 0.9 * max(cos(PZ_TAU * (h + vec3<f32>(0.0, 0.33, 0.67))), vec3<f32>(0.0));
  return hue * along * across * on;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  let dimsI = vec2<i32>(dims);
  let coord = vec2<i32>(gid.xy);
  if (any(coord >= dimsI)) { return; }

  let dimsF = vec2<f32>(dims);
  let aspect = dimsF.x / max(dimsF.y, 1.0);
  let suv = (vec2<f32>(coord) + 0.5) / dimsF;
  let t = u.config.x;
  let hold = u.zoom_params.x;
  let spectacle = u.zoom_params.y;
  let decay = u.zoom_params.z;
  let faceRadius = u.zoom_params.w;
  let bass = plasmaBuffer[0].x;
  let treble = plasmaBuffer[0].z;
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

  // Age of whichever hit is strongest (the segment drop or the newest click):
  // the growth clock for the fractures and the snap flash. Negative before the
  // segment drop, so nothing shows at rest.
  let lastHit = dropLastHit();
  let clickAge = select(1.0e3, t - lastHit.z, lastHit.z > 0.0);
  let segAge = (phase - 0.68) * SEGMENT_10S;
  let clickEnv = dropEnvelope(clickAge, 0.03, mix(0.18, 1.35, decay));
  let segEnv = segmentDrop(phase, 0.68, SEGMENT_10S, 0.04, mix(0.2, 0.9, decay));
  let snapAge = select(clickAge, segAge, segEnv >= clickEnv);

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

  // ── Shared by ideas 2-4: geometry round the subject (the face marker sits on
  // his head, so the body is a little below it).
  let sa = (screen - (faceC + vec2<f32>(0.0, 0.17))) * vec2<f32>(aspect, 1.0);
  let sr = length(sa);
  let sang = atan2(sa.y, sa.x);
  var baseShown = base;

  // ── Idea 2: ice fractures. At the hit, cracks run out from the subject (a
  // growth front from the hit age), glowing frost-white; the shards between
  // them slide a few texels on the held plate. Display only: A stores `base`.
  let crackAmt = smoothstep(0.0, 0.05, snapAge) * exp(-max(snapAge, 0.0) / mix(0.5, 2.3, decay));
  if (crackAmt > 0.002) {
    let front = snapAge * 1.6;
    let reach = 1.0 - smoothstep(front - 0.08, front, sr);
    let cf = pzCracks(sa);
    let line = 1.0 - smoothstep(0.0012, 0.0034, cf.x);
    let frost = (line + 0.25 * exp(-cf.x / 0.01)) * reach * crackAmt * smoothstep(0.03, 0.09, sr);
    fx += vec3<f32>(0.7, 0.95, 1.15) * frost * 0.9;
    if (!refresh) {
      let slide = (vec2<f32>(pzHash(cf.y + 3.0), pzHash(cf.y + 9.0)) - 0.5)
                * 0.016 * crackAmt * reach * guard * spectacle;
      let sc = clamp(coord + vec2<i32>(round(slide * dimsF)), vec2<i32>(1), dimsI - vec2<i32>(1));
      baseShown = textureLoad(dataTextureC, sc, 0).rgb;
    }
  }

  // ── Idea 1: slit-scan laser pass. Once per segment (phase 0.1 to 0.52, then calm before
  // the hit) a neon line scans down the held frame; a thin slit around it shows
  // the live frame instead of the held plate. On the stand-in the live guy sways
  // in the slit; on footage the slit shows real motion.
  let scanOn = smoothstep(0.08, 0.12, phase) * (1.0 - smoothstep(0.5, 0.54, phase));
  let scanY = mix(-0.05, 1.05, smoothstep(0.1, 0.52, phase));
  let sdy = screen.y - scanY;
  let slit = exp(-(sdy / 0.014) * (sdy / 0.014));
  let scanCore = exp(-(sdy / 0.004) * (sdy / 0.004));
  let scanHalo = exp(-abs(sdy) / 0.05);
  var slitLive = live;
  if (!hasSource) {
    let slitPose = 0.045 * sin(t * 1.7);
    slitLive = plate(screen - vec2<f32>(slitPose, 0.0), slitPose);
  }
  baseShown = mix(baseShown, slitLive, slit * scanOn * 0.9 * spectacle * guard);
  fx += scanOn * (vec3<f32>(0.9, 1.0, 1.2) * scanCore * 1.4 + vec3<f32>(1.0, 0.15, 0.7) * scanHalo * 0.3
                + vec3<f32>(0.25, 0.9, 1.1) * slit * 0.25);

  // ── Idea 3: comic freeze-snap flash. On the hit: a cold flash that rises in a
  // frame and is gone in about 0.2 s (peak +0.3, so it is a pop, not a strobe),
  // speed lines bursting from the subject (an integer multiple of the angle, so
  // no seam), and a shock ring that expands from him.
  let snapOn = smoothstep(0.0, 0.012, snapAge);
  let flash = exp(-max(snapAge, 0.0) * 9.0) * snapOn;
  let burst = exp(-max(snapAge, 0.0) * 4.0) * snapOn;
  let speedLines = pow(0.5 + 0.5 * cos(sang * 20.0 + 1.3), 10.0) * smoothstep(0.1, 0.28, sr) * exp(-sr * 2.2);
  let shockQ = (sr - max(snapAge, 0.0) * 1.9) / 0.018;
  let shock = exp(-shockQ * shockQ) * exp(-max(snapAge, 0.0) * 3.0) * snapOn;
  fx += vec3<f32>(0.55, 0.8, 1.0) * flash * 0.3
      + vec3<f32>(0.6, 1.0, 1.2) * speedLines * burst * 0.5
      + vec3<f32>(0.5, 0.95, 1.2) * shock * 0.45;

  // ── Idea 4: background chaos on the audio. The world moves, he does not:
  // wide slow lanes on the bass, fine fast ones on the treble, masked off an
  // ellipse round the subject (anchored on the face marker, so it follows the
  // parked Face Radius ellipse). Zero in silence.
  let subj = length((screen - (faceC + vec2<f32>(0.0, 0.22))) / vec2<f32>(0.2, 0.42));
  let bgMask = smoothstep(0.95, 1.35, subj);
  let chaos = pzStreaks(screen, 7.0, 0.35, 0.24, t, 1.0) * clamp(bass * 1.3, 0.0, 1.0)
            + pzStreaks(screen, 23.0, 0.9, 0.12, t, 5.0) * clamp(treble * 1.5, 0.0, 1.0);
  fx += chaos * bgMask * 1.1;

  var col = baseShown + fx * spectacle * guard;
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
