// ═══════════════════════════════════════════════════════════════════
//  WoF Velvet Curtain Strobe
//  Category: generative
//  Features: hybrid, audio-reactive, mouse-driven, click-reactive, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-26
//  Upgraded: 2026-12-26
//  Helpers: _wof.wgsl (docs/WOF_HELPERS.md): FaceGuard, faceGuardAmount, segmentPhase, segmentDrop.
//           _gen_pointer.wgsl: genPointerUv, genRippleUv, genFlipY.
//  Ideas: pleated drapes (crimson and black velvet that bunches tighter as it opens,
//         under a gold-fringed valance); cloth waves (a damped wave equation in A rolls
//         through the folds and bends their sheen); velvet nap (brushed cloth stays
//         turned and catches the light differently until it settles); moving heads (an
//         amber and a blue beam sweep the pleats and pulse in turn); brush and part (the
//         pointer presses the folds, holding it opens them onto the footage); dual-gel
//         hit (a click fires a split amber and blue flash with hard pleat shadows);
//         curtain call (the drop throws the drapes open and both heads meet on the cast);
//         crushed velvet (with music, random pile patches each light at their own fold
//         angle as the pleats sway); gold tassels (a bullion row on each leading edge,
//         dark until music, gels, a click or the drop light it, glinting on treble); slow drape
//         recovery (pleats crowd aside round a held parting, then swing back past rest
//         and settle); pleat chase (a click sends one lit front across the crests, amber
//         and blue on alternate folds, on cloth only).
//  A packing: raw state. r = cloth height, g = cloth velocity, b = parting 0..1,
//             a = nap turn -1..1.
//             Texel (0,0) = (release point xy, drape swing, swing speed) and texel (1,0) =
//             (music ease 0..1, 0, 0, clock); the cloth never reads those two.
// ═══════════════════════════════════════════════════════════════════
//
//  Sliders:
//    p1 Curtain Close  how far the drapes close over the picture
//    p2 Fold Sway      sway and cloth-wave strength
//    p3 Strobe Power   moving heads and rim strobe
//    p4 Face Guard     ellipse kept clear of cloth and light, default 0 = off
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_wof.wgsl"
#include "_gen_pointer.wgsl"

const VCS_AMBER = vec3<f32>(1.0, 0.6, 0.2);
const VCS_BLUE = vec3<f32>(0.2, 0.42, 1.0);
const VCS_TAU: f32 = 6.2831853;

fn vcsLuma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn vcsAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn vcsHash(p: vec2<f32>) -> f32 {
  let b = bitcast<vec2<u32>>(p + vec2<f32>(0.0));
  var x = (b.x * 2376431431u) ^ (b.y * 3625718849u) ^ 0x9e3779b9u;
  x = (x ^ (x >> 15u)) * 739982445u;
  x = (x ^ (x >> 13u)) * 2654435769u;
  return f32((x ^ (x >> 16u)) >> 8u) / 16777216.0;
}

fn vcsNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  return mix(mix(vcsHash(i), vcsHash(i + vec2<f32>(1.0, 0.0)), w.x),
             mix(vcsHash(i + vec2<f32>(0.0, 1.0)), vcsHash(i + vec2<f32>(1.0, 1.0)), w.x), w.y);
}

fn vcsCapsule(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>, r: f32) -> f32 {
  let ab = b - a;
  let h = clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0);
  return length(p - a - ab * h) - r;
}

// True when a picture is bound. Nine spread taps, so one dark patch does not
// flip the shader into its stand-in scene.
fn vcsHasSource() -> bool {
  var sum = 0.0;
  for (var i = 0; i < 9; i++) {
    let o = vec2<f32>(0.18 + 0.32 * f32(i % 3), 0.18 + 0.32 * f32(i / 3));
    sum += dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0));
  }
  return sum > 0.03;
}

