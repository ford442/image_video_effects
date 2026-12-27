// ═══════════════════════════════════════════════════════════════════
//  Marble Chimes
//  Category: simulation
//  Features: audio-output, mouse-driven, temporal
//
//  Makes sound: glass marbles bounce on eight sprung chime bars. Every landing strikes the bar's
//  note, every marble that hits another or a wall clicks. The bars and the sparks are lit by the
//  same hits. Hold the pointer down to pull the marbles towards it.
//
//  dataTextureA (fed back through dataTextureC), one column per marble in the first rows:
//    row 0  position (x in screen heights, y down), velocity
//    row 1  last landing: count modulo 256, strength 0..1, bar, seconds since
//    row 2  last click:   count modulo 256, strength 0..1, 0, seconds since
//    row 3  column 0: fraction of the second it was stepped at, 0, 0, SEEDED
//    below  rgb = trails
//  audio_main reads rows 1 and 2. It compares the counts with the last ones it saw, so it hears
//  each hit once however frames and blocks fall.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_audio_out.wgsl"

const PI: f32 = 3.14159265358979;
const TAU: f32 = 6.28318530717959;
const MARBLES: u32 = 16u;
const BARS: u32 = 8u;
const STATE_ROWS: i32 = 4;
/// Marks a state that this shader wrote; dataTextureC may hold another shader's picture at first.
const SEEDED: f32 = 0.8125;
const RADIUS: f32 = 0.024;
const FLOOR: f32 = 0.86;
const GRAVITY: f32 = 1.9;
const SUBSTEPS: u32 = 4u;

// ── Shared by the sound and the picture ────────────────────────────

/// Marbles in play, 2..16.
fn marbles() -> u32 {
  return 2u + u32(round(u.zoom_params.x * f32(MARBLES - 2u)));
}

/// Seconds a bar rings, to -60 dB.
fn ringSeconds() -> f32 {
  return 0.4 * exp2(3.0 * u.zoom_params.w);
}

/// Pitch of a bar: major pentatonic, from 220..880 Hz up.
fn barHz(b: u32) -> f32 {
  let scale = array<f32, 5>(0.0, 2.0, 4.0, 7.0, 9.0);
  return 220.0 * exp2(2.0 * u.zoom_params.z + (scale[b % 5u] + 12.0 * f32(b / 5u)) / 12.0);
}

fn seeded() -> bool {
  return abs(textureLoad(dataTextureC, vec2<i32>(0, 3), 0).w - SEEDED) < 0.001;
}

// ── Copied verbatim from _std ──────────────────────────────────────

fn pcg2d(v_in: vec2<u32>) -> vec2<u32> {
  var v = v_in * 1664525u + 1013904223u;
  v.x += v.y * 1664525u;
  v.y += v.x * 1664525u;
  v = v ^ (v >> vec2<u32>(16u));
  v.x += v.y * 1664525u;
  v.y += v.x * 1664525u;
  v = v ^ (v >> vec2<u32>(16u));
  return v;
}

fn synthGlidePhase(start: f32, step0: f32, step1: f32, n: f32, frames: f32) -> f32 {
  return fract(start + n * (step0 + 0.5 * (step1 - step0) * n / frames));
}

fn synthSine(phase: f32) -> f32 {
  return sin(TAU * fract(phase));
}

fn synthPartialGain(step: f32) -> f32 {
  return 1.0 - smoothstep(0.4, 0.48, abs(step));
}

fn synthNoise(frame: u32, seed: u32) -> f32 {
  return f32(pcg2d(vec2<u32>(frame, seed)).x >> 8u) / 8388608.0 - 1.0;
}

fn synthDecay(n: f32, t60: f32, sampleRate: f32) -> f32 {
  return exp(-6.90775528 * n / (max(t60, 1e-4) * sampleRate));
}

fn synthEnvelope(t: f32, attack: f32, t60: f32) -> f32 {
  if (t <= 0.0) {
    return 0.0;
  }
  let a = max(attack, 1e-4);
  let rise = 0.5 - 0.5 * cos(PI * saturate(t / a));
  return rise * exp(-6.90775528 * max(t - a, 0.0) / max(t60, 1e-4));
}

