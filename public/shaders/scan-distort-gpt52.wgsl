// ═══ Scan Distort Matrix gpt52 (Advanced-Hybrid) ═════════════════
//  Category: advanced-hybrid
//  Techniques: scanline distortion + domain-warped FBM + audio-driven palette
//  Features: glitch, animated, depth-aware, upgraded-rgba, audio-reactive,
//            domain-warp, palette
//  Complexity: High
//  Upgrades: canonical math, branchless band mixing, textureLoad depth,
//            domain-warped FBM displacement, audio-reactive color palette
//  Upgraded: 2026-11-09, 2026-11-29, 2026-12-07
//  Ideas: band-seam ghost echo; warp-stretched scanline pitch; scan-head trailing phosphor wake; horizontal blanking; aperture grille on the lit crest; P22 phosphor decay of torn lines (C read: where a jittered line was, its phosphor keeps glowing, red longest, blue shortest, in real time); beam-current spot growth (bright lines fatten, dark lines thin)
//  A packing: A = phosphor state, not colour: rgb = held torn picture H (display, trace-free), a = -62 - 0.99*fract(t/8)
//             (band (-63,-62] tag + frame clock); C reads it back (Idea 6). writeTexture = display RGBA + alpha as before.

#include "_prelude.wgsl"

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;

// ── Canonical math ────────────────────────────────────────────────
fn hash21(p: vec2<f32>) -> f32 {
  return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453123);
}

fn valueNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let u = f * f * (3.0 - 2.0 * f);
  return mix(
    mix(hash21(i), hash21(i + vec2<f32>(1.0, 0.0)), u.x),
    mix(hash21(i + vec2<f32>(0.0, 1.0)), hash21(i + vec2<f32>(1.0, 1.0)), u.x),
    u.y
  );
}

fn fbm(p: vec2<f32>, oct: i32) -> f32 {
  var s = 0.0;
  var a = 0.5;
  var f = 1.0;
  for (var i: i32 = 0; i < oct; i = i + 1) {
    s = s + a * valueNoise(p * f);
    f = f * 2.0;
    a = a * 0.5;
  }
  return s;
}