// Stand-in cast: a crooner at a stand microphone. p is centred, y down.
fn vcsFigure(p: vec2<f32>, t: f32) -> f32 {
  let q = p - vec2<f32>(0.01 * sin(t * 1.1), 0.0);
  var d = length((q - vec2<f32>(0.0, -0.15)) * vec2<f32>(1.0, 0.86)) - 0.056;
  d = min(d, vcsCapsule(q, vec2<f32>(-0.045, -0.035), vec2<f32>(0.045, -0.035), 0.036));
  d = min(d, vcsCapsule(q, vec2<f32>(0.0, 0.0), vec2<f32>(0.0, 0.15), 0.068));
  d = min(d, vcsCapsule(q, vec2<f32>(-0.03, 0.18), vec2<f32>(-0.05, 0.4), 0.03));
  d = min(d, vcsCapsule(q, vec2<f32>(0.03, 0.18), vec2<f32>(0.055, 0.4), 0.03));
  d = min(d, vcsCapsule(q, vec2<f32>(-0.075, -0.03), vec2<f32>(-0.115, 0.08), 0.02));
  d = min(d, vcsCapsule(q, vec2<f32>(-0.115, 0.08), vec2<f32>(-0.07, -0.05), 0.017));
  d = min(d, vcsCapsule(q, vec2<f32>(0.075, -0.03), vec2<f32>(0.17, -0.1), 0.02));
  let stand = vcsCapsule(p, vec2<f32>(-0.07, -0.08), vec2<f32>(-0.07, 0.42), 0.004);
  return min(d, min(stand, vcsCapsule(p, vec2<f32>(-0.07, -0.105), vec2<f32>(-0.062, -0.085), 0.013)));
}

fn vcsStage(p: vec2<f32>, t: f32) -> vec3<f32> {
  let c = p - vec2<f32>(0.0, -0.05);
  var col = vec3<f32>(0.03, 0.03, 0.06) + vec3<f32>(0.42, 0.3, 0.2) * exp(-dot(c, c) * 9.0);
  let f = (p - vec2<f32>(0.0, 0.41)) * vec2<f32>(1.0, 4.0);
  col += vec3<f32>(0.5, 0.36, 0.22) * (1.0 - smoothstep(0.24, 0.3, length(f)));
  let d = vcsFigure(p, t);
  let rim = exp(-max(-d, 0.0) * 60.0);
  let fig = vec3<f32>(0.09, 0.06, 0.06) + vec3<f32>(0.75, 0.52, 0.34) * rim * (0.35 + 0.65 * smoothstep(0.1, -0.2, p.y));
  return mix(col, fig, 1.0 - smoothstep(-0.002, 0.003, d));
}

// A's texels (0,0) and (1,0) carry state, so picture reads of them go to the next row.
fn vcsTexel(i: vec2<i32>, dims: vec2<i32>) -> vec2<i32> {
  let c = clamp(i, vec2<i32>(0), dims - 1);
  return select(c, vec2<i32>(c.x, 1), c.y == 0 && c.x < 2);
}

// Seconds since last frame, from the clock kept in state (fract(t) + 1, 0 = never written).
fn vcsStep(clock: f32, t: f32) -> f32 {
  if (clock < 0.999 || clock > 2.001) {
    return 0.0;
  }
  return min(fract(fract(t) - clock + 2.0), 0.05);
}

// Loudness eased across frames: wakes in about half a second, settles over a few.
fn vcsPlay(was: f32, bass: f32, mids: f32, treble: f32, dt: f32) -> f32 {
  let loud = smoothstep(0.04, 0.4, max(bass, max(mids, treble)));
  let now = clamp(was, 0.0, 1.0);
  let next = now + (loud - now) * (1.0 - exp(-dt * select(0.7, 4.0, loud > now)));
  return select(next, 0.0, next < 0.002);
}

// The head's place in frame. New overlays stay off it even with Face Guard at 0.
fn vcsHeadClear(scr: vec2<f32>, aspect: f32, faceRadius: f32) -> f32 {
  return faceGuardMask(scr, FaceGuard(vec2<f32>(0.5, 0.34), vec2<f32>(max(0.14, 0.2 * faceRadius) / aspect, max(0.18, 0.24 * faceRadius)), 0.05));
}

