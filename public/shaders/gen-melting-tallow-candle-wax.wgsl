// ═══════════════════════════════════════════════════════════════════
//  Melting Tallow Candle Wax
//  Category: generative
//  Features: simulation, audio-reactive, mouse-driven, click-reactive, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-20
//  Upgraded: 2026-12-25
//  Ideas (2026-12-25): pool meniscus (bass, surge or a held draught fills the
//         melt pool: level translucent wax stands in the dips of the rim, climbs
//         the wick on its capillary length and carries a bright line); curling
//         wick with an ember tip (mids or a draught burn the braid into a curl
//         that leans out of the flame and glows); soot puffs and heat shimmer
//         (each beat puts soot into the air above the flame, where it climbs and
//         thins while the hot gas bends the lights behind it); draught lean and
//         wax tear (a held draught bows the soft pillar until it springs back; a
//         click drops one heavy tear down a flute, and its trail freezes).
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
//  A packing: raw sim state. On the pillar r = liquid wax thickness, g =
//             temperature, b = downward flow speed, a = frozen ridge thickness.
//             In the air r, g, a = 0 and b = soot. Row 0 is under the pillar and
//             holds state: (0,0) = (wick curl, bow, bow velocity, ember heat),
//             (1,0) = (pool fill, bass average, 0, 0). All of it rests at 0.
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
#include "_gen_pointer.wgsl"

const WAX_AMBER = vec3<f32>(1.0, 0.55, 0.18);
const WAX_CREAM = vec3<f32>(0.93, 0.82, 0.6);
const WAX_FLAME = vec3<f32>(1.0, 0.62, 0.22);
const WAX_HALF_W: f32 = 0.2;   // pillar half width, in screen-height units
const WAX_TOP: f32 = 0.58;     // rim height (0 = bottom of screen)
const WAX_BASE: f32 = 0.06;
const WAX_FLUTE: f32 = 0.0897598;  // flute spacing, TAU / 70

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

// The wavy lip of the pillar.
fn waxRim(x: f32) -> f32 {
  return WAX_TOP + 0.012 * cos(x * 40.0);
}

// Soot in the air at texel position q (last frame). Nothing below the lip counts:
// there the channel holds the flow speed.
fn waxSoot(q: vec2<f32>, dims: vec2<i32>) -> f32 {
  if (q.y < (WAX_TOP + 0.016) * f32(dims.y)) {
    return 0.0;
  }
  let b = floor(q);
  let f = q - b;
  let i = vec2<i32>(b);
  if (waxLoad(vec2<i32>(round(q)), dims).b <= 0.0) {
    return 0.0;
  }
  return mix(mix(waxLoad(i, dims).b, waxLoad(i + vec2<i32>(1, 0), dims).b, f.x),
             mix(waxLoad(i + vec2<i32>(0, 1), dims).b, waxLoad(i + vec2<i32>(1, 1), dims).b, f.x), f.y);
}

// Sideways shift of the bowed pillar at height y: fixed at the foot, all at the lip.
fn waxBow(bow: f32, y: f32) -> f32 {
  let k = clamp((y - WAX_BASE) / (WAX_TOP - WAX_BASE), 0.0, 1.0);
  return bow * k * k;
}

