// ═══════════════════════════════════════════════════════════════════
//  Ice Cathedral Caustics
//  Category: generative
//  Features: raymarched, audio-reactive, mouse-driven, click-reactive, temporal, upgraded-rgba
//  Complexity: Very High
//  Created: 2026-12-20
//  Upgraded: 2026-12-21
//  Ideas (2026-12-21): frost motes (on treble, and shaken loose by a
//         toll: slow falling motes on depth planes, lit by the lantern and
//         brighter inside a caustic shaft); rib sub-bounce (while the
//         lantern is carried, and on mids, candle warmth scatters inside
//         the arched ribs); a bell ripple that crosses the ice floor after
//         a click, bending the mirror and glinting on its crests; an
//         organ-chord refraction pulse (bass swells travel down the nave
//         and widen the dispersion of caustics and icicle spectra)
//  Ideas: a raymarched gothic nave carved from ice (clustered piers,
//         pointed transverse ribs, a ridge rib, a pointed barrel vault);
//         chromatic dispersion caustics thrown across the floor and walls
//         by a hand-held candle lantern; hanging icicle prisms that split
//         the lantern into spectral glints; a mirror-ice floor; a
//         resonance pulse that rings down the ribs on bass, on a slow
//         bell cadence and on every click
//  A packing: display RGBA (ACES); texel (0,0) = (lantern x, lantern y, carry, 1)
// ═══════════════════════════════════════════════════════════════════
//
//  A gothic nave built entirely of glacial ice, seen from the aisle. Warm
//  candlelight from a lantern is set against the cyan of the ice: the
//  lantern casts caustics on the floor and piers, each colour channel at
//  a slightly different scale so their edges split into rainbows, and
//  every icicle hanging from the vault turns the lantern into a small
//  spectrum. The floor is polished ice and mirrors the vault.
//
//  A resonance pulse travels down the nave along the ribs: on a slow bell
//  cadence, on every click (a bell toll from where you are), and as a
//  steady breathing glow with the bass. Mids shimmer the icicles.
//
//  Sliders:
//    p1 Lantern     candle brightness (and how far its warmth reaches)
//    p2 Dispersion  how far the caustic channels and icicle spectra split
//    p3 Frost       icicle count and length
//    p4 Resonance   strength of the pulses and the bass glow
//  Hold the pointer to carry the lantern (x across the nave, y its
//  height); release and it stays, then drifts gently.
//
//  Screen space is `scr` (y = 0 at the top); the generator stage shows
//  storage row 0 at the bottom, so scr.y = 1 − suv.y.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const IC_CANDLE = vec3<f32>(1.0, 0.6, 0.28);
const IC_GLACIER = vec3<f32>(0.1, 0.42, 0.62);
const IC_PULSE = vec3<f32>(0.55, 0.9, 1.0);
const IC_YS = 3.0;      // springing height of the vault
const IC_A = 1.0;       // offset of each arc's centre past the axis
const IC_R = 3.2;       // arc radius (springs at x = ±2.2)
const IC_PIER_X = 2.2;
const IC_BAY = 3.0;     // bay length along the nave
const IC_AISLE_X = 3.4;
const IC_FAR = 38.0;

fn icHash(p: vec2<f32>) -> f32 {
  let q = fract(p * vec2<f32>(127.1, 311.7));
  return fract((q.x + q.y + 19.19) * (q.x * 3.7 + q.y * 1.3 + 7.1) * 43.7585);
}

fn icNoise1(x: f32) -> f32 {
  let i = floor(x);
  let f = fract(x);
  return mix(icHash(vec2<f32>(i, 1.3)), icHash(vec2<f32>(i + 1.0, 1.3)), f * f * (3.0 - 2.0 * f));
}

