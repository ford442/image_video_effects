// ═══════════════════════════════════════════════════════════════════
//  VHS Tracking
//  Category: retro-glitch
//  Features: audio-reactive, mouse-driven, depth-aware, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-09-21, 2026-11-21, 2027-01-01
//  Ideas: head-switch skew (flagging); dropout-compensator line repeat;
//         line-alternate chroma phase; Schmitt tracking lock (§12.2B); field interlace (§12.2B)
//  Ideas (2027-01-01): rolling tracking bar (lost signal, comet snow, colour gone); edge tearing and ringing
//         from the FM white clip; colour-under bandwidth (coarse, late, a line low)
//  A packing: raw row state (walk, tracking lock, chroma phase, head band)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const PI: f32 = 3.14159265359;

fn hash12(p: vec2<f32>) -> f32 {
  return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453123);
}

fn gaussian_noise(seed: vec2<f32>) -> f32 {
  let u1 = max(hash12(seed), 1e-4);
  let u2 = hash12(seed + vec2<f32>(19.19, 73.73));
  return sqrt(-2.0 * log(u1)) * cos(2.0 * PI * u2);
}

fn clamp_uv(uv: vec2<f32>) -> vec2<f32> {
  return clamp(uv, vec2<f32>(0.001), vec2<f32>(0.999));
}

fn rgb_to_yiq(rgb: vec3<f32>) -> vec3<f32> {
  return vec3<f32>(
    dot(rgb, vec3<f32>(0.299, 0.587, 0.114)),
    dot(rgb, vec3<f32>(0.596, -0.275, -0.321)),
    dot(rgb, vec3<f32>(0.212, -0.523, 0.311))
  );
}

fn yiq_to_rgb(yiq: vec3<f32>) -> vec3<f32> {
  return vec3<f32>(
    yiq.x + 0.956 * yiq.y + 0.621 * yiq.z,
    yiq.x - 0.272 * yiq.y - 0.647 * yiq.z,
    yiq.x - 1.106 * yiq.y + 1.703 * yiq.z
  );
}

fn hue_shift(color: vec3<f32>, shift: f32) -> vec3<f32> {
  let k = vec3<f32>(0.57735026919);
  let cs = cos(shift);
  let sn = sin(shift);
  return color * cs + cross(k, color) * sn + k * dot(k, color) * (1.0 - cs);
}

fn lumaOf(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.299, 0.587, 0.114));
}

fn tapeLuma(uv: vec2<f32>) -> f32 {
  return lumaOf(textureSampleLevel(readTexture, u_sampler, clamp_uv(uv), 0.0).rgb);
}

// Signal lost at distance d (in frame heights) from the middle of a tracking bar.
fn barLoss(d: f32, halfWidth: f32) -> f32 {
  return 1.0 - smoothstep(halfWidth * 0.35, halfWidth, abs(d));
}

