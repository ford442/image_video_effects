// ═══════════════════════════════════════════════════════════════════
//  Neon Rain Porch Puddle (Weeks on Fire)
//  Category: generative
//  Features: hybrid, audio-reactive, mouse-driven, click-reactive, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-20
//  Upgraded: 2026-12-26
//  Ideas: a persistent 2D raindrop wave PDE (A → C) whose ripples refract
//         the footage; a wet-patio mirror puddle that reflects the upper
//         frame through those ripples; sodium porchlight and cyan/magenta
//         laser reflections smeared into long vertical streaks; ripple
//         crests that flash with neon glints; wet patches that darken
//         where drops land and dry slowly; an oil-slick rainbow fringe along
//         the shoreline; slanted wind-driven rain that lights up where it
//         crosses a beam; a boot-wake (bow wave and shoulder crests) behind
//         a dragged pointer; a forked lightning bolt on the drop, mirrored
//         in the puddle
//  A packing: r = wave height now, g = wave height one step back,
//             b = wetness 0..1, a = 1;
//             texel (0,0) = (last time, last pointer x, last pointer y, 1)
// ═══════════════════════════════════════════════════════════════════
//
//  Hybrid for the Episode 3 wet backyard patio at night. Rain falls on
//  the patio and every drop starts a ring in a real wave equation kept
//  from frame to frame, so rings spread, cross and reflect off each
//  other. The rings refract the cast footage, and the lower part of the
//  frame is a standing puddle that mirrors the upper frame through the
//  same rings. The warm sodium porch lamp and two sweeping lasers, cyan
//  and magenta, reflect in the puddle as long vertical streaks the way
//  lights do on wet pavement, and every ripple crest catches them as a
//  glint. Where drops land the paving darkens and slowly dries again.
//
//  Over each 10 s segment the neon glare surges on the drop at 0.7
//  (drop envelope from _wof.wgsl); a click drops a heavy splash at the
//  pointer and surges the glare too. Hold the pointer and drag to pull
//  a wake through the puddle; the faster the drag, the higher the bow
//  wave. The drop also calls down one lightning bolt, over the click when
//  a click fired it.
//
//  Sliders:
//    p1 Rain        drop rate and drop weight
//    p2 Neon        laser beams, lamp, reflections and glints
//    p3 Puddle      how much of the frame is mirror puddle and how
//                   strongly it reflects
//    p4 Face Radius face guard from _wof.wgsl, default 0 = off: inside the
//                   ellipse the output is the source exactly
//
//  With no picture bound (generator stage, storage row 0 shown at the
//  bottom) a stand-in backyard is drawn: night sky, the back of the
//  house with a lit window and the porch lamp, a fence and wet pavers.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_wof.wgsl"

const PUD_SODIUM = vec3<f32>(1.0, 0.52, 0.14);
const PUD_CYAN = vec3<f32>(0.1, 0.88, 1.0);
const PUD_MAGENTA = vec3<f32>(1.0, 0.12, 0.72);
const PUD_H_CAP = 3.0;
const PUD_CELL = 26.0;

fn pudLuma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn pudAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn pudHash(p: vec2<f32>) -> f32 {
  let q = fract(p * vec2<f32>(127.1, 311.7));
  return fract((q.x + q.y + 19.19) * (q.x * 3.7 + q.y * 1.3 + 7.1) * 43.7585);
}

fn pudNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  let a = pudHash(i);
  let b = pudHash(i + vec2<f32>(1.0, 0.0));
  let c = pudHash(i + vec2<f32>(0.0, 1.0));
  let d = pudHash(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

fn pudSdSeg(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>) -> f32 {
  let pa = p - a;
  let ba = b - a;
  let h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-8), 0.0, 1.0);
  return length(pa - ba * h);
}

// Sim state from last frame; texel (0,0) is the global state, not water.
fn pudSim(c: vec2<i32>, dims: vec2<i32>) -> vec4<f32> {
  var q = clamp(c, vec2<i32>(0), dims - vec2<i32>(1));
  if (q.x == 0 && q.y == 0) {
    q = vec2<i32>(1, 0);
  }
  let v = textureLoad(dataTextureC, q, 0);
  return vec4<f32>(clamp(v.xy, vec2<f32>(-PUD_H_CAP), vec2<f32>(PUD_H_CAP)), clamp(v.z, 0.0, 1.0), v.w);
}

