// ═══════════════════════════════════════════════════════════════════
//  Cyber Lens — Holographic Tactical Sensor & HUD
//  Category: distortion
//  Features: mouse-driven, audio-reactive, upgraded-rgba, chromatic-aberration,
//            hud-overlay, rolling-shutter, telemetry-rings, semantic-alpha, ACES
//  Complexity: High
//  Upgraded: 2026-11-01, 2027-01-01
//  Ideas: cursor-velocity lead vector (track state in A corner texels) with lock-on ring that closes as the cursor settles (range ticks spin while seeking); Sobel contour trace of the scene inside the lens disc
//  Ideas (2027-01-01): lock-on zoom of the glass inside the lens; contrast gate that boxes the object near the
//         reticle; seven-segment range readout of the depth under it, rolling while the lens seeks
//  A packing: display RGBA (ACES) + semantic alpha; texels (0,0)/(1,0) hold cursor-track state [mouse,time]/[velocity] with sentinel w=0.7371
//              (1,0).z = -1 - fract(time): the frame clock that survives rgba16float, and this file's own mark
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=HUDScale, y=TargetSize, z=GlitchIntensity, w=ChromaticAberration

const TAU: f32 = 6.28318530718;

fn hash12(p: vec2<f32>) -> f32 {
  return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453);
}