fn synthSoftClip(x: f32) -> f32 {
  let v = clamp(x, -3.0, 3.0);
  return v * (27.0 + v * v) / (27.0 + 9.0 * v * v);
}

fn synthPan(pan: f32) -> vec2<f32> {
  let a = (clamp(pan, -1.0, 1.0) + 1.0) * 0.25 * PI;
  return vec2<f32>(cos(a), sin(a));
}

// ── Sound ──────────────────────────────────────────────────────────
// audioState[b]      = bar b at the end of the block: (phase, step, level, overtone level)
// audioState[8 + b]  = (overtone phase, 0, 0, 0)
// audioState[16 + i] = marble i: (landings seen, clicks seen, click level, pan of the click)
//
// A bar is one voice with a fixed pitch. A second landing adds to what still rings instead of
// restarting it, so nothing jumps.

const BAR_LEVEL: f32 = 0.22;
const OVERTONE_LEVEL: f32 = 0.07;
const CLICK_LEVEL: f32 = 0.06;
/// The second mode of a tuned bar, and how much sooner it dies away.
const OVERTONE_RATIO: f32 = 3.93;
const OVERTONE_RING: f32 = 0.22;
const STRIKE_SECONDS: f32 = 0.0025;
const CLICK_RING: f32 = 0.035;

@compute @workgroup_size(64, 1, 1)
fn audio_main(@builtin(global_invocation_id) gid: vec3<u32>) {
  if (gid.x >= audioParams.blockFrames) { return; }
  let n = f32(gid.x);
  let frames = f32(audioParams.blockFrames);
  let rate = f32(audioParams.sampleRate);
  let ring = ringSeconds();
  let first = audioParams.reset == 1u;
  let ready = seeded();

  // New hits since the last block.
  var struck = array<f32, 8>();
  var out = vec2<f32>(0.0);
  for (var i = 0u; i < MARBLES; i++) {
    let was = audioStatePrev[16u + i];
    let landing = textureLoad(dataTextureC, vec2<i32>(i32(i), 1), 0);
    let click = textureLoad(dataTextureC, vec2<i32>(i32(i), 2), 0);
    let heard = !first && ready;
    if (heard && landing.x != was.x) {
      struck[min(u32(landing.z), BARS - 1u)] += landing.y;
    }
    let clicked = select(0.0, click.y, heard && click.x != was.y);
    let pan = select(was.w, 1.4 * textureLoad(dataTextureC, vec2<i32>(i32(i), 0), 0).x * u.config.w / u.config.z - 0.7, was.z < 0.001);

    let level = was.z * synthDecay(n, CLICK_RING, rate) + clicked * synthEnvelope(n / rate, 0.001, CLICK_RING);
    // Glass has no low end: the difference of neighbouring noise samples keeps the highs.
    let t = audioParams.startFrame + gid.x;
    out += synthPan(pan) * (CLICK_LEVEL * level * (synthNoise(t + 1u, i) - synthNoise(t, i)));
    if (gid.x == i) {
      let end = was.z * synthDecay(frames, CLICK_RING, rate) + clicked * synthEnvelope(frames / rate, 0.001, CLICK_RING);
      audioState[16u + i] = vec4<f32>(select(was.xy, vec2<f32>(landing.x, click.x), ready), end, pan);
    }
  }

  for (var b = 0u; b < BARS; b++) {
    let was = audioStatePrev[b];
    let over_phase = audioStatePrev[BARS + b].x;
    let hit = min(struck[b], 1.5);
    let step1 = barHz(b) / rate;
    let step0 = select(was.y, step1, first);
    let strike = synthEnvelope(n / rate, STRIKE_SECONDS, ring);
    let strike_over = synthEnvelope(n / rate, STRIKE_SECONDS, ring * OVERTONE_RING);
    let level = was.z * synthDecay(n, ring, rate) + hit * strike;
    let over = was.w * synthDecay(n, ring * OVERTONE_RING, rate) + hit * hit * strike_over;
    let tone = BAR_LEVEL * level * synthSine(synthGlidePhase(was.x, step0, step1, n, frames));
    let overtone = OVERTONE_LEVEL * over * synthPartialGain(OVERTONE_RATIO * step1)
      * synthSine(synthGlidePhase(over_phase, OVERTONE_RATIO * step0, OVERTONE_RATIO * step1, n, frames));
    out += synthPan(1.4 * (f32(b) + 0.5) / f32(BARS) - 0.7) * (tone + overtone);
    if (gid.x == b) {
      let end = was.z * synthDecay(frames, ring, rate) + hit * synthEnvelope(frames / rate, STRIKE_SECONDS, ring);
      let end_over = was.w * synthDecay(frames, ring * OVERTONE_RING, rate)
        + hit * hit * synthEnvelope(frames / rate, STRIKE_SECONDS, ring * OVERTONE_RING);
      audioState[b] = vec4<f32>(synthGlidePhase(was.x, step0, step1, frames, frames), step1, end, end_over);
    }
    if (gid.x == BARS + b) {
      audioState[BARS + b] = vec4<f32>(
        synthGlidePhase(over_phase, OVERTONE_RATIO * step0, OVERTONE_RATIO * step1, frames, frames), 0.0, 0.0, 0.0);
    }
  }
  audioOut[gid.x] = vec2<f32>(synthSoftClip(out.x), synthSoftClip(out.y));
}

