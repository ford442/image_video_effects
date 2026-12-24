// ═══════════════════════════════════════════════════════════════════
//  Candlelit Hearth Embers
//  Category: generative
//  Features: procedural, temporal, audio-reactive, mouse-driven, click-reactive, generated-depth
//  Complexity: High
//  Created: 2026-12-20
//  Upgraded: 2026-12-24
//  By: Claude Opus 5.5 (Christmas + Weeks on Fire shader day)
//  Ideas (2026-12-24): a charred coal bed under the logs whose low red
//         light rakes up the brick faces (bass, bellows, poke); resin pops
//         on audio onsets (a flash, a spit of curling sparks and a puff of
//         heat, each onset kept in A so it runs its course); a bellows
//         vortex pair shed by the held gust; a log poke (click near the
//         logs: they jolt, the coals flare and slow ember flakes lift off)
//  Ideas: a persistent 2D buoyant fluid (A → C): velocity, heat and smoke
//         advected semi-Lagrangian inside the firebox, so flames lick and
//         smoke curls and pools under the arch before it pours up the
//         throat; blackbody cooling of the rising heat (white-yellow at
//         the logs, orange, then dull red into smoke); sparks and
//         pine-needle streaks that rise on the draft and cool as they go;
//         firelight measured from the fire itself flickering over the
//         bricks, the mantel garland and the stockings
//  A packing: rg = velocity in screen aspect units per second (y down),
//             b = heat 0..3, a = smoke 0..3;
//             texel (0,0) = (last time, last pointer x, last pointer y,
//             -7 + 0.4 x bellows);
//             texels (1..3,0) = (resin pop time, strength, last level, -7)
// ═══════════════════════════════════════════════════════════════════
//
//  A Christmas fireplace at night: a brick arch under a mantel hung with
//  a pine garland, berries and two stockings. On the hearth, two logs
//  glow along their cracks. The fire is a small fluid simulation kept
//  from frame to frame: heat rises off the logs by buoyancy, swirls on
//  curl-noise turbulence, and cools as it climbs, through white-yellow,
//  orange and dull red to smoke. The smoke pools under the arch and
//  pours up the chimney throat. Sparks and burning pine needles ride the
//  draft up out of the flames, each one cooling to a dim red before it
//  winks out. The light on the room is measured from the fire's own heat,
//  so the bricks and the garland flicker with the flames.
//
//  Hold the pointer: an updraft gust that also drags the fire with the
//  pointer's motion, puffing like a bellows and brightening the coals.
//  Click near the logs to poke them. Click: a fresh shower of sparks thrown from the
//  click, and a puff of heat if it lands in the firebox.
//  Audio: bass stokes the draft and the heat, mids breathe the firelight,
//  treble crackles the needle sparks; a sudden bass or treble hit pops a
//  pocket of resin. All audio terms are bounded.
//
//  Sliders:
//    p1 Fire    how hot the logs burn
//    p2 Draft   buoyancy and turbulence of the flames
//    p3 Sparks  how many sparks and needles fly
//    p4 Smoke   smoke yield and how long it hangs
//
//  Orientation: generator stage, storage row 0 at the screen bottom, so
//  screen uv is (x, 1 - y) and the pointer acts at its own (x, y).
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const HE_SENTINEL = -7.0;
const HE_SPARKS = 40u;
const HE_SHOWER = 14u;
const HE_POPS = 3;
const HE_POP_LIFE = 1.3;
const HE_POKE_N = 16u;
const HE_COAL = vec3<f32>(1.0, 0.3, 0.08);
const HE_GOLD = vec3<f32>(1.0, 0.62, 0.22);
const HE_PINE = vec3<f32>(0.05, 0.16, 0.07);
const HE_BERRY = vec3<f32>(0.75, 0.04, 0.06);

struct HeCtx {
  dims: vec2<f32>,
  asp: vec2<f32>,
};

fn heLuma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn heAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn heHash(p: vec2<f32>) -> f32 {
  return fract(sin(dot(p, vec2<f32>(12.9898, 78.233))) * 43758.5453);
}

fn heNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  return mix(mix(heHash(i), heHash(i + vec2<f32>(1.0, 0.0)), w.x),
             mix(heHash(i + vec2<f32>(0.0, 1.0)), heHash(i + vec2<f32>(1.0, 1.0)), w.x), w.y);
}

// Divergence-free swirl from the gradient of a noise potential.
fn heCurl(p: vec2<f32>) -> vec2<f32> {
  let e = 0.05;
  let nx = heNoise(p + vec2<f32>(e, 0.0)) - heNoise(p - vec2<f32>(e, 0.0));
  let ny = heNoise(p + vec2<f32>(0.0, e)) - heNoise(p - vec2<f32>(0.0, e));
  return vec2<f32>(ny, -nx) / (2.0 * e);
}