// The puddle's far edge in screen space (y = 0 at the top), a little
// irregular, as a real puddle is.
fn pudLine(x: f32, puddle: f32) -> f32 {
  return mix(0.86, 0.5, puddle) + 0.035 * (pudNoise(vec2<f32>(x * 5.0, 3.7)) - 0.5) + 0.012 * sin(x * 17.0);
}

// The porch lamp and the two laser emitters, in screen uv.
const PUD_LAMP = vec2<f32>(0.14, 0.24);

fn pudLaserA(t: f32) -> vec3<f32> {
  // origin.xy, angle
  return vec3<f32>(0.97, 0.06, 2.35 + 0.42 * sin(t * 0.37));
}

fn pudLaserB(t: f32) -> vec3<f32> {
  return vec3<f32>(0.03, 0.1, 0.78 + 0.38 * sin(t * 0.29 + 1.7));
}

// A laser in haze: intensity at p (aspect space) for a beam from o at angle a.
fn pudBeam(p: vec2<f32>, o: vec2<f32>, a: f32, width: f32) -> f32 {
  let dir = vec2<f32>(cos(a), sin(a));
  let rel = p - o;
  let along = dot(rel, dir);
  let perp = rel.x * dir.y - rel.y * dir.x;
  let core = exp(-perp * perp / (width * width)) + 0.25 * exp(-perp * perp / (width * width * 40.0));
  return select(0.0, core * exp(-along * 0.6), along > 0.0);
}

// Stand-in backyard when nothing is bound. scr is screen uv, y down.
fn pudBackyard(scr: vec2<f32>, aspect: f32, t: f32, pxH: f32) -> vec3<f32> {
  let asp = vec2<f32>(aspect, 1.0);
  var col = mix(vec3<f32>(0.01, 0.012, 0.03), vec3<f32>(0.04, 0.03, 0.06), smoothstep(0.0, 0.45, scr.y));
  // House wall with clapboard lines, left half.
  let wallMask = (1.0 - smoothstep(0.52 - pxH, 0.52 + pxH, scr.x)) * smoothstep(0.08 - pxH, 0.08 + pxH, scr.y);
  let clap = 0.8 + 0.2 * smoothstep(0.0, 0.25, fract(scr.y * 42.0));
  var wall = vec3<f32>(0.05, 0.045, 0.05) * clap;
  // Lit window.
  let wq = abs(scr - vec2<f32>(0.34, 0.27)) - vec2<f32>(0.07, 0.07);
  let win = 1.0 - smoothstep(-pxH, pxH, max(wq.x, wq.y));
  let mullion = 1.0 - smoothstep(0.0, 1.5 * pxH, min(abs(scr.x - 0.34), abs(scr.y - 0.27)));
  wall = mix(wall, vec3<f32>(0.55, 0.32, 0.1) * (0.9 + 0.1 * sin(t * 3.0)) * (1.0 - mullion * 0.9), win);
  col = mix(col, wall, wallMask);
  // Fence on the right.
  let fx = scr.x * aspect / 0.06;
  let slat = abs(fract(fx) - 0.5);
  let topY = 0.3 + 0.015 * (1.0 - 2.0 * slat);
  let fenceMask = smoothstep(0.52 - pxH, 0.52 + pxH, scr.x) * smoothstep(topY - pxH, topY + pxH, scr.y);
  let wood = vec3<f32>(0.035, 0.03, 0.03) * (0.7 + 0.5 * pudNoise(vec2<f32>(fx * 3.0, scr.y * 50.0)));
  col = mix(col, mix(wood, vec3<f32>(0.006), smoothstep(0.43, 0.47, slat)), fenceMask);
  // Pavers.
  let paveMask = smoothstep(0.58 - pxH, 0.58 + pxH, scr.y);
  let pv = vec2<f32>(scr.x * aspect * 7.0 + 0.5 * floor(scr.y * 9.0), scr.y * 9.0);
  let grout = min(abs(fract(pv.x) - 0.5), abs(fract(pv.y) - 0.5));
  let stone = vec3<f32>(0.05, 0.048, 0.052) * (0.7 + 0.5 * pudHash(floor(pv)));
  col = mix(col, mix(vec3<f32>(0.012), stone, smoothstep(0.42, 0.46, 0.5 - grout)), paveMask);
  // Lamp fixture.
  let lampD = length((scr - PUD_LAMP) * asp);
  col = mix(col, vec3<f32>(0.9, 0.6, 0.3), 1.0 - smoothstep(0.012, 0.012 + 2.0 * pxH, lampD));
  col += PUD_SODIUM * 0.22 * exp(-lampD * 4.0);
  return col;
}

