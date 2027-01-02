// ═══════════════════════════════════════════════════════════════════
//  Audio Reactive Temporal Decay — Spectral Cinema Edition
//  Category: post-processing
//  Features: audio-reactive, temporal, fft-bins, upgraded-rgba
//  Complexity: High
//  Created: 2026-05-23
//  Upgraded: 2026-11-09, 2027-01-01
//  Ideas: row bright-pass anamorphic smear (replaces a fixed x=0.5 line); spectral persistence (bin range split in thirds -> separate R/G/B decay); bass push (trails re-sampled with a bass-scaled outward zoom)
//  Ideas (2027-01-01): attack and release; beat prints; cooling trails
//  A packing: linear trail RGBA (pre-grade blended history, exact C loads); texel (0,0) = (mark, slow bass, print guard, mark)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

// ACES filmic (Narkowicz) — display RGB only; stored A/sim fields stay linear.
fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let v = max(x, vec3<f32>(0.0));
    return clamp((v * (2.51 * v + 0.03)) / (v * (2.43 * v + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}
// zoom_params: x=DecayBase, y=AudioDrive, z=BinLo, w=BinHi

// Texel (0,0) holds this file's mark in x and w instead of light. Light is never negative, so a C that
// another effect wrote is never taken for this file's own trail. y = slow bass level, z = print guard.
const TRAIL_MARK: vec2<f32> = vec2<f32>(-9.5, 6.25);

// Exact load of the trail. A load that lands on the mark takes the texel beside it.
fn trailAt(p: vec2<i32>, last: vec2<i32>) -> vec4<f32> {
  let q = clamp(p, vec2<i32>(0), last);
  return textureLoad(dataTextureC, select(q, vec2<i32>(1, 0), all(q == vec2<i32>(0))), 0);
}

// Rescue (2027-01-01): the trail between texels, four exact loads weighted by hand. HEAD cut the position to a whole
// pixel, so a push or fringe of less than half a pixel did nothing and its edge showed as a wedge.
fn trailBetween(pos: vec2<f32>, last: vec2<i32>) -> vec4<f32> {
  let b = floor(pos); let f = pos - b; let i = vec2<i32>(b);
  return mix(mix(trailAt(i, last), trailAt(i + vec2<i32>(1, 0), last), f.x),
             mix(trailAt(i + vec2<i32>(0, 1), last), trailAt(i + vec2<i32>(1, 1), last), f.x), f.y);
}

fn lumaOf(c: vec3<f32>) -> f32 { return dot(c, vec3<f32>(0.299, 0.587, 0.114)); }

// Return normalised [0,1] magnitude for FFT bin `idx` (0-127).
fn fftBin(idx: u32) -> f32 {
  let slot = idx + 5u;
  if (slot >= arrayLength(&extraBuffer)) { return 0.0; }
  return clamp(extraBuffer[slot], 0.0, 1.0);
}

// Average FFT energy over bins [lo, hi] (inclusive).
fn avgBins(lo: u32, hi: u32) -> f32 {
  if (hi < lo) { return 0.0; }
  var acc = 0.0;
  for (var b = lo; b <= hi; b++) {
    acc += fftBin(b);
  }
  return acc / f32(hi - lo + 1u);
}

fn hash21(p: vec2<f32>) -> f32 {
    return fract(sin(dot(p, vec2<f32>(12.9898, 78.233))) * 43758.5453);
}

// Temporal grain
fn temporalGrain(gid: vec2<f32>, time: f32, treble: f32) -> f32 {
    let t1 = hash21(gid + fract(time * 0.7) * 100.0);
    let t2 = hash21(gid * 1.3 + fract(time * 0.3) * 100.0);
    return (mix(t1, t2, 0.5) - 0.5) * (1.0 + treble * 0.3);
}

// Chromatic aberration on trails
fn trailChromatic(uv: vec2<f32>, strength: f32) -> vec2<f32> {
    let center = uv - vec2<f32>(0.5);
    let r2 = dot(center, center);
    return center * r2 * strength;
}

// Scanlines
fn scanlines(y: f32, time: f32, intensity: f32) -> f32 {
    let freq = 800.0;
    let scan = sin(y * freq) * 0.5 + 0.5;
    let fade = sin(y * freq * 0.5 + time * 2.0) * 0.3 + 0.7;
    return 1.0 - scan * intensity * fade;
}

// Vignette
fn vignette(uv: vec2<f32>, strength: f32) -> f32 {
    let center = uv - vec2<f32>(0.5);
    let r = length(center) * 1.4142;
    return pow(1.0 - r * strength, 2.0);
}

// IDEA 1: anamorphic streaks — bright-pass smear along the row, so every bright point
// spills sideways like a 2:1 anamorphic front element (HEAD drew one fixed line at x=0.5).
fn anamorphicStreaks(uv: vec2<f32>, px: f32, strength: f32) -> vec3<f32> {
    var acc = vec3<f32>(0.0);
    for (var i: i32 = -6; i <= 6; i = i + 1) {
        if (i == 0) { continue; }
        let x = f32(i);
        let su = vec2<f32>(clamp(uv.x + x * px * 6.0, 0.0, 1.0), uv.y);
        let c = textureSampleLevel(readTexture, u_sampler, su, 0.0).rgb;
        let b = smoothstep(0.6, 0.95, dot(c, vec3<f32>(0.299, 0.587, 0.114)));
        acc = acc + c * b * exp(-abs(x) * 0.35);
    }
    return acc * vec3<f32>(0.6, 0.75, 1.0) * strength * 0.25;
}

// Bloom on bright areas (simple Gaussian approximation)
fn bloomApprox(tex: texture_2d<f32>, samp: sampler, uv: vec2<f32>, amount: f32) -> vec3<f32> {
    let blurSize = 0.003 * amount;
    var bloom = vec3<f32>(0.0);
    var totalWeight = 0.0;
    for (var i: i32 = -2; i <= 2; i = i + 1) {
        for (var j: i32 = -2; j <= 2; j = j + 1) {
            let offset = vec2<f32>(f32(i), f32(j)) * blurSize;
            let weight = exp(-f32(i * i + j * j) / 2.0);
            let sample = textureSampleLevel(tex, samp, clamp(uv + offset, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
            let luma = dot(sample, vec3<f32>(0.299, 0.587, 0.114));
            let bright = smoothstep(0.5, 0.9, luma);
            bloom = bloom + sample * bright * weight;
            totalWeight = totalWeight + weight * bright;
        }
    }
    return bloom / max(totalWeight, 0.001);
}

// Spectral color from FFT bin energy
fn spectralColor(energy: f32, binIndex: f32) -> vec3<f32> {
    // Map bin index to hue (low freq = red, high freq = violet)
    let hue = binIndex / 127.0;
    var spec: vec3<f32>;
    if (hue < 0.17) {
        spec = mix(vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(1.0, 0.5, 0.0), hue / 0.17);
    } else if (hue < 0.33) {
        spec = mix(vec3<f32>(1.0, 0.5, 0.0), vec3<f32>(1.0, 1.0, 0.0), (hue - 0.17) / 0.16);
    } else if (hue < 0.5) {
        spec = mix(vec3<f32>(1.0, 1.0, 0.0), vec3<f32>(0.0, 1.0, 0.0), (hue - 0.33) / 0.17);
    } else if (hue < 0.67) {
        spec = mix(vec3<f32>(0.0, 1.0, 0.0), vec3<f32>(0.0, 0.5, 1.0), (hue - 0.5) / 0.17);
    } else if (hue < 0.83) {
        spec = mix(vec3<f32>(0.0, 0.5, 1.0), vec3<f32>(0.0, 0.0, 1.0), (hue - 0.67) / 0.16);
    } else {
        spec = mix(vec3<f32>(0.0, 0.0, 1.0), vec3<f32>(0.5, 0.0, 1.0), (hue - 0.83) / 0.17);
    }
    return spec * energy;
}

// Color grading: lift/gamma/gain
fn colorGrade(color: vec3<f32>, lift: vec3<f32>, gamma: vec3<f32>, gain: vec3<f32>) -> vec3<f32> {
    var c = color;
    c = c + lift * (1.0 - c);
    c = pow(max(c, vec3<f32>(0.0)), gamma); // rescue (2027-01-01): grain and lift can go below zero, where pow() is undefined
    c = c * gain;
    return c;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let res = vec2<f32>(u.config.z, u.config.w);
  if (f32(global_id.x) >= res.x || f32(global_id.y) >= res.y) { return; }

  let uv = (vec2<f32>(global_id.xy) + 0.5) / res;
  let time = u.config.x;
  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;

  // ── Parameters ──────────────────────────────────────────────────
  let decayBase  = mix(0.01, 0.30, u.zoom_params.x);
  let audioDrive = mix(0.0,  1.0,  u.zoom_params.y);
  let binLo      = u32(clamp(u.zoom_params.z * 127.0, 0.0, 127.0));
  let binHi      = u32(clamp(u.zoom_params.w * 127.0, f32(binLo), 127.0));

  // ── Frequency energy in the selected bin range ───────────────────
  let energy = avgBins(binLo, binHi);
  // IDEA 2: spectral persistence — split the chosen range into thirds; the low third
  // drives the red channel's decay, the middle green, the top blue.
  let span = binHi - binLo;
  let t1 = binLo + span / 3u;
  let t2 = binLo + (2u * span) / 3u;
  let eBand = vec3<f32>(avgBins(binLo, t1), avgBins(t1, t2), avgBins(t2, binHi));

  let AUDIO_DRIVE_CEILING = 0.4;
  let decay = clamp(decayBase + energy * audioDrive * AUDIO_DRIVE_CEILING, 0.001, 0.99);
  let decayRgb = clamp(vec3<f32>(decayBase) + mix(vec3<f32>(energy), eBand, 0.7) * audioDrive * AUDIO_DRIVE_CEILING,
                       vec3<f32>(0.001), vec3<f32>(0.99));

  // ── Cinematic params ──
  let caStrength = 0.01 + bass * 0.02;
  let scanlineIntensity = 0.04 + treble * 0.03;
  let vignetteStrength = 0.4 + bass * 0.15;
  let anamorphicStrength = 0.2 + bass * 0.3;
  let bloomAmount = 0.3 + mids * 0.4;
  let spectralAmount = 0.2 + energy * 0.3;

  // ── Sample current and previous-frame colour ─────────────────────
  let current  = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
  // IDEA 3: bass push — history is fetched from slightly closer to the centre, so the
  // trail image grows outward each frame while bass is up.
  let push = 1.0 - bass * 0.012 * (0.5 + audioDrive);
  let histUv = (uv - 0.5) * push + 0.5;
  let caOffset = trailChromatic(uv, caStrength);
  let resI = vec2<i32>(res) - vec2<i32>(1);
  let pc = histUv * res - 0.5;
  let pr = (histUv + caOffset) * res - 0.5;
  let pb = (histUv - caOffset) * res - 0.5;
  // Exact C loads (rgba32float is not filterable); CA on trails kept from HEAD.
  let prevC = trailBetween(pc, resI);
  var previous = vec4<f32>(trailBetween(pr, resI).r, prevC.g, trailBetween(pb, resI).b, prevC.a);
  previous = select(vec4<f32>(0.0), clamp(previous, vec4<f32>(0.0), vec4<f32>(4.0)), previous == previous);
  // first frame / shader switch: a history that is empty or not this file's own adopts the live frame
  let own = textureLoad(dataTextureC, vec2<i32>(0), 0);
  let mine = own.x == TRAIL_MARK.x && own.w == TRAIL_MARK.y;
  if (!mine || previous.a <= 0.0) { previous = current; }

  // ── Idea (2027-01-01): attack and release ────────────────────────
  // One rate for both directions makes a dark thing drag a shadow as long as a light's trail. A phosphor lights at
  // once and fades slowly: where the live picture is brighter than the trail, six steps are taken in one.
  // Decay and the music still set the release.
  let rise = lumaOf(current.rgb) - lumaOf(previous.rgb);
  let attack = vec3<f32>(1.0) - pow(vec3<f32>(1.0) - decayRgb, vec3<f32>(6.0));
  let rate = mix(decayRgb, attack, smoothstep(0.0, 0.12, rise));

  // ── Idea (2027-01-01): beat prints ───────────────────────────────
  // Edgerton fired his flash on the beat and got one clear print per step. On a bass onset (bass well over its slow
  // level) a moving light is stored overexposed, so that print outlives the smear around it. The guard keeps it to one
  // print per onset. What moves is found by its front: light that has just arrived has left nothing in the trail, while
  // a still one left at least one attack step last frame, however far the push of the bass carries the rest. So a still
  // picture does not flash. Where most of the picture is new it is a cut, and a cut is not overexposed either.
  let slowBass = select(bass, clamp(own.y, 0.0, 4.0), mine);
  let guard = select(1.0, clamp(own.z, 0.0, 1.0), mine);
  let onset = smoothstep(0.10, 0.30, bass - slowBass);
  let live = lumaOf(current.rgb);
  var flash = max(onset - guard, 0.0);
  if (flash > 0.15 && live > 0.2) {
    // eight rays from here: the emptiest trail under light like this one, and how dark it is beside the light
    var front = live;
    var beside = 4.0;
    for (var k = 0; k < 48; k = k + 1) {
      let a = f32(k / 6) * 0.7854 + 0.2;
      let q = clamp(vec2<i32>(global_id.xy) + vec2<i32>(round(vec2<f32>(cos(a), sin(a)) * f32(k % 6) * res.y / 130.0)), vec2<i32>(0), resI);
      let now = lumaOf(textureLoad(readTexture, q, 0).rgb);
      let was = lumaOf(trailAt(q, resI).rgb);
      if (now > 0.7 * live) { front = min(front, was * live / now); } else { beside = min(beside, min(now, was)); }
    }
    beside = select(beside, 0.0, beside > live);
    let trace = 1.0 - pow(1.0 - decayBase, 6.0); // the smallest attack step the music can leave
    let held = clamp((front - beside) / max(live - beside, 0.001), 0.0, 1.0);
    // With Decay near 0 that step is too small to tell the two apart, and the prints fade out.
    let fresh = smoothstep(0.12, 0.25, live - front) * (1.0 - smoothstep(0.3 * trace, 0.6 * trace, held)) * smoothstep(0.08, 0.22, trace);
    var alsoNew = 0.0;
    for (var k = 0; k < 8; k = k + 1) {
      let a = f32(k) * 0.7854 + 0.3;
      let at = clamp(uv + vec2<f32>(cos(a), sin(a)) * vec2<f32>(0.22, 0.30), vec2<f32>(0.001), vec2<f32>(0.999));
      let was = lumaOf(trailAt(vec2<i32>(at * res), resI).rgb);
      alsoNew += 0.125 * smoothstep(0.03, 0.12, lumaOf(textureSampleLevel(readTexture, u_sampler, at, 0.0).rgb) - was);
    }
    flash *= fresh * (1.0 - smoothstep(0.2, 0.5, alsoNew));
  } else {
    flash = 0.0;
  }

  // ── Blend: per-channel decay toward the live frame ──
  var blended = vec4<f32>(mix(previous.rgb, current.rgb * (1.0 + 2.6 * flash), max(rate, vec3<f32>(0.85 * flash))),
                          mix(previous.a, current.a, decay));
  let trail = blended;

  // ── Idea (2027-01-01): cooling trails ────────────────────────────
  // What the trail has over the live picture is light from something that is gone. Its white part cools like a
  // filament that was switched off: blue goes first, then green. A coloured fringe keeps its colour. Screen only.
  let left = max(blended.rgb - current.rgb, vec3<f32>(0.0));
  let white = min(left.r, min(left.g, left.b));
  blended = vec4<f32>(blended.rgb - white * vec3<f32>(0.0, 0.04, 0.16) / (white + vec3<f32>(1.0, 0.04, 0.16)), blended.a);

  // ── Spectral visualization overlay ──
  let midBin = f32(binLo + binHi) / 2.0;
  let specColor = spectralColor(energy, midBin) * spectralAmount;
  let specBlend = smoothstep(0.2, 0.8, energy) * 0.3;
  blended = vec4<f32>(blended.rgb + specColor * specBlend, blended.a);

  var color = blended.rgb;

  // ── Bloom on bright trail areas ──
  let bloom = bloomApprox(readTexture, u_sampler, uv, bloomAmount) * bloomAmount;
  color = color + bloom * vec3<f32>(0.5, 0.75, 1.0);

  // ── Film grain ──
  let grain = temporalGrain(vec2<f32>(global_id.xy), time, treble);
  color = color + grain * 0.05;

  // ── Scanlines ──
  let scan = scanlines(uv.y, time, scanlineIntensity);
  color = color * scan;

  // ── Vignette ──
  let vig = vignette(uv, vignetteStrength * 0.7);
  color = color * mix(0.5, 1.0, vig);

  // ── Color grading ──
  let lift = vec3<f32>(0.01, 0.005, -0.005) * (1.0 + bass * 0.1);
  let gamma = vec3<f32>(0.97, 0.98, 1.03) - mids * 0.03;
  let gain = vec3<f32>(1.03, 1.0, 0.97) * (1.0 + treble * 0.03);
  color = colorGrade(color, lift, gamma, gain);

  // ── Anamorphic streaks from bright points ──
  let luma = dot(color, vec3<f32>(0.299, 0.587, 0.114));
  let brightMask = smoothstep(0.5, 0.9, luma);
  let streaks = anamorphicStreaks(uv, 1.0 / res.x, anamorphicStrength) * (0.5 + brightMask);
  color = color + streaks;

  color = max(color, vec3<f32>(0.0));
  let display = acesToneMap(color);
  let alpha = clamp(blended.a + energy * 0.1, 0.0, 1.0);

  // Rescue (2027-01-01): `display` is tone mapped already; HEAD sent it through the curve a second time.
  textureStore(writeTexture, global_id.xy, vec4<f32>(display, alpha));

  // Pass-through depth
  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  textureStore(writeDepthTexture, global_id.xy, vec4<f32>(depth, 0.0, 0.0, 1.0));

  // Persist blended frame in dataTextureA for next-frame access via dataTextureC
  // A keeps the ungraded trail so grade/vignette/scanlines never compound frame to frame.
  var stored = vec4<f32>(trail.rgb, max(trail.a, 0.004));
  if (all(global_id.xy == vec2<u32>(0u))) {
    stored = vec4<f32>(TRAIL_MARK.x, mix(slowBass, bass, 0.06), max(guard * 0.9, onset), TRAIL_MARK.y);
  }
  textureStore(dataTextureA, global_id.xy, stored);
}