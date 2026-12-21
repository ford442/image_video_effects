// ═══════════════════════════════════════════════════════════════════
//  WoF Stage Haze Fluid — project + render
//  Category: generative
//  Features: audio-reactive, mouse-driven, multi-pass, simulation, upgraded-rgba
//  Created: 2026-12-13
//  Ideas: stable-fluids stage haze (advect → Jacobi ×12 → project);
//         laser fan that is only visible where it cuts through the haze;
//         drop blast that throws the haze outward and flares the beams;
//         face guard keeps haze and beams off a face
//  Upgraded: 2026-12-21
//  Ideas (2nd pass): vorticity-confinement wisps that scatter the beams
//         harder (curl from the projection neighbours); click vortex-ring
//         jet (advect); haze slides round the cast with a rim where it
//         piles up (source bound); drop haze-machine surge with nozzle flare
//  A packing: raw (projected velocity px/frame xy, haze density, pressure)
// ═══════════════════════════════════════════════════════════════════
//  Subtracts the pressure gradient (the projection), stores the state, and
//  shades haze plus lasers over the picture or, with none bound, a dark
//  stage with a truss. Face Radius (zoom_params.w, default 0 = off) places
//  a face guard at (0.5, 0.3); hold the pointer to move it.

#include "_prelude.wgsl"
#include "_wof.wgsl"

fn loadS(p: vec2<i32>, maxC: vec2<i32>) -> vec4<f32> {
  return textureLoad(dataTextureC, clamp(p, vec2<i32>(0), maxC), 0);
}

