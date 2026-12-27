// ═══════════════════════════════════════════════════════════════════
//  Buddhabrot Aura
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: Very High
//  Upgraded: 2026-10-25, 2026-12-14, 2026-12-27
//  Ideas: Nebulabrot early/mid/late escape channels; anti-Buddhabrot interior dust; min-distance orbit spine; escape-argument streaks; main-cardioid limb; period-2 bulb; dwell isochrones; smooth escape time (§12.2E); period-3 limb; probe orbit (a wandering c, or the point under the cursor, draws its own escape trajectory as a bright polyline with beads: a literal Buddhabrot path); boundary filament (the exterior distance estimate lights the set's edge as a hairline one pixel thick at any zoom); interior period tint (orbits that never escape are tinted by the period of the cycle they settle into, gold / blue / violet like the bulb limbs)
//  Second pass (2026-12-27; zero in silence with nothing held and no click): satellite minibrots (mids: the island copies on the filament, at their true nuclei and turns, get their own
//       cardioid limb and period-2 disk); the pinch (bass, held: light squeezed at the neck c = -3/4, with rungs in the gap at heights pi / N, where escape takes N steps); dust lanes
//       (treble: dark lanes and sparse grains along the far equipotentials); landing ring (click: one equipotential falls onto the coast and flares the filament)
//  A packing: ACES display RGBA
//  Rescue (2026-12-14): uv.y is +1 at the screen top (storage row 0 is the bottom) but the pointer and click y are top-down, so (1) the view pan went the wrong way in y (pointer
//       up looked down the plane), (2) the click kick sat at the mirror image of the click, and (3) a pointer that had left the canvas parks at (-1,-1) and panned the view by
//       (-1.65, -1.65) at the default Mouse Zoom. The pan is (x - 0.5, 0.5 - y) now, the click is read at 1 - y, and a parked pointer is read as the centre.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"
// zoom_params: x=Orbit Threshold, y=Density Scale, z=Mouse Zoom, w=Aura Intensity

fn hash22(p: vec2<f32>) -> vec2<f32> {
  let h = vec2<f32>(dot(p, vec2<f32>(127.1, 311.7)), dot(p, vec2<f32>(269.5, 183.3)));
  return fract(sin(h) * 43758.5453123);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = x * (x * 0.15 + 0.05) + 0.004;
  let b = x * (x * 0.15 + 0.50) + 0.06;
  return clamp(a / b - 0.0033, vec3<f32>(0.0), vec3<f32>(1.0));
}

// Interior period tint palette (index = period of the attracting cycle; 0 = not settled, no tint).
var<private> periodPal: array<vec3<f32>, 7> = array<vec3<f32>, 7>(
  vec3<f32>(0.0), vec3<f32>(0.9, 0.78, 0.42), vec3<f32>(0.45, 0.72, 1.0), vec3<f32>(0.85, 0.42, 0.95),
  vec3<f32>(0.3, 0.95, 0.8), vec3<f32>(1.0, 0.45, 0.6), vec3<f32>(0.7, 1.0, 0.4));

// ── Second pass helpers (2026-12-27) ──
// The largest island copies of the set with Im c >= 0 (the rest are their mirror images), in order of period: xy = nucleus (0 returns to 0 after `period` steps), zw = the complex
// size 1 / (b L^2) of the renormalisation at that nucleus. Dividing by it turns the island into the main set. Found by Newton's method.
const ISLANDS: i32 = 8;
var<private> island: array<vec4<f32>, 8> = array<vec4<f32>, 8>(
  vec4<f32>(-1.754878, 0.0, 0.019036, 0.0), vec4<f32>(-0.156520, 1.032247, 0.006918, -0.004909),
  vec4<f32>(0.359259, 0.642514, 0.002501, -0.004110), vec4<f32>(-1.625414, 0.0, 0.004059, 0.0),
  vec4<f32>(-0.044212, 0.986581, -0.003373, 0.000840), vec4<f32>(-1.256368, 0.380321, -0.001693, -0.002332),
  vec4<f32>(-1.476015, 0.0, 0.005170, 0.0), vec4<f32>(0.443326, 0.372962, 0.000749, -0.002910));