fn heSdSeg(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>) -> f32 {
  let pa = p - a;
  let ba = b - a;
  let h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-8), 0.0, 1.0);
  return length(pa - ba * h);
}

// Firebox opening (screen y down, aspect x): 1 inside the arch, 0 in the
// brickwork; the chimney throat continues up above the arch's crown.
fn heFirebox(a: vec2<f32>, aspect: f32) -> f32 {
  let cx = 0.5 * aspect;
  let halfW = min(0.3 * aspect, 0.38);
  let dx = abs(a.x - cx);
  let side = 1.0 - smoothstep(halfW - 0.01, halfW, dx);
  let floorY = 1.0 - smoothstep(0.86, 0.87, a.y);
  // Arch: a half-ellipse crown above y = 0.42.
  let archY = 0.42 - 0.16 * sqrt(max(1.0 - (dx / halfW) * (dx / halfW), 0.0));
  let crown = smoothstep(archY - 0.01, archY, a.y);
  let throat = (1.0 - smoothstep(0.06, 0.075, dx)) * step(0.0, a.y);
  return clamp(max(side * crown, throat) * floorY, 0.0, 1.0);
}

// Row 0 texels 0..3 hold state, not fluid; the next one stands in.
fn heField(q: vec2<i32>) -> vec4<f32> {
  return textureLoad(dataTextureC, select(q, vec2<i32>(HE_POPS + 1, 0), q.y == 0 && q.x <= HE_POPS), 0);
}

// Last frame's field at an aspect-space point, bilinear over exact loads.
fn hePrev(a: vec2<f32>, c: HeCtx) -> vec4<f32> {
  let scr = a / c.asp;
  let px = vec2<f32>(scr.x, 1.0 - scr.y) * c.dims - 0.5;
  let i = floor(px);
  let f = px - i;
  let hi = vec2<i32>(c.dims) - vec2<i32>(1);
  let q00 = clamp(vec2<i32>(i), vec2<i32>(0), hi);
  let q11 = clamp(vec2<i32>(i) + vec2<i32>(1, 1), vec2<i32>(0), hi);
  let q10 = vec2<i32>(q11.x, q00.y);
  let q01 = vec2<i32>(q00.x, q11.y);
  let v = mix(mix(heField(q00), heField(q10), f.x), mix(heField(q01), heField(q11), f.x), f.y);
  return clamp(v, vec4<f32>(-2.0, -2.0, 0.0, 0.0), vec4<f32>(2.0, 2.0, 3.0, 3.0));
}

// Blackbody ramp for cooling gas: 0.25 dull red .. 2.5 white-yellow.
fn heBlackbody(h: f32) -> vec3<f32> {
  let x = clamp((h - 0.2) / 2.3, 0.0, 1.0);
  let c = vec3<f32>(smoothstep(0.0, 0.3, x), smoothstep(0.15, 0.75, x) * 0.8, smoothstep(0.55, 1.0, x) * 0.55);
  return c * (x * x * 2.6 + x * 0.6);
}

// Where resin pop number s (its start time) bursts: a point on the upper log.
fn hePopSite(born: f32, k: f32, cx: f32, logY: f32) -> vec2<f32> {
  let h = heHash(vec2<f32>(fract(born * 0.731) * 91.0, k + 2.5));
  return mix(vec2<f32>(cx - 0.15, logY + 0.018), vec2<f32>(cx + 0.1, logY - 0.004), h) - vec2<f32>(0.0, 0.026);
}

// Lumps of charred coal: x = brightness of the lump face, y = its id hash.
fn heLumps(p: vec2<f32>) -> vec2<f32> {
  let i = floor(p);
  let f = fract(p);
  var best = 8.0;
  var id = 0.0;
  for (var y = -1; y <= 1; y++) {
    for (var x = -1; x <= 1; x++) {
      let g = vec2<f32>(f32(x), f32(y));
      let h = heHash(i + g);
      let r = g + vec2<f32>(0.2 + 0.6 * h, 0.2 + 0.6 * heHash(i + g + 17.0)) - f;
      let d = dot(r, r);
      if (d < best) {
        best = d;
        id = h;
      }
    }
  }
  return vec2<f32>(1.0 - smoothstep(0.12, 0.5, best), id);
}