// Same obstacle as the advect pass (near depth, else very dark shapes).
fn castSolid(uv: vec2<f32>, useDepth: bool) -> f32 {
  // Source bound means image rows (y down); the floor band, where the
  // hazers sit, is never a wall.
  let aboveFloor = smoothstep(0.1, 0.22, 1.0 - uv.y);
  if (useDepth) {
    return smoothstep(0.74, 0.84, textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r) * aboveFloor;
  }
  let l = dot(textureSampleLevel(readTexture, u_sampler, uv, 0.0).rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
  return smoothstep(0.1, 0.05, l) * aboveFloor;
}

fn luma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// y = 1 at the top.
fn stage(up: vec2<f32>, t: f32) -> vec3<f32> {
  var col = mix(vec3<f32>(0.01, 0.01, 0.02), vec3<f32>(0.03, 0.02, 0.05), up.y);
  let floorM = smoothstep(0.2, 0.18, up.y);
  col = mix(col, vec3<f32>(0.05, 0.035, 0.03) * (0.6 + 0.4 * smoothstep(0.0, 0.2, up.y)), floorM);
  // Truss across the top: two chords and a zigzag web.
  let chord = smoothstep(0.004, 0.0, abs(up.y - 0.93)) + smoothstep(0.004, 0.0, abs(up.y - 0.88));
  let zz = abs(fract(up.x * 18.0) - 0.5) * 2.0;
  let web = smoothstep(0.006, 0.0, abs(up.y - (0.88 + 0.05 * zz))) * step(0.88, up.y) * step(up.y, 0.93);
  col += vec3<f32>(0.12, 0.12, 0.14) * min(chord + web, 1.0);
  // Par cans along the truss.
  let can = smoothstep(0.012, 0.006, length(vec2<f32>((fract(up.x * 6.0) - 0.5) / 6.0, up.y - 0.86)));
  col += vec3<f32>(0.9, 0.5, 0.2) * can * (0.4 + 0.2 * sin(t * 1.3));
  return col;
}

fn segDist(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>) -> vec2<f32> {
  let pa = p - a;
  let ba = b - a;
  let h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
  return vec2<f32>(length(pa - ba * h), h);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  let dimsI = vec2<i32>(dims);
  let coord = vec2<i32>(gid.xy);
  if (any(coord >= dimsI)) { return; }
  let res = vec2<f32>(dims);
  let maxC = dimsI - vec2<i32>(1);
  let suv = (vec2<f32>(coord) + 0.5) / res;
  let t = u.config.x;

  let hazeAmt = u.zoom_params.x;
  let laserAmt = u.zoom_params.y;
  let decay = u.zoom_params.z;
  let faceRadius = u.zoom_params.w;
  let bass = plasmaBuffer[0].x;
  let treble = plasmaBuffer[0].z;

  var srcSum = 0.0;
  for (var i = 0; i < 5; i++) {
    let o = vec2<f32>(0.2 + 0.15 * f32(i), 0.3 + 0.1 * f32(i));
    srcSum += dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0));
  }
  let hasSource = srcSum > 0.02;
  let up = vec2<f32>(suv.x, select(suv.y, 1.0 - suv.y, hasSource));

  // ── Projection: subtract the pressure gradient ────────────────────
  let c = loadS(coord, maxC);
  let nl = loadS(coord - vec2<i32>(1, 0), maxC);
  let nr = loadS(coord + vec2<i32>(1, 0), maxC);
  let nd = loadS(coord - vec2<i32>(0, 1), maxC);
  let nu = loadS(coord + vec2<i32>(0, 1), maxC);
  let pl = nl.w;
  let pr = nr.w;
  let pd = nd.w;
  let pu = nu.w;
  let vel = c.xy - 0.5 * vec2<f32>(pr - pl, pu - pd);
  // Idea 5 (render side): curl over ±2 px. Curling filaments, which the
  // advect pass's vorticity confinement keeps alive, scatter more of a beam
  // than smooth haze does.
  let fl = loadS(coord - vec2<i32>(2, 0), maxC);
  let fr = loadS(coord + vec2<i32>(2, 0), maxC);
  let fd = loadS(coord - vec2<i32>(0, 2), maxC);
  let fu = loadS(coord + vec2<i32>(0, 2), maxC);
  let curl = 0.25 * ((fr.y - fl.y) - (fu.x - fd.x)) + 0.25 * ((nr.y - nl.y) - (nu.x - nd.x));
  // Pressure is relaxed toward 0 so the warm start cannot drift.
  textureStore(dataTextureA, coord, vec4<f32>(vel, c.z, c.w * 0.98));

  let dens = clamp(c.z, 0.0, 3.0);
  let hz = 1.0 - exp(-dens * 1.6);
  let kS = res.y / 360.0;
  let wisp = smoothstep(0.04, 0.2, abs(curl) / kS) * hz;

  // Drop, recomputed statelessly (same formula as the advect pass).
  let decayT = mix(0.2, 1.8, decay);
  let env = dropAmount(t, 0.03, decayT, smoothstep(0.5, 0.9, bass));
  let seg = segmentPhase(t, SEGMENT_10S, 0.0);
  let fire = segmentDrop(seg, 0.72, SEGMENT_10S, 0.04, decayT);
  let blast = max(env, fire);
  let build = segmentBuild(seg, 0.72);

  // ── Laser fan: visible only where it cuts through haze ──────────────
  let aspect = res.x / res.y;
  let pA = vec2<f32>(up.x * aspect, up.y);
  let fixture = vec2<f32>(0.5 * aspect, 0.86);
  var beams = vec3<f32>(0.0);
  for (var b = 0; b < 6; b++) {
    let fb = f32(b);
    let spread = mix(0.55, 0.95, blast);
    let ang = -1.5708 + (fb / 5.0 - 0.5) * 2.0 * spread + 0.25 * sin(t * (0.35 + 0.07 * fb) + fb * 1.9);
    let dir = vec2<f32>(cos(ang), sin(ang));
    let sd = segDist(pA, fixture, fixture + dir * 2.0);
    let w = (0.0018 + 0.0012 * blast) * (1.0 + sd.y * 3.0);
    let core = exp(-sd.x * sd.x / (w * w));
    let sheath = exp(-sd.x / (w * 5.0)) * 0.35;
    let hueSel = b % 3;
    var colB = vec3<f32>(0.15, 1.6, 0.3);
    if (hueSel == 1) { colB = vec3<f32>(0.2, 0.9, 1.6); }
    if (hueSel == 2) { colB = vec3<f32>(1.5, 0.2, 1.1); }
    // A thin floor of visibility so a beam never vanishes entirely.
    let vis = 0.04 + 1.8 * hz * (1.0 + 1.3 * wisp);
    beams += colB * (core + sheath) * vis * (0.7 + 0.5 * build + 1.4 * blast);
  }
  beams *= laserAmt * (1.0 + treble * 0.3);

  var faceC = vec2<f32>(0.5, 0.3);
  if (u.zoom_config.w > 0.5) { faceC = u.zoom_config.yz; }
  let guardUv = vec2<f32>(up.x, 1.0 - up.y);
  let faceR = faceRadius * 0.4;
  let guard = faceGuardMask(guardUv, FaceGuard(faceC, vec2<f32>(faceR, faceR * 1.3), 0.035));

  var base: vec3<f32>;
  if (hasSource) {
    base = textureSampleLevel(readTexture, u_sampler, suv, 0.0).rgb;
  } else {
    base = stage(up, t);
  }
  // Haze: scatters a cool stage wash and veils what is behind it.
  let hazeCol = vec3<f32>(0.22, 0.24, 0.3) * (0.6 + 0.4 * up.y) + vec3<f32>(0.25, 0.1, 0.2) * blast;
  let veil = hz * hazeAmt * 0.7 * guard;
  var col = mix(base, hazeCol, veil) + hazeCol * veil * 0.3;

  // Idea 7 (render side): where the haze slides round the cast it piles up
  // against the outline; a soft rim of lit haze traces it (source bound).
  var castRim = 0.0;
  if (hasSource) {
    var dMin = 1.0;
    var dMax = 0.0;
    for (var i = 0; i < 5; i++) {
      let o = vec2<f32>(0.2 + 0.15 * f32(i), 0.3 + 0.1 * f32(i));
      let dz = textureSampleLevel(readDepthTexture, non_filtering_sampler, o, 0.0).r;
      dMin = min(dMin, dz);
      dMax = max(dMax, dz);
    }
    let useDepth = dMax - dMin > 0.08;
    let e = 3.0 / res;
    let gS = vec2<f32>(castSolid(suv + vec2<f32>(e.x, 0.0), useDepth) - castSolid(suv - vec2<f32>(e.x, 0.0), useDepth),
                       castSolid(suv + vec2<f32>(0.0, e.y), useDepth) - castSolid(suv - vec2<f32>(0.0, e.y), useDepth));
    castRim = clamp(length(gS), 0.0, 1.0) * (1.0 - castSolid(suv, useDepth)) * hz;
  }
  col += (hazeCol * 1.6 + vec3<f32>(0.1, 0.25, 0.35)) * castRim * hazeAmt * guard;

  // Idea 8 (render side): the hazer nozzles flare as they surge on the drop.
  var nozzle = 0.0;
  for (var h = 0; h < 2; h++) {
    let nz = vec2<f32>((0.5 + select(-1.0, 1.0, h == 1) * 0.38) * aspect, 0.06);
    let dn = length(pA - nz);
    nozzle += exp(-dn * dn / 0.0012);
  }
  col += vec3<f32>(1.0, 0.62, 0.38) * nozzle * blast * (0.3 + hazeAmt) * 1.2 * guard;

  col += clamp(beams, vec3<f32>(0.0), vec3<f32>(8.0)) * guard;
  col = clamp(col, vec3<f32>(0.0), vec3<f32>(10.0));

  let outRgb = acesToneMap(col);
  let alpha = select(1.0, clamp(max(luma(base), max(veil, luma(beams) * guard)), 0.0, 1.0), hasSource);
  textureStore(writeTexture, coord, vec4<f32>(outRgb, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(mix(0.8, 0.4, hz), 0.0, 0.0, 0.0));
}