// Distance to the main cardioid, first order: |F| / |grad F|.
fn cardioidDist(c: vec2<f32>) -> f32 {
  let x = c.x - 0.25;
  let q = x * x + c.y * c.y;
  let f = q * (q + x) - 0.25 * c.y * c.y;
  let g = vec2<f32>(2.0 * x * (q + x) + q * (2.0 * x + 1.0), 2.0 * c.y * (q + x) + 2.0 * q * c.y - 0.5 * c.y);
  return abs(f) / max(length(g), 1e-3);
}

// The external coordinate w of a point far from the set (|w| = 1 is the set, log|w| the potential, arg w the external angle): the first terms of the inverse of psi(w) = w - 1/2 + 1/(8w).
fn externalCoord(c: vec2<f32>) -> vec2<f32> {
  let a = c + vec2<f32>(0.5, 0.0);
  return a - 0.125 * vec2<f32>(a.x, -a.y) / max(dot(a, a), 0.04);
}

fn orbitTrapColor(z: vec2<f32>, trapCenter: vec2<f32>) -> vec3<f32> {
  let d = length(z - trapCenter);
  let t = 1.0 / (1.0 + d * 3.0);
  return vec3<f32>(t * 1.2, t * t * 0.9, t * t * t * 1.4);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let resolution = u.config.zw;
  if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) { return; }

  let uv = (vec2<f32>(global_id.xy) - 0.5 * resolution) / resolution.y;
  let uv01 = vec2<f32>(global_id.xy) / resolution;
  let time = u.config.x;
  let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);

  let orbitThreshold = u.zoom_params.x;
  let densityScale = u.zoom_params.y;
  let mouseZoom = u.zoom_params.z;
  let aura = u.zoom_params.w;

  let mouseRaw = u.zoom_config.yz;
  let pointerOn = mouseRaw.x >= 0.0 && mouseRaw.y >= 0.0;           // off-canvas parks at (-1,-1)
  let mouse = select(vec2<f32>(0.5), mouseRaw, pointerOn);
  let mouseC = vec2<f32>(mouse.x - 0.5, 0.5 - mouse.y) * 2.2 * mouseZoom;
  let heldOn = select(0.0, 1.0, pointerOn && u.zoom_config.w > 0.5);
  let depth = smoothstep(0.0, 1.0, u.config.w / resolution.y);

  let baseIter = i32(20.0 + orbitThreshold * 120.0 + bass * 40.0);
  let scale = 2.0 + mouseZoom * 2.0;
  let center = uv * scale + mouseC;

  var density = 0.0;
  var escapeVel = 0.0;
  var orbitColor = vec3<f32>(0.0);
  var bloom = vec3<f32>(0.0);
  var nebulaRGB = vec3<f32>(0.0);
  var interior = 0.0;
  var spine = 0.0;
  var escArg = vec3<f32>(0.0);
  var dwell = 0.0;
  var filament = 0.0;
  var coastD = 0.0;                                                 // exterior distance to the set, plane units (0 inside)
  var lnPot = -99.0;                                                // log of the potential G = log|z_n| / 2^n
  var periodTint = vec3<f32>(0.0);
  let aspect = resolution.x / resolution.y;
  let px = scale / resolution.y;                                   // plane units per pixel

  let samples = 4u;
  let h0 = hash22(vec2<f32>(f32(global_id.x), f32(global_id.y)) + fract(time) * 13.37);

  let phi = 1.6180339887;

  // Click ripples kick c (a probe into nearby orbits).
  var cKick = vec2<f32>(0.0);
  let rippleCount = min(u32(u.config.y), 50u);
  for (var ri = 0u; ri < rippleCount; ri = ri + 1u) {
    let rp = u.ripples[ri];
    let age = time - rp.z;
    if (age < 0.0 || age > 2.5) { continue; }
    let clickUv = genRippleUv(ri);
    let dist = length(uv01 - clickUv);
    let envelope = exp(-dist * 7.0) * exp(-age * 1.3);
    cKick = cKick + (uv01 - clickUv) * envelope * 0.08;
  }

  for (var s: u32 = 0u; s < samples; s = s + 1u) {
    let h = hash22(h0 + vec2<f32>(f32(s) * phi, f32(s) * 2.718));
    let offset = (h - 0.5) * 0.002;
    let c = center + offset + cKick;

    var z = vec2<f32>(0.0);
    var dz = vec2<f32>(0.0);
    var orbit = vec3<f32>(0.0);
    var escaped = false;
    var minTrap = 4.0;
    let trapC = vec2<f32>(0.35, 0.12);

    for (var i: i32 = 0; i < baseIter; i = i + 1) {
      // d/dc of the orbit (clamped so a long-lived orbit cannot overflow into NaN): the distance estimate below needs it. Sample 0 only (s is uniform, so the branch is free).
      if (s == 0u) {
        dz = clamp(vec2<f32>(2.0 * (z.x * dz.x - z.y * dz.y) + 1.0, 2.0 * (z.x * dz.y + z.y * dz.x)), vec2<f32>(-1e15), vec2<f32>(1e15));
      }
      z = vec2<f32>(z.x * z.x - z.y * z.y, 2.0 * z.x * z.y) + c;
      let dist = dot(z, z);
      orbit += orbitTrapColor(z, trapC);
      // Idea: min-distance spine along the existing trap.
      minTrap = min(minTrap, length(z - trapC));

      if (dist > 4.0) {
        escaped = true;
        escapeVel = escapeVel + 1.0;
        // ── Idea: smooth escape time (§12.2E) — fractional iteration at the break ──
        let zLen = max(sqrt(dist), 2.0);
        let smoothI = f32(i) + 1.0 - log2(max(log(zLen) / log(2.0), 1e-4));
        let esc = clamp(smoothI / f32(baseIter), 0.0, 1.0);
        density += esc * (1.0 + bass * 0.5);
        bloom += orbit * esc * esc * (0.3 + treble * 0.4);
        // Idea 1 — Nebulabrot: early / mid / late escape bands → R / G / B.
        let tEsc = esc;
        let early = 1.0 - smoothstep(0.22, 0.38, tEsc);
        let mid   = smoothstep(0.22, 0.38, tEsc) * (1.0 - smoothstep(0.58, 0.78, tEsc));
        let late  = smoothstep(0.58, 0.78, tEsc);
        nebulaRGB += vec3<f32>(early, mid, late) * esc;
        // Idea: escape argument — angular streak, separate from the time bins.
        let argHue = atan2(z.y, z.x) / 6.2831853 + 0.5;
        escArg += vec3<f32>(
          0.5 + 0.5 * cos(6.2831853 * argHue),
          0.5 + 0.5 * cos(6.2831853 * argHue + 2.094395),
          0.5 + 0.5 * cos(6.2831853 * argHue + 4.188790)
        ) * esc;
        // Idea — boundary filament: the exterior distance estimate 0.5 |z| ln|z| / |dz| (in plane units) is a hairline of fixed pixel width at any zoom. At the bailout
        // radius 2 it is a factor of a few short of the true distance (a cloud, not a line), so three more squarings (z and dz only) take |z| well past 16 first.
        if (s == 0u) {
          var zt = z;
          var dzt = dz;
          for (var e: i32 = 0; e < 3; e = e + 1) {
            dzt = clamp(vec2<f32>(2.0 * (zt.x * dzt.x - zt.y * dzt.y) + 1.0, 2.0 * (zt.x * dzt.y + zt.y * dzt.x)), vec2<f32>(-1e15), vec2<f32>(1e15));
            zt = vec2<f32>(zt.x * zt.x - zt.y * zt.y, 2.0 * zt.x * zt.y) + c;
          }
          let ztLen = max(length(zt), 2.0);
          let de = 0.5 * ztLen * log(ztLen) / max(length(dzt), 1e-6);
          coastD = de;
          lnPot = log(log(ztLen)) - f32(i + 4) * 0.69314718;
          filament += (exp(-de / (px * 1.3)) + 0.12 * exp(-de / (px * 4.0))) * f32(samples);   // one sample stands for all four
        }
        // Idea: dwell isochrones — thin rings of escape time, separate from the RGB bins.
        let dwellPhase = abs(fract(esc * 8.0) - 0.5);
        dwell += (1.0 - smoothstep(0.42, 0.5, dwellPhase)) * esc;
        break;
      }
    }
    spine += exp(-minTrap * 18.0);
    orbitColor += orbit * (1.0 / f32(baseIter));
    // Idea 2 — anti-Buddhabrot interior dust for orbits that never escape.
    interior += select(1.0, 0.0, escaped);
    // Idea — interior period tint: a few more steps from where the orbit stopped; the first lag that returns to the start is the cycle's period.
    if (!escaped) {
      let zStart = z;
      var zq = z;
      var period = 0;
      for (var k: i32 = 1; k < 7; k = k + 1) {
        zq = vec2<f32>(zq.x * zq.x - zq.y * zq.y, 2.0 * zq.x * zq.y) + c;
        let dd = zq - zStart;
        period = select(period, k, period == 0 && dot(dd, dd) < 2.5e-5);
      }
      periodTint += periodPal[period];
    }
  }

  density = density / f32(samples);
  escapeVel = escapeVel / f32(samples);
  orbitColor = orbitColor / f32(samples);
  bloom = bloom / f32(samples);
  nebulaRGB = nebulaRGB / f32(samples);
  interior = interior / f32(samples);
  spine = spine / f32(samples);
  escArg = escArg / f32(samples);
  dwell = dwell / f32(samples);
  filament = filament / f32(samples);
  periodTint = periodTint / f32(samples);

  // Idea — probe orbit: the trajectory of one c, drawn in the plane. The pointer's own point when a pointer is live, else a probe wandering over the set. 20 steps, escaped
  // orbits stop at |z| > 4 (so the squaring cannot overflow).
  let pointerLive = pointerOn && abs(mouse.x - 0.5) + abs(mouse.y - 0.5) > 0.004;
  let wander = vec2<f32>(-0.45 + 0.85 * sin(time * 0.13 + 0.5), 0.75 * sin(time * 0.17 + 2.0));
  let probeC = select(wander, vec2<f32>((mouse.x - 0.5) * aspect, 0.5 - mouse.y) * scale + mouseC, pointerLive);
  var probe = vec3<f32>(0.0);
  var pz = vec2<f32>(0.0);
  for (var k: i32 = 0; k < 20; k = k + 1) {
    let pn = vec2<f32>(pz.x * pz.x - pz.y * pz.y, 2.0 * pz.x * pz.y) + probeC;
    let ba = pn - pz;
    let pa = center - pz;
    let hh = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-8), 0.0, 1.0);
    let dl = pa - ba * hh;
    let dn = center - pn;
    let pcol = 0.5 + 0.5 * cos(6.2831853 * (f32(k) * 0.045 + vec3<f32>(0.0, 0.33, 0.67)));
    probe += pcol * (exp(-dot(dl, dl) / (px * px * 5.0)) * 0.55 + exp(-dot(dn, dn) / (px * px * 20.0)) * 1.6) * (1.0 - 0.04 * f32(k));
    pz = pn;
    if (dot(pz, pz) > 16.0) { break; }
  }

  let dMap = density * densityScale * 3.0;
  let nebula = vec3<f32>(
    fract(dMap * 1.6 + mids * 0.25 + time * 0.02),
    fract(dMap * 1.05 + treble * 0.15),
    fract(dMap * 0.7 + bass * 0.12 + time * 0.015)
  );

  var color = mix(nebula, orbitColor, 0.35) * (0.5 + aura * 1.2);
  color += bloom * aura * 2.5;
  color += nebulaRGB * vec3<f32>(1.15, 0.85, 1.35) * aura * 1.4;
  color += vec3<f32>(0.18, 0.10, 0.28) * interior * aura * (0.7 + mids * 0.4);
  color += vec3<f32>(1.0, 0.92, 0.75) * spine * aura * 0.85;
  color += escArg * aura * 0.55;
  color += vec3<f32>(0.9, 0.95, 1.0) * dwell * aura * 0.4;
  color += vec3<f32>(0.7, 0.95, 1.0) * filament * aura * 4.0;
  color += periodTint * aura * 2.2;
  color += probe * aura * 5.0;
  // Idea: main cardioid and the period-2 bulb, the set these orbits sample.
  let cx = center.x;
  let cy = center.y;
  let cardQ = (cx - 0.25) * (cx - 0.25) + cy * cy;
  let card = cardQ * (cardQ + (cx - 0.25)) - 0.25 * cy * cy;
  let limb = exp(-abs(card) * 36.0);
  let bulb = abs(length(center - vec2<f32>(-1.0, 0.0)) - 0.25);
  let bulbLine = exp(-bulb * 22.0);
  color += vec3<f32>(0.9, 0.78, 0.42) * limb * aura * 0.55;
  color += vec3<f32>(0.45, 0.72, 1.0) * bulbLine * aura * 0.5;
  // ── Idea: period-3 limb — the next bulb after the period-2 disk ──
  let p3 = abs(length(center - vec2<f32>(-0.1226, 0.7449)) - 0.035);
  let p3Line = exp(-p3 * 30.0);
  color += vec3<f32>(0.85, 0.42, 0.95) * p3Line * aura * 0.5;

  // ── Second pass (2026-12-27) ──
  var extra = vec3<f32>(0.0);
  var hush = 0.0;                                                   // how far the field steps back under the new lines
  let wExt = externalCoord(center);
  let wLen = max(length(wExt), 1e-3);

  // IDEA A — satellite minibrots: each island of the filament gets its own cardioid limb and period-2 disk at its true place, size and turn (never under a few pixels), lit in
  // order of period by the mids.
  if (mids > 0.0) {
    let folded = vec2<f32>(center.x, abs(center.y));
    for (var k: i32 = 0; k < ISLANDS; k = k + 1) {
      let isl = island[k];
      let sz = length(isl.zw);
      let shown = max(sz, px * 11.0);
      let dv = folded - isl.xy;
      if (dot(dv, dv) > shown * shown * 36.0) { continue; }
      let turn = isl.zw / sz;
      let m = vec2<f32>(dv.x * turn.x + dv.y * turn.y, dv.y * turn.x - dv.x * turn.y) / shown;   // divided by the island's complex size
      let lineW = px * 1.2 / shown;
      let limbD = cardioidDist(m) / lineW;
      let diskD = abs(length(m + vec2<f32>(1.0, 0.0)) - 0.25) / lineW;
      let turnOn = 0.5 + 0.5 * cos(time * 0.9 - f32(k) * 0.7853982);
      let lit = 0.25 + 0.75 * turnOn * turnOn * turnOn;
      let midsOn = mids / (mids + 0.25);
      hush = max(hush, exp(-dot(m, m) * 0.7) * 0.92 * midsOn);
      extra += (vec3<f32>(1.0, 0.5, 0.08) * (exp(-limbD * limbD) * 1.6 + 0.12 * exp(-dot(m, m) * 0.5))
              + vec3<f32>(0.2, 0.5, 1.0) * exp(-diskD * diskD) * 1.6) * lit * 7.0 * midsOn;
    }
  }

  // IDEA B — the pinch: at c = -3/4 + i eps the orbit needs pi / eps steps to leave, so rungs stand in the gap between cardioid and period-2 disk at eps = pi / N, N growing by a
  // fixed ratio, and crowd toward the contact, where the light is squeezed to a point.
  let pinchAmt = bass / (bass + 0.3) + heldOn * 0.6;
  if (pinchAmt > 0.0) {
    let q = center - vec2<f32>(-0.75, 0.0);
    let eps = max(abs(q.y), 1e-5);
    let y2 = min(q.y * q.y, 0.0624);
    let xL = -(0.25 - sqrt(0.0625 - y2));                           // the disk's edge
    let xR = 0.75 * y2;                                             // the cardioid's edge
    let inGap = smoothstep(xL - px, xL + px, q.x) * (1.0 - smoothstep(xR - px, xR + px, q.x));
    let rungK = log(3.14159265 / (eps * 9.0)) / 0.3364722;           // N = 9 * 1.4^k
    let rungGap = eps * 0.3364722;                                  // height of one step of k
    let rungD = abs(rungK - round(rungK)) * rungGap / (px * 0.9);
    let run = 0.5 + 0.5 * cos(rungK * 1.1 - time * 2.2);
    let rung = exp(-rungD * rungD) * inGap * smoothstep(px * 2.5, px * 6.0, rungGap) * (1.0 - smoothstep(0.2, 0.25, eps));
    let nip = exp(-(q.x * q.x * 4.0 + q.y * q.y) / 0.0011);
    hush = max(hush, inGap * (1.0 - smoothstep(0.18, 0.25, eps)) * 0.7 * min(pinchAmt, 1.0));
    extra += vec3<f32>(1.0, 0.8, 0.45) * (rung * (3.0 + 9.0 * run * run * run) + nip * 9.0) * pinchAmt;
  }

  // IDEA C — dust lanes: dark lanes along the equipotentials of the far exterior with sparse grains in them, each lane turning at its own constant rate.
  var laneDark = 0.0;
  if (treble > 0.0) {
    let trebleOn = treble / (treble + 0.2);
    let farOut = smoothstep(0.32, 0.58, log(wLen));
    let laneF = log(wLen) * 7.0;
    let lane = floor(laneF);
    let laneV = fract(laneF) - 0.5;
    let turns = atan2(wExt.y, wExt.x) / 6.2831853 + 0.5;
    let drift = time * (0.006 + 0.004 * fract(lane * 0.618));
    let broken = 0.5 + 0.5 * sin(6.2831853 * (turns * 3.0 + lane * 0.37 + drift * 3.0));
    laneDark = exp(-laneV * laneV * 70.0) * (0.12 + 0.88 * broken * broken) * farOut * trebleOn;
    let ga = (turns + drift) * 64.0;
    let cell = vec2<f32>(floor(ga) - 64.0 * floor(ga / 64.0), lane);
    let hg = hash22(cell + vec2<f32>(3.1, 7.7));
    let gOff = vec2<f32>((fract(ga) - 0.2 - 0.6 * hg.x) * 0.09817477, (laneV - (hg.y - 0.5) * 0.35) / 7.0) * wLen / (px * 1.5);
    let grain = exp(-dot(gOff, gOff)) * step(fract(hg.x * 7.31 + hg.y * 3.7), 0.34);
    extra += vec3<f32>(1.0, 0.84, 0.66) * grain * farOut * trebleOn * (3.0 + 3.0 * sin(time * 1.3 + hg.y * 40.0));
  }

  // IDEA D — landing ring: a click sends one equipotential inward from its own potential. log G / |grad log G| is twice the distance estimate, so the ring keeps its pixel width while it
  // takes the shape of the coast; it is brightest at the click's external angle, and the filament flares as it lands.
  for (var ri = 0u; ri < rippleCount; ri = ri + 1u) {
    let age = time - u.ripples[ri].z;
    if (age < 0.0 || age > 3.0 || lnPot < -90.0) { continue; }
    let wc = externalCoord((genRippleUv(ri) - 0.5) * vec2<f32>(aspect, 1.0) * scale + mouseC);
    let wcLen = max(length(wc), 1e-3);
    let front = log(log(max(wcLen, 1.2))) - age * 2.6;
    let bearing = 0.3 + 0.7 * exp(2.5 * (dot(wExt, wc) / (wLen * wcLen) - 1.0));
    let ringW = min(px * 1.6 / max(coastD, 1e-7), 0.5);
    let rd = (lnPot - front) / ringW;
    let tail = exp(-max(lnPot - front, 0.0) * 2.2) * step(front, lnPot) * 0.10;
    let landed = 1.0 - smoothstep(-4.6, -2.6, front);
    let fade = (1.0 - smoothstep(2.2, 3.0, age)) * smoothstep(0.0, 0.08, age);
    extra += (vec3<f32>(0.72, 0.95, 1.0) * (exp(-rd * rd) * 5.0 + tail * 4.0) + vec3<f32>(1.0, 0.93, 0.8) * filament * landed * 4.0) * bearing * fade;
  }
  color = color * (1.0 - 0.6 * laneDark) * (1.0 - hush);
  color += min(extra * aura, vec3<f32>(12.0));

  let centerGlow = length(uv - mouseC * 0.25);
  color += vec3<f32>(0.2, 0.15, 0.35) * smoothstep(0.9, 0.15, centerGlow) * aura * (0.6 + bass * 0.4);

  let caStr = 0.003 * (1.0 + bass) + depth * 0.001;
  color = vec3<f32>(color.r + caStr, color.g, color.b - caStr * 0.5);

  color = acesToneMap(min(color, vec3<f32>(64.0)) * (1.0 + densityScale * 0.4));

  let semantic_alpha = clamp(density * escapeVel * (0.4 + depth * 0.6) + interior * 0.35, 0.25, 0.98);

  let coord = vec2<i32>(global_id.xy);
  let dims = textureDimensions(dataTextureC);
  let prevCoord = clamp(coord, vec2<i32>(0), vec2<i32>(dims) - vec2<i32>(1));
  let prev = textureLoad(dataTextureC, prevCoord, 0);
  let decay = 0.96;
  let temporal = mix(prev.rgb * decay, color, 0.25);

  textureStore(writeTexture, coord, vec4<f32>(temporal, semantic_alpha));
  textureStore(dataTextureA, coord, vec4<f32>(temporal, semantic_alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(density * 0.7 + interior * 0.2, 0.0, 0.0, 0.0));
}