// A click's wax tear at `age`: (x, y, head radius). It swells on the lip, breaks, runs
// down its flute and slows as it cools.
fn waxTear(clickX: f32, seed: f32, age: f32, viscosity: f32) -> vec3<f32> {
  let flute = round((clamp(clickX, -0.17, 0.17) - 0.25 * WAX_FLUTE) / WAX_FLUTE) * WAX_FLUTE + 0.25 * WAX_FLUTE;
  let run = max(age - 0.4, 0.0);
  let fall = (0.26 + 0.14 * seed) * (1.0 - exp(-run * mix(0.8, 0.35, viscosity)));
  let y = WAX_TOP - 0.004 - fall;
  let r = 0.014 * smoothstep(0.0, 0.4, age) * (1.0 - 0.3 * smoothstep(0.0, 0.35, fall));
  return vec3<f32>(flute + 0.003 * sin(y * 46.0 + seed * 6.0) * smoothstep(0.0, 0.05, fall), y, r);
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
  let pointer = genPointerUv();
  let mouse = vec2<f32>((pointer.x - 0.5) * aspect, pointer.y);
  let down = u.zoom_config.w > 0.5;

  // ── Breeze: pointer side of the flame pushes it away; holding blows harder.
  let wick = vec2<f32>(0.0, WAX_TOP + 0.03);
  let toW = wick - mouse;
  let breezeMag = exp(-length(toW) * 2.0) * select(0.6, 1.6, down);
  // The side is a short ramp, not a sign, so the flame does not jump as the pointer crosses it.
  let breeze = clamp(clamp(toW.x / 0.04, -1.0, 1.0) * breezeMag, -1.5, 1.5);
  let draught = select(0.0, min(abs(breeze), 1.0), down);

  // ── Click surge.
  var surge = 0.0;
  let n = min(u32(u.config.y), 50u);
  for (var k = 0u; k < min(n, 4u); k++) {
    let age = t - u.ripples[n - 1u - k].z;
    if (u.ripples[n - 1u - k].z > 0.0 && age >= 0.0 && age < 4.0) {
      surge = max(surge, exp(-age * 1.2) * smoothstep(0.0, 0.1, age));
    }
  }

  // ── Slow state in row 0. A held draught bows the soft pillar like a spring; heat burns the
  // wick into a curl that trims back over about ten seconds; the pool fills and drains.
  let st0 = waxLoad(vec2<i32>(0, 0), dimsI);
  let st1 = waxLoad(vec2<i32>(1, 0), dimsI);
  var bowVel = st0.z * 0.9 + (select(0.0, 0.028 * breeze, down) - st0.y) * 0.02;
  var bow = st0.y + bowVel;
  if (!down && abs(bow) < 4e-5 && abs(bowVel) < 4e-5) {
    bow = 0.0;
    bowVel = 0.0;
  }
  let curlGoal = clamp(0.9 * mids + 0.8 * draught, 0.0, 1.0);
  let curl = select(max(st0.x - 0.0016, 0.0), st0.x + (curlGoal - st0.x) * 0.03, curlGoal > st0.x);
  let ember = max(st0.w + (curl * clamp(0.4 + 0.5 * mids + 0.7 * draught, 0.0, 1.2) - st0.w) * 0.08 - 2e-4, 0.0);
  let fillGoal = clamp(0.9 * bass + 0.9 * surge + 0.6 * draught, 0.0, 1.0);
  let fill = max(st1.x + (fillGoal - st1.x) * 0.1 - 5e-4, 0.0);
  let bassAvg = max(st1.y + (bass - st1.y) * 0.08 - 5e-4, 0.0);

  // The bowed pillar: the solver keeps its own upright space and the picture is sheared, so the
  // wax field, wick and flame base ride along with the bow.
  let ps = vec2<f32>(p.x - waxBow(bow, p.y), p.y);
  let pw = vec2<f32>(p.x - bow, p.y);
  let shown = waxPillar(ps);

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
  // Downwind is the side the flame leans to: +x for a positive breeze.
  let downwind = 0.5 + 0.5 * clamp(p.x * breeze * 8.0, -1.0, 1.0);
  let rimBand = exp(-pow(rimDist / 0.012, 2.0));
  let spill = rimBand * smoothstep(0.55, 0.85, spillSpot * (0.7 + 0.6 * downwind))
            * (mix(0.002, 0.03, meltRate) + 0.08 * surge) * (1.0 + 0.5 * bass);
  h = (h + spill) * onPillar;

  // ── Idea 4: a click's tear leaves hot wax along its flute, and the solver takes it from there.
  // `bead` keeps the tear that covers this pixel for the drawing below: offset in head widths,
  // distance 0..1 from its axis, age. Its fourth number is negative where there is none.
  var tearHeat = 0.0;
  var bead = vec4<f32>(0.0, 0.0, 0.0, -1.0);
  for (var k = 0u; k < min(n, 4u); k++) {
    let ri = n - 1u - k;
    let age = t - u.ripples[ri].z;
    if (u.ripples[ri].z <= 0.0 || age < 0.0 || age > 8.5) {
      continue;
    }
    let tr = waxTear((genRippleUv(ri).x - 0.5) * aspect, waxHash(vec2<f32>(u.ripples[ri].z, 2.0)), age, viscosity);
    let dq = vec2<f32>(p.x - tr.x, p.y - tr.y - tr.z * 0.5) / vec2<f32>(0.0045, 0.012);
    tearHeat = max(tearHeat, exp(-dot(dq, dq)) * smoothstep(0.35, 0.6, age) * exp(-age * 0.5));
    let q = ps - tr.xy;
    let tail = clamp(q.y / 0.075, 0.0, 1.0);
    let width = max(tr.z * mix(1.0, 0.22, sqrt(tail)), 1e-4);
    let e = length(vec2<f32>(q.x, min(q.y, 0.0) + max(q.y - 0.075, 0.0))) / width;
    if (e < 1.0 && ps.y <= WAX_TOP + 0.006) {
      bead = vec4<f32>(q / width, e, age);
    }
  }
  h += tearHeat * 0.012 * onPillar;

  // Temperature: flame heat soaks into the top, advects down with flow, cools.
  let flicker = 0.85 + 0.15 * waxNoise(vec2<f32>(t * 6.0, 0.0)) + 0.25 * mids;
  let heatSrc = exp(-max(rimDist, 0.0) * 20.0) * exp(-abs(p.x) * 4.0) * mix(0.3, 1.0, flameH) * flicker;
  var temp = mix(here.g, (above.g * mobA + left.g + right.g + here.g) / (3.0 + mobA), 0.3);
  temp = temp * 0.985 + heatSrc * 0.06 + inFlow * above.g * 2.0;
  temp = max(temp, tearHeat * 0.6);
  temp = clamp(temp * onPillar, 0.0, 1.5);

  // Freezing: cool liquid wax becomes a persistent ridge.
  let freeze = h * smoothstep(0.25, 0.05, temp) * 0.04;
  h = clamp(h - freeze, 0.0, 0.25);
  let ridge = clamp((here.a + freeze) * mix(0.995, 0.99995, ridgeMem) * onPillar, 0.0, 0.3);
  let speed = outFlow;

  // ── The wax as shown: read back through the bow's shear when there is one.
  var hS = h;
  var tempS = temp;
  var ridgeS = ridge;
  var gradX = right.r + right.a - left.r - left.a;
  var gradY = above.r + above.a - here.r - here.a;
  if (shown > 0.5 && ps.x != p.x) {
    let xs = f32(coord.x) - (p.x - ps.x) * dimsF.y;
    let x0 = i32(floor(xs));
    let fx0 = xs - floor(xs);
    let c0 = waxLoad(vec2<i32>(x0 - 1, coord.y), dimsI);
    let c1 = waxLoad(vec2<i32>(x0, coord.y), dimsI);
    let c2 = waxLoad(vec2<i32>(x0 + 1, coord.y), dimsI);
    let c3 = waxLoad(vec2<i32>(x0 + 2, coord.y), dimsI);
    let up = mix(waxLoad(vec2<i32>(x0, coord.y + 1), dimsI), waxLoad(vec2<i32>(x0 + 1, coord.y + 1), dimsI), fx0);
    let mid = mix(c1, c2, fx0);
    let dx = mix(c2, c3, fx0) - mix(c0, c1, fx0);
    hS = mid.r;
    tempS = mid.g;
    ridgeS = mid.a;
    gradX = dx.r + dx.a;
    gradY = up.r + up.a - mid.r - mid.a;
  }

  // ── Idea 3: soot puffs and heat shimmer. The air above the lip carries last frame's soot up;
  // a beat feeds the flame tip. The gas's own wobble bends what is seen through it.
  let flameSize = mix(0.06, 0.16, flameH) * (1.0 + 0.25 * bass + 0.1 * sin(t * 9.0) * treble);
  let beat = clamp((bass - bassAvg) * 2.5, 0.0, 1.0);
  let hot = clamp(0.6 * mids + 0.4 * bass + 0.4 * treble, 0.0, 1.0);
  let plume = max(p.y - wick.y - flameSize, 0.0);
  let wander = 0.5 * sin(p.y * 21.0 - t * 0.9 + 1.6 * sin(p.x * 13.0 + t * 0.31));
  var soot = 0.0;
  if (shown < 0.5 && p.y > WAX_TOP + 0.016) {
    let drift = vec2<f32>(wander * 0.0045 + breeze * 0.0016, 0.0036) * dimsF.y;
    soot = max(waxSoot(vec2<f32>(coord) - drift, dimsI) * 0.993 - 7e-4, 0.0);
    let tip = vec2<f32>(pw.x - breeze * 0.8 * flameSize, p.y - wick.y - flameSize * 0.98);
    soot = min(soot + exp(-dot(tip, tip) / 2.0e-4) * (0.05 * hot + 0.4 * beat), 1.0);
  }
  var shimmer = vec2<f32>(0.0);
  if (hot > 0.0 && p.y > wick.y) {
    let column = exp(-pow(pw.x / (0.035 + 0.22 * plume), 2.0)) * smoothstep(-0.02, 0.06, p.y - wick.y - flameSize) * exp(-plume * 2.2);
    let wobble = vec2<f32>(waxNoise(vec2<f32>(p.x * 42.0, p.y * 30.0 - t * 4.0)) - 0.5,
                           waxNoise(vec2<f32>(p.x * 42.0 + 9.0, p.y * 30.0 - t * 4.0)) - 0.5);
    shimmer = wobble * column * hot * 0.05;
  }

  // ── Shading.
  let bg = vec3<f32>(0.025, 0.012, 0.01) + vec3<f32>(0.06, 0.03, 0.012) * exp(-length(pw + shimmer - wick) * 2.0);
  var col = bg;
  // Bokeh of distant tree lights.
  let bUv = suv + shimmer / vec2<f32>(aspect, 1.0);
  let bc = floor(bUv * vec2<f32>(9.0, 6.0));
  let bh = waxHash(bc);
  let bp = fract(bUv * vec2<f32>(9.0, 6.0)) - 0.5;
  let bokeh = smoothstep(0.3, 0.2, length(bp * vec2<f32>(aspect * 6.0 / 9.0, 1.0))) * step(0.7, bh) * (0.5 + 0.5 * sin(t + bh * 30.0));
  col += mix(vec3<f32>(0.9, 0.2, 0.1), vec3<f32>(0.2, 0.8, 0.3), step(0.85, bh)) * bokeh * 0.08 * (1.0 - shown);

  var emissive = vec3<f32>(0.0);
  if (shown > 0.5) {
    // Fluted cylinder normal, nudged by wax thickness gradient.
    let cx = ps.x / WAX_HALF_W;
    let fl = cos(ps.x * 70.0) * 0.18;
    let hx = gradX * 30.0;
    let hy = gradY * 30.0;
    let nrm = normalize(vec3<f32>(cx * 0.9 + fl - hx, -hy, sqrt(max(1.0 - cx * cx, 0.05))));
    let lightDir = normalize(vec3<f32>(wick.x - ps.x, wick.y - ps.y, 0.6));
    let dif = max(dot(nrm, lightDir), 0.0);
    let wax = WAX_CREAM * (0.15 + 0.6 * dif) * (0.6 + 0.4 * waxFbm(ps * vec2<f32>(20.0, 6.0)));
    // Subsurface amber: glows near the top and through thin drips.
    let depthBelow = max(rimDist, 0.0);
    let breathe = 0.85 + 0.15 * sin(t * 1.3) + 0.3 * bass;
    let sss = WAX_AMBER * exp(-depthBelow * mix(9.0, 4.0, flameH)) * breathe * (1.0 + 2.5 * tempS)
            * (0.5 + 0.5 * (1.0 - abs(cx)));
    let dripGlow = WAX_AMBER * (hS * 14.0) * (0.3 + tempS) + WAX_CREAM * ridgeS * 2.0 * (0.3 + 0.6 * dif);
    let spec = pow(max(dot(nrm, normalize(lightDir + vec3<f32>(0.0, 0.0, 1.0))), 0.0), 40.0) * (hS * 30.0 + 0.1);
    col = wax;
    emissive = sss * 0.9 + dripGlow * 0.5 + vec3<f32>(1.0, 0.85, 0.6) * spec;
    // Melt pool on top: hot, glossy.
    let pool = rimBand * (0.5 + 0.5 * tempS);
    emissive += WAX_AMBER * pool * 1.5 * (1.0 + surge);

    // ── Idea 4: the tear itself, a glossy bead with a tapering tail, amber while it is hot.
    if (bead.w >= 0.0) {
      let body = smoothstep(1.0, 0.75, bead.z) * (1.0 - smoothstep(5.5, 8.5, bead.w));
      let bn = normalize(vec3<f32>(bead.x, min(bead.y, 0.0), sqrt(max(1.0 - bead.z * bead.z, 0.0)) + 0.15));
      let heat = exp(-bead.w * 0.45);
      let gloss = pow(max(dot(bn, normalize(lightDir + vec3<f32>(0.0, 0.0, 1.0))), 0.0), 50.0);
      // Light enters at the top of the bead and gathers in a crescent low on it.
      let gather = smoothstep(0.35, 0.95, bead.z) * smoothstep(0.2, -0.8, bead.y);
      col = mix(col, mix(WAX_CREAM * 0.55, WAX_AMBER * 0.45, heat) * (0.35 + 0.65 * max(dot(bn, lightDir), 0.0)), body * 0.8);
      emissive = emissive * (1.0 - 0.75 * body)
               + (WAX_AMBER * (0.25 + 1.5 * gather) * (0.35 + heat) + vec3<f32>(1.0, 0.9, 0.7) * gloss * 2.2) * body;
    }
  }

  // ── Flame: teardrop above the wick, bent by the breeze, dancing to audio.
  let fh = flameSize;
  let fy = (p.y - wick.y) / fh;
  let dance = (waxNoise(vec2<f32>(t * 3.0, 1.0)) - 0.5) * 0.3 * (1.0 + mids);
  let bend = (breeze * 0.8 + dance) * max(fy, 0.0) * max(fy, 0.0) * fh;
  let fx = (pw.x - bend) / (fh * 0.28);
  let fr = length(vec2<f32>(fx, (fy - 0.35) * 1.6)) - (1.0 - clamp(fy, 0.0, 1.0)) * 0.6;
  let flame = smoothstep(0.35, -0.2, fr) * step(-0.25, fy);
  let core = smoothstep(0.0, -0.4, fr + 0.1);
  let blue = exp(-pow((fy + 0.1) * 6.0, 2.0)) * exp(-fx * fx * 2.0) * 0.4;
  emissive += WAX_FLAME * flame * 3.0 + vec3<f32>(1.0, 0.95, 0.8) * core * 3.0 + vec3<f32>(0.2, 0.35, 1.0) * blue;
  // Halo.
  let glowD = length(pw + shimmer - wick - vec2<f32>(bend * 0.5, fh * 0.4));
  emissive += WAX_FLAME * exp(-glowD * 7.0) * 0.5 * (0.8 + 0.3 * bass) * mix(0.5, 1.2, flameH);
  // Wick.
  let wk = step(abs(pw.x), 0.004) * step(WAX_TOP - 0.005, p.y) * step(p.y, wick.y + 0.01 - 0.02 * curl);
  col = mix(col, vec3<f32>(0.02), wk);

  // ── Idea 2: the burnt braid curls out of the flame. It stays dark inside the flame's cool
  // base, and its tip glows, hotter while the draught feeds it.
  if (curl > 0.0 && abs(pw.x - 0.02) < 0.09 && abs(p.y - wick.y) < 0.08) {
    let a0 = vec2<f32>(0.0, WAX_TOP + 0.008);
    let a1 = vec2<f32>(0.002 * curl, wick.y + 0.02 + 0.012 * curl);
    let a2 = vec2<f32>(0.044 * curl, wick.y + 0.012 + 0.006 * curl);
    var dist = 1e3;
    var along = 0.0;
    var prevPt = a0;
    for (var k = 1; k <= 10; k++) {
      let s = f32(k) / 10.0;
      let pt = mix(mix(a0, a1, s), mix(a1, a2, s), s);
      let seg = pt - prevPt;
      let hh = clamp(dot(pw - prevPt, seg) / max(dot(seg, seg), 1e-9), 0.0, 1.0);
      let dd = length(pw - prevPt - seg * hh);
      if (dd < dist) {
        dist = dd;
        along = s - 0.1 + 0.1 * hh;
      }
      prevPt = pt;
    }
    let grow = smoothstep(0.0, 0.25, curl);
    let braid = 0.0036 + 0.0006 * sin(along * 60.0) + 0.0022 * smoothstep(0.8, 1.0, along) * curl;
    let cord = smoothstep(braid + 0.0012, braid - 0.0006, dist) * grow * step(waxRim(pw.x), p.y);
    col = mix(col, vec3<f32>(0.02, 0.014, 0.012), cord);
    emissive *= 1.0 - 0.93 * cord;
    // Char cracks open and close as the ember breathes.
    let char = 0.45 + 0.55 * waxNoise(vec2<f32>(along * 26.0, dist * 700.0 + t * 0.7));
    let live = smoothstep(0.45, 1.0, along) * ember;
    emissive += mix(vec3<f32>(0.95, 0.13, 0.015), vec3<f32>(1.0, 0.5, 0.12), clamp(live, 0.0, 1.0))
              * live * (3.2 * char * cord + 0.55 * exp(-dist / 0.007) * grow);
  }

  // ── Idea 1: the pool's meniscus. Level wax shows in the dips of the lip, climbs the wick on
  // its capillary length and stays pinned at the pillar's edge.
  if (fill > 0.0 && abs(ps.x) < WAX_HALF_W && abs(p.y - WAX_TOP) < 0.06) {
    let lip = waxRim(ps.x);
    let level = WAX_TOP + mix(-0.013, 0.009, fill);
    let pinned = mix(level, min(level, waxRim(WAX_HALF_W)), exp(-(WAX_HALF_W - abs(ps.x)) / 0.012));
    let surf = pinned + 0.026 * fill * exp(-abs(ps.x) / 0.013);
    let px = 1.0 / dimsF.y;
    let near = exp(-abs(ps.x) * 9.0);
    let wet = smoothstep(surf + px, surf - px, ps.y) * step(lip, ps.y) * smoothstep(0.0, 0.2, fill);
    // Light from the flame crosses the wax and comes out amber, paler where the film is thin.
    let thin = clamp((surf - ps.y) / 0.02, 0.0, 1.0);
    let clear = mix(vec3<f32>(1.0, 0.62, 0.24), vec3<f32>(0.85, 0.3, 0.06), thin);
    col = mix(col, clear * 0.25, wet * 0.8);
    emissive = emissive * (1.0 - 0.7 * wet) + clear * wet * (0.18 + 0.6 * near);
    let line = exp(-pow((ps.y - surf + 0.8 * px) / (0.0011 + 0.9 * px), 2.0)) * step(lip - 2.0 * px, surf) * smoothstep(0.0, 0.2, fill);
    emissive += vec3<f32>(1.0, 0.92, 0.74) * line * (0.7 + 2.6 * near);
  }

  // ── Soot wisps rising from the tip, bent downwind.
  let tipY = wick.y + fh;
  let rise = max(p.y - tipY, 0.0);
  let sx = pw.x + shimmer.x - bend - breeze * rise * 0.6 - 0.04 * sin(rise * 14.0 - t * 1.5);
  let wisp = exp(-sx * sx / (0.0004 + rise * 0.004)) * step(tipY, p.y) * exp(-rise * 4.0)
           * waxFbm(vec2<f32>(sx * 30.0, rise * 8.0 - t * 1.2));
  col = mix(col, vec3<f32>(0.18, 0.16, 0.15), clamp(wisp * 0.8, 0.0, 0.6));
  // Idea 3: the puffs, lit from below by the flame they came from.
  let sootLit = vec3<f32>(0.13, 0.115, 0.11) + WAX_FLAME * 0.32 * exp(-plume * 7.0);
  col = mix(col, sootLit, clamp(soot * 0.85, 0.0, 0.75));

  emissive = min(emissive, vec3<f32>(8.0));
  let outRgb = clamp(col + waxAces(emissive) * (vec3<f32>(1.0) - col * 0.5), vec3<f32>(0.0), vec3<f32>(1.0));
  let alpha = clamp(max(shown, max(flame, max(wisp * 0.6, soot * 0.7))) * 0.9 + 0.1 + dot(waxAces(emissive), vec3<f32>(0.2)), 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(outRgb, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(0.2 + 0.6 * shown + 0.2 * flame, 0.0, 1.0), 0.0, 0.0, 0.0));
  var stored = vec4<f32>(h, temp, speed + soot * (1.0 - onPillar), ridge);
  if (coord.y == 0 && coord.x == 0) {
    stored = vec4<f32>(curl, bow, bowVel, ember);
  } else if (coord.y == 0 && coord.x == 1) {
    stored = vec4<f32>(fill, bassAvg, 0.0, 0.0);
  }
  textureStore(dataTextureA, coord, stored);
}