// ── Simulation ─────────────────────────────────────────────────────

fn random2(a: u32, b: u32) -> vec2<f32> {
  return vec2<f32>(pcg2d(vec2<u32>(a, b)) >> vec2<u32>(8u)) / 16777216.0;
}

/// Speed at which a bar throws marble i back up. It varies, so the pattern never repeats.
fn launch(i: u32, count: f32) -> f32 {
  let height = mix(0.12, 0.68, u.zoom_params.y) * mix(0.55, 1.0, random2(i, u32(count)).x);
  return sqrt(2.0 * GRAVITY * height);
}

/// State texel (column i, row) one frame on. Every texel runs the whole little world, because a
/// marble needs the others at every substep; it is 16 marbles, and only 64 texels ask.
fn stepWorld(column: u32, row: i32, aspect: f32) -> vec4<f32> {
  var body: array<vec4<f32>, 16>;
  var landing: array<vec4<f32>, 16>;
  var click: array<vec4<f32>, 16>;
  let ok = seeded();
  let now = fract(u.config.x);
  let clock = textureLoad(dataTextureC, vec2<i32>(0, 3), 0).x;
  // Time since the last step from the fraction of the second; a stall is not caught up with.
  let dt = select(0.0, min(fract(now - clock + 1.0), 0.05), ok);
  if (row == 3) {
    return vec4<f32>(now, 0.0, 0.0, SEEDED);
  }

  for (var i = 0u; i < MARBLES; i++) {
    if (ok) {
      body[i] = textureLoad(dataTextureC, vec2<i32>(i32(i), 0), 0);
      landing[i] = textureLoad(dataTextureC, vec2<i32>(i32(i), 1), 0);
      click[i] = textureLoad(dataTextureC, vec2<i32>(i32(i), 2), 0);
    } else {
      // Steps of 7 spread any number of marbles over the whole width.
      let r = random2(i, 77u);
      let q = random2(i, 78u);
      body[i] = vec4<f32>((0.08 + 0.84 * (f32((i * 7u) % MARBLES) + 0.5) / f32(MARBLES)) * aspect, 0.15 + 0.5 * r.x, 0.5 * (r.y - 0.5), 0.3 * (q.x - 0.5));
      landing[i] = vec4<f32>(0.0, 0.0, 0.0, 8.0);
      click[i] = vec4<f32>(0.0, 0.0, 0.0, 8.0);
    }
    landing[i].w = min(landing[i].w + dt, 8.0);
    click[i].w = min(click[i].w + dt, 8.0);
  }

  let h = dt / f32(SUBSTEPS);
  let active_ = marbles();
  let hand = vec2<f32>(u.zoom_config.y * aspect, u.zoom_config.z);
  for (var s = 0u; s < SUBSTEPS; s++) {
    let old = body;
    for (var i = 0u; i < active_; i++) {
      var p = old[i].xy;
      var v = old[i].zw;
      var knock = 0.0;

      // Marble against marble: equal masses swap most of their approach speed.
      for (var j = 0u; j < active_; j++) {
        if (j == i) { continue; }
        let apart = p - old[j].xy;
        let d = length(apart);
        if (d < 2.0 * RADIUS && d > 1e-5) {
          let normal = apart / d;
          let approach = dot(old[i].zw - old[j].zw, normal);
          if (approach < 0.0) {
            v -= 0.95 * approach * normal;
            knock = max(knock, -approach);
          }
          p += 0.5 * (2.0 * RADIUS - d) * normal;
        }
      }

      v.y += GRAVITY * h;
      if (u.zoom_config.w > 0.5) {
        let to = hand - p;
        v += to / (dot(to, to) + 0.05) * 0.5 * h;
      }
      v *= min(1.0, 2.2 / max(length(v), 1e-4));
      p += v * h;

      if (p.x < RADIUS && v.x < 0.0) { knock = max(knock, -v.x); v.x = -0.9 * v.x; }
      if (p.x > aspect - RADIUS && v.x > 0.0) { knock = max(knock, v.x); v.x = -0.9 * v.x; }
      if (p.y < RADIUS && v.y < 0.0) { knock = max(knock, -v.y); v.y = -0.9 * v.y; }
      p = vec2<f32>(clamp(p.x, RADIUS, aspect - RADIUS), max(p.y, RADIUS));

      if (p.y > FLOOR - RADIUS) {
        p.y = FLOOR - RADIUS;
        if (v.y > 0.0) {
          let b = floor(clamp(p.x / aspect, 0.0, 0.9999) * f32(BARS));
          let count = (landing[i].x + 1.0) % 256.0;
          landing[i] = vec4<f32>(count, clamp(v.y / 1.6, 0.12, 1.0), b, 0.0);
          v.y = -launch(i, count);
          v.x += 0.35 * (random2(i + 32u, u32(count)).y - 0.5);
        }
      }
      if (knock > 0.06) {
        click[i] = vec4<f32>((click[i].x + 1.0) % 256.0, clamp(knock / 1.2, 0.0, 1.0), 0.0, 0.0);
      }
      body[i] = vec4<f32>(p, v);
    }
  }
  if (row == 0) { return body[column]; }
  if (row == 1) { return landing[column]; }
  return click[column];
}

