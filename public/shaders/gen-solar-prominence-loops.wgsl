// ═══════════════════════════════════════════════════════════════════════════════
//  gen-solar-prominence-loops
//
//  Category: generative
//  Created: 2026-12-13
//
//  A limb in H-alpha. Magnetic loops lift off the upper limb and fall back.
//  The Snap slider sharpens that fall. A bass onset, or a click via
//  dropFromClicks, is a reconnection: the arches collapse and a white knot
//  flares at each apex.
//  Spicules prickle the limb. Dragging the pointer lifts the nearest arch.
//
//  State in dataTextureA (0,0), read back from dataTextureC:
//    x previous bass, y hit time, z 1 once initialised, w unused.
//  Silence adds no extra collapse. The rise/fall clock is time * constant.
// ═══════════════════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_wof.wgsl"

fn hash21(p: vec2<f32>) -> f32 {
  let q = fract(p * vec2<f32>(0.1031, 0.11369));
  let h = q.x * (q.y + 33.33) + q.y * (q.x + 33.33);
  return fract(h);
}

fn distSeg(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>) -> f32 {
  let ab = b - a;
  let t = clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0);
  return length(p - (a + ab * t));
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  let dimsI = vec2<i32>(dims);
  let coord = vec2<i32>(gid.xy);
  if (any(coord >= dimsI)) { return; }

  let dimsF = vec2<f32>(dims);
  let suv = (vec2<f32>(coord) + 0.5) / dimsF;
  let aspect = dimsF.x / max(dimsF.y, 1.0);
  let t = u.config.x;

  let loopHeight = u.zoom_params.x;
  let density = u.zoom_params.y;
  let snap = u.zoom_params.z;
  let heat = u.zoom_params.w;

  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;

  let st = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let virgin = st.z < 0.5;
  let prevBass = select(st.x, bass, virgin);
  var hitT = select(st.y, -10.0, virgin);
  if (bass >= 0.38 && prevBass < 0.38) { hitT = t; }
  let env = max(dropEnvelope(t - hitT, 0.03, 0.55), dropFromClicks(t, 0.03, 0.55));

  // Storage y grows toward the top of a generative frame.
  let p = (suv - vec2<f32>(0.5)) * vec2<f32>(aspect, 1.0);
  let mouse = u.zoom_config.yz;
  let down = u.zoom_config.w > 0.5;
  let mp = (vec2<f32>(mouse.x, 1.0 - mouse.y) - vec2<f32>(0.5)) * vec2<f32>(aspect, 1.0);

  let sunC = vec2<f32>(0.0, -0.28);
  let sunR = 0.46;
  let dSun = length(p - sunC);

  var col = mix(vec3<f32>(0.012, 0.004, 0.02), vec3<f32>(0.03, 0.006, 0.015), smoothstep(-0.2, 0.9, p.y));
  let sg = floor((p + vec2<f32>(3.0, 1.0)) * 26.0);
  let sh = hash21(sg);
  let sd = length(fract((p + vec2<f32>(3.0, 1.0)) * 26.0) - 0.5);
  col += vec3<f32>(0.75, 0.8, 0.95) * step(0.985, sh) * smoothstep(0.22, 0.0, sd) * (0.55 + 0.45 * sin(t * 1.4 + sh * 20.0));

  let corona = exp(-max(dSun - sunR, 0.0) * 3.2);
  col += vec3<f32>(0.55, 0.08, 0.04) * corona * (0.55 + 0.45 * heat);

  if (dSun < sunR) {
    let limb = smoothstep(sunR * 0.62, sunR * 0.98, dSun);
    let grain = sin(p.x * 28.0 + sin(p.y * 19.0 + t * 0.15));
    col = vec3<f32>(0.62, 0.07, 0.035) * (0.28 + 0.95 * limb) * (0.9 + 0.1 * grain);
  }

  let limbQ = (dSun - sunR) / 0.012;
  let limbGlow = exp(-limbQ * limbQ);
  col += vec3<f32>(1.3, 0.35, 0.12) * limbGlow * (0.45 + 0.55 * heat);

  // Spicules on the upper limb.
  for (var k = 0; k < 18; k++) {
    let a = mix(-1.25, 1.25, f32(k) / 17.0);
    let n = vec2<f32>(sin(a), cos(a));
    let base = sunC + n * sunR;
    let len = (0.018 + 0.028 * (0.5 + 0.5 * sin(t * 0.9 + f32(k) * 1.7))) * (0.65 + 0.7 * heat);
    let tip = base + n * len;
    let ds = distSeg(p, base, tip);
    col += vec3<f32>(1.0, 0.22, 0.06) * exp(-ds * ds / 0.000018) * 0.45;
  }

  let nLoops = 3 + i32(clamp(density, 0.0, 1.0) * 5.0);
  let maxH = mix(0.06, 0.42, loopHeight);
  let thick = mix(0.0035, 0.009, heat) * (1.0 + mids * 0.35);
  let wigAmp = 0.01 + treble * 0.012;

  for (var i = 0; i < 8; i++) {
    if (i < nLoops) {
      let fi = f32(i);
      let ang = mix(-1.15, 1.15, (fi + 0.5) / f32(nLoops));
      let span = mix(0.18, 0.42, snap) + 0.02 * sin(t * 0.17 + fi);
      let nL = vec2<f32>(sin(ang - span), cos(ang - span));
      let nR = vec2<f32>(sin(ang + span), cos(ang + span));
      let footL = sunC + nL * sunR;
      let footR = sunC + nR * sunR;
      let mid = (footL + footR) * 0.5;
      let outward = mid - sunC;
      let nrm = outward / max(length(outward), 1e-4);

      let cycle = fract(t * 0.07 + fi * 0.137);
      let rise = smoothstep(0.0, 0.5, cycle);
      let dropAt = mix(0.58, 0.9, snap);
      let hEnv = rise * (1.0 - smoothstep(dropAt, dropAt + 0.08, cycle));
      let pull = select(0.0, exp(-abs(mid.x - mp.x) * 5.0) * 0.22, down);
      let hTall = hEnv * maxH + pull;
      let h = hTall * (1.0 - env * 0.92 * hEnv);
      let apexHot = mid + nrm * hTall;
      let apex = mid + nrm * h;
      let wob = t * 0.6 + fi * 2.0;
      var md = 1e3;
      var prevPt = footL;
      for (var s = 1; s <= 7; s++) {
        let su = f32(s) / 7.0;
        let omt = 1.0 - su;
        var bp = footL * (omt * omt) + apex * (2.0 * omt * su) + footR * (su * su);
        let wig = sin(su * 8.0 + wob) * wigAmp * hEnv;
        let tangent = vec2<f32>(nrm.y, -nrm.x);
        bp = bp + tangent * wig;
        md = min(md, distSeg(p, prevPt, bp));
        prevPt = bp;
      }

      let sheath = exp(-md * md / max(thick * thick * 4.0, 1e-8));
      let core = exp(-md * md / max(thick * thick, 1e-8));
      let plasma = mix(vec3<f32>(0.85, 0.08, 0.04), vec3<f32>(1.55, 1.15, 0.75), core);
      col += plasma * sheath * (0.55 + 0.45 * heat);

      let knot = length(p - apexHot);
      let flash = env * hEnv * exp(-knot * knot / 0.0009);
      col += vec3<f32>(1.8, 1.55, 1.2) * flash;
    }
  }

  col = clamp(col, vec3<f32>(0.0), vec3<f32>(12.0));
  let luma = dot(col, vec3<f32>(0.2126, 0.7152, 0.0722));
  let onDisk = smoothstep(sunR + 0.01, sunR - 0.01, dSun);
  let alpha = clamp(mix(0.08 + luma * 1.15, 0.55 + luma * 0.6, onDisk), 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(acesToneMap(col), alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(mix(0.25, 0.7, onDisk), 0.0, 0.0, 0.0));

  var state = vec4<f32>(0.0);
  if (coord.x == 0 && coord.y == 0) {
    state = vec4<f32>(bass, hitT, 1.0, env);
  }
  textureStore(dataTextureA, coord, state);
}
