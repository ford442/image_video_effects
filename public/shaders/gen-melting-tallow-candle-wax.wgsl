// ═══════════════════════════════════════════════════════════════════
//  Melting Tallow Candle Wax
//  Category: generative
//  Features: simulation, audio-reactive, mouse-driven, click-reactive, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-20
//  Ideas: viscous drip heightfield (melted wax thickness in A flows down the
//         fluted pillar under gravity with temperature-dependent viscosity, and
//         meanders between the flutes); thermal advection (heat from the flame
//         soaks down from the melt pool, rides the drips and cools away; cooled
//         wax freezes into persistent translucent ridges); amber subsurface
//         scattering (the wax glows from inside beneath the wick and shines
//         brightest through thin drips); breeze (the pointer bends the flame and
//         tips the melt pool so it spills downwind); wax surge (a click floods
//         the rim); flame dance and candle-glow breathing from plasmaBuffer;
//         soot wisps rising from the flame tip.
//  A packing: raw sim state. r = liquid wax thickness, g = temperature,
//             b = downward flow speed, a = frozen ridge thickness.
// ═══════════════════════════════════════════════════════════════════
//
//  Sliders:
//    p1 Melt Rate     how fast the pool spills over the rim
//    p2 Viscosity     high = slow, thick drips
//    p3 Flame Height  flame size, heat and glow
//    p4 Ridge Memory  how long cooled wax ridges persist
//  Storage row 0 is shown at the bottom: "up" is higher rows and the pointer
//  acts at 1 - mouse.y.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const WAX_AMBER = vec3<f32>(1.0, 0.55, 0.18);
const WAX_CREAM = vec3<f32>(0.93, 0.82, 0.6);
const WAX_FLAME = vec3<f32>(1.0, 0.62, 0.22);
const WAX_HALF_W: f32 = 0.2;   // pillar half width, in screen-height units
const WAX_TOP: f32 = 0.58;     // rim height (0 = bottom of screen)
const WAX_BASE: f32 = 0.06;

fn waxAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn waxHash(p: vec2<f32>) -> f32 {
  let b = bitcast<vec2<u32>>(p);
  var x = (b.x * 2376431431u) ^ (b.y * 3625718849u) ^ 0x165667b1u;
  x = x ^ (x >> 15u);
  x = x * 739982445u;
  x = x ^ (x >> 12u);
  return f32(x >> 8u) / 16777216.0;
}

fn waxNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  return mix(mix(waxHash(i), waxHash(i + vec2<f32>(1.0, 0.0)), w.x),
             mix(waxHash(i + vec2<f32>(0.0, 1.0)), waxHash(i + vec2<f32>(1.0, 1.0)), w.x), w.y);
}

fn waxFbm(p: vec2<f32>) -> f32 {
  var s = 0.0;
  var a = 0.5;
  var q = p;
  for (var i = 0; i < 4; i++) {
    s += a * waxNoise(q);
    q = q * 2.1 + vec2<f32>(3.1, 1.7);
    a *= 0.5;
  }
  return s;
}

// Exact feedback load with clamp to the texture.
fn waxLoad(q: vec2<i32>, dims: vec2<i32>) -> vec4<f32> {
  return textureLoad(dataTextureC, clamp(q, vec2<i32>(0), dims - 1), 0);
}