// ── Picture ────────────────────────────────────────────────────────

fn hue(h: f32) -> vec3<f32> {
  return 0.5 + 0.5 * cos(TAU * (vec3<f32>(h) + vec3<f32>(0.0, 0.33, 0.67)));
}

fn barHue(b: f32) -> vec3<f32> {
  return hue(0.02 + 0.8 * b / f32(BARS));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let res = u.config.zw;
  let coord = vec2<i32>(gid.xy);
  if (any(vec2<f32>(gid.xy) >= res)) { return; }
  let aspect = res.x / res.y;
  let uv = (vec2<f32>(coord) + 0.5) / res;
  let p = vec2<f32>(uv.x * aspect, uv.y);
  let ready = seeded();

  var sample_at = uv;
  var light = vec3<f32>(0.0);
  var glass = vec3<f32>(0.0);
  var cover = 0.0;
  var lit = array<f32, 8>();
  if (ready) {
    for (var i = 0u; i < marbles(); i++) {
      let body = textureLoad(dataTextureC, vec2<i32>(i32(i), 0), 0);
      let landing = textureLoad(dataTextureC, vec2<i32>(i32(i), 1), 0);
      let click = textureLoad(dataTextureC, vec2<i32>(i32(i), 2), 0);
      let b = min(u32(landing.z), BARS - 1u);
      // The bar's light dies away as its sound does.
      lit[b] += landing.y * exp(-6.90775528 * landing.w / ringSeconds()) * select(0.0, 1.0, landing.w < 7.9);

      let to = (p - body.xy) / RADIUS;
      let d = length(to);
      let tint = barHue(landing.z);
      let spark = click.y * exp(-click.w * 14.0);
      light += (tint * 0.05 + vec3<f32>(1.0, 0.95, 0.85) * spark * 0.5) * exp(-max(d - 1.0, 0.0) * 1.8);
      if (d < 1.0) {
        // A glass ball: the picture behind it upside down, a tinted rim and a highlight.
        let z = sqrt(1.0 - d * d);
        sample_at = clamp(vec2<f32>((body.x - to.x * RADIUS * 3.0) / aspect, body.y - to.y * RADIUS * 3.0), vec2<f32>(0.0), vec2<f32>(1.0));
        let rim = pow(1.0 - z, 1.5);
        let highlight = pow(max(dot(vec3<f32>(to, z), normalize(vec3<f32>(-0.5, -0.65, 0.6))), 0.0), 24.0);
        glass = tint * (0.18 + 0.75 * rim) + vec3<f32>(highlight) + vec3<f32>(spark);
        cover = smoothstep(1.0, 0.9, d);
      }
    }
  }

  let src = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
  let behind = textureSampleLevel(readTexture, u_sampler, sample_at, 0.0).rgb;

  // The chime bars under the floor line; high notes are shorter bars, as on a real instrument.
  let slot = clamp(uv.x, 0.0, 0.9999) * f32(BARS);
  let b = u32(slot);
  let glow = min(lit[b], 1.5);
  let shake = 0.004 * glow * sin(TAU * fract(u.config.x * 23.0));
  let depth_of_bar = 0.105 - 0.006 * f32(b);
  let half_size = vec2<f32>(0.44, 0.5 * depth_of_bar);
  let outside = abs(vec2<f32>(fract(slot) - 0.5, p.y - FLOOR - half_size.y - shake)) - half_size;
  let inside = smoothstep(0.0, -0.012, outside.x) * smoothstep(0.0, -0.004, outside.y);
  let color_of_bar = barHue(f32(b));
  let sheen = 0.5 + 0.5 * cos(PI * clamp((p.y - FLOOR) / depth_of_bar, 0.0, 1.0));
  let metal = color_of_bar * (0.22 + 0.25 * sheen + 1.3 * glow);
  // Light rises off a bar that rings.
  let above = max(FLOOR - p.y, 0.0);
  let column = color_of_bar * glow * 0.45 * exp(-above * 7.0) * smoothstep(0.5, 0.2, abs(fract(slot) - 0.5)) * step(p.y, FLOOR);

  let trail_before = select(vec3<f32>(0.0), textureLoad(dataTextureC, coord, 0).rgb, ready && coord.y >= STATE_ROWS);
  let trail = min(max(trail_before * 0.90, light), vec3<f32>(4.0));

  var color = src.rgb * 0.38 + trail + column;
  color = mix(color, metal, inside);
  color = mix(color, behind * 0.75 + glass, cover);
  let lum = dot(trail + column, vec3<f32>(0.299, 0.587, 0.114));
  textureStore(writeTexture, coord, vec4<f32>(color, clamp(max(src.a, max(lum, max(inside, cover))), 0.0, 1.0)));
  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  textureStore(writeDepthTexture, coord, vec4<f32>(max(depth, max(0.7 * inside, 0.9 * cover)), 0.0, 0.0, 0.0));

  if (coord.y < STATE_ROWS) {
    let state = coord.x < i32(MARBLES);
    if (state) {
      textureStore(dataTextureA, coord, stepWorld(gid.x, coord.y, aspect));
    } else {
      textureStore(dataTextureA, coord, vec4<f32>(0.0));
    }
  } else {
    textureStore(dataTextureA, coord, vec4<f32>(trail, 1.0));
  }
}