fn vcsState(c: vec2<i32>, dims: vec2<i32>) -> vec4<f32> {
  return textureLoad(dataTextureC, vcsTexel(c, dims), 0);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  if (gid.x >= dims.x || gid.y >= dims.y) {
    return;
  }
  let coord = vec2<i32>(gid.xy);
  let dimsF = vec2<f32>(dims);
  let suv = (vec2<f32>(coord) + 0.5) / dimsF;
  let aspect = dimsF.x / max(dimsF.y, 1.0);
  let t = u.config.x;
  let bass = clamp(plasmaBuffer[0].x, 0.0, 2.0);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 2.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 2.0);

  // scr is the screen, y = 0 at the top. Storage row 0 is the bottom of the screen in
  // Generative input and the top with a picture bound (docs/BINDING_CONTRACT.md).
  // genPointerUv / genRippleUv give generative storage uv; genFlipY takes them to scr,
  // so the pointer lands under the cursor both ways.
  let hasSource = vcsHasSource();
  let flip = select(-1.0, 1.0, hasSource);
  let scr = select(genFlipY(suv), suv, hasSource);
  let half = vec2<f32>(aspect, 1.0);
  let p = (scr - 0.5) * half;
  let ptr = (genFlipY(genPointerUv()) - 0.5) * half;
  let held = u.zoom_config.w > 0.5;
  let faceRadius = clamp(u.zoom_params.w, 0.0, 1.0);
  let guard = faceGuardAmount(scr, FaceGuard(vec2<f32>(0.5, 0.34), vec2<f32>(0.2 * faceRadius / aspect, 0.24 * faceRadius), 0.04), select(0.0, 1.0, faceRadius > 0.004));
  let close = clamp(u.zoom_params.x, 0.0, 1.0);
  let sway = clamp(u.zoom_params.y, 0.0, 1.0);
  let power = clamp(u.zoom_params.z, 0.0, 1.0);
  let dimsI = vec2<i32>(dims);

  let seg = segmentPhase(t, SEGMENT_10S, 0.0);
  let drop = max(segmentDrop(seg, 0.6, SEGMENT_10S, 0.25, 2.6), smoothstep(1.3, 1.9, bass));

  // Eased state from last frame.
  let wasA = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let wasB = textureLoad(dataTextureC, vec2<i32>(1, 0), 0);
  let dt = vcsStep(wasB.w, t);
  let play = vcsPlay(wasB.x, bass, mids, treble, dt);
  let headClear = vcsHeadClear(scr, aspect, faceRadius);
  // Drape swing: eased open while held, then a slow heavy spring once let go.
  var hook = clamp(wasA.xy, -half, half);
  var swing = clamp(wasA.z, -1.5, 1.5);
  var swingV = clamp(wasA.w, -10.0, 10.0);
  if (held) {
    hook = ptr;
    swing += (1.0 - swing) * (1.0 - exp(-dt * 6.0));
    swingV = 0.0;
  } else {
    swingV += (-16.0 * swing - 2.2 * swingV) * dt;
    swing += swingV * dt;
    if (abs(swing) + abs(swingV) * 0.25 < 0.004) {
      swing = 0.0;
      swingV = 0.0;
    }
  }
  let stateA = vec4<f32>(hook, swing, swingV);
  let stateB = vec4<f32>(play, 0.0, 0.0, fract(t) + 1.0);

  var src = vec4<f32>(vcsStage(p, t), 0.0);
  if (hasSource) {
    src = textureSampleLevel(readTexture, u_sampler, scr, 0.0);
  }

  // ── Cloth state. The lattice stride scales with height so waves cross the drape
  // in about the same time at any resolution; the tight ring keeps the
  // interleaved lattices together.
  let sx = max(1, i32(dims.y) / 130);
  let me = vcsState(coord, dimsI);
  let e = vcsState(coord + vec2<i32>(sx, 0), dimsI);
  let w = vcsState(coord - vec2<i32>(sx, 0), dimsI);
  let n = vcsState(coord + vec2<i32>(0, sx), dimsI);
  let s = vcsState(coord - vec2<i32>(0, sx), dimsI);
  let near = 0.25 * (vcsState(coord + vec2<i32>(1, 0), dimsI) + vcsState(coord - vec2<i32>(1, 0), dimsI)
                   + vcsState(coord + vec2<i32>(0, 1), dimsI) + vcsState(coord - vec2<i32>(0, 1), dimsI));
  let grad = vec2<f32>(e.r - w.r, (n.r - s.r) * flip);
  let partGrad = vec2<f32>(e.b - w.b, (n.b - s.b) * flip);

  let toPtr = p - ptr;
  let press = exp(-dot(toPtr, toPtr) * 90.0);
  let slit = exp(-toPtr.x * toPtr.x * 60.0 - toPtr.y * toPtr.y * 7.0);
  var force = -press * select(0.006, 0.02, held);
  // Bass leans on the cloth in broad slow billows; treble shivers it.
  force += sway * (0.0045 * bass * sin(p.x * 7.0 + t * 2.1) * sin(p.y * 4.0 - t * 1.3)
                 + 0.0016 * sin(p.x * 5.0 - t * 1.2 + 2.0 * p.y)
                 + 0.003 * treble * sin(p.x * 23.0 + p.y * 9.0 - t * 9.0));
  force += drop * 0.006 * sin(abs(p.x) * 11.0 - t * 7.0);

  // ── Dual-gel hit from each recent click: a flash and a kick to the cloth.
  var flash = vec2<f32>(0.0);
  var chase = 0.0;
  let clicks = min(u32(u.config.y), 50u);
  for (var j = 0u; j < min(clicks, 3u); j++) {
    let id = clicks - 1u - j;
    let start = u.ripples[id].z;
    let age = t - start;
    if (start <= 0.0 || age < 0.0 || age > 1.4) {
      continue;
    }
    let d = p - (genFlipY(genRippleUv(id)) - 0.5) * half;
    let r = length(d * vec2<f32>(0.62, 1.0));
    let env = dropEnvelope(age, 0.0, 0.55) * smoothstep(1.4, 1.0, age);
    // Two hard-edged pools, amber thrown left and blue thrown right, meeting on the click.
    let left = 1.0 - smoothstep(0.235, 0.25, length((d + vec2<f32>(0.13, 0.0)) * vec2<f32>(0.75, 1.0)));
    let right = 1.0 - smoothstep(0.235, 0.25, length((d - vec2<f32>(0.13, 0.0)) * vec2<f32>(0.75, 1.0)));
    flash = max(flash, vec2<f32>(left, right) * env);
    // Pleat chase: one front leaves the click and crosses the folds.
    chase = max(chase, exp(-pow((length(d) - 0.08 - age * 0.95) * 9.0, 2.0)) * exp(-age * 1.1) * smoothstep(1.4, 1.0, age));
    force += 0.05 * exp(-pow((r - age * 0.75) * 16.0, 2.0)) * exp(-age * 3.5);
  }

  let lap = (e.r + w.r + n.r + s.r) * 0.25 - me.r;
  var vel = (me.g + (near.g - me.g) * 0.25 + lap * 0.55 - me.r * 0.006 + force) * 0.975;
  vel = clamp(vel, -0.5, 0.5);
  let height = clamp(me.r + (near.r - me.r) * 0.2 + vel, -1.5, 1.5);
  // Parting opens quickly under a held pointer and falls shut slowly.
  let want = select(0.12 * press, slit, held);
  let part = clamp(select(max(me.b * 0.984 - 0.0004, want), me.b + (want - me.b) * 0.16, want > me.b), 0.0, 1.0);
  // Nap: cloth under the brush is turned away from it, then slowly recovers.
  let turnTo = clamp(toPtr.x * 26.0, -1.0, 1.0);
  let nap = clamp(mix(me.a * 0.994, turnTo, press * select(0.25, 0.6, held)), -1.0, 1.0);

  // ── Drapes. |x| past the opening is cloth. Opening bunches the same cloth into less
  // width, so the pleats crowd.
  let wide = aspect * 0.5;
  let sideSign = select(-1.0, 1.0, p.x >= 0.0);
  let mx = abs(p.x);
  let billow = 0.02 * sway * sin(p.y * 5.0 + t * 0.9 + sideSign) + 0.012 * sin(p.y * 9.0 - t * 0.6 + 2.0 * sideSign) + height * 0.03;
  let openTo = wide * mix(1.02, 0.12, close);
  let hem = mix(openTo, max(openTo, wide * 0.84), drop) * (0.8 + 0.2 * smoothstep(-0.5, 0.25, p.y)) + billow;
  let span = max(wide - hem, 0.05);
  let along = (mx - hem) / span;
  let px = 1.0 / dimsF.y;
  let drape = smoothstep(-px, px, mx - hem);

  let pleats = 7.0;
  // Drape recovery: cloth pushed aside round the parting crowds the pleats next to it.
  let toHook = p - hook;
  let shove = -swing * 6.4 * toHook.x * sideSign * exp(-toHook.x * toHook.x * 60.0 - toHook.y * toHook.y * 6.0);
  let fold = along * pleats + shove + partGrad.x * sideSign * 0.9
           + 0.16 * sway * (sin(p.y * 4.2 + t * 1.1 + along * 5.0) + 0.6 * sin(p.y * 8.3 - t * 0.8 + along * 9.0 + sideSign))
           + (bass * 0.09 * sway) * sin(p.y * 3.0 - t * 2.2 + along * 3.0) + height * 0.22;
  let ph = fold * VCS_TAU;
  // Slope of a rounded pleat plus the passing cloth wave.
  let crest = 0.5 + 0.5 * cos(ph);
  let slope = sideSign * (sin(ph) + 0.35 * sin(2.0 * ph + 0.9 + p.y * 1.5));
  let normal = normalize(vec3<f32>(slope * 1.15 - grad.x * 3.0, -grad.y * 3.0 + 0.12 * sin(p.y * 6.0 + fold * 2.0), 0.85));
  let idx = floor(fold + 0.5);
  let isBlack = 1.0 - smoothstep(0.2, 0.8, abs(idx - 3.0 * floor(idx / 3.0) - 1.0));
  let dye = mix(vec3<f32>(0.42, 0.012, 0.045), vec3<f32>(0.03, 0.018, 0.028), isBlack);
  let valley = 0.12 + 0.88 * smoothstep(0.0, 0.75, crest);
  // Velvet is brightest where it turns away from the eye.
  let graze = pow(clamp(1.0 - normal.z, 0.0, 1.0), 1.4);
  // Crushed velvet: every patch of pile lies its own way and is lit at its own fold angle.
  let crushAt = vec2<f32>(fold * 1.7 + sideSign * 37.0 + 90.0, p.y * 9.0 + 30.0);
  let lay = 0.65 * vcsNoise(crushAt) + 0.35 * vcsNoise(crushAt * 2.7);
  let crushed = 1.0 + play * 0.62 * cos(lay * 12.0 + normal.x * 3.4 * sideSign + height * 2.0) * (0.6 + 0.4 * graze);
  let brushed = (1.0 + 0.55 * nap * sideSign * normal.x + 0.35 * abs(nap)) * crushed;
  let pile = 0.9 + 0.2 * vcsHash(vec2<f32>(coord));

  // ── Moving heads. Each pulses 1.2 times a second, half a beat apart; treble pushes
  // the beat forward by a bounded amount instead of changing its rate.
  let beat = t * 1.2 + 0.18 * treble;
  let pulse = vec2<f32>(pow(0.5 + 0.5 * cos(beat * VCS_TAU), 5.0), pow(0.5 - 0.5 * cos(beat * VCS_TAU), 5.0));
  let level = mix(vec2<f32>(0.3), 0.35 + 1.5 * pulse, 0.3 + 0.7 * power) * mix(0.35, 1.7, power) * (0.85 + 0.35 * mids);
  let castAt = vec2<f32>(0.0, -0.08);
  let aimA = mix(vec2<f32>(wide * 0.75 * sin(t * 0.43 - 0.9), 0.05 + 0.2 * sin(t * 0.61)), castAt, drop);
  let aimB = mix(vec2<f32>(wide * 0.75 * sin(t * 0.37 + 2.4), 0.02 + 0.2 * sin(t * 0.53 + 1.0)), castAt, drop);
  let headA = vec2<f32>(-wide * 0.72, -0.62);
  let headB = vec2<f32>(wide * 0.72, -0.62);
  var spot = vec2<f32>(0.0);
  var shaft = vec2<f32>(0.0);
  var diffuse = vec2<f32>(0.0);
  var gleam = vec2<f32>(0.0);
  for (var i = 0; i < 2; i++) {
    let head = select(headA, headB, i == 1);
    let aimAt = select(aimA, aimB, i == 1);
    let axis = normalize(aimAt - head);
    let d = p - head;
    let far = dot(d, axis);
    let across = abs(d.x * axis.y - d.y * axis.x);
    let cone = max(far, 0.0) * 0.17 + 0.012;
    let long = length(aimAt - head);
    // Pool where the beam lands, and the shaft in the haze on the way there.
    let along01 = (far - long) / 0.27;
    let pool = 1.0 - smoothstep(0.8, 1.0, length(vec2<f32>(along01, across / max(long * 0.17, 0.05))));
    let ray = exp(-pow(across / cone, 2.0) * 2.2) * smoothstep(0.0, 0.08, far) * exp(-far * 1.1) * (1.0 - smoothstep(long, long + 0.25, far));
    let l = normalize(vec3<f32>(head - p, 0.55));
    let h = normalize(l + vec3<f32>(0.0, 0.0, 1.0));
    spot[i] = pool;
    shaft[i] = ray;
    diffuse[i] = clamp(dot(normal, l), 0.0, 1.0);
    gleam[i] = pow(clamp(dot(normal, h), 0.0, 1.0), 14.0);
  }

  // Rim strobe: the crests alone, gated by the treble, in step with the opposite head.
  let rimGate = pulse.yx * smoothstep(0.2, 0.9, treble + 0.3 * bass) * power;
  let rim = pow(clamp(1.0 - abs(crest - 0.62) * 3.4, 0.0, 1.0), 2.0) * graze * 2.2;

  let warm = vec3<f32>(1.0, 0.8, 0.7) * (0.42 + 0.2 * smoothstep(0.5, -0.5, p.y));
  var cloth = dye * valley * warm * (0.55 + graze * 2.2) * brushed * pile;
  var clothLight = vec3<f32>(0.0);
  let sheenDye = dye * 4.0 + vec3<f32>(0.07);
  // The click's pools use hard side-lighting: one flank of each pleat, black beyond.
  let hardA = smoothstep(0.02, 0.2, -normal.x) * valley;
  let hardB = smoothstep(0.02, 0.2, normal.x) * valley;
  for (var i = 0; i < 2; i++) {
    let gel = select(VCS_AMBER, VCS_BLUE, i == 1);
    let lit = (spot[i] * 1.9 + 0.3) * level[i];
    clothLight += gel * lit * valley * brushed * pile * (sheenDye * (diffuse[i] * 0.75 + graze * 1.5) + 0.45 * gleam[i]);
    clothLight += gel * rim * rimGate[i] * 0.8;
    clothLight += gel * flash[i] * select(hardA, hardB, i == 1) * (sheenDye * 2.6 + 0.9);
  }

  // Alternate folds take alternate gels; the colour changes in the valley, where it is dark.
  let foldOdd = abs(idx - 2.0 * floor(idx * 0.5));
  clothLight += mix(VCS_AMBER, VCS_BLUE, foldOdd) * chase * crest * crest * crest * (sheenDye * 1.6 + 0.55) * 1.7 * headClear;

  // ── Gold tassels down each leading edge, on the cloth side so the cast stays clear.
  let tasselOn = clamp(play + drop + max(flash.x, flash.y) + chase, 0.0, 1.0) * headClear;
  if (tasselOn > 0.0 && mx - hem < 0.05 && mx > hem) {
    let pitch = 0.135;
    let row = floor((p.y + 0.5) / pitch);
    let ly = (p.y + 0.5) - row * pitch;
    let lx = mx - hem - 0.02 - (0.004 * sin(t * 1.7 + row * 1.3 + sideSign) + height * 0.02) * smoothstep(0.02, 0.08, ly);
    let knot = 1.0 - smoothstep(0.0075, 0.0075 + px, length(vec2<f32>(lx, ly - 0.022)));
    let skirtW = mix(0.0045, 0.0135, smoothstep(0.03, 0.09, ly));
    let skirt = (1.0 - smoothstep(skirtW, skirtW + px, abs(lx))) * smoothstep(0.026, 0.028, ly) * (1.0 - smoothstep(0.078, 0.08, ly));
    let cord = 1.0 - smoothstep(0.0022, 0.0022 + px, abs(mx - hem - 0.003));
    let bullion = max(max(knot, skirt), cord) * tasselOn;
    let strand = floor(lx * 620.0);
    let tick = floor(t * 7.0) % 512.0;
    let spark = smoothstep(0.86, 1.0, mix(vcsHash(vec2<f32>(strand + 50.0, row * 13.0 + tick)), vcsHash(vec2<f32>(strand + 50.0, row * 13.0 + tick + 1.0)), fract(t * 7.0)));
    let round = 0.45 + 0.55 * sqrt(max(1.0 - pow(lx / max(skirtW, 0.0075), 2.0), 0.0));
    // Threads fan out with the skirt; they fade to a flat tone where pixels cannot hold them.
    let threadsOn = 0.4 * (1.0 - smoothstep(0.0011, 0.0022, px));
    let weave = (0.6 + threadsOn * sin(lx / skirtW * 17.0)) * round * mix(1.0, 0.45, smoothstep(0.007, 0.0, abs(ly - 0.031)));
    let gels = VCS_AMBER * (spot.x * level.x + 0.8 * flash.x) + VCS_BLUE * (spot.y * level.y + 0.8 * flash.y);
    cloth = mix(cloth, vec3<f32>(0.5, 0.31, 0.085) * weave, bullion);
    let goldLit = vec3<f32>(1.0, 0.68, 0.24) * weave * (0.14 + 0.35 * drop + 0.5 * chase) + gels * weave * 0.6
                + vec3<f32>(1.0, 0.85, 0.5) * spark * (0.25 + 1.6 * treble) * play;
    clothLight = mix(clothLight, goldLit, bullion);
  }

  // ── Valance: swagged cloth across the top with a gold fringe.
  let swagX = p.x / (aspect / 5.0);
  let swagU = fract(swagX + 0.5) - 0.5;
  let drop0 = mix(0.0, 0.105, smoothstep(0.0, 0.25, close));
  let hang = -0.5 + drop0 * (1.0 + 0.5 * cos(swagU * VCS_TAU * 0.5) + 0.05 * sin(t * 1.3 + floor(swagX + 0.5)) * sway);
  let valance = (1.0 - smoothstep(-px, px, p.y - hang)) * smoothstep(0.001, 0.02, drop0);
  let folds = sin((p.y + 0.5 + swagU * swagU * 0.35) * 150.0);
  let fringe = smoothstep(hang - 0.02, hang - 0.017, p.y);
  let swagCol = vec3<f32>(0.3, 0.01, 0.035) * (0.42 + 0.28 * folds);
  let threads = 0.55 + 0.45 * sin(p.x * 560.0);
  let gold = vec3<f32>(0.62, 0.4, 0.12) * threads;
  let valCol = mix(swagCol, gold, fringe);
  let valLight = (VCS_AMBER * (shaft.x + spot.x * 0.6) * level.x + VCS_BLUE * (shaft.y + spot.y * 0.6) * level.y) * mix(valCol * 2.2, gold * 1.2, fringe);

  // ── The parted gap shows the footage. Its lip gathers and shades.
  let gapOpen = smoothstep(0.42, 0.5, part);
  let lip = smoothstep(0.12, 0.42, part) * (1.0 - gapOpen);
  let cover = drape * (1.0 - gapOpen);
  cloth *= 1.0 - 0.55 * lip;
  clothLight *= 1.0 + 0.7 * lip * abs(normal.x);

  // Footage: the drape throws a soft shadow on it and both heads spill colour.
  let shadow = 1.0 - 0.45 * smoothstep(-0.09, 0.0, mx - hem) * (1.0 - drape);
  let tint = VCS_AMBER * spot.x * level.x + VCS_BLUE * spot.y * level.y + (VCS_AMBER * flash.x + VCS_BLUE * flash.y) * 1.8;
  let show = src.rgb * shadow;
  let showLight = src.rgb * tint * 0.5 + tint * 0.03;

  var pic = mix(show, cloth, cover);
  var emissive = mix(showLight, clothLight, cover);
  pic = mix(pic, valCol, valance);
  emissive = mix(emissive, valLight, valance);
  emissive += (VCS_AMBER * shaft.x * level.x + VCS_BLUE * shaft.y * level.y) * 0.26 * (1.0 + drop);
  emissive = clamp(emissive, vec3<f32>(0.0), vec3<f32>(6.0));
  let glow = vcsAces(emissive);
  let base = clamp(pic, vec3<f32>(0.0), vec3<f32>(1.0));
  let outRgb = mix(src.rgb, base + glow * (1.0 - base), guard);

  // Alpha: cloth is solid, light adds coverage; a bound picture keeps its own.
  let solid = clamp(max(max(cover, valance), vcsLuma(glow)), 0.0, 1.0) * guard;
  let figure = 1.0 - smoothstep(-0.002, 0.003, vcsFigure(p, t));
  let under = select(0.3 + 0.55 * figure, src.a, hasSource);
  let depthIn = textureSampleLevel(readDepthTexture, non_filtering_sampler, suv, 0.0).r;
  let ground = select(0.2 + 0.3 * figure, depthIn, hasSource);
  let clothDepth = mix(0.8 + 0.08 * crest, 0.95, valance);
  textureStore(writeTexture, coord, vec4<f32>(outRgb, clamp(under + (1.0 - under) * solid, 0.0, 1.0)));
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(mix(ground, clothDepth, max(cover, valance) * guard), 0.0, 1.0), 0.0, 0.0, 0.0));
  var keepA = vec4<f32>(height, vel, part, nap);
  if (coord.y == 0 && coord.x < 2) {
    keepA = select(stateB, stateA, coord.x == 0);
  }
  textureStore(dataTextureA, coord, keepA);
}