// Pillar mask in centred coords (x in screen-height units, y up 0..1).
fn waxPillar(p: vec2<f32>) -> f32 {
  let side = WAX_HALF_W - abs(p.x);
  return step(0.0, side) * step(WAX_BASE, p.y) * step(p.y, WAX_TOP + 0.012 * cos(p.x * 40.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  let coord = vec2<i32>(gid.xy);
  if (gid.x >= dims.x || gid.y >= dims.y) {
    return;
  }
  let dimsI = vec2<i32>(dims);
  let dimsF = vec2<f32>(dims);
  let suv = (vec2<f32>(coord) + 0.5) / dimsF;
  let aspect = dimsF.x / max(dimsF.y, 1.0);
  let t = u.config.x;
  let p = vec2<f32>((suv.x - 0.5) * aspect, suv.y);

  let meltRate = clamp(u.zoom_params.x, 0.0, 1.0);
  let viscosity = clamp(u.zoom_params.y, 0.0, 1.0);
  let flameH = clamp(u.zoom_params.z, 0.0, 1.0);
  let ridgeMem = clamp(u.zoom_params.w, 0.0, 1.0);
  let bass = clamp(plasmaBuffer[0].x, 0.0, 2.0);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 2.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 2.0);
  let mouse = vec2<f32>((u.zoom_config.y - 0.5) * aspect, 1.0 - u.zoom_config.z);
  let down = u.zoom_config.w > 0.5;

  // ── Breeze: pointer side of the flame pushes it away; holding blows harder.
  let wick = vec2<f32>(0.0, WAX_TOP + 0.03);
  let toW = wick - mouse;
  let breezeMag = exp(-length(toW) * 2.0) * select(0.6, 1.6, down);
  let breeze = clamp(sign(toW.x) * breezeMag, -1.5, 1.5);

  // ── Click surge.
  var surge = 0.0;
  let n = min(u32(u.config.y), 50u);
  for (var k = 0u; k < min(n, 4u); k++) {
    let age = t - u.ripples[n - 1u - k].z;
    if (u.ripples[n - 1u - k].z > 0.0 && age >= 0.0 && age < 4.0) {
      surge = max(surge, exp(-age * 1.2) * smoothstep(0.0, 0.1, age));
    }
  }

  // ── Simulation (one texel step per frame).
  let here = waxLoad(coord, dimsI);
  let above = waxLoad(coord + vec2<i32>(0, 1), dimsI);
  let aboveL = waxLoad(coord + vec2<i32>(-1, 1), dimsI);
  let aboveR = waxLoad(coord + vec2<i32>(1, 1), dimsI);
  let left = waxLoad(coord + vec2<i32>(-1, 0), dimsI);
  let right = waxLoad(coord + vec2<i32>(1, 0), dimsI);
  let onPillar = waxPillar(p);
  let rimDist = WAX_TOP - p.y;

  // Mobility: warm wax flows, cool wax stalls; viscosity slows everything.
  let visc = mix(0.9, 0.25, viscosity);
  let mob = clamp(here.g * 1.4, 0.0, 1.0) * visc;
  let mobA = clamp(above.g * 1.4, 0.0, 1.0) * visc;
  let mobAL = clamp(aboveL.g * 1.4, 0.0, 1.0) * visc;
  let mobAR = clamp(aboveR.g * 1.4, 0.0, 1.0) * visc;
  // Meander: drips drift toward flute valleys and noisy wobble.
  let wob = waxNoise(vec2<f32>(p.x * 30.0, p.y * 8.0 + t * 0.05)) - 0.5;
  let lean = clamp(0.5 + 0.8 * wob + 0.35 * cos(p.x * 70.0), 0.0, 1.0);
  let thick = 0.02;
  let outFlow = max(here.r - thick * 0.5, 0.0) * mob;
  let inFlow = max(above.r - thick * 0.5, 0.0) * mobA * 0.7
             + max(aboveL.r - thick * 0.5, 0.0) * mobAL * 0.15 * (1.0 - lean)
             + max(aboveR.r - thick * 0.5, 0.0) * mobAR * 0.15 * lean;
  var h = here.r - outFlow + inFlow;
  // Lateral spread (surface tension smoothing).
  h += (left.r + right.r - 2.0 * here.r) * 0.05;

  // Rim spill source: the pool spills where noise and breeze say, more on a surge.
  let spillSpot = waxNoise(vec2<f32>(p.x * 14.0 + breeze * 2.0, floor(t * 0.4)));
  let downwind = 0.5 + 0.5 * clamp(-p.x * breeze * 8.0, -1.0, 1.0);
  let rimBand = exp(-pow(rimDist / 0.012, 2.0));
  let spill = rimBand * smoothstep(0.55, 0.85, spillSpot * (0.7 + 0.6 * downwind))
            * (mix(0.002, 0.03, meltRate) + 0.08 * surge) * (1.0 + 0.5 * bass);
  h = (h + spill) * onPillar;

  // Temperature: flame heat soaks into the top, advects down with flow, cools.
  let flicker = 0.85 + 0.15 * waxNoise(vec2<f32>(t * 6.0, 0.0)) + 0.25 * mids;
  let heatSrc = exp(-max(rimDist, 0.0) * 20.0) * exp(-abs(p.x) * 4.0) * mix(0.3, 1.0, flameH) * flicker;
  var temp = mix(here.g, (above.g * mobA + left.g + right.g + here.g) / (3.0 + mobA), 0.3);
  temp = temp * 0.985 + heatSrc * 0.06 + inFlow * above.g * 2.0;
  temp = clamp(temp * onPillar, 0.0, 1.5);

  // Freezing: cool liquid wax becomes a persistent ridge.
  let freeze = h * smoothstep(0.25, 0.05, temp) * 0.04;
  h = clamp(h - freeze, 0.0, 0.25);
  let ridge = clamp((here.a + freeze) * mix(0.995, 0.99995, ridgeMem) * onPillar, 0.0, 0.3);
  let speed = outFlow;

  // ── Shading.
  let bg = vec3<f32>(0.025, 0.012, 0.01) + vec3<f32>(0.06, 0.03, 0.012) * exp(-length(p - wick) * 2.0);
  var col = bg;
  // Bokeh of distant tree lights.
  let bc = floor(suv * vec2<f32>(9.0, 6.0));
  let bh = waxHash(bc);
  let bp = fract(suv * vec2<f32>(9.0, 6.0)) - 0.5;
  let bokeh = smoothstep(0.3, 0.2, length(bp * vec2<f32>(aspect * 6.0 / 9.0, 1.0))) * step(0.7, bh) * (0.5 + 0.5 * sin(t + bh * 30.0));
  col += mix(vec3<f32>(0.9, 0.2, 0.1), vec3<f32>(0.2, 0.8, 0.3), step(0.85, bh)) * bokeh * 0.08 * (1.0 - onPillar);

  var emissive = vec3<f32>(0.0);
  if (onPillar > 0.5) {
    // Fluted cylinder normal, nudged by wax thickness gradient.
    let cx = p.x / WAX_HALF_W;
    let fl = cos(p.x * 70.0) * 0.18;
    let hx = (right.r + right.a - left.r - left.a) * 30.0;
    let hy = (above.r + above.a - here.r - here.a) * 30.0;
    let nrm = normalize(vec3<f32>(cx * 0.9 + fl - hx, -hy, sqrt(max(1.0 - cx * cx, 0.05))));
    let lightDir = normalize(vec3<f32>(wick.x - p.x, wick.y - p.y, 0.6));
    let dif = max(dot(nrm, lightDir), 0.0);
    let wax = WAX_CREAM * (0.15 + 0.6 * dif) * (0.6 + 0.4 * waxFbm(p * vec2<f32>(20.0, 6.0)));
    // Subsurface amber: glows near the top and through thin drips.
    let depthBelow = max(rimDist, 0.0);
    let breathe = 0.85 + 0.15 * sin(t * 1.3) + 0.3 * bass;
    let sss = WAX_AMBER * exp(-depthBelow * mix(9.0, 4.0, flameH)) * breathe * (1.0 + 2.5 * temp)
            * (0.5 + 0.5 * (1.0 - abs(cx)));
    let dripGlow = WAX_AMBER * (h * 14.0) * (0.3 + temp) + WAX_CREAM * ridge * 2.0 * (0.3 + 0.6 * dif);
    let spec = pow(max(dot(nrm, normalize(lightDir + vec3<f32>(0.0, 0.0, 1.0))), 0.0), 40.0) * (h * 30.0 + 0.1);
    col = wax;
    emissive = sss * 0.9 + dripGlow * 0.5 + vec3<f32>(1.0, 0.85, 0.6) * spec;
    // Melt pool on top: hot, glossy.
    let pool = rimBand * (0.5 + 0.5 * temp);
    emissive += WAX_AMBER * pool * 1.5 * (1.0 + surge);
  }

  // ── Flame: teardrop above the wick, bent by the breeze, dancing to audio.
  let fh = mix(0.06, 0.16, flameH) * (1.0 + 0.25 * bass + 0.1 * sin(t * 9.0) * treble);
  let fy = (p.y - wick.y) / fh;
  let dance = (waxNoise(vec2<f32>(t * 3.0, 1.0)) - 0.5) * 0.3 * (1.0 + mids);
  let bend = (breeze * 0.8 + dance) * max(fy, 0.0) * max(fy, 0.0) * fh;
  let fx = (p.x - bend) / (fh * 0.28);
  let fr = length(vec2<f32>(fx, (fy - 0.35) * 1.6)) - (1.0 - clamp(fy, 0.0, 1.0)) * 0.6;
  let flame = smoothstep(0.35, -0.2, fr) * step(-0.25, fy);
  let core = smoothstep(0.0, -0.4, fr + 0.1);
  let blue = exp(-pow((fy + 0.1) * 6.0, 2.0)) * exp(-fx * fx * 2.0) * 0.4;
  emissive += WAX_FLAME * flame * 3.0 + vec3<f32>(1.0, 0.95, 0.8) * core * 3.0 + vec3<f32>(0.2, 0.35, 1.0) * blue;
  // Halo.
  let glowD = length(p - wick - vec2<f32>(bend * 0.5, fh * 0.4));
  emissive += WAX_FLAME * exp(-glowD * 7.0) * 0.5 * (0.8 + 0.3 * bass) * mix(0.5, 1.2, flameH);
  // Wick.
  let wk = step(abs(p.x), 0.004) * step(WAX_TOP - 0.005, p.y) * step(p.y, wick.y + 0.01);
  col = mix(col, vec3<f32>(0.02), wk);

  // ── Soot wisps rising from the tip, bent downwind.
  let tipY = wick.y + fh;
  let rise = max(p.y - tipY, 0.0);
  let sx = p.x - bend - breeze * rise * 0.6 - 0.04 * sin(rise * 14.0 - t * 1.5);
  let wisp = exp(-sx * sx / (0.0004 + rise * 0.004)) * step(tipY, p.y) * exp(-rise * 4.0)
           * waxFbm(vec2<f32>(sx * 30.0, rise * 8.0 - t * 1.2));
  col = mix(col, vec3<f32>(0.18, 0.16, 0.15), clamp(wisp * 0.8, 0.0, 0.6));

  emissive = min(emissive, vec3<f32>(8.0));
  let outRgb = clamp(col + waxAces(emissive) * (vec3<f32>(1.0) - col * 0.5), vec3<f32>(0.0), vec3<f32>(1.0));
  let alpha = clamp(max(onPillar, max(flame, wisp * 0.6)) * 0.9 + 0.1 + dot(waxAces(emissive), vec3<f32>(0.2)), 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(outRgb, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(0.2 + 0.6 * onPillar + 0.2 * flame, 0.0, 1.0), 0.0, 0.0, 0.0));
  textureStore(dataTextureA, coord, vec4<f32>(h, temp, speed, ridge));
}