fn warpedFBM(p: vec2<f32>, oct: i32, warp: f32, time: f32) -> f32 {
  let q = vec2<f32>(
    fbm(p + vec2<f32>(0.0, 0.0), oct),
    fbm(p + vec2<f32>(5.2, 1.3), oct)
  );
  let r = vec2<f32>(
    fbm(p + warp * q + vec2<f32>(1.7, 9.2) + 0.15 * time, oct),
    fbm(p + warp * q + vec2<f32>(8.3, 2.8) + 0.126 * time, oct)
  );
  return fbm(p + warp * r, oct);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn luma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn toLinear(c: vec3<f32>) -> vec3<f32> {
  return pow(c, vec3<f32>(2.2));
}

fn toSrgb(c: vec3<f32>) -> vec3<f32> {
  return pow(c, vec3<f32>(1.0 / 2.2));
}

fn audioPalette(t: f32, bass: f32, mids: f32, treble: f32) -> vec3<f32> {
  let a = vec3<f32>(0.5, 0.5, 0.5);
  let b = vec3<f32>(0.5, 0.5, 0.5);
  let c = vec3<f32>(1.0, 1.0, 1.0);
  let d = vec3<f32>(0.263, 0.416, 0.557) + vec3<f32>(bass * 0.4, mids * 0.25, treble * 0.35);
  return a + b * cos(TAU * (c * t + d));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let pixel = vec2<i32>(global_id.xy);
  let res = vec2<f32>(u.config.zw);
  if (pixel.x >= i32(res.x) || pixel.y >= i32(res.y)) { return; }

  let uv01 = vec2<f32>(pixel) / res;
  let time = u.config.x;
  let mouse = u.zoom_config.yz;
  let held = f32(u.zoom_config.w > 0.5);

  // Params
  let scanIntensity = u.zoom_params.x;
  let bandSplit = u.zoom_params.y;
  let fbmScale = u.zoom_params.z;
  let chromaticMix = u.zoom_params.w;

  // Audio + depth
  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;
  let depth = textureLoad(readDepthTexture, pixel, 0).r;

  // Barrel distortion
  let aspect = res.x / res.y;
  let centered = (uv01 - 0.5) * vec2<f32>(aspect, 1.0);
  let radius = length(centered);
  let bend = mix(0.0, 0.18, bandSplit);
  var warped = uv01 + centered * (radius * radius) * bend;

  // Domain-warped FBM displacement
  let warpAmp = 0.08 * fbmScale * (1.0 + bass * 1.5);
  let warpCoord = warped * mix(2.0, 8.0, fbmScale) + vec2<f32>(time * 0.05, time * 0.07);
  let domainWarp = warpedFBM(warpCoord, 3, 1.2, time);
  warped = warped + (domainWarp - 0.5) * warpAmp;

  // FBM-perturbed scan lines
  let fbmPerturb = fbm(vec2<f32>(warped.y * fbmScale * 5.0, time * 0.3), 4) * 0.02 * fbmScale;
  // Idea 2 — warp-stretched scanline pitch: the raster bunches where the
  // domain warp is high and spreads where it is low (same FBM, no extra taps).
  let pitchStretch = 1.0 + (domainWarp - 0.5) * fbmScale * 1.6;
  let baseLines = mix(200.0, 1400.0, scanIntensity);
  let lines = baseLines * pitchStretch;
  let glitch = scanIntensity * 0.08;
  let roll = time * mix(0.2, 2.5, chromaticMix);
  let linePhase = (warped.y + roll + fbmPerturb) * lines;
  let scan = sin(linePhase) * 0.5 + 0.5;

  // Branchless 3-band weights
  let bandT = uv01.y * 3.0;
  let b1 = saturate(1.0 - abs(bandT - 0.5));
  let b2 = saturate(1.0 - abs(bandT - 1.5));
  let b3 = saturate(1.0 - abs(bandT - 2.5));

  // Audio-driven band distortion
  let bandDistort = (1.0 + mids * 3.0) * (1.0 + bass * 0.6);
  let lineId = floor(warped.y * baseLines * 0.05);
  let phase1 = hash21(vec2<f32>(lineId, 11.0)) * TAU;
  let phase2 = hash21(vec2<f32>(lineId + 100.0, 19.0)) * TAU;
  let phase3 = hash21(vec2<f32>(lineId + 200.0, 29.0)) * TAU;
  let jit1 = sin(time * 7.0 + phase1) * glitch * bandDistort * 0.5;
  let jit2 = sin(time * 5.3 + phase2) * glitch * bandDistort * 0.75;
  let jit3 = sin(time * 8.1 + phase3) * glitch * bandDistort * 0.35;

  let blockId = floor(warped.y * 30.0);
  let blockNoise = hash21(vec2<f32>(blockId, 37.0));
  let blockJitter = sin(time * (2.4 + blockNoise * 3.0) + blockNoise * TAU)
                  * glitch * 0.5 * step(blockNoise, scanIntensity * 0.6);

  // Two continuous tear structures: opposing scan heads and a diagonal tear conveyor.
  let headPhase = fract(warped.y - time * 0.32) - 0.5;
  let scanHead = exp(-abs(headPhase) * 52.0);
  // Idea 3 — trailing phosphor wake: one-sided glow left behind the head's travel.
  let headWake = select(0.0, exp(headPhase * 7.0) * (1.0 - scanHead), headPhase < 0.0);
  let tearRunner = sin((warped.y * 9.0 + warped.x * 2.5) * TAU - time * 8.0);
  let pointerBand = exp(-abs(warped.y - mouse.y) * 45.0) * held;

  var clickWave = 0.0;
  let rippleCount = min(u32(u.config.y), 50u);
  for (var i: u32 = 0u; i < rippleCount; i = i + 1u) {
    let rp = u.ripples[i];
    let age = time - rp.z;
    if (rp.z > 0.0 && age >= 0.0 && age < 1.2) {
      clickWave = max(clickWave,
        exp(-abs(distance(uv01, rp.xy) - age * 0.58) * 80.0) * (1.0 - age / 1.2));
    }
  }
  let tearOffset = (scanHead * tearRunner * 0.018 + pointerBand * (mouse.x - uv01.x) * 0.12 + clickWave * 0.025)
                 * scanIntensity;
  let totalOffset = vec2<f32>(jit1 * b1 + jit2 * b2 + jit3 * b3 + blockJitter + tearOffset, 0.0);

  // Chromatic tear
  let aberr = (scanIntensity * 0.01 + 0.002) * (1.0 + treble * 1.5);
  let r = textureSampleLevel(readTexture, u_sampler, warped + totalOffset + vec2<f32>(aberr, 0.0), 0.0).r;
  let g = textureSampleLevel(readTexture, u_sampler, warped + totalOffset, 0.0).g;
  let b = textureSampleLevel(readTexture, u_sampler, warped + totalOffset - vec2<f32>(aberr, 0.0), 0.0).b;

  // Idea 1 — band-seam ghost echo: where two jitter bands overlap, the picture
  // carries both bands' offsets, so the seam shows a faint horizontal double image.
  let seam12 = b1 * b2 * 4.0;
  let seam23 = b2 * b3 * 4.0;
  let seamW = saturate(seam12 + seam23);
  let ghostShift = (jit1 - jit2) * seam12 + (jit2 - jit3) * seam23;
  let ghostUV = warped + totalOffset + vec2<f32>(ghostShift * 2.5 + sign(ghostShift) * 0.004 * scanIntensity, 0.0);
  let ghost = textureSampleLevel(readTexture, u_sampler, ghostUV, 0.0).rgb;

  let pic = mix(vec3<f32>(r, g, b), ghost, seamW * 0.42 * (0.4 + scanIntensity));

  // ── Idea 7: beam-current spot growth ───────────────────────────
  // The beam spot grows with beam current: in the highlights the scanline
  // crests fatten and the gaps close, in the shadows the lines stay thin.
  let picL = clamp(luma(pic), 0.0, 1.0);
  let spotScan = pow(scan, mix(3.0, 0.3, picL));
  let scanBoost = 0.65 + 0.75 * mix(scan, spotScan, scanIntensity);

  // HDR scan processing
  var color = toLinear(pic) * scanBoost;
  color = color * (1.0 + headWake * 0.45 * scanIntensity * (1.0 + bass * 0.5));

  // Film grain
  let grainPhase = hash21(vec2<f32>(pixel)) * TAU;
  let grain = sin(time * 17.0 + grainPhase) * 0.018
            + sin(time * 11.0 - grainPhase * 1.7) * 0.009;
  color = color + vec3<f32>(grain) * scanIntensity;

  // Depth haze
  let fogAmount = smoothstep(0.0, 1.0, depth * 0.5 + radius * 0.35) * 0.4;
  let fogColor = vec3<f32>(0.08, 0.06, 0.04);
  color = mix(color, fogColor * 1.5, fogAmount);

  // Split-tone: cool shadows / warm highlights
  let lum = luma(color);
  let shadowTint = vec3<f32>(0.6, 0.75, 1.0);
  let highlightTint = vec3<f32>(1.15, 0.95, 0.7);
  let shadowMask = 1.0 - smoothstep(0.0, 0.25, lum);
  let highlightMask = smoothstep(0.5, 1.0, lum);
  color = color * mix(vec3<f32>(1.0), shadowTint, shadowMask * 0.3);
  color = color * mix(vec3<f32>(1.0), highlightTint, highlightMask * 0.25);

  // Audio-driven palette overlay
  let palette = audioPalette(lum + time * 0.05, bass, mids, treble);
  color = mix(color, color * palette * 1.4, chromaticMix * 0.35);
  color += audioPalette(time * 0.08 + uv01.y, treble, bass, mids)
         * (scanHead * 0.08 + clickWave * 0.22);

  // Rim glow + vignette
  let rim = pow(radius * 1.6, 3.0);
  color = color + vec3<f32>(1.0, 0.85, 0.5) * rim * 0.6 * (1.0 - bandSplit * 0.3);
  let vignette = 1.0 - smoothstep(0.4, 1.2, radius);
  color = color * (0.55 + 0.45 * vignette);

  // ── Idea 1: horizontal blanking ────────────────────────────────
  // The retrace sits where the line phase restarts. Scan Intensity
  // scales the gap. It is a few percent of each line, not a vignette.
  let retrace = 1.0 - smoothstep(0.0, 0.045, fract(linePhase));
  color = color * (1.0 - retrace * 0.5 * scanIntensity);

  // ── Idea 2: aperture grille ─────────────────────────────────────
  // Vertical slots, and only on the lit crest of the beam. Chromatic Mix
  // is the beam-separation control, so it owns the grille.
  let slot = 0.72 + 0.28 * sin(uv01.x * res.x * 1.5707963);
  let crest = smoothstep(0.45, 0.9, scan);
  color = color * mix(vec3<f32>(1.0), vec3<f32>(slot), chromaticMix * crest);

  // ACES tone map
  color = acesToneMap(max(color, vec3<f32>(0.0)));

  // Semantic alpha
  let effectStrength = scanIntensity + bandDistort * 0.3 + length(totalOffset) * 10.0;
  let alpha = saturate(effectStrength);

  // ── Idea 6: P22 phosphor decay of torn lines (THE READ) ──────────
  // When a line jitters or tears sideways, the phosphor where the picture
  // WAS keeps glowing for tens of ms (P22: red slowest, blue fastest; tau 0.2 / 0.15 / 0.06 s). C holds
  // last frame's held torn picture H (trace-free) and a frame clock in the
  // band tag, so the decay runs in real time. Only the deficit H - picture
  // glows, after the tone map: a still picture adds nothing, a zero / foreign
  // C (tag outside (-63,-62]) or a stale clock starts from the picture now.
  let prevP = textureLoad(dataTextureC, pixel, 0);
  let clockNow = fract(time / 8.0);
  let clockPrev = (-62.0 - prevP.a) / 0.99;
  let dtP = fract(clockNow - clockPrev + 1.0) * 8.0;
  let pOk = prevP.a <= -62.0 && prevP.a > -63.0 && dtP > 0.0 && dtP <= 0.5;
  let picD = clamp(pic, vec3<f32>(0.0), vec3<f32>(1.0));
  let decayP = exp(-vec3<f32>(dtP) / vec3<f32>(0.2, 0.15, 0.06));
  let heldP = select(picD, max(picD, clamp(prevP.rgb, vec3<f32>(0.0), vec3<f32>(1.0)) * decayP), pOk);
  let deficit = heldP - picD;
  let glowP = smoothstep(vec3<f32>(0.01), vec3<f32>(0.12), deficit) * deficit;
  let phosphor = glowP * vec3<f32>(1.0, 0.85, 0.7) * (1.0 + 1.5 * scanIntensity) * (0.55 + 0.45 * vignette);

  let outC = vec4<f32>(min(toSrgb(color) + phosphor, vec3<f32>(1.0)), alpha);
  textureStore(writeTexture, pixel, outC);
  textureStore(dataTextureA, pixel, vec4<f32>(heldP, -62.0 - 0.99 * clockNow));
  textureStore(writeDepthTexture, pixel, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