// One spark at age `age` (0..life): position in aspect space.
fn heSparkPos(base: vec2<f32>, seed: f32, age: f32, draft: f32, gust: vec2<f32>) -> vec2<f32> {
  let rise = (0.18 + 0.22 * heHash(vec2<f32>(seed, 2.0))) * (0.7 + 0.6 * draft);
  let wob = sin(age * (3.0 + 4.0 * heHash(vec2<f32>(seed, 5.0))) + seed * 7.0) * 0.03 * age;
  let drift = (heHash(vec2<f32>(seed, 9.0)) - 0.5) * 0.12 * age;
  return base + vec2<f32>(drift + wob, -rise * age - 0.04 * age * age) + gust * age * age;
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
  let scr = vec2<f32>(suv.x, 1.0 - suv.y);
  let aspect = dimsF.x / max(dimsF.y, 1.0);
  let asp = vec2<f32>(aspect, 1.0);
  let a = scr * asp;
  let pxH = 1.0 / max(dimsF.y, 1.0);
  let t = u.config.x;
  var ctx: HeCtx;
  ctx.dims = dimsF;
  ctx.asp = asp;

  let fireAmt = clamp(u.zoom_params.x, 0.0, 1.0);
  let draftAmt = clamp(u.zoom_params.y, 0.0, 1.0);
  let sparkAmt = clamp(u.zoom_params.z, 0.0, 1.0);
  let smokeAmt = clamp(u.zoom_params.w, 0.0, 1.0);
  let bass = clamp(plasmaBuffer[0].x, 0.0, 1.5);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 1.5);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.5);
  let mouse = clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0));
  let mouseA = mouse * asp;
  let down = u.zoom_config.w > 0.5;

  // ── Global state and time step.
  let st = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let inited = st.w < HE_SENTINEL + 0.5 && st.w > HE_SENTINEL - 0.5 && st.x <= t && st.x > t - 5.0;
  let dt = select(1.0 / 60.0, clamp(t - st.x, 0.0, 0.05), inited);
  let prevMouseA = select(mouseA, clamp(st.yz, vec2<f32>(0.0), vec2<f32>(1.0)) * asp, inited);

  let n = min(u32(u.config.y), 50u);
  let cx = 0.5 * aspect;
  let logY = 0.8;

  // Bellows: how long the pointer has been working the fire, eased in A.
  let blowOld = select(0.0, clamp((st.w - HE_SENTINEL) * 2.5, 0.0, 1.0), inited);
  var blow = mix(blowOld, select(0.0, 1.0, down), 1.0 - exp(-dt * select(2.5, 5.0, down)));
  blow = select(blow, 0.0, blow < 0.004);
  let wheeze = 0.5 + 0.5 * sin(t * 6.5);
  let puff = blow * wheeze * wheeze;

  // Resin pops: a jump in bass or treble bursts the first pocket that is
  // not still popping. Each keeps its own start time.
  let popLevel = clamp(max(treble, 0.8 * bass), 0.0, 1.5);
  var pops = array<vec4<f32>, 3>(vec4<f32>(-100.0, 0.0, 0.0, 0.0), vec4<f32>(-100.0, 0.0, 0.0, 0.0), vec4<f32>(-100.0, 0.0, 0.0, 0.0));
  var ready = inited;
  for (var k = 0; k < HE_POPS; k++) {
    let ps = textureLoad(dataTextureC, vec2<i32>(k + 1, 0), 0);
    let known = inited && abs(ps.w - HE_SENTINEL) < 0.1;
    if (known) {
      pops[k] = ps;
    }
    let hit = popLevel - ps.z;
    let busy = t - pops[k].x < HE_POP_LIFE;
    if (known && ready && !busy && hit > 0.14) {
      pops[k] = vec4<f32>(t, clamp(0.45 + hit, 0.0, 1.2), 0.0, 0.0);
      ready = false;
    }
    if (known && t - pops[k].x < 0.09) {
      ready = false;
    }
  }

  // Log poke: a click near the logs jolts them and stirs the coals.
  var jolt = vec2<f32>(0.0);
  var stir = 0.0;
  for (var k = 0u; k < 3u; k++) {
    if (k >= n) {
      break;
    }
    let rp = u.ripples[n - 1u - k];
    let age = t - rp.z;
    if (rp.z <= 0.0 || age < 0.0 || age > 3.6) {
      continue;
    }
    let o = rp.xy * asp;
    let far = heSdSeg(o, vec2<f32>(cx - 0.17, logY + 0.03), vec2<f32>(cx + 0.18, logY + 0.02));
    let touch = 1.0 - smoothstep(0.09, 0.15, far);
    let side = clamp((cx - o.x) / 0.15, -1.0, 1.0);
    jolt += touch * vec2<f32>(0.35 * side, -0.8) * 0.017 * exp(-age * 6.5) * sin(age * 34.0);
    stir += touch * exp(-age * 1.3) * smoothstep(0.0, 0.08, age);
  }
  let coal = clamp(0.95 * bass + 0.45 * blow + 0.55 * puff + stir, 0.0, 1.5);

  let box = heFirebox(a, aspect);
  let draft = (0.6 + 0.8 * draftAmt) * (1.0 + 0.7 * bass);

  // ── Fluid step: semi-Lagrangian backtrace along last frame's velocity.
  var vel = vec2<f32>(0.0);
  var heat = 0.0;
  var smoke = 0.0;
  if (inited) {
    let here = hePrev(a, ctx);
    let Q = a - here.xy * dt;
    let s = hePrev(Q, ctx);
    let e = 2.0 * pxH;
    let n1 = hePrev(Q + vec2<f32>(e, 0.0), ctx);
    let n2 = hePrev(Q - vec2<f32>(e, 0.0), ctx);
    let n3 = hePrev(Q + vec2<f32>(0.0, e), ctx);
    let n4 = hePrev(Q - vec2<f32>(0.0, e), ctx);
    let avg = (n1 + n2 + n3 + n4) * 0.25;
    // A little viscosity keeps the field smooth without a pressure solve.
    let mixed = mix(s, avg, 0.3);
    vel = mixed.xy;
    heat = mixed.z;
    smoke = mixed.w;
  }

  // Buoyancy (up is −y), curl turbulence and damping.
  vel.y -= dt * draft * 1.6 * heat;
  vel += dt * heCurl(a * 7.0 + vec2<f32>(0.0, t * 0.8)) * (0.25 + 0.55 * draftAmt) * (0.3 + heat);
  vel *= exp(-dt * 1.4);

  // Heat source: tongues of flame along the tops of the logs.
  let fx = (a.x - cx) / 0.2;
  let tongue = heNoise(vec2<f32>(a.x * 22.0, t * 2.4)) * heNoise(vec2<f32>(a.x * 9.0 - t * 0.7, 1.3));
  let srcBand = exp(-pow((a.y - (logY - 0.03)) / 0.025, 2.0)) * (1.0 - smoothstep(0.75, 1.0, abs(fx)));
  heat += dt * srcBand * (2.0 + 8.0 * tongue) * mix(0.6, 1.6, fireAmt) * (1.0 + 0.6 * bass);
  // Embers on the hearth floor keep a little heat in.
  heat += dt * 0.6 * exp(-pow((a.y - 0.84) / 0.012, 2.0)) * (1.0 - smoothstep(0.9, 1.1, abs(fx)));

  // Pointer: an updraft gust, dragging the fire with the pointer.
  if (down) {
    let md = heSdSeg(a, prevMouseA, mouseA);
    let g = exp(-md * md / 0.004);
    let mv = (mouseA - prevMouseA) / max(dt, 1e-3);
    vel += g * (clamp(mv, vec2<f32>(-3.0), vec2<f32>(3.0)) * 0.25 + vec2<f32>(0.0, -0.9)) * min(dt * 12.0, 1.0);
    heat += g * dt * 1.5 * box;
    // ── Idea 3: bellows swirl. Each puff sheds a vortex pair: up the middle,
    // curling out and back down both sides (a divergence-free dipole).
    let bv = (a - mouseA) / 0.075;
    let be = exp(-dot(bv, bv));
    let dipole = vec2<f32>(-2.0 * bv.x * bv.y, 2.0 * bv.x * bv.x - 1.0) * be;
    vel += dipole * puff * 0.95 * min(dt * 14.0, 1.0);
    heat += srcBand * dt * 4.5 * puff * exp(-abs(a.x - mouseA.x) / 0.12);
  }

  // ── Idea 2: resin pops. The burst puffs heat and a jet into the fluid.
  for (var k = 0; k < HE_POPS; k++) {
    let age = t - pops[k].x;
    if (age < 0.0 || age > 0.4) {
      continue;
    }
    let o = hePopSite(pops[k].x, f32(k), cx, logY);
    let d = a - o;
    let g = exp(-dot(d, d) / 0.0009) * exp(-age * 9.0) * pops[k].y;
    heat += dt * 26.0 * g * box;
    vel.y -= dt * 9.0 * g;
  }

  // Clicks inside the firebox: a puff of heat.
  for (var k = 0u; k < 4u; k++) {
    if (k >= n) {
      break;
    }
    let rp = u.ripples[n - 1u - k];
    let age = t - rp.z;
    if (rp.z <= 0.0 || age < 0.0 || age > 0.3) {
      continue;
    }
    let d = length(a - rp.xy * asp);
    heat += dt * 10.0 * exp(-d * d / 0.002) * exp(-age * 8.0) * box;
  }

  // Blackbody cooling: heat sheds as it rises, and the lost heat is smoke.
  let cool = 1.0 - exp(-dt * mix(1.6, 1.1, fireAmt));
  let shed = heat * cool;
  heat -= shed;
  smoke = smoke * exp(-dt * mix(0.9, 0.18, smokeAmt)) + shed * mix(0.15, 0.6, smokeAmt);

  // Walls: nothing moves or burns in the brickwork; smoke clings a moment.
  vel *= box;
  heat *= box;
  smoke *= mix(0.9, 1.0, box);
  vel = clamp(vel, vec2<f32>(-1.8), vec2<f32>(1.8));
  heat = clamp(heat, 0.0, 3.0);
  smoke = clamp(smoke, 0.0, 3.0);

  // ═════════════ Display ═════════════
  // Firelight: measured from last frame's heat just above the logs.
  var fireMeasure = 0.0;
  for (var j = 0; j < 3; j++) {
    fireMeasure += hePrev(vec2<f32>(cx + (f32(j) - 1.0) * 0.08, logY - 0.08), ctx).z;
  }
  let firelight = clamp(fireMeasure / 3.0, 0.0, 2.0) * (0.85 + 0.15 * mids) + 0.15;
  let fireC = vec2<f32>(cx, logY - 0.08);
  let fd = length(a - fireC);
  // ── Idea 1: coal bed. Low red light from the charred bed under the logs.
  let bedD = heSdSeg(a, vec2<f32>(cx - 0.18, 0.86), vec2<f32>(cx + 0.18, 0.86));
  let coalFall = HE_COAL * coal * (0.33 / (bedD * bedD * 11.0 + 0.3));
  var lightFall = firelight * HE_GOLD * (0.6 / (fd * fd * 5.0 + 0.25)) + vec3<f32>(0.03, 0.035, 0.06);
  if (coal > 0.0) {
    lightFall += coalFall;
  }

  // Wall and bricks around the arch.
  let br = vec2<f32>(a.x * 14.0 + 0.5 * floor(a.y * 28.0), a.y * 28.0);
  let mortar = min(abs(fract(br.x) - 0.5) * 1.0, abs(fract(br.y) - 0.5));
  let brickTone = vec3<f32>(0.32, 0.12, 0.08) * (0.65 + 0.5 * heHash(floor(br)));
  var col = mix(vec3<f32>(0.05, 0.045, 0.045), brickTone, smoothstep(0.03, 0.07, mortar)) * lightFall;
  // The bounce comes from below, so it catches each brick's lower edge and
  // the edge that faces the opening.
  if (coal > 0.0) {
    let bf = fract(br) - 0.5;
    let lowEdge = smoothstep(0.12, 0.42, bf.y) * step(a.y, 0.86) + smoothstep(0.12, 0.42, -bf.y) * step(0.86, a.y);
    let inEdge = smoothstep(0.2, 0.44, bf.x * sign(cx - a.x));
    col += brickTone * coalFall * smoothstep(0.03, 0.07, mortar) * (1.9 * lowEdge + 1.1 * inEdge);
  }
  // Inside the firebox: soot-black back wall.
  // The throat above the mantel carries the fluid but is behind the wall.
  let shown = smoothstep(0.235, 0.245, a.y);
  let inner = smoothstep(0.0, 0.5, box) * shown;
  col = mix(col, vec3<f32>(0.04, 0.025, 0.02) * lightFall * 1.4, inner);
  var cov = 1.0;
  var depth = mix(0.35, 0.1, inner);

  // Mantel shelf, pine garland, berries, stockings.
  let shelfY = 0.2;
  let shelf = (1.0 - smoothstep(0.0, pxH * 1.5, abs(a.y - shelfY) - 0.018)) * (1.0 - smoothstep(0.42 * aspect, 0.42 * aspect + pxH, abs(a.x - cx)));
  col = mix(col, vec3<f32>(0.16, 0.09, 0.05) * (0.4 + lightFall * 0.9), shelf);
  // Garland swags: three drops between the nails.
  let swS = cos((a.x - cx) / (0.8 * aspect) * 3.14159 * 3.0);
  let garlY = shelfY + 0.024 + 0.022 * (1.0 - swS * swS);
  let needles = heNoise(vec2<f32>(a.x * 160.0, a.y * 60.0)) * heNoise(vec2<f32>(a.x * 40.0, a.y * 90.0));
  let garl = (1.0 - smoothstep(0.016, 0.026 + 0.01 * needles, abs(a.y - garlY))) * (1.0 - smoothstep(0.4 * aspect, 0.42 * aspect, abs(a.x - cx)));
  col = mix(col, HE_PINE * (0.6 + 1.2 * needles) * (0.5 + 1.2 * lightFall), garl);
  let bc = floor(vec2<f32>(a.x * 55.0, 0.0));
  let bp = vec2<f32>((bc.x + 0.5) / 55.0, garlY + (heHash(bc) - 0.5) * 0.02);
  let berry = step(0.62, heHash(bc + 4.0)) * (1.0 - smoothstep(0.005, 0.005 + pxH, length(a - bp))) * garl;
  col = mix(col, HE_BERRY * (0.4 + 1.5 * lightFall), berry);
  for (var s = -1; s <= 1; s += 2) {
    let sx = cx + f32(s) * 0.25 * min(aspect, 1.3);
    let q = a - vec2<f32>(sx, shelfY + 0.035);
    let leg = abs(q.x) - 0.028;
    let legD = max(leg, max(-q.y, q.y - 0.11));
    let foot = length((q - vec2<f32>(f32(s) * -0.02, 0.12)) / vec2<f32>(0.05, 0.028)) - 1.0;
    let sock = min(legD, foot * 0.028);
    let cuff = step(q.y, 0.025) * step(legD, 0.0);
    let m = 1.0 - smoothstep(0.0, pxH * 1.5, sock);
    let stripe = step(0.5, fract(q.y * 28.0));
    let sockCol = mix(vec3<f32>(0.55, 0.05, 0.06), vec3<f32>(0.08, 0.3, 0.1), stripe * 0.4);
    col = mix(col, mix(sockCol, vec3<f32>(0.85, 0.82, 0.78), cuff) * (0.25 + 0.9 * lightFall), m);
    depth = mix(depth, 0.65, m);
  }

  // Logs with glowing cracks.
  var emissive = vec3<f32>(0.0);
  let la = a - jolt;
  let logA = heSdSeg(la, vec2<f32>(cx - 0.17, logY + 0.02), vec2<f32>(cx + 0.12, logY - 0.005)) - 0.028;
  let logB = heSdSeg(la, vec2<f32>(cx - 0.1, logY + 0.045), vec2<f32>(cx + 0.19, logY + 0.03)) - 0.024;
  let logD = min(logA, logB);
  let logM = 1.0 - smoothstep(0.0, pxH * 1.5, logD);
  let bark = heNoise(vec2<f32>(la.x * 90.0, la.y * 30.0));
  col = mix(col, vec3<f32>(0.06, 0.035, 0.02) * (0.6 + 0.6 * bark) * (0.4 + lightFall), logM);
  let ridge = 1.0 - abs(heNoise(vec2<f32>(la.x * 45.0, la.y * 45.0) + vec2<f32>(t * 0.15, 0.0)) * 2.0 - 1.0);
  let crackGlow = smoothstep(0.86, 0.97, ridge)
                * (0.6 + 0.4 * sin(t * 2.0 + a.x * 40.0)) * logM * smoothstep(-0.02, 0.0, -logD);
  emissive += heBlackbody(1.0 + 1.2 * fireAmt + 0.5 * bass) * crackGlow * 1.2;
  depth = mix(depth, 0.55, logM);
  if (coal > 0.0) {
    let sag = 0.848 + 0.006 * heNoise(vec2<f32>(a.x * 30.0, 4.0));
    let bedM = smoothstep(sag - 0.02, sag - 0.006, a.y) * (1.0 - smoothstep(0.864, 0.869, a.y)) * (1.0 - smoothstep(0.17, 0.215, abs(a.x - cx)));
    let lump = heLumps(vec2<f32>(a.x * 62.0, a.y * 78.0));
    let breath = 0.55 + 0.45 * heNoise(vec2<f32>(lump.y * 37.0, t * 1.1));
    let ember = heBlackbody(0.55 + coal * breath * (0.6 + 0.8 * lump.y));
    col = mix(col, vec3<f32>(0.035, 0.028, 0.026), bedM * (1.0 - logM) * min(coal * 2.0, 1.0) * 0.8);
    emissive += ember * bedM * (0.25 + 1.5 * lump.x) * min(coal, 1.0) * (1.0 - 0.8 * logM);
    // Charred undersides of the logs catch it too.
    let under = logM * exp(-max(0.866 - a.y, 0.0) / 0.02);
    emissive += HE_COAL * under * coal * (0.12 + 0.3 * bark);
  }

  // Fire and smoke from the field.
  let flame = heBlackbody(heat) * 1.4;
  emissive += flame * (1.0 - logM * 0.7) * shown;
  let smokeD = clamp(smoke * 0.45, 0.0, 0.8);
  let smokeCol = vec3<f32>(0.26, 0.23, 0.21) * (0.5 + 0.8 * lightFall);
  col = mix(col, smokeCol, smokeD * (1.0 - logM) * shown);
  emissive *= (1.0 - smokeD * 0.5);

  // ── Sparks and pine needles riding the draft.
  // Held pointer: the updraft gust lifts the sparks too.
  let gust = select(vec2<f32>(0.0), vec2<f32>((mouseA.x - cx) * 0.2, -0.15), down);
  let sparkN = u32(round(mix(8.0, f32(HE_SPARKS), sparkAmt)));
  for (var i = 0u; i < HE_SPARKS; i++) {
    if (i >= sparkN) {
      break;
    }
    let seed = f32(i) * 1.618 + 0.37;
    let life = 1.6 + 1.6 * heHash(vec2<f32>(seed, 1.0));
    let cyc = t / life + heHash(vec2<f32>(seed, 3.0));
    let gen = floor(cyc);
    let age = fract(cyc) * life;
    let base = vec2<f32>(cx + (heHash(vec2<f32>(seed, gen)) - 0.5) * 0.3, logY - 0.03);
    let isNeedle = heHash(vec2<f32>(seed, gen + 0.5)) < 0.3;
    let p0 = heSparkPos(base, seed + gen * 0.1, age, draft, gust);
    let p1 = heSparkPos(base, seed + gen * 0.1, max(age - select(0.035, 0.09, isNeedle), 0.0), draft, gust);
    let d = heSdSeg(a, p0, p1);
    let temp = 2.6 - age / life * 2.3;
    let w = select(0.0022, 0.0016, isNeedle);
    let core = exp(-d * d / (w * w));
    var c = heBlackbody(temp) * core * (1.0 - smoothstep(0.85, 1.0, age / life));
    if (isNeedle) {
      // Burning needles crackle: brief bright flashes, golden-green.
      let crackle = 0.6 + 1.4 * step(0.7, heNoise(vec2<f32>(seed * 13.0, t * 20.0))) * (0.5 + 0.7 * treble);
      c = c * crackle + vec3<f32>(0.5, 0.55, 0.1) * core * crackle * 0.3 * (1.0 - age / life);
    }
    emissive += c * 1.6;
  }

  // Resin pops: a flash at the pocket and a spit of sparks that curl as the
  // resin on them burns off unevenly.
  for (var k = 0; k < HE_POPS; k++) {
    let age = t - pops[k].x;
    if (age < 0.0 || age > HE_POP_LIFE) {
      continue;
    }
    let born = fract(pops[k].x * 0.377) * 53.0;
    let o = hePopSite(pops[k].x, f32(k), cx, logY);
    let rel = a - o;
    let r2 = dot(rel, rel);
    if (r2 > 0.4) {
      continue;
    }
    let star = exp(-r2 / 0.00035) + 0.5 * exp(-abs(rel.x) / 0.0022) * exp(-abs(rel.y) / 0.03) + 0.4 * exp(-abs(rel.y) / 0.0018) * exp(-abs(rel.x) / 0.035);
    emissive += vec3<f32>(1.0, 0.82, 0.5) * star * exp(-age * 13.0) * 4.0 * pops[k].y;
    for (var j = 0; j < 9; j++) {
      let h = heHash(vec2<f32>(f32(j) * 2.3, born));
      let h2 = heHash(vec2<f32>(born, f32(j) * 1.9 + 4.0));
      let ang = -1.5708 + (h - 0.5) * 2.7;
      let v0 = vec2<f32>(cos(ang), sin(ang)) * (0.4 + 0.9 * h2) * (0.6 + 0.5 * pops[k].y);
      let life = 0.55 + 0.7 * h2;
      if (age > life) {
        continue;
      }
      let spin = 11.0 + 9.0 * h;
      let ab = max(age - 0.035, 0.0);
      let side = vec2<f32>(-v0.y, v0.x);
      let pA = o + v0 * (1.0 - exp(-2.6 * age)) / 2.6 + side * 0.045 * age * sin(age * spin) + vec2<f32>(0.0, 0.2 * age * age);
      let pB = o + v0 * (1.0 - exp(-2.6 * ab)) / 2.6 + side * 0.045 * ab * sin(ab * spin) + vec2<f32>(0.0, 0.2 * ab * ab);
      let d = heSdSeg(a, pB, pA);
      emissive += heBlackbody(2.9 - 2.3 * age / life) * exp(-d * d / 0.0000055) * 2.2 * (1.0 - smoothstep(0.8 * life, life, age));
    }
  }

  // ── Idea 4: log poke. Ember flakes lift off the bed where the poker went
  // in, tumble, ride the draft and dim; slower than the thrown sparks.
  for (var k = 0u; k < 2u; k++) {
    if (k >= n) {
      break;
    }
    let rp = u.ripples[n - 1u - k];
    let age = t - rp.z;
    if (rp.z <= 0.0 || age < 0.0 || age > 3.6) {
      continue;
    }
    let o = rp.xy * asp;
    let far = heSdSeg(o, vec2<f32>(cx - 0.17, logY + 0.03), vec2<f32>(cx + 0.18, logY + 0.02));
    let touch = 1.0 - smoothstep(0.09, 0.15, far);
    if (touch <= 0.0 || a.y > logY + 0.08) {
      continue;
    }
    for (var j = 0u; j < HE_POKE_N; j++) {
      let fj = f32(j);
      let h = heHash(vec2<f32>(fj * 1.31, fract(rp.z * 0.53) * 41.0));
      let h2 = heHash(vec2<f32>(fj * 3.7 + 1.0, fract(rp.z * 0.29) * 67.0));
      let e = age - 0.28 * h;
      let life = 1.6 + 1.6 * h2;
      if (e < 0.0 || e > life) {
        continue;
      }
      let bx = clamp(o.x, cx - 0.16, cx + 0.16) + (h2 - 0.5) * 0.17;
      let up = (0.09 + 0.13 * h) * (0.7 + 0.6 * draftAmt) * e * (1.0 + 0.35 * e);
      let sway = 0.022 * sin(e * (2.0 + 2.5 * h2) + h * 6.3) * min(e, 1.5);
      let c = a - vec2<f32>(bx + sway + (cx - bx) * 0.12 * e, logY - 0.01 - up);
      let ca = cos(e * (3.0 + 4.0 * h) + h2 * 6.3);
      let sa = sin(e * (3.0 + 4.0 * h) + h2 * 6.3);
      let q = vec2<f32>(c.x * ca + c.y * sa, c.y * ca - c.x * sa) / vec2<f32>(0.0036, 0.0036 * (0.3 + 0.7 * abs(ca)));
      let flick = 0.7 + 0.5 * sin(e * 13.0 + fj * 2.0);
      emissive += heBlackbody(2.3 - 1.9 * e / life) * exp(-dot(q, q)) * touch * flick * 2.0 * (1.0 - smoothstep(0.75 * life, life, e));
    }
  }

  // Click spark showers: thrown up and out, falling, cooling.
  for (var k = 0u; k < 3u; k++) {
    if (k >= n) {
      break;
    }
    let rp = u.ripples[n - 1u - k];
    let age = t - rp.z;
    if (rp.z <= 0.0 || age < 0.0 || age > 2.2) {
      continue;
    }
    let o = rp.xy * asp;
    for (var j = 0u; j < HE_SHOWER; j++) {
      let hj = heHash(vec2<f32>(f32(j) * 3.1, rp.z));
      let ang = -1.5708 + (hj - 0.5) * 2.4;
      let speed = 0.35 + 0.45 * heHash(vec2<f32>(f32(j), rp.z + 1.0));
      let v0 = vec2<f32>(cos(ang), sin(ang)) * speed;
      let g = vec2<f32>(0.0, 0.55);
      let pA = o + v0 * age + 0.5 * g * age * age;
      let ab = max(age - 0.04, 0.0);
      let pB = o + v0 * ab + 0.5 * g * ab * ab;
      let d = heSdSeg(a, pA, pB);
      let temp = 2.8 - age * 1.2;
      emissive += heBlackbody(temp) * exp(-d * d / 0.000006) * 1.8 * (1.0 - smoothstep(1.8, 2.2, age));
    }
  }

  emissive = clamp(emissive, vec3<f32>(0.0), vec3<f32>(10.0));
  let light = heAces(emissive);
  let baseC = clamp(col, vec3<f32>(0.0), vec3<f32>(1.0));
  let outRgb = baseC + light * (vec3<f32>(1.0) - baseC);
  let alpha = clamp(max(cov * 0.9, heLuma(light)), 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(outRgb, alpha));
  depth = mix(depth, 0.4, clamp(heLuma(flame) * 0.5, 0.0, 1.0));
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(depth, 0.0, 1.0), 0.0, 0.0, 0.0));

  var stored = vec4<f32>(vel, heat, smoke);
  if (coord.x == 0 && coord.y == 0) {
    stored = vec4<f32>(t, mouse, HE_SENTINEL + 0.4 * blow);
  } else if (coord.y == 0 && coord.x <= HE_POPS) {
    stored = vec4<f32>(pops[coord.x - 1].xy, popLevel, HE_SENTINEL);
  }
  textureStore(dataTextureA, coord, stored);
}