fn icAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn icSpectrum(x: f32) -> vec3<f32> {
  let h = fract(x);
  return clamp(abs(fract(vec3<f32>(h) + vec3<f32>(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0) - 1.0, vec3<f32>(0.0), vec3<f32>(1.0));
}

// Height of the vault surface above a point at |x| (inside the pier line).
fn icVaultY(qx: f32) -> f32 {
  let dx = qx + IC_A;
  return IC_YS + sqrt(max(IC_R * IC_R - dx * dx, 0.0));
}

// Icicles hanging from the vault on a jittered grid.
fn icIcicles(p: vec3<f32>, frost: f32) -> f32 {
  let qx = abs(p.x);
  let bound = max(qx - 2.0, (IC_YS - 1.2) - p.y);
  if (bound > 0.25) {
    return bound;
  }
  let sx = 0.3;
  let sz = 0.42;
  let cx = round(p.x / sx);
  let cz = round(p.z / sz);
  let h = icHash(vec2<f32>(cx, cz));
  let h2 = icHash(vec2<f32>(cz, cx) + vec2<f32>(4.1, 7.3));
  let cell = vec2<f32>(p.x - cx * sx, p.z - cz * sz);
  // Never step past this cell's border: a neighbour may hold an icicle.
  let border = min(sx * 0.5 - abs(cell.x), sz * 0.5 - abs(cell.y)) + 0.04;
  if (h > 0.3 + 0.55 * frost) {
    return max(border, 0.02);
  }
  let local = vec2<f32>(cell.x + (h2 - 0.5) * 0.08, cell.y);
  let baseY = icVaultY(abs(cx * sx)) - 0.04;
  let len = (0.2 + 1.1 * h2 * h2) * (0.35 + 0.9 * frost);
  let yy = baseY - p.y;
  let hn = clamp(yy / len, 0.0, 1.0);
  let r = 0.055 * pow(1.0 - hn, 1.4) * (0.7 + 0.6 * h);
  let dxz = length(local);
  var d = dxz - r;
  if (yy > len) {
    d = length(vec2<f32>(dxz, yy - len));
  }
  if (yy < 0.0) {
    d = max(d, -yy);
  }
  return min(d * 0.6, max(border, 0.02));
}

// Scene: x = distance, y = material (0 floor, 1 ice masonry, 2 rib, 3 icicle).
fn icMap(p: vec3<f32>, frost: f32) -> vec2<f32> {
  let qx = abs(p.x);
  let zr = p.z - IC_BAY * round(p.z / IC_BAY);
  // Air: the vault interior unioned with the aisle box below the springing.
  let vaultAir = IC_R - length(vec2<f32>(qx + IC_A, p.y - IC_YS));
  let aisleAir = min(IC_AISLE_X - qx, IC_YS + 0.4 - p.y);
  let air = max(vaultAir, aisleAir);
  var res = vec2<f32>(air, 1.0);
  // Floor.
  if (p.y < res.x) {
    res = vec2<f32>(p.y, 0.0);
  }
  // Clustered piers with flutes.
  let pv = vec2<f32>(qx - IC_PIER_X, zr);
  let ang = atan2(pv.y, pv.x);
  let pier = length(pv) - 0.3 - 0.025 * cos(8.0 * ang);
  let pierD = max(pier, p.y - (IC_YS + 0.6));
  if (pierD < res.x) {
    res = vec2<f32>(pierD, 1.0);
  }
  // Transverse pointed rib between the piers.
  let arcR = length(vec2<f32>(qx + IC_A, p.y - IC_YS)) - (IC_R - 0.05);
  let rib = select(1e3, length(vec2<f32>(arcR, zr)) - 0.12, p.y > IC_YS - 0.2 && qx < IC_PIER_X + 0.15);
  if (rib < res.x) {
    res = vec2<f32>(rib, 2.0);
  }
  // Ridge rib along the apex.
  let ridge = length(vec2<f32>(p.x, p.y - (icVaultY(0.0) - 0.05))) - 0.09;
  if (ridge < res.x) {
    res = vec2<f32>(ridge, 2.0);
  }
  let ice = icIcicles(p, frost);
  if (ice < res.x) {
    res = vec2<f32>(ice, 3.0);
  }
  return res;
}

fn icNormal(p: vec3<f32>, frost: f32) -> vec3<f32> {
  let e = 0.002;
  let k = vec2<f32>(1.0, -1.0);
  return normalize(k.xyy * icMap(p + k.xyy * e, frost).x + k.yyx * icMap(p + k.yyx * e, frost).x
                 + k.yxy * icMap(p + k.yxy * e, frost).x + k.xxx * icMap(p + k.xxx * e, frost).x);
}

// x = hit distance (or −1), y = material.
fn icMarch(ro: vec3<f32>, rd: vec3<f32>, frost: f32, steps: i32, far: f32) -> vec2<f32> {
  var t = 0.02;
  for (var i = 0; i < steps; i++) {
    let h = icMap(ro + rd * t, frost);
    if (h.x < 0.0015 * t) {
      return vec2<f32>(t, h.y);
    }
    t += h.x;
    if (t > far) {
      break;
    }
  }
  return vec2<f32>(-1.0, 0.0);
}

fn icShadow(ro: vec3<f32>, rd: vec3<f32>, maxT: f32, frost: f32) -> f32 {
  var res = 1.0;
  var t = 0.05;
  for (var i = 0; i < 22; i++) {
    let h = icMap(ro + rd * t, frost).x;
    res = min(res, 10.0 * h / t);
    t += clamp(h, 0.04, 0.6);
    if (res < 0.02 || t > maxT) {
      break;
    }
  }
  return clamp(res, 0.0, 1.0);
}

// Caustic web: the bright borders of an animated Voronoi diagram.
fn icVoro(p: vec2<f32>, t: f32) -> f32 {
  let i = floor(p);
  let f = fract(p);
  var f1 = 8.0;
  var f2 = 8.0;
  for (var j = -1; j <= 1; j++) {
    for (var k = -1; k <= 1; k++) {
      let g = vec2<f32>(f32(k), f32(j));
      let h = vec2<f32>(icHash(i + g), icHash(i + g + vec2<f32>(17.3, 5.1)));
      let o = vec2<f32>(0.5) + 0.42 * sin(vec2<f32>(t * 0.55) + h * 6.2831853);
      let d = length(g + o - f);
      if (d < f1) {
        f2 = f1;
        f1 = d;
      } else if (d < f2) {
        f2 = d;
      }
    }
  }
  return exp(-(f2 - f1) * 10.0);
}

fn icCaustic(p: vec2<f32>, t: f32) -> f32 {
  return icVoro(p, t) * 0.75 + icVoro(p * 1.7 + vec2<f32>(3.1, 7.7), t * 1.3) * 0.45;
}

// Dispersed caustic: each channel at a slightly different scale.
fn icCausticRgb(p: vec2<f32>, t: f32, disp: f32) -> vec3<f32> {
  let k = 0.035 + 0.09 * disp;
  return vec3<f32>(icCaustic(p, t), icCaustic(p * (1.0 + k), t), icCaustic(p * (1.0 + 2.0 * k), t));
}

struct IcCtx {
  lamp: vec3<f32>,
  lampPow: f32,
  disp: f32,
  frost: f32,
  pulse: f32,
  camZ: f32,
  t: f32,
  mids: f32,
  warm: f32,
};

fn icShade(p: vec3<f32>, n: vec3<f32>, rd: vec3<f32>, mat: f32, c: IcCtx, withShadow: bool) -> vec3<f32> {
  let toL = c.lamp - p;
  let dl = length(toL);
  let ldir = toL / max(dl, 1e-4);
  let atten = c.lampPow / (1.0 + 0.22 * dl * dl);
  var sh = 1.0;
  if (withShadow) {
    sh = icShadow(p + n * 0.02, ldir, dl, c.frost);
  }
  let ndl = max(dot(n, ldir), 0.0);
  let hv = normalize(ldir - rd);
  let spec = pow(max(dot(n, hv), 0.0), 48.0);
  let fres = pow(clamp(1.0 + dot(rd, n), 0.0, 1.0), 3.0);

  var albedo = vec3<f32>(0.45, 0.7, 0.85);
  if (mat < 0.5) {
    albedo = vec3<f32>(0.3, 0.5, 0.65);
  } else if (mat > 1.5 && mat < 2.5) {
    albedo = vec3<f32>(0.7, 0.88, 1.0);
  }
  // Ambient glacier light from above, plus the ice glowing from within.
  let amb = IC_GLACIER * (0.25 + 0.2 * n.y) * 0.5;
  var col = albedo * (amb + IC_CANDLE * atten * ndl * sh) + IC_CANDLE * atten * spec * sh * 0.8;
  col += IC_GLACIER * fres * 0.35;

  // Caustics on the floor and the lower piers.
  if (mat < 0.5) {
    let cs = icCausticRgb(p.xz * 1.4, c.t, c.disp);
    col += cs * IC_CANDLE * atten * sh * 1.6 + cs * IC_GLACIER * 0.12;
  } else if (mat < 1.5 && p.y < IC_YS) {
    let cs = icCausticRgb(vec2<f32>(p.z + p.x, p.y) * 1.8, c.t, c.disp);
    col += cs * IC_CANDLE * atten * sh * ndl * 0.9;
  }
  // Icicle prisms: spectral glints of the lantern, reflected and transmitted.
  if (mat > 2.5) {
    let rf = reflect(rd, n);
    let g = max(dot(rf, ldir), 0.0);
    let tr = max(dot(rd, ldir), 0.0);
    let band = 1.5 + 4.0 * c.disp;
    let glint = icSpectrum(g * band + n.x * 0.8) * pow(g, 10.0) + icSpectrum(tr * band - n.z) * pow(tr, 5.0) * 0.8;
    col += glint * atten * (1.2 + 2.5 * c.disp) * (1.0 + 0.6 * c.mids * (0.5 + 0.5 * sin(c.t * 2.3 + p.x * 9.0)));
    col += IC_GLACIER * 0.25;
  }
  // Rib sub-bounce: candle warmth scattered inside the arched ribs. Wrap
  // lit, so it reaches round the rib, and it gutters with the flame.
  if (c.warm > 0.0 && mat > 1.5 && mat < 2.5) {
    let wrap = 0.35 + 0.65 * clamp(0.5 + 0.5 * dot(n, ldir), 0.0, 1.0);
    let gutter = 0.7 + 0.3 * icNoise1(c.t * 4.0 + p.z * 0.7);
    let deep = 1.0 - 0.6 * pow(clamp(-dot(rd, n), 0.0, 1.0), 2.0);
    col += IC_CANDLE * vec3<f32>(1.0, 0.8, 0.6) * c.lampPow / (1.0 + 0.05 * dl * dl) * wrap * gutter * deep * c.warm * 0.19;
  }
  // Resonance pulse on the ribs and icicles.
  let ribW = select(0.25, 1.0, mat > 1.5);
  col += IC_PULSE * c.pulse * ribW;
  return col;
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
  let scr = vec2<f32>(suv.x, 1.0 - suv.y);
  let t = u.config.x;

  let lanternAmt = clamp(u.zoom_params.x, 0.0, 1.0);
  let dispAmt = clamp(u.zoom_params.y, 0.0, 1.0);
  let frost = clamp(u.zoom_params.z, 0.0, 1.0);
  let resonance = clamp(u.zoom_params.w, 0.0, 1.0);
  let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);
  let mouse = clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0));
  let down = u.zoom_config.w > 0.5;

  // ── Lantern control (C texel 0,0): follows the held pointer, stays where
  // released. A gentle drift rides on top.
  let st = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let inited = st.w > 0.5 && st.w < 1.5;
  var ctrl = select(vec2<f32>(0.62, 0.55), clamp(st.xy, vec2<f32>(0.0), vec2<f32>(1.0)), inited);
  // Carry (state in st.z): eases up while the lantern is held, down after.
  var carry = select(0.0, clamp(st.z, 0.0, 1.0), inited);
  carry = mix(carry, select(0.0, 1.0, down), 0.08);
  if (carry < 0.002) {
    carry = 0.0;
  }
  if (down) {
    ctrl = mix(ctrl, mouse, 0.2);
  }
  let drift = vec2<f32>(sin(t * 0.23), sin(t * 0.17 + 1.0)) * vec2<f32>(0.03, 0.02);
  let lc = ctrl + drift;

  // ── Camera: in the nave, slowly swaying along it.
  let camZ = 1.2 * sin(t * 0.045);
  let ro = vec3<f32>(0.35 * sin(t * 0.031), 1.55, camZ);
  let yaw = 0.12 * sin(t * 0.027);
  let pitch = 0.17;
  let uvc = vec2<f32>((scr.x - 0.5) * aspect, 0.5 - scr.y);
  var rd = normalize(vec3<f32>(uvc, 0.95));
  rd = vec3<f32>(rd.x, rd.y * cos(pitch) + rd.z * sin(pitch), -rd.y * sin(pitch) + rd.z * cos(pitch));
  rd = vec3<f32>(rd.x * cos(yaw) + rd.z * sin(yaw), rd.y, -rd.x * sin(yaw) + rd.z * cos(yaw));

  let lamp = vec3<f32>((lc.x - 0.5) * 3.4, 0.5 + (1.0 - lc.y) * 3.2, camZ + 3.2);
  let flick = 0.95 + 0.05 * icNoise1(t * 3.0) + 0.02 * treble;
  let lampPow = (0.6 + 3.4 * lanternAmt) * flick;

  // ── Resonance: bell cadence, clicks, and a bass glow.
  var pulse = 0.0;
  let bellAge = fract(t / 9.0) * 9.0;
  // Evaluated per hit point below (depends on z); keep ages here.
  let n = min(u32(u.config.y), 50u);
  // How lately a bell was tolled by a click (shakes frost loose).
  var toll = 0.0;
  for (var k = 0u; k < 4u; k++) {
    if (k >= n) {
      break;
    }
    let r = u.ripples[n - 1u - k];
    let age = t - r.z;
    if (r.z > 0.0 && age >= 0.0 && age < 8.0) {
      toll = max(toll, smoothstep(0.0, 0.5, age) * exp(-age * 0.45));
    }
  }
  let warm = carry * 0.9 + mids * 0.6;

  let hit = icMarch(ro, rd, frost, 110, IC_FAR);
  var col = vec3<f32>(0.0);
  var dist = IC_FAR;
  var cover = 0.0;
  if (hit.x > 0.0) {
    dist = hit.x;
    let p = ro + rd * hit.x;
    var nrm = icNormal(p, frost);
    // Pulses ring down the nave from the camera.
    let dz = p.z - camZ;
    let bellD = (dz - bellAge * 4.5) / 0.7;
    pulse = exp(-bellD * bellD) * exp(-bellAge * 0.35) * 0.6;
    for (var k = 0u; k < 4u; k++) {
      if (k >= n) {
        break;
      }
      let r = u.ripples[n - 1u - k];
      let age = t - r.z;
      if (r.z <= 0.0 || age < 0.0 || age > 6.0) {
        continue;
      }
      // The toll starts from the clicked side of the nave.
      let side = (r.x - 0.5) * 3.0;
      let dd = length(vec2<f32>(p.x - side, dz)) - age * 6.0;
      pulse += exp(-dd * dd / 0.5) * exp(-age * 0.6) * 1.4;
    }
    pulse += bass * 0.35 * (0.5 + 0.5 * sin(p.y * 2.0 - t * 1.5));
    pulse *= resonance * 1.6;
    // Organ-chord refraction (bass): three swells travel down the nave and
    // widen the dispersion as they pass.
    let chord = 0.4 + 0.25 * sin(dz * 0.9 - t * 1.1) + 0.2 * sin(dz * 1.35 - t * 1.65 + 1.0) + 0.15 * sin(dz * 1.8 - t * 2.2 + 2.3);
    let disp = dispAmt + bass * chord * 0.9;
    // Bell ripple on the ice floor: a click's toll crosses the floor as a
    // slow ripple that bends the mirror.
    var crest = 0.0;
    if (hit.y < 0.5) {
      var tilt = vec2<f32>(0.0);
      for (var k = 0u; k < 4u; k++) {
        if (k >= n) {
          break;
        }
        let r = u.ripples[n - 1u - k];
        let age = t - r.z;
        if (r.z <= 0.0 || age < 0.0 || age > 8.0) {
          continue;
        }
        let fromC = vec2<f32>(p.x - (r.x - 0.5) * 3.0, dz - 2.5);
        let fd = length(fromC);
        let band = fd - age * 1.7;
        let env = exp(-band * band / 1.6) * exp(-age * 0.5) * smoothstep(0.0, 0.3, age);
        let wv = sin(band * 7.0);
        tilt += fromC / max(fd, 1e-3) * cos(band * 7.0) * env;
        crest += wv * wv * wv * wv * env;
      }
      if (dot(tilt, tilt) > 0.0) {
        nrm = normalize(nrm + vec3<f32>(tilt.x, 0.0, tilt.y) * 0.3 * (0.4 + resonance));
      }
    }
    let ctx = IcCtx(lamp, lampPow, disp, frost, pulse, camZ, t, mids, warm);
    col = icShade(p, nrm, rd, hit.y, ctx, true);
    col += IC_PULSE * crest * 0.4 * (0.4 + resonance);
    cover = 1.0;
    // Mirror-ice floor: one reflection bounce.
    if (hit.y < 0.5) {
      let rrd = reflect(rd, nrm);
      let rh = icMarch(p + nrm * 0.02, rrd, frost, 56, 22.0);
      var rcol = IC_GLACIER * 0.12;
      if (rh.x > 0.0) {
        let rp = p + nrm * 0.02 + rrd * rh.x;
        let rn = icNormal(rp, frost);
        let rctx = IcCtx(lamp, lampPow, disp, frost, pulse * 0.5, camZ, t, mids, warm);
        rcol = icShade(rp, rn, rrd, rh.y, rctx, false);
        rcol = mix(IC_GLACIER * 0.15, rcol, exp(-rh.x * 0.07));
      }
      let fr = 0.25 + 0.6 * pow(clamp(1.0 + dot(rd, nrm), 0.0, 1.0), 4.0);
      col = mix(col, rcol, fr);
    }
    // Glacial fog with depth.
    col = mix(IC_GLACIER * 0.06, col, exp(-dist * 0.045));
  } else {
    // Ray left through the far end: glacial dark with a cold glow.
    col = IC_GLACIER * 0.06 + IC_PULSE * 0.04 * max(rd.z, 0.0);
  }

  // Lantern flame and halo where the ray passes it in front of the hit.
  let tc = clamp(dot(lamp - ro, rd), 0.0, dist);
  let ld = length(ro + rd * tc - lamp);
  let halo = IC_CANDLE * lampPow * (0.004 / (ld * ld + 0.004) + 0.12 * exp(-ld * 1.6));
  col += halo;

  // Frost motes (treble, or a toll): slow falling motes on depth planes
  // down the nave, lit by the lantern, brighter inside a caustic shaft.
  var motes = vec3<f32>(0.0);
  let moteAmt = clamp(treble * 0.9 + toll * 0.8, 0.0, 1.0);
  if (moteAmt > 0.001 && rd.z > 0.05) {
    for (var i = 0; i < 6; i++) {
      let fi = f32(i);
      let zp = 1.3 + 1.5 * fi + 0.4 * icHash(vec2<f32>(fi, 4.2));
      let tm = (zp - ro.z) / rd.z;
      if (tm < 0.3 || tm > dist) {
        continue;
      }
      let pm = ro + rd * tm;
      let q = vec2<f32>(pm.x + 0.15 * sin(t * 0.21 + fi * 1.9 + pm.y), pm.y + t * (0.05 + 0.012 * fi)) * 5.0 + vec2<f32>(fi * 7.3, fi * 3.1);
      let cell = floor(q);
      let h = icHash(cell + vec2<f32>(fi, 0.5));
      if (h < 0.76) {
        continue;
      }
      let jit = vec2<f32>(icHash(cell + vec2<f32>(2.7, fi)), icHash(cell + vec2<f32>(fi, 6.1))) - 0.5;
      let md = length(fract(q) - 0.5 - jit * 0.6);
      let rad = 0.035 + 0.012 * tm;
      let mote = exp(-md * md / (rad * rad));
      let ml = length(lamp - pm);
      let shaft = icVoro(vec2<f32>(pm.x, pm.z + 0.6 * pm.y) * 1.4, t);
      let twinkle = 0.6 + 0.4 * sin(t * (1.0 + 2.0 * h) + h * 50.0);
      motes += (IC_CANDLE * lampPow / (1.0 + 0.22 * ml * ml) * (0.35 + 2.2 * shaft) + IC_GLACIER * 0.25)
             * mote * twinkle * exp(-tm * 0.045);
    }
    motes = motes * moteAmt * 0.95;
    col += motes;
  }

  let hdr = min(col, vec3<f32>(8.0));
  let display = icAces(hdr);
  let glowA = clamp(dot(halo + motes, vec3<f32>(0.33)), 0.0, 1.0);
  let alpha = clamp(mix(0.9, 1.0, cover) + glowA, 0.0, 1.0);
  let outColor = vec4<f32>(display, alpha);
  textureStore(writeTexture, coord, outColor);
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(1.0 - dist / IC_FAR, 0.0, 1.0), 0.0, 0.0, 0.0));

  var stored = outColor;
  if (coord.x == 0 && coord.y == 0) {
    stored = vec4<f32>(ctrl, carry, 1.0);
  }
  textureStore(dataTextureA, coord, stored);
}