// Comets: a flash where the noise beats the carrier, with a tail that dies away to the right.
// x is in cells along the line, density 0..1 is the share of cells that flash.
fn comet(x: f32, row: f32, tick: f32, density: f32) -> f32 {
  let cell = floor(x);
  let f = x - cell;
  let here = hash12(vec2<f32>(cell + 3.0, row * 1.37 + tick * 11.0));
  let before = hash12(vec2<f32>(cell + 2.0, row * 1.37 + tick * 11.0));
  let head = select(0.0, exp(-f * 3.2), here < density);
  let tail = select(0.0, exp(-(f + 1.0) * 3.2), before < density);
  return max(head, tail);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let size = vec2<u32>(u32(u.config.z), u32(u.config.w));
  if (global_id.x >= size.x || global_id.y >= size.y) {
    return;
  }

  let coord = vec2<i32>(global_id.xy);
  let resolution = vec2<f32>(f32(size.x), f32(size.y));
  let texel = 1.0 / resolution;
  let uv = (vec2<f32>(f32(global_id.x), f32(global_id.y)) + 0.5) / resolution;
  let time = u.config.x;
  let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);
  let held = u.zoom_config.w > 0.5;
  let mouse = u.zoom_config.yz;

  // The raw pointer: the engine clears extraBuffer[133..255] every frame, so the spring that
  // lived there never moved, and other threads could read it half written.
  let smoothMouse = mouse;

  var rippleDrop = 0.0;
  let aspect = resolution.x / max(resolution.y, 1.0);
  let rippleCount = min(u32(u.config.y), 50u);
  for (var ri = 0u; ri < rippleCount; ri = ri + 1u) {
    let rp = u.ripples[ri];
    let age = time - rp.z;
    if (age >= 0.0 && age < 1.2) {
      rippleDrop = max(rippleDrop, smoothstep(0.1, 0.0, length((uv - rp.xy) * vec2<f32>(aspect, 1.0))) * (1.0 - age * 0.85));
    }
  }
  let mouseDown = select(clamp(u.zoom_config.w, 0.0, 1.0), 1.0, held);

  let bandWidth = 5.0 / resolution.y;
  let headBand = max(
    smoothstep(bandWidth, 0.0, abs(uv.y - 0.0)),
    smoothstep(bandWidth, 0.0, abs(uv.y - 0.5))
  );

  // C is row state only if it looks like what this row must have written: this row's head band, a lock of
  // exactly 0 or 1, a walk and a phase in range. Another effect's picture, or an empty texture (which
  // read as a full walk to the left), starts the row at rest.
  let rowRaw = textureLoad(dataTextureC, vec2<i32>(0, coord.y), 0);
  let rowOwn = abs(rowRaw.a - headBand) < 0.002 && (rowRaw.g == 0.0 || rowRaw.g == 1.0)
            && rowRaw.r >= 0.0 && rowRaw.r <= 1.0 && rowRaw.b > 0.1 && rowRaw.b < 0.9;
  let rowState = select(vec4<f32>(0.5, 0.0, 0.5, headBand), rowRaw, rowOwn);
  let prevWalk = (rowState.r * 2.0 - 1.0) * 0.02;
  let sigma = (0.00015 + u.zoom_params.x * 0.0012) * (1.0 + bass * 2.5);
  let noise = gaussian_noise(vec2<f32>(f32(coord.y), floor(time * 60.0))) * sigma;
  // ── Idea 1: Schmitt-trigger tracking lock (§12.2B) ─────────────────
  // Once the row error crosses hi it holds and creeps home, ignoring new
  // noise, until it falls under lo. The bit lives in the row state's
  // second channel, which was written and never read.
  let hi = 0.0012 + u.zoom_params.x * 0.0016;
  let lo = hi * 0.45;
  let absW = abs(prevWalk);
  var lock = step(0.5, rowState.g);
  lock = select(lock, 1.0, absW > hi);
  lock = select(lock, 0.0, absW < lo);
  let freeWalk = clamp(0.8 * prevWalk + noise, -0.02, 0.02);
  let latched = clamp(prevWalk * 0.97, -0.02, 0.02);
  let walk = select(freeWalk, latched, lock > 0.5);
  let capstan = 0.002 * sin(2.0 * PI * 0.1 * time + f32(coord.y) * 0.03);
  let mouseTracking = mouseDown * (uv.y - smoothMouse.y) * exp(-abs(uv.y - smoothMouse.y) * 18.0) * (0.02 + bass * 0.035) * select(1.0, 1.4, held);

  // ── Idea 1: head-switch skew (flagging) ───────────────────────────
  // After the head switches, tape tension has not settled, so the first few
  // percent of each field bends horizontally before the servo catches it.
  // Anchored to the same two band positions the head-switch noise uses, and
  // driven by the Tracking Error slider that already sets the walk sigma.
  let sinceSwitch = min(uv.y, abs(uv.y - 0.5));
  let flagPhase = hash12(vec2<f32>(floor(time * 6.0), floor(uv.y * 2.0))) * 2.0 - 1.0;
  let skew = exp(-sinceSwitch * 55.0) * (0.006 + u.zoom_params.x * 0.05)
           * (0.45 + 0.55 * flagPhase) * (1.0 + bass * 0.8);

  // ── Idea (2027-01-01): tracking bar ───────────────────────────────
  // Where the heads cross onto the neighbouring track the signal drops out. That place rolls slowly up
  // the picture. Tracking Error sets the height of the bar, and a held pointer drags a second bar to
  // itself, as turning the tracking knob does.
  let barHalf = 0.015 + u.zoom_params.x * 0.085 + bass * 0.02;
  let barY = 1.15 - fract(time * 0.043 + 0.35) * 1.3;
  let barEdge = (hash12(vec2<f32>(f32(coord.y), floor(time * 24.0))) - 0.5) * barHalf * 0.35;
  let barRoll = barLoss(uv.y - barY + barEdge, barHalf);
  let barHeld = barLoss(uv.y - mouse.y + barEdge, barHalf * 0.8) * mouseDown;
  let lost = max(barRoll, barHeld) * smoothstep(0.0, 0.12, u.zoom_params.x);
  let barPull = lost * lost * (0.010 + 0.030 * hash12(vec2<f32>(floor(f32(coord.y) * 0.5), floor(time * 30.0))));

  let totalOffset = capstan + walk + mouseTracking + skew + barPull;

  let sampleUV = clamp_uv(uv + vec2<f32>(totalOffset, 0.0));
  // ── Idea 2: field interlace (§12.2B) ───────────────────────────────
  // Luma sits a fraction of a line off the chroma line, alternating by
  // row and frame. Tracking Error sets how far. Chroma stays on sampleUV.
  let field = f32((u32(coord.y) + u32(floor(time * 59.94))) & 1u);
  let fieldShift = (field * 2.0 - 1.0) * texel.y * (0.45 + u.zoom_params.x * 1.6);
  let lumaUV = clamp_uv(sampleUV + vec2<f32>(0.0, fieldShift));
  let source = textureSampleLevel(readTexture, u_sampler, sampleUV, 0.0);
  let lumaSource = textureSampleLevel(readTexture, u_sampler, lumaUV, 0.0);
  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;

  let thetaAz = u.zoom_params.y * 0.1 * PI / 180.0;
  let azimuthLoss = clamp(1.0 - cos(thetaAz), 0.0, 1.0);
  // The four blur taps that stood here are gone. This loss never exceeds 0.0000015, so all that was left
  // of them was a one-texel colour blur with the mids, and colour-under below does that on a real scale.

  var yiq = rgb_to_yiq(source.rgb);
  yiq.x = dot(lumaSource.rgb, vec3<f32>(0.299, 0.587, 0.114));

  // ── Idea (2027-01-01): colour-under ───────────────────────────────
  // The tape keeps colour in a channel a tenth as wide as the brightness, so along the line it is a slow
  // smear that arrives late, and the decoder's delay line leaves it one scan line low (480 to a frame).
  // Mids widen it a little, as they widened the blur that stood here.
  let colourStep = 0.0078 * (1.0 + mids * 0.25);
  let colourAt = sampleUV - vec2<f32>(0.0052, 1.0 / 480.0);
  var under = textureSampleLevel(readTexture, u_sampler, clamp_uv(colourAt), 0.0).rgb * 0.4;
  under += textureSampleLevel(readTexture, u_sampler, clamp_uv(colourAt - vec2<f32>(colourStep, 0.0)), 0.0).rgb * 0.3;
  under += textureSampleLevel(readTexture, u_sampler, clamp_uv(colourAt + vec2<f32>(colourStep, 0.0)), 0.0).rgb * 0.3;
  let underYiq = rgb_to_yiq(under);
  yiq.y = mix(yiq.y, underYiq.y, 0.85);
  yiq.z = mix(yiq.z, underYiq.z, 0.85);

  // ── Idea (2027-01-01): edge tearing ───────────────────────────────
  // Brightness is an FM carrier. A hard step from dark to bright overshoots it: the edge rings, and past
  // the white clip the carrier is lost for a moment, so some lines tear off to the right in black.
  let px = 1.0 / 720.0;
  let y0 = yiq.x;
  let y1 = tapeLuma(lumaUV - vec2<f32>(px * 2.0, 0.0));
  let y2 = tapeLuma(lumaUV - vec2<f32>(px * 4.0, 0.0));
  let y3 = tapeLuma(lumaUV - vec2<f32>(px * 7.0, 0.0));
  let y4 = tapeLuma(lumaUV - vec2<f32>(px * 12.0, 0.0));
  let ringing = (y0 - y1) * 0.28 - (y1 - y2) * 0.18 + (y2 - y3) * 0.09;
  yiq.x = max(yiq.x + ringing, 0.0);
  let stepNear = smoothstep(0.28, 0.55, y2 - y3);
  let stepFar = smoothstep(0.28, 0.55, y3 - y4);
  let tearRow = hash12(vec2<f32>(f32(coord.y) * 0.73, floor(time * 30.0) + 5.0));
  let tear = max(stepNear, stepFar * 0.7) * step(tearRow, 0.10 + u.zoom_params.x * 0.30);
  yiq.x = yiq.x * (1.0 - tear * 0.85);

  // ── Idea 3: line-alternate chroma phase ───────────────────────────
  // VHS records chroma "under" with the burst phase inverted on alternate
  // lines. Flipping the sign by row parity turns a uniform hue wobble into
  // the comb pattern that actually reads as chroma crawl.
  let phaseMag = (0.05 + u.zoom_params.w * 0.35 + bass * 0.25);
  let lineFlip = 1.0 - 2.0 * f32(u32(coord.y) & 1u);
  let phaseShift = sin(time * 0.7 + uv.y * 120.0) * phaseMag * lineFlip;
  var color = hue_shift(yiq_to_rgb(yiq), phaseShift);

  let headNoise = (hash12(vec2<f32>(uv.x * resolution.x * 0.25, floor(time * 180.0))) - 0.5) * headBand;
  color = mix(color, vec3<f32>(0.02) + vec3<f32>(headNoise * 0.2), headBand * 0.9);

  // Tracking bar, continued: with no carrier there is no colour, and what is left is snow.
  // Noise Level sets how dense it is, and the faint hiss over the rest of the picture.
  let noiseLevel = u.zoom_params.y;
  let snowTick = floor(fract(time * 0.1) * 300.0);
  var snow = 0.0;
  if (lost > 0.0) {
    snow = comet(uv.x * 62.0 + hash12(vec2<f32>(f32(coord.y), snowTick)) * 9.0, f32(coord.y), snowTick, 0.06 + noiseLevel * 0.55);
  }
  let barGrey = vec3<f32>(lumaOf(color) * 0.55 + 0.07);
  color = mix(color, barGrey, lost * 0.85);
  color = mix(color, vec3<f32>(0.92, 0.95, 1.0), clamp(snow * lost * (0.55 + noiseLevel), 0.0, 1.0));
  let hissTick = floor(fract(time * 0.1) * 600.0);
  let hiss = hash12(vec2<f32>(floor(uv.x * 360.0) + 0.5, f32(coord.y) + hissTick * 1.7)) - 0.5;
  let hissTint = hash12(vec2<f32>(floor(uv.x * 60.0), floor(f32(coord.y) * 0.5) + hissTick * 2.3)) - 0.5;
  color += (vec3<f32>(hiss) + vec3<f32>(0.6, -0.25, -0.6) * hissTint) * noiseLevel * 0.10;
  color = max(color, vec3<f32>(0.0));

  let dropoutRate = clamp(u.zoom_params.z * (1.0 + bass * 1.5) + rippleDrop * 0.35, 0.0, 1.0);
  let rowDrop = step(1.0 - dropoutRate * 0.08, hash12(vec2<f32>(f32(coord.y), floor(time * 50.0))));
  let seg = step(0.55, hash12(vec2<f32>(floor(uv.x * 18.0), f32(coord.y) + floor(time * 70.0))));
  let dropoutMask = rowDrop * seg * smoothstep(0.45, 0.0, abs(fract(uv.x * 18.0) - 0.5));
  // ── Idea 2: dropout-compensator line repeat ───────────────────────
  // A real VCR conceals a dropout by re-playing the previous line out of the
  // DOC delay line, not by printing white noise. The hash survives only as
  // the residue that leaks past the concealment.
  let docUV = clamp_uv(vec2<f32>(sampleUV.x, sampleUV.y - texel.y));
  if (dropoutMask > 0.0) {
    let docLine = textureSampleLevel(readTexture, u_sampler, docUV, 0.0).rgb;
    let dropoutNoise = hash12(vec2<f32>(uv.x * 800.0, f32(coord.y) * 2.0 + floor(time * 120.0)));
    let docResidue = mix(vec3<f32>(0.0), vec3<f32>(1.0), step(0.5, dropoutNoise));
    let concealed = mix(docLine, docResidue, 0.22 + u.zoom_params.z * 0.3);
    color = mix(color, concealed, dropoutMask * 0.95);
  }

  let chromaSmear = textureSampleLevel(readTexture, u_sampler, clamp_uv(sampleUV - vec2<f32>((0.003 + bass * 0.004), 0.0)), 0.0).rgb;
  let smearYiq = rgb_to_yiq(chromaSmear);
  yiq = rgb_to_yiq(color);
  let smearMix = 0.32 + 0.28 * mids;
  yiq.y = mix(yiq.y, smearYiq.y, smearMix);
  yiq.z = mix(yiq.z, smearYiq.z, smearMix);
  color = yiq_to_rgb(yiq);

  let luma = dot(color, vec3<f32>(0.299, 0.587, 0.114));
  color = mix(vec3<f32>(luma), color, 0.76 - 0.12 * azimuthLoss);
  color = color * vec3<f32>(1.04, 1.0, 0.88) + vec3<f32>(0.03, 0.018, 0.0);
  let scanline = 0.92 + 0.08 * sin(uv.y * resolution.y * PI);
  color = color * scanline;

  color = acesToneMap(color * (0.95 + mids * 0.05));
  let alpha = clamp(source.a * (0.88 + 0.12 * luma) + dropoutMask * 0.08 + rippleDrop * 0.06 - lost * 0.12, 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(clamp(color, vec3<f32>(0.0), vec3<f32>(1.0)), alpha));
  textureStore(dataTextureA, coord, vec4<f32>((walk / 0.02) * 0.5 + 0.5, lock, phaseShift * 0.5 + 0.5, headBand));
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(depth * 0.9 + headBand * 0.08 + dropoutMask * 0.06, 0.0, 1.0), 0.0, 0.0, 0.0));
}