fn hash13(p: vec3<f32>) -> f32 {
  return fract(sin(dot(p, vec3<f32>(127.1, 311.7, 74.7))) * 43758.5453);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn hudFlicker(t: f32, bass: f32) -> f32 {
  return 1.0 - step(0.92 + bass * 0.06, fract(sin(t * 37.0) * 43758.5453)) * 0.35;
}

fn lumaAt(uvc: vec2<f32>) -> f32 {
  return dot(textureSampleLevel(readTexture, u_sampler, clamp(uvc, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb, vec3<f32>(0.299, 0.587, 0.114));
}

// Distance from p to the segment a-b.
fn segDist(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>) -> f32 {
  let pa = p - a;
  let ba = b - a;
  let h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-8), 0.0, 1.0);
  return length(pa - ba * h);
}

// How far the lens pulls a point towards its centre: full in the middle, nothing at the rim.
fn lensPull(r: f32, radius: f32, zoom: f32) -> f32 {
  let k = clamp(1.0 - (r * r) / max(radius * radius, 1e-6), 0.0, 1.0);
  return zoom * k * k;
}

// Seven-segment digit in a box 1 wide and 2 high, p from its centre. Returns coverage.
fn sevenSeg(p: vec2<f32>, digit: u32, soft: f32) -> f32 {
  // Bits: 0 top, 1 upper right, 2 lower right, 3 bottom, 4 lower left, 5 upper left, 6 middle.
  var masks = array<u32, 10>(63u, 6u, 91u, 79u, 102u, 109u, 125u, 7u, 127u, 111u);
  let m = masks[min(digit, 9u)];
  let bar = vec2<f32>(0.34, 0.0);
  let post = vec2<f32>(0.0, 0.34);
  var d = 9.0;
  if ((m & 1u) != 0u) { d = min(d, segDist(p, vec2<f32>(0.0, -0.84) - bar, vec2<f32>(0.0, -0.84) + bar)); }
  if ((m & 2u) != 0u) { d = min(d, segDist(p, vec2<f32>(0.42, -0.42) - post, vec2<f32>(0.42, -0.42) + post)); }
  if ((m & 4u) != 0u) { d = min(d, segDist(p, vec2<f32>(0.42, 0.42) - post, vec2<f32>(0.42, 0.42) + post)); }
  if ((m & 8u) != 0u) { d = min(d, segDist(p, vec2<f32>(0.0, 0.84) - bar, vec2<f32>(0.0, 0.84) + bar)); }
  if ((m & 16u) != 0u) { d = min(d, segDist(p, vec2<f32>(-0.42, 0.42) - post, vec2<f32>(-0.42, 0.42) + post)); }
  if ((m & 32u) != 0u) { d = min(d, segDist(p, vec2<f32>(-0.42, -0.42) - post, vec2<f32>(-0.42, -0.42) + post)); }
  if ((m & 64u) != 0u) { d = min(d, segDist(p, -bar, bar)); }
  return 1.0 - smoothstep(0.07, 0.07 + soft, d);
}

fn hexDist(p: vec2<f32>) -> f32 {
  let s = vec2<f32>(1.0, 1.732);
  let h = s * 0.5;
  let a = fract(p) - 0.5;
  let b = abs(a) - h;
  return dot(max(b, vec2<f32>(0.0)), vec2<f32>(1.0)) + min(max(b.x, b.y), 0.0);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = u.config.zw;
  if (gid.x >= u32(dims.x) || gid.y >= u32(dims.y)) { return; }

  let coord = vec2<i32>(gid.xy);
  let uv = vec2<f32>(gid.xy) / dims;
  let rawMouse = u.zoom_config.yz;
  let held = select(0.0, 1.0, u.zoom_config.w > 0.5);
  let time = u.config.x;
  let aspect = dims.x / max(dims.y, 1.0);
  let audio = plasmaBuffer[0].xyz;
  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;

  // Exact parameter contracts
  let hudScale = mix(0.06, 0.45, u.zoom_params.x);
  let targetSize = mix(0.02, 0.18, u.zoom_params.y);
  let glitchIntensity = u.zoom_params.z;
  let chroma = u.zoom_params.w * 0.06;

  // The raw pointer: the engine clears extraBuffer[133..255] every frame, so the spring that
  // lived there never moved, and threads could read it half written.
  let mouse = rawMouse;

  let flicker = hudFlicker(time, audio.x);
  let bassPulse = 1.0 + audio.x * 0.4;
  // Bass leans on the phase; it used to multiply absolute time, which jumps further the longer the app runs.
  let timeWarp = time + audio.x * 0.4;

  // ── Idea 1: lead vector + lock-on. Cursor track state cannot live in extraBuffer[133..138] (the host
  // re-uploads those slots every frame), so the previous cursor sample rides texels (0,0) and (1,0) of A
  // (read back as C): (0,0) = [mouse.xy, time, sentinel], (1,0) = [smoothed velocity.xy, 0, sentinel].
  // A fast cursor opens the ring (no lock) and leaves a lead tick pointing where it is heading; a settled
  // cursor closes the ring to targetSize (idle = HEAD). Those two display pixels are sacrificed.
  let trackA = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let trackB = textureLoad(dataTextureC, vec2<i32>(1, 0), 0);
  // 0.7371 lands 0.0003 off in rgba16float, and the time in (0,0).z has half-second steps there after ten
  // minutes, so the frame clock is the fraction kept in (1,0).z. Its range also tells this file's state
  // from the many others that use the same sentinel.
  let trackOk = abs(trackA.w - 0.7371) < 0.0004 && abs(trackB.w - 0.7371) < 0.0004
             && trackB.z <= -0.999 && trackB.z >= -2.001;
  let trackStep = fract(time) - (-1.0 - trackB.z);
  let trackDt = select(trackStep, trackStep + 1.0, trackStep < 0.0);
  let trackLive = trackOk && trackDt > 0.0005 && trackDt < 0.25;
  let moved = rawMouse - trackA.xy;
  // Less than a thousandth of the frame is rounding, not movement.
  let instVel = moved / max(trackDt, 0.0005) * smoothstep(0.0003, 0.0010, length(moved));
  let sVelNew = select(vec2<f32>(0.0), mix(trackB.xy, instVel, 0.25), trackLive);
  let sVel = sVelNew * vec2<f32>(aspect, 1.0);
  let sSpeed = length(sVel);
  let lock = exp(-sSpeed * 3.0);
  let lockSize = targetSize * (1.0 + (1.0 - lock) * 0.5);

  // Rolling-shutter scan skew
  let rowTime = uv.y * (0.012 + audio.y * 0.018);
  let shutterPhase = time - rowTime;
  let skew = sin(shutterPhase * 3.1 + uv.y * 24.0) * (0.002 + glitchIntensity * 0.010) * (0.4 + audio.z * 1.4);
  let shutterUV = clamp(uv + vec2<f32>(skew, 0.0), vec2<f32>(0.0), vec2<f32>(1.0));

  // Depth parallax between HUD layers
  let parallax1 = (uv - 0.5) * depth * 0.04;
  let parallax2 = (uv - 0.5) * depth * 0.015;
  let hudUV1 = uv - parallax1;
  let hudUV2 = uv - parallax2;

  // Chromatic aberration around mouse
  let offset = uv - mouse;
  let delta = vec2<f32>(offset.x * aspect, offset.y);
  let dist = length(delta);
  let dir = offset / max(length(offset), 1e-4);
  let lensMask = 1.0 - smoothstep(hudScale, hudScale + 0.03, dist);

  // ── Idea (2027-01-01): lock-on zoom. Once the ring has closed, the glass pulls the target nearer, up to
  // 1.5 times in the middle and nothing at the rim; a moving cursor lets it go again.
  let zoom = 0.34 * lock * lock;
  let glassUV = clamp(shutterUV - offset * lensPull(dist, hudScale, zoom), vec2<f32>(0.0), vec2<f32>(1.0));

  let split = dir * chroma * lensMask * (1.0 + audio.z * 0.6 + held * 0.4);
  var lensColor = vec3<f32>(
    textureSampleLevel(readTexture, u_sampler, clamp(glassUV - split, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r,
    textureSampleLevel(readTexture, u_sampler, glassUV, 0.0).g,
    textureSampleLevel(readTexture, u_sampler, clamp(glassUV + split, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).b
  );

  // Glitch horizontal slice displacement
  let glitchSeed = floor(time * 4.0);
  let glitchLine = step(0.88, hash12(vec2<f32>(glitchSeed, uv.y * 40.0))) * glitchIntensity;
  let glitchOffset = (hash12(vec2<f32>(glitchSeed, floor(uv.y * 40.0))) - 0.5) * 0.08 * bassPulse;
  let glitchUV = vec2<f32>(glassUV.x + glitchOffset * glitchLine, glassUV.y);
  let glitchColor = textureSampleLevel(readTexture, u_sampler, clamp(glitchUV, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
  lensColor = mix(lensColor, glitchColor, glitchLine);

  // ── Idea 2: contour trace. Inside the lens disc the sensor outlines what it sees: central-difference
  // gradient of the shuttered image, thresholded into thin cyan contours that fade with the lens edge.
  let ct = vec2<f32>(2.0) / dims;
  let cGx = lumaAt(glassUV + vec2<f32>(ct.x, 0.0)) - lumaAt(glassUV - vec2<f32>(ct.x, 0.0));
  let cGy = lumaAt(glassUV + vec2<f32>(0.0, ct.y)) - lumaAt(glassUV - vec2<f32>(0.0, ct.y));
  let contour = smoothstep(0.035, 0.18, length(vec2<f32>(cGx, cGy))) * lensMask;

  // Primary HUD grid
  let gridUV = hudUV1 * 48.0;
  let lineX = 1.0 - smoothstep(0.0, 0.05, abs(fract(gridUV.x - timeWarp * 0.5) - 0.5));
  let lineY = 1.0 - smoothstep(0.0, 0.05, abs(fract(gridUV.y + timeWarp * 0.2) - 0.5));
  let grid = max(lineX, lineY) * flicker * (0.5 + audio.y * 0.7);

  // Scan lines
  let scan = 0.85 + 0.15 * sin(uv.y * dims.y * 0.5 + timeWarp * 9.0);

  // Targeting reticle at mouse
  let toRet = (hudUV1 - mouse) * vec2<f32>(aspect, 1.0);
  let reticleDist = length(toRet);
  let reticleRing = smoothstep(lockSize, lockSize - 0.005, reticleDist) - smoothstep(lockSize - 0.005, lockSize - 0.01, reticleDist);
  let reticleCrossH = (1.0 - smoothstep(0.0, 0.003, abs(hudUV1.y - mouse.y))) * step(reticleDist, lockSize * 1.3);
  let reticleCrossV = (1.0 - smoothstep(0.0, 0.003, abs(hudUV1.x - mouse.x))) * step(reticleDist, lockSize * 1.3);
  // Range ticks around the ring: 24 ticks, every sixth one long; they spin while still seeking.
  let tickAng = atan2(toRet.y, toRet.x) + (1.0 - lock) * time * 2.2;
  let tickCell = fract(tickAng / TAU * 24.0 + 0.5) - 0.5;
  let tickIdx = floor(tickAng / TAU * 24.0 + 0.5);
  let tickLong = select(0.0, 1.0, (u32(tickIdx + 48.0) % 6u) == 0u);
  let tickBand = smoothstep(lockSize * 1.02, lockSize * 1.06, reticleDist) * (1.0 - smoothstep(lockSize * (1.10 + tickLong * 0.08), lockSize * (1.14 + tickLong * 0.08), reticleDist));
  let ticks = tickBand * (1.0 - smoothstep(0.0, 0.14, abs(tickCell))) * (0.5 + 0.5 * lock);
  let leadDir = sVel / max(sSpeed, 1e-4);
  let leadLen = clamp(sSpeed * 0.16, 0.0, 0.14);
  let leadD = segDist(toRet, leadDir * lockSize * 1.2, leadDir * (lockSize * 1.2 + leadLen));
  let lead = (1.0 - smoothstep(0.0012, 0.0035, leadD)) * smoothstep(0.02, 0.12, sSpeed);
  let reticle = (reticleRing + reticleCrossH + reticleCrossV + ticks * 0.8) * flicker;

  // ── Idea (2027-01-01): contrast gate. A tracker looks at a window round the reticle, takes the window's
  // border as background, and weighs every sample by how much it differs. The weighted mean and spread are
  // the object's place and size; four brackets close on it as the lens locks.
  var gate = 0.0;
  let gateHalf = clamp(targetSize * 2.2, 0.07, 0.24);
  let gateLook = gateHalf * 1.75;
  if (max(abs(toRet.x), abs(toRet.y)) < gateLook) {
    let toUV = vec2<f32>(1.0 / aspect, 1.0);
    var back = vec3<f32>(0.0);
    for (var k = 0u; k < 12u; k = k + 1u) {
      let a = f32(k) / 12.0 * TAU;
      let edge = vec2<f32>(cos(a), sin(a));
      let q = edge / max(abs(edge.x), abs(edge.y)) * gateHalf;
      back += textureSampleLevel(readTexture, u_sampler, clamp(mouse + q * toUV, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
    }
    back = back / 12.0;
    var mass = 0.0;
    var first = vec2<f32>(0.0);
    var second = vec2<f32>(0.0);
    for (var gy = -3; gy <= 3; gy = gy + 1) {
      for (var gx = -3; gx <= 3; gx = gx + 1) {
        let g = vec2<f32>(f32(gx), f32(gy)) / 3.0;
        let q = g * gateHalf * 0.92;
        let c = textureSampleLevel(readTexture, u_sampler, clamp(mouse + q * toUV, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb - back;
        let nearer = 1.0 - 0.45 * dot(g, g) * 0.5;
        let weight = dot(c, c) * nearer;
        mass += weight;
        first += q * weight;
        second += q * q * weight;
      }
    }
    let seen = smoothstep(0.15, 0.9, mass);
    let centre = first / max(mass, 1e-5);
    let spread = sqrt(max(second / max(mass, 1e-5) - centre * centre, vec2<f32>(0.0)));
    let onLock = lock * seen;
    // The box is measured in the scene; the zoom moves it on the glass.
    let glassGain = 1.0 / (1.0 - lensPull(length(centre) * 1.3, hudScale, zoom));
    let boxAt = centre * glassGain * onLock;
    let boxHalf = mix(vec2<f32>(gateHalf * 1.15), clamp(spread * 1.7 * glassGain, vec2<f32>(0.022), vec2<f32>(gateHalf * 1.1)), onLock);
    let gp = abs(toRet - boxAt) - boxHalf;
    let line = 1.3 / dims.y;
    let onSide = vec2<f32>(1.0) - smoothstep(vec2<f32>(line), vec2<f32>(line * 2.0), abs(gp));
    let armLen = min(boxHalf.x, boxHalf.y) * 0.45;
    let inArm = smoothstep(vec2<f32>(-armLen - line), vec2<f32>(-armLen), gp) * (vec2<f32>(1.0) - smoothstep(vec2<f32>(line), vec2<f32>(line * 2.0), gp));
    gate = max(onSide.x * inArm.y, onSide.y * inArm.x) * mix(0.35, 1.0, onLock);
  }

  // ── Idea (2027-01-01): range readout. The depth under the reticle as three digits and a unit dot beside the
  // ring. Before the lock the digits roll, as a rangefinder's do before the echo is steady.
  var readout = 0.0;
  var readPlate = 0.0;
  let digitH = 0.0105 + targetSize * 0.055;
  let side = select(1.0, -1.0, mouse.x > 0.84);
  let readAt = vec2<f32>(side * (lockSize * 1.32 + digitH * 2.4), lockSize * 0.95);
  let rp0 = (toRet - readAt) / digitH;
  if (abs(rp0.x) < 2.6 && abs(rp0.y) < 1.4) {
    readPlate = (1.0 - smoothstep(2.3, 2.6, abs(rp0.x))) * (1.0 - smoothstep(1.15, 1.4, abs(rp0.y)));
    let depthAt = textureSampleLevel(readDepthTexture, non_filtering_sampler, clamp(mouse, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r;
    let range = u32(clamp(depthAt, 0.0, 1.0) * 985.0 + 14.0);
    let slot = clamp(i32(floor((rp0.x + 2.1) / 1.4)), 0, 2);
    let place = array<u32, 3>(100u, 10u, 1u);
    let steadyDigit = (range / place[slot]) % 10u;
    let rolled = u32(hash12(vec2<f32>(floor(fract(time * 0.1) * 120.0), f32(slot) * 7.0)) * 9.99);
    let steady = lock > 0.55 + 0.12 * f32(slot);
    let digit = select(rolled, steadyDigit, steady);
    let cell = vec2<f32>(rp0.x + 1.4 - 1.4 * f32(slot), rp0.y);
    let soft = 1.2 / (digitH * dims.y);
    readout = sevenSeg(cell, digit, soft);
    readout = max(readout, 1.0 - smoothstep(0.09, 0.09 + soft, length(rp0 - vec2<f32>(0.7, 0.84))));
  }

  // Corner brackets
  let cornerUV = abs(hudUV2 - 0.5);
  let cornerBracket = step(cornerUV.x, 0.04) * step(cornerUV.y, 0.003) + step(cornerUV.x, 0.003) * step(cornerUV.y, 0.04);
  let corner = cornerBracket * flicker;

  // Hexagonal threat zone around mouse
  let hexUV = (hudUV2 - mouse) * vec2<f32>(aspect, 1.0) * 14.0;
  let hex = 1.0 - smoothstep(0.0, 0.04, abs(hexDist(hexUV) - 0.42));
  let hexPulse = sin(timeWarp * 3.0 + audio.x * 6.0) * 0.5 + 0.5;
  let threat = hex * hexPulse * flicker;

  // Cyan holographic HUD composition
  let hudColor = vec3<f32>(0.05, 0.95, 0.95) * (grid + corner * 0.8) +
                 vec3<f32>(0.95, 0.35, 1.0) * reticle * 0.9 +
                 vec3<f32>(1.0, 0.2, 0.3) * threat * 0.7;

  let bloom = reticle * 0.5 * (1.0 + audio.y * 0.6);
  let grain = (hash13(vec3<f32>(uv * 300.0, time)) - 0.5) * 0.03;
  let radialGlow = exp(-dist * 4.0) * 0.12 * bassPulse;

  // Per-band HUD telemetry rings
  let toReticle = (uv - mouse) * vec2<f32>(aspect, 1.0);
  let ringR = length(toReticle);
  let ringA = atan2(toReticle.y, toReticle.x);
  var telemetry = 0.0;
  for (var b = 0u; b < 8u; b = b + 1u) {
    let fb = f32(b);
    // FFT bins an octave apart (bins start at extraBuffer[5]); plasmaBuffer has one entry only.
    let energy = clamp(extraBuffer[5u + min((1u << b) - 1u, 126u)], 0.0, 1.0);
    let radius = targetSize * (1.6 + fb * 0.42);
    let off = (ringR - radius) * 210.0;
    let band = exp(-off * off);
    let sweep = ringA + time * (0.6 + fb * 0.23) * select(1.0, -1.0, (b & 1u) == 1u);
    let arc = smoothstep(0.0, 0.35, sin(sweep) * 0.5 + 0.5 - (1.0 - energy) * 0.6);
    telemetry += band * arc * (0.25 + energy * 1.5);
  }
  telemetry = min(telemetry, 2.0);

  // Click target-lock pings
  var lockPing = 0.0;
  let rippleCount = min(u32(u.config.y), 50u);
  for (var i = 0u; i < rippleCount; i = i + 1u) {
    let rp = u.ripples[i];
    let age = time - rp.z;
    if (age >= 0.0 && age < 2.0) {
      let r = length((uv - rp.xy) * vec2<f32>(aspect, 1.0));
      let front = r - age * 0.45;
      lockPing += exp(-front * front * 320.0) * exp(-age * 1.6);
    }
  }
  lockPing = min(lockPing, 1.5);

  var finalColor = lensColor * scan + hudColor + vec3<f32>(bloom) + grain + radialGlow;
  finalColor += vec3<f32>(0.25, 1.0, 0.75) * telemetry * 0.35;
  finalColor += vec3<f32>(0.1, 1.0, 0.9) * contour * flicker * (0.45 + audio.y * 0.5);
  finalColor += vec3<f32>(1.0, 0.8, 0.2) * lead * flicker * 0.9;
  // Brackets and digits replace the picture under them, so they stay readable on a bright scene.
  finalColor = mix(finalColor, vec3<f32>(0.42, 1.0, 0.16), gate * flicker * 0.9);
  finalColor = mix(finalColor * (1.0 - 0.6 * readPlate), vec3<f32>(1.15, 0.80, 0.16), readout * flicker);
  finalColor += vec3<f32>(1.0, 0.55, 0.25) * lockPing * (0.5 + audio.x * 0.8);

  finalColor = acesToneMap(finalColor);

  let vignette = 1.0 - smoothstep(0.3, 0.8, dist) * 0.2;
  finalColor = finalColor * vignette;

  // Phosphor persistence (exact dataTextureC load). C holds display colour, so the trail joins here, after
  // ACES: fed back in before it, every pass brightened the trail until the lens filled with flat grey.
  // Only this shader's own history counts, not the picture another effect in the stack left behind.
  let isTrackTexel = (coord.y == 0 && coord.x < 2);
  let prevFrame = select(textureLoad(dataTextureC, coord, 0), vec4<f32>(0.0), isTrackTexel || !trackOk);
  finalColor = max(finalColor, prevFrame.rgb * (0.70 + glitchIntensity * 0.14));

  let hudIntensity = clamp(lensMask + grid * 0.5 + reticle * 0.8 + corner * 0.4 + telemetry * 0.3 + contour * 0.3 + lead * 0.3 + gate * 0.5 + readout * 0.5, 0.0, 1.0);
  let targetingConfidence = smoothstep(lockSize * 2.0, 0.0, reticleDist);
  let finalAlpha = clamp(hudIntensity * targetingConfidence * depth + lockPing * 0.25 + telemetry * 0.15 + 0.1, 0.08, 0.98);

  let outDepth = clamp(mix(depth, 0.3 + hudIntensity * 0.5, 0.25), 0.0, 1.0);

  let outColor = vec4<f32>(finalColor, finalAlpha);
  textureStore(writeTexture, coord, outColor);
  var aOut = outColor;
  if (coord.y == 0 && coord.x == 0) { aOut = vec4<f32>(rawMouse, time, 0.7371); }
  if (coord.y == 0 && coord.x == 1) { aOut = vec4<f32>(sVelNew, -1.0 - fract(time), 0.7371); }
  textureStore(dataTextureA, coord, aOut);
  textureStore(writeDepthTexture, coord, vec4<f32>(outDepth, 0.0, 0.0, 0.0));
}