fn pudSource(scr: vec2<f32>, suvBase: vec2<f32>, hasSource: bool, aspect: f32, t: f32, pxH: f32) -> vec3<f32> {
  if (hasSource) {
    return textureSampleLevel(readTexture, u_sampler, clamp(suvBase, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
  }
  return pudBackyard(clamp(scr, vec2<f32>(0.0), vec2<f32>(1.0)), aspect, t, pxH);
}

// Every light that can reflect, seen at screen point p (aspect space).
fn pudLights(p: vec2<f32>, aspect: f32, t: f32, neon: f32, glare: f32, mids: f32) -> vec3<f32> {
  let la = pudLaserA(t);
  let lb = pudLaserB(t);
  let w = 0.0022 * (1.0 + 1.6 * glare);
  let beams = PUD_CYAN * pudBeam(p, la.xy * vec2<f32>(aspect, 1.0), la.z, w)
            + PUD_MAGENTA * pudBeam(p, lb.xy * vec2<f32>(aspect, 1.0), lb.z, w);
  let lampD = length(p - PUD_LAMP * vec2<f32>(aspect, 1.0));
  let flicker = 0.9 + 0.1 * sin(t * 13.0) * sin(t * 7.3) + 0.2 * mids;
  let lamp = PUD_SODIUM * (0.05 / (lampD * lampD + 0.004)) * 0.035 * flicker;
  return beams * neon * (1.2 + 2.5 * glare) + lamp * (0.6 + 0.4 * neon);
}

// Thin petrol film lit by white light: reflectance per gun for a film
// `nm` thick (index 1.4, half-wave flip at the top face).
fn pudFilm(nm: f32) -> vec3<f32> {
  return 0.5 - 0.5 * cos(vec3<f32>(17.593) * nm / vec3<f32>(640.0, 540.0, 455.0));
}

// Jagged 1D offset for the bolt: straight runs between hashed kinks.
fn pudKink(y: f32, seed: f32) -> f32 {
  let i = floor(y);
  return mix(pudHash(vec2<f32>(i, seed)), pudHash(vec2<f32>(i + 1.0, seed)), fract(y)) - 0.5;
}

// One forked lightning bolt from the top of the frame down to `tip`, at screen
// point q. x = the white channel, y = its wide glow.
fn pudBolt(q: vec2<f32>, tip: vec2<f32>, seed: f32, aspect: f32, pxH: f32) -> vec2<f32> {
  if (q.y < 0.0 || q.y > tip.y) {
    return vec2<f32>(0.0);
  }
  let k = q.y / max(tip.y, 0.05);
  let pin = min((1.0 - k) * 5.0, 1.0);
  let top = tip.x + 0.3 * (pudHash(vec2<f32>(seed, 2.3)) - 0.5);
  let zig = 0.13 * pudKink(q.y * 11.0, seed) + 0.05 * pudKink(q.y * 31.0, seed + 5.0) + 0.016 * pudKink(q.y * 90.0, seed + 9.0);
  let d = abs(q.x - mix(top, tip.x, k) - zig * pin) * aspect;
  let w = max(0.0022, 1.2 * pxH);
  var core = exp(-d * d / (w * w));
  // The fork leaves the channel at 45 % and dies out before the ground.
  let fk = clamp((k - 0.45) / 0.4, 0.0, 1.0);
  let side = select(-1.0, 1.0, pudHash(vec2<f32>(seed, 6.1)) > 0.5);
  let fd = abs(q.x - mix(top, tip.x, k) - zig * pin - side * fk * 0.16 - 0.06 * fk * pudKink(q.y * 40.0, seed + 13.0)) * aspect;
  core += 0.6 * exp(-fd * fd / (w * w * 0.6)) * step(0.45, k) * (1.0 - fk);
  return vec2<f32>(core, exp(-d * 14.0) * (0.5 + 0.5 * pin));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  if (gid.x >= dims.x || gid.y >= dims.y) {
    return;
  }
  let coord = vec2<i32>(gid.xy);
  let dimsI = vec2<i32>(dims);
  let dimsF = vec2<f32>(dims);
  let suv = (vec2<f32>(coord) + 0.5) / dimsF;
  let aspect = dimsF.x / max(dimsF.y, 1.0);
  let asp = vec2<f32>(aspect, 1.0);
  let pxH = 1.0 / max(dimsF.y, 1.0);
  let pxScale = clamp(dimsF.y / 720.0, 0.25, 2.0);
  let t = u.config.x;

  let rainAmt = clamp(u.zoom_params.x, 0.0, 1.0);
  let neonAmt = clamp(u.zoom_params.y, 0.0, 1.0);
  let puddleAmt = clamp(u.zoom_params.z, 0.0, 1.0);
  let faceRadius = clamp(u.zoom_params.w, 0.0, 1.0);
  let bass = clamp(plasmaBuffer[0].x, 0.0, 1.5);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 1.5);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.5);
  let mouse = clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0));
  let down = u.zoom_config.w > 0.5;

  // Is a picture bound? (The generator stage clears the source to black.)
  var probe = 0.0;
  for (var i = 0; i < 5; i++) {
    let o = vec2<f32>(0.2 + 0.15 * f32(i), 0.3 + 0.1 * f32(i));
    probe += dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0));
  }
  let hasSource = probe > 0.02;
  let flipY = !hasSource;
  // Screen space, y = 0 at the top. Equal to storage uv when a picture is bound.
  let scr = vec2<f32>(suv.x, select(suv.y, 1.0 - suv.y, flipY));
  let scrPx = scr * dimsF;

  // ── Global state (C texel 0,0).
  let st = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let inited = st.w > 0.5 && st.w < 1.5 && st.x <= t && st.x > t - 5.0;
  let prevMouse = select(mouse, clamp(st.yz, vec2<f32>(0.0), vec2<f32>(1.0)), inited);
  let dt = select(1.0 / 60.0, clamp(t - st.x, 0.0, 0.1), inited);

  // ── Wave equation step (isotropic, so storage orientation is moot).
  let c0 = pudSim(coord, dimsI);
  let cE = pudSim(coord + vec2<i32>(1, 0), dimsI);
  let cW = pudSim(coord - vec2<i32>(1, 0), dimsI);
  let cN = pudSim(coord + vec2<i32>(0, 1), dimsI);
  let cS = pudSim(coord - vec2<i32>(0, 1), dimsI);
  var h = 0.0;
  var hPrev = 0.0;
  var wet = 0.0;
  if (inited) {
    h = c0.x;
    hPrev = c0.y;
    wet = c0.z;
  }
  let lap = select(0.0, cE.x + cW.x + cN.x + cS.x - 4.0 * c0.x, inited);
  var hNew = (2.0 * h - hPrev + 0.42 * lap) * 0.991;

  // ── Raindrops: at most one per cell per slot, kept off the cell edges. The
  // clock never depends on the audio; bass opens a second set of drops instead.
  let cell = floor(scrPx / (PUD_CELL * pxScale));
  let rate = mix(0.04, 0.55, rainAmt);
  var force = 0.0;
  for (var lay = 0; lay < 2; lay++) {
    let lk = f32(lay) * vec2<f32>(37.0, 53.0);
    let layGain = select(clamp(bass, 0.0, 1.0), 1.0, lay == 0);
    let off = pudHash(cell + lk + vec2<f32>(3.3, 9.1)) * 11.0;
    let phase = t * rate + off;
    let slot = floor(phase);
    let dropAge = (phase - slot) / max(rate, 1e-3);
    if (dropAge < 0.14 && layGain > 0.0) {
      let jitter = vec2<f32>(pudHash(cell + lk + vec2<f32>(slot, 1.7)), pudHash(cell + lk + vec2<f32>(4.1, slot)));
      let dropPx = (cell + 0.2 + 0.6 * jitter) * PUD_CELL * pxScale;
      let r = 2.2 * pxScale * (0.8 + 0.6 * pudHash(cell + lk + vec2<f32>(slot * 0.37, 8.8)));
      let d = length(scrPx - dropPx);
      let weight = mix(0.18, 0.34, rainAmt);
      let hit = exp(-d * d / (r * r)) * exp(-dropAge * 22.0) * layGain;
      force -= weight * hit;
      wet += hit * 0.5;
    }
  }

  // ── Pointer wake: a depression dragged along the pointer's path.
  if (down) {
    let segD = pudSdSeg(scrPx, prevMouse * dimsF, mouse * dimsF);
    let rr = 5.0 * pxScale;
    force -= 0.22 * exp(-segD * segD / (rr * rr));
    // Boot-wake: a moving boot also piles water up in front of itself and
    // shoves a crest off each shoulder. The wave equation spreads the V.
    let drag = (mouse - prevMouse) * dimsF;
    let dragLen = length(drag);
    let stride = clamp(dragLen / (5.0 * pxScale), 0.0, 1.0);
    if (stride > 0.02) {
      let dir = drag / dragLen;
      let rel = scrPx - mouse * dimsF;
      let ahead = dot(rel, dir);
      let bow = rel - dir * 10.0 * pxScale;
      force += 0.3 * stride * exp(-dot(bow, bow) / (rr * rr * 1.6));
      let shoulder = (segD - 11.0 * pxScale) / (3.2 * pxScale);
      force += 0.2 * stride * exp(-shoulder * shoulder) * (1.0 - smoothstep(0.0, 6.0 * pxScale, ahead));
      wet += 0.25 * stride * exp(-segD * segD / (6.0 * rr * rr));
    }
  }

  // ── Clicks: a heavy splash, a deep central dip and a raised crown.
  let n = min(u32(u.config.y), 50u);
  for (var k = 0u; k < 8u; k++) {
    if (k >= n) {
      break;
    }
    let rp = u.ripples[n - 1u - k];
    let age = t - rp.z;
    if (rp.z <= 0.0 || age < 0.0 || age > 0.25) {
      continue;
    }
    let d = length(scrPx - rp.xy * dimsF);
    let rr = 11.0 * pxScale;
    let env = exp(-age * 16.0);
    force -= 0.9 * env * exp(-d * d / (rr * rr));
    let ring = d - 2.2 * rr;
    force += 0.35 * env * exp(-ring * ring / (rr * rr * 0.4));
    wet += 0.6 * env * exp(-d * d / (9.0 * rr * rr));
  }
  hNew = clamp(hNew + force, -PUD_H_CAP, PUD_H_CAP);
  wet = clamp(wet * exp(-dt * 0.06), 0.0, 1.0);

  // ── Surface normal from the ripple field, turned into screen space.
  var gradS = vec2<f32>(cE.x - cW.x, cN.x - cS.x) * 0.5;
  if (!inited) {
    gradS = vec2<f32>(0.0);
  }
  let gradScr = vec2<f32>(gradS.x, select(gradS.y, -gradS.y, flipY));
  let nrm = normalize(vec3<f32>(-gradScr * 2.2, 1.0));

  // ── Drop envelope: the neon glare surges.
  let seg = segmentPhase(t, SEGMENT_10S, 0.0);
  let glare = clamp(max(segmentDrop(seg, 0.7, SEGMENT_10S, 0.05, 1.6), dropFromClicks(t, 0.03, 1.2)) + 0.25 * bass, 0.0, 1.5);

  // ── Lightning: one bolt per drop. The newer of the segment hit and the last
  // click owns it; it rises once and fades, never a train of flashes.
  let segAge = (seg - 0.7) * SEGMENT_10S;
  let lastHit = dropLastHit();
  let hitAge = select(-1.0, t - lastHit.z, lastHit.z > 0.0);
  let byClick = hitAge >= 0.0 && (segAge < 0.0 || hitAge < segAge);
  let boltAge = select(segAge, hitAge, byClick);
  let boltEnv = select(0.0, dropEnvelope(boltAge, 0.04, 0.8), boltAge < 1.6);
  let boltSeed = select(floor(t / SEGMENT_10S) % 97.0, floor(fract(lastHit.z * 0.37) * 89.0) + 0.5, byClick);
  let boltTip = select(vec2<f32>(0.58 + 0.34 * pudHash(vec2<f32>(boltSeed, 4.4)), 0.33),
                       vec2<f32>(lastHit.x, clamp(lastHit.y, 0.12, 0.9)), byClick);

  // ── Base picture: footage (or stand-in) refracted by the ripples.
  let refrScr = scr + gradScr * 0.006 * (1.0 + puddleAmt);
  let refrSuv = suv + gradS * 0.006 * (1.0 + puddleAmt);
  var base = pudSource(refrScr, refrSuv, hasSource, aspect, t, pxH);
  let src = select(vec4<f32>(pudBackyard(scr, aspect, t, pxH), 1.0),
                   textureSampleLevel(readTexture, u_sampler, suv, 0.0), hasSource);
  // Wet patches: darker, more saturated paving.
  base = base * mix(1.0, 0.72, wet * 0.6);

  // ── Mirror puddle below the puddle line.
  let y0 = pudLine(scr.x, puddleAmt);
  let puddleMask = smoothstep(y0 - 2.0 * pxH, y0 + 0.012, scr.y) * (0.35 + 0.65 * puddleAmt);
  let ripple = nrm.xy * 0.045;
  let mirScr = vec2<f32>(scr.x + ripple.x, 2.0 * y0 - scr.y + ripple.y * 2.0);
  let mirSuv = vec2<f32>(mirScr.x, select(mirScr.y, 1.0 - mirScr.y, flipY));
  let mirrored = pudSource(mirScr, mirSuv, hasSource, aspect, t, pxH);
  let fres = 0.45 + 0.4 * pow(clamp(scr.y - y0, 0.0, 1.0) * 2.0, 0.5);
  base = mix(base, mirrored * 0.85 * vec3<f32>(0.92, 0.95, 1.05), puddleMask * clamp(fres, 0.0, 0.85));

  // ── Lights: direct in the air above the puddle, smeared reflections in it.
  let p = scr * asp;
  let direct = pudLights(p, aspect, t, neonAmt, glare, mids) * (1.0 - puddleMask * 0.8);
  var refl = vec3<f32>(0.0);
  for (var s = 0; s < 5; s++) {
    // Vertical smear: wet pavement stretches a reflection into a column.
    let sy = (f32(s) - 2.0) * 0.018 * (1.0 + glare);
    let q = vec2<f32>(scr.x + nrm.x * 0.03, 2.0 * y0 - scr.y + sy + nrm.y * 0.05);
    refl += pudLights(q * asp, aspect, t, neonAmt, glare, mids);
  }
  refl = refl * 0.2 * puddleMask * (0.6 + 0.5 * wet);

  // ── Oil-slick fringe: a petrol film gathered along the shoreline, thinning
  // toward open water, stretched by the ripples. It has no light of its own;
  // it colours whatever the puddle is reflecting there.
  let inW = scr.y - y0;
  let shore = smoothstep(-0.003, 0.008, inW) * exp(-max(inW, 0.0) * 15.0);
  let swirl = pudNoise(vec2<f32>(scr.x * aspect * 9.0 + 0.35 * sin(t * 0.17), scr.y * 26.0 - t * 0.05));
  let patchy = smoothstep(0.2, 0.62, pudNoise(vec2<f32>(scr.x * aspect * 4.0 + 11.0, 2.3 + t * 0.02)));
  let film = pudFilm(210.0 + 520.0 * exp(-max(inW, 0.0) * 22.0) + 260.0 * swirl + 420.0 * dot(gradScr, vec2<f32>(0.6, 0.8)));
  let filmLight = 0.07 + 0.9 * pudLuma(mirrored) + 2.0 * pudLuma(refl);
  let slick = film * filmLight * shore * (0.25 + 0.75 * patchy) * smoothstep(0.0, 0.25, puddleAmt);

  // ── Glints: ripple crests catch the lamp and the lasers.
  let la = pudLaserA(t);
  let lb = pudLaserB(t);
  let crest = clamp(length(gradScr) * 6.0, 0.0, 1.0);
  var glint = vec3<f32>(0.0);
  let lightPos = array<vec2<f32>, 3>(PUD_LAMP, la.xy + vec2<f32>(cos(la.z), sin(la.z)) * 0.35, lb.xy + vec2<f32>(cos(lb.z), sin(lb.z)) * 0.35);
  let lightCol = array<vec3<f32>, 3>(PUD_SODIUM, PUD_CYAN, PUD_MAGENTA);
  for (var j = 0; j < 3; j++) {
    let lp = lightPos[j];
    let toL = (vec2<f32>(lp.x, 2.0 * y0 - lp.y) - scr) * asp;
    let l = normalize(vec3<f32>(toL * 1.5, 0.6));
    let hv = normalize(l + vec3<f32>(0.0, 0.0, 1.0));
    let spec = pow(max(dot(nrm, hv), 0.0), 90.0);
    glint += lightCol[j] * spec * select(neonAmt, 0.7, j == 0);
  }
  glint = glint * crest * (1.5 + 2.0 * glare + 1.2 * treble) * (0.4 + 0.6 * puddleMask + 0.4 * wet);

  // ── Rain streaks in the light, falling past the camera.
  let rx = scr.x * aspect * 90.0;
  let col = floor(rx);
  let rh = pudHash(vec2<f32>(col, 7.7));
  let fall = fract(scr.y * 1.6 - t * (1.4 + rh) + rh * 9.0);
  let streak = exp(-pow((fract(rx) - 0.5) * 6.0, 2.0)) * smoothstep(0.0, 0.05, fall) * (1.0 - smoothstep(0.05, 0.18, fall));
  let streakLit = streak * step(0.72 - 0.25 * rainAmt, rh) * (0.08 + pudLuma(direct) * 0.5 + 0.05 * pudLuma(base));
  let rainCol = mix(vec3<f32>(0.7, 0.75, 0.85), PUD_SODIUM, 0.3) * streakLit * rainAmt;

  // ── Wind-driven rain: a slanted sheet, dark until it crosses a beam.
  let gust = 0.3 + 0.12 * sin(t * 0.31) + 0.05 * sin(t * 0.83 + 1.0) + 0.05 * mids;
  let wx = (scr.x * aspect + (scr.y - 0.5) * gust) * 62.0;
  let wh = pudHash(vec2<f32>(floor(wx), 21.3));
  let wFall = fract(scr.y * 1.9 - t * (2.1 + 0.9 * wh) + wh * 13.0);
  let wStreak = exp(-pow((fract(wx) - 0.5) * 7.0, 2.0)) * smoothstep(0.0, 0.03, wFall) * (1.0 - smoothstep(0.06, 0.3, wFall));
  let spillA = pudBeam(p, la.xy * asp, la.z, 0.011);
  let spillB = pudBeam(p, lb.xy * asp, lb.z, 0.011);
  let gustRain = (PUD_CYAN * spillA + PUD_MAGENTA * spillB) * wStreak * step(0.3, wh)
               * rainAmt * neonAmt * (2.6 + 2.0 * glare + 1.2 * treble);

  // The bolt in the air, and again in the puddle through the ripples.
  var strike = vec3<f32>(0.0);
  if (boltEnv > 0.003) {
    let b0 = pudBolt(scr, boltTip, boltSeed, aspect, pxH) * (1.0 - puddleMask);
    let b1 = pudBolt(vec2<f32>(scr.x + nrm.x * 0.05, 2.0 * y0 - scr.y + nrm.y * 0.08), boltTip, boltSeed, aspect, pxH) * puddleMask * 0.8;
    let b = b0 + b1;
    strike = (vec3<f32>(0.92, 0.95, 1.0) * b.x * 5.0 + vec3<f32>(0.45, 0.5, 1.0) * b.y * 0.55) * boltEnv;
    base = base * (vec3<f32>(1.0) + vec3<f32>(0.35, 0.42, 0.6) * boltEnv);
  }

  var emissive = direct + refl + glint + rainCol + slick + gustRain + strike;
  emissive = clamp(emissive, vec3<f32>(0.0), vec3<f32>(8.0));
  let light = pudAces(emissive);
  // Neon spill tints the wet surface; the footage itself is never tone-mapped.
  let spill = vec3<f32>(1.0) + (PUD_CYAN * pudLuma(refl) * 0.3 + PUD_MAGENTA * 0.1 * glare * neonAmt) * puddleMask;
  let baseC = clamp(base * spill, vec3<f32>(0.0), vec3<f32>(1.0));
  let lit = baseC + light * (vec3<f32>(1.0) - baseC);

  // Face guard: the source, exactly, inside the ellipse.
  let faceR = faceRadius * 0.4;
  let guard = faceGuardMask(scr, FaceGuard(vec2<f32>(0.5, 0.36), vec2<f32>(faceR / aspect, faceR * 1.25), 0.03));
  let outRgb = mix(src.rgb, lit, guard);
  let alpha = clamp(max(src.a, pudLuma(light) * guard), 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(outRgb, alpha));
  // Depth: the puddle lies flat and far below the lights.
  let depth = mix(0.35 + 0.3 * pudLuma(src.rgb), 0.15 + 0.25 * scr.y, puddleMask * guard);
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(depth, 0.0, 1.0), 0.0, 0.0, 0.0));

  var stored = vec4<f32>(hNew, h, wet, 1.0);
  if (coord.x == 0 && coord.y == 0) {
    stored = vec4<f32>(t, mouse, 1.0);
  }
  textureStore(dataTextureA, coord, stored);
}
