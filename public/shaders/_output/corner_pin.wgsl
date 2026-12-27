// ═══════════════════════════════════════════════════════════════════
//  _output/corner_pin.wgsl — stage output present pass (Part A/B of the
//  "leave the tab" plan). One full-screen triangle per output canvas
//  (vs/fs), or, when the output has a warped mesh, the surface as a triangle
//  mesh built on the CPU (vs_mesh/fs_mesh, src/output/meshWarp.ts). Both end
//  in shade():
//
//    output pixel → inverse corner pin → surface UV (0..1 in the pinned quad)
//      → crop rectangle → program UV → generative Y flip → program texture
//
//  then gain, the edge-blend weight (linear light, measured in surface UV),
//  the sRGB encode and the display trim (gamma, black level).
//  Calibration test patterns are drawn here, in program UV, so they warp
//  with the pin like the picture does, and two outputs with overlapping
//  crops draw the same line at the same spot. Never a catalog shader;
//  bundled by src/renderer/webgpu/outputs.ts. Layout: src/output/outputConfig.ts.
// ═══════════════════════════════════════════════════════════════════

struct OutputParams {
  // Rows of the inverse homography (output UV → surface UV); .w unused.
  h0: vec4<f32>,
  h1: vec4<f32>,
  h2: vec4<f32>,
  // gain, gamma, black level, flipY (1 = the program is Y-up / generative)
  colour: vec4<f32>,
  // pattern id (0 none, 1 grid, 2 crosshatch, 3 bars, 4 white, 5 align, 6 black, 7 blend, 8 corners),
  // outline, width px, height px
  misc: vec4<f32>,
  // crop origin x, y, size w, h in program UV (0,0,1,1 = the whole program)
  crop: vec4<f32>,
  // edge-blend ramp widths: left, right, top, bottom, in surface UV (0 = hard edge)
  ramps: vec4<f32>,
  // ramp curve, weight exponent (2.2 / projector gamma), black lift (linear), unused
  shape: vec4<f32>,
  // calibration dot: surface u, v, show (0/1), unused
  marker: vec4<f32>,
};

@group(0) @binding(0) var src: texture_2d<f32>;
@group(0) @binding(1) var<uniform> op: OutputParams;

struct VSOut {
  @builtin(position) pos: vec4<f32>,
};

@vertex
fn vs(@builtin(vertex_index) idx: u32) -> VSOut {
  var p = array<vec2<f32>, 3>(vec2<f32>(-1.0, -1.0), vec2<f32>(3.0, -1.0), vec2<f32>(-1.0, 3.0));
  var out: VSOut;
  out.pos = vec4<f32>(p[idx], 0.0, 1.0);
  return out;
}

fn tap(p: vec2<i32>, maxP: vec2<i32>) -> vec4<f32> {
  return textureLoad(src, clamp(p, vec2<i32>(0), maxP), 0);
}

// Manual bilinear (textureLoad: rgba32float is unfilterable), same as the main blit.
fn sampleProgram(uv: vec2<f32>) -> vec3<f32> {
  let dim  = vec2<i32>(textureDimensions(src));
  let p    = uv * vec2<f32>(dim) - 0.5;
  let base = floor(p);
  let f    = p - base;
  let p0   = vec2<i32>(base);
  let maxP = dim - vec2<i32>(1);
  let c = mix(
    mix(tap(p0, maxP), tap(p0 + vec2<i32>(1, 0), maxP), f.x),
    mix(tap(p0 + vec2<i32>(0, 1), maxP), tap(p0 + vec2<i32>(1, 1), maxP), f.x),
    f.y,
  );
  return max(c.rgb, vec3<f32>(0.0));
}

// 1 on a line of the lattice uv * n, ~1.5 output pixels wide (fw = fwidth(uv)).
fn lattice(uv: vec2<f32>, fw: vec2<f32>, n: f32, widthPx: f32) -> f32 {
  let d = abs(fract(uv * n + 0.5) - 0.5) / max(fw * n, vec2<f32>(1e-6));
  return 1.0 - clamp(min(d.x, d.y) - widthPx * 0.5 + 0.5, 0.0, 1.0);
}

fn lineDist(v: f32, fw: f32, widthPx: f32) -> f32 {
  return 1.0 - clamp(abs(v) / max(fw, 1e-6) - widthPx * 0.5 + 0.5, 0.0, 1.0);
}

// SMPTE-style 75 % bars (encoded values), top two thirds; a ramp below.
fn bars(uv: vec2<f32>) -> vec3<f32> {
  if (uv.y > 0.7) {
    return vec3<f32>(uv.x);
  }
  let i = i32(clamp(floor(uv.x * 7.0), 0.0, 6.0));
  var c = array<vec3<f32>, 7>(
    vec3<f32>(0.75, 0.75, 0.75), vec3<f32>(0.75, 0.75, 0.0), vec3<f32>(0.0, 0.75, 0.75),
    vec3<f32>(0.0, 0.75, 0.0),   vec3<f32>(0.75, 0.0, 0.75), vec3<f32>(0.75, 0.0, 0.0),
    vec3<f32>(0.0, 0.0, 0.75),
  );
  return c[i];
}

// One edge's ramp, 0 at the edge and 1 at its inner end: w(t) + w(1 - t) = 1 for any curve,
// so the two sides of an overlap add up in linear light (src/output/edgeBlend.ts).
fn ramp(dist: f32, width: f32, curve: f32) -> f32 {
  if (width <= 0.0) {
    return 1.0;
  }
  let t = clamp(dist / width, 0.0, 1.0);
  if (t < 0.5) {
    return 0.5 * pow(max(2.0 * t, 1e-6), curve);
  }
  return 1.0 - 0.5 * pow(max(2.0 - 2.0 * t, 1e-6), curve);
}

// Edge blend of a linear colour (already clamped to 0..1) at surface UV `s`, plus the
// black-level compensation where fewer projectors overlap than at this output's deepest spot.
fn blended(c: vec3<f32>, s: vec2<f32>) -> vec3<f32> {
  let r = op.ramps;
  if (all(r <= vec4<f32>(0.0))) {
    return c;
  }
  let curve = op.shape.x;
  let w = ramp(s.x, r.x, curve) * ramp(1.0 - s.x, r.y, curve) * ramp(s.y, r.z, curve) * ramp(1.0 - s.y, r.w, curve);
  let weight = pow(max(w, 1e-12), op.shape.y);

  // vec2 of 1 or 2: how many projectors can cover each axis here, and at most.
  let here = vec2<f32>(1.0) + select(vec2<f32>(0.0), vec2<f32>(1.0), vec2<bool>(
    s.x < r.x || s.x > 1.0 - r.y,
    s.y < r.z || s.y > 1.0 - r.w,
  ));
  let most = vec2<f32>(1.0) + select(vec2<f32>(0.0), vec2<f32>(1.0), vec2<bool>(r.x + r.y > 0.0, r.z + r.w > 0.0));
  let lift = clamp((most.x * most.y - here.x * here.y) * op.shape.z, 0.0, 1.0);
  return vec3<f32>(lift) + c * weight * (1.0 - lift);
}

// The 'align' pattern: the program grid with this output's overlap tinted green, the surface
// (crop) edge in orange and the inner end of each ramp in cyan. Drawn without the blend, so the
// operator sees the whole overlap; lined up, one output's cyan sits on the other's orange.
fn alignPattern(uv: vec2<f32>, fwp: vec2<f32>, s: vec2<f32>, fw: vec2<f32>) -> vec3<f32> {
  var v = 0.04;
  v = max(v, 0.35 * lattice(uv, fwp, 16.0, 1.0));
  v = max(v, 0.7 * lattice(uv, fwp, 4.0, 2.0));
  var c = vec3<f32>(v);
  let r = op.ramps;
  let px = max(fw, vec2<f32>(1e-6));
  if (s.x < r.x || s.x > 1.0 - r.y || s.y < r.z || s.y > 1.0 - r.w) {
    c += vec3<f32>(0.0, 0.08, 0.0);
  }
  var inner = 0.0;
  if (r.x > 0.0) { inner = max(inner, lineDist(s.x - r.x, px.x, 2.5)); }
  if (r.y > 0.0) { inner = max(inner, lineDist(s.x - (1.0 - r.y), px.x, 2.5)); }
  if (r.z > 0.0) { inner = max(inner, lineDist(s.y - r.z, px.y, 2.5)); }
  if (r.w > 0.0) { inner = max(inner, lineDist(s.y - (1.0 - r.w), px.y, 2.5)); }
  c = mix(c, vec3<f32>(0.0, 0.7, 1.0), inner);
  let edge = min(min(s.x, 1.0 - s.x) / px.x, min(s.y, 1.0 - s.y) / px.y);
  return mix(c, vec3<f32>(1.0, 0.25, 0.0), 1.0 - clamp(edge - 2.0, 0.0, 1.0));
}

// The 'blend' pattern: only the overlap is lit, white under this output's ramp (blended() applies it),
// with a red line down the middle of each ramp. Two matching outputs add up to an even white strip
// and one red line; a second line or a bright / dark edge is the misalignment.
fn blendPattern(s: vec2<f32>, fw: vec2<f32>) -> vec3<f32> {
  let r = op.ramps;
  if (!(s.x < r.x || s.x > 1.0 - r.y || s.y < r.z || s.y > 1.0 - r.w)) {
    return vec3<f32>(0.02);
  }
  var mid = 0.0;
  if (r.x > 0.0) { mid = max(mid, lineDist(s.x - 0.5 * r.x, fw.x, 2.5)); }
  if (r.y > 0.0) { mid = max(mid, lineDist(s.x - (1.0 - 0.5 * r.y), fw.x, 2.5)); }
  if (r.z > 0.0) { mid = max(mid, lineDist(s.y - 0.5 * r.z, fw.y, 2.5)); }
  if (r.w > 0.0) { mid = max(mid, lineDist(s.y - (1.0 - 0.5 * r.w), fw.y, 2.5)); }
  return mix(vec3<f32>(1.0), vec3<f32>(1.0, 0.0, 0.0), mid);
}

// The 'corners' pattern: each corner of the surface carries the number that selects it on the
// keyboard (1 TL red, 2 TR green, 3 BR blue, 4 BL yellow) and a bracket along its edges. A mirrored
// or upside-down projector shows at once. Drawn without the blend, so a ramp never hides a corner.
fn cornersPattern(s: vec2<f32>, fw: vec2<f32>) -> vec3<f32> {
  let right = s.x > 0.5;
  let low = s.y > 0.5;
  let i = select(select(0, 1, right), select(3, 2, right), low);
  var colours = array<vec3<f32>, 4>(
    vec3<f32>(1.0, 0.05, 0.05), vec3<f32>(0.05, 1.0, 0.05), vec3<f32>(0.1, 0.2, 1.0), vec3<f32>(1.0, 0.9, 0.0),
  );
  // 3 x 5 digits, one bit per cell, row by row from the top left (bit 14 first).
  var digits = array<u32, 4>(0x2C97u, 0x73E7u, 0x73CFu, 0x5BC9u);

  let fromCorner = min(s, 1.0 - s);
  let edgePx = min(fromCorner.x / max(fw.x, 1e-6), fromCorner.y / max(fw.y, 1e-6));
  if (edgePx < 6.0 && all(fromCorner < vec2<f32>(0.25))) {
    return colours[i];
  }
  // The digit's box: 0.09 x 0.25 of the surface, inset from its corner.
  let size = vec2<f32>(0.09, 0.25);
  let inset = vec2<f32>(0.04, 0.08);
  let origin = select(inset, 1.0 - inset - size, vec2<bool>(right, low));
  let cell = floor((s - origin) / size * vec2<f32>(3.0, 5.0));
  if (all(cell >= vec2<f32>(0.0)) && cell.x < 3.0 && cell.y < 5.0) {
    let bit = 14u - (u32(cell.y) * 3u + u32(cell.x));
    if (((digits[i] >> bit) & 1u) == 1u) {
      return colours[i];
    }
  }
  return vec3<f32>(0.02);
}

// What the surface shows at surface UV `s` (fw = fwidth(s)), as the encoded output colour.
fn shade(s: vec2<f32>, fw: vec2<f32>) -> vec4<f32> {
  // Surface UV → program UV: the crop rectangle. Identity for the default crop.
  let uv  = op.crop.xy + s * op.crop.zw;
  let fwp = fw * op.crop.zw;

  let pattern = i32(op.misc.x + 0.5);
  var lin: vec3<f32>;
  if (pattern == 0) {
    let suv = select(uv, vec2<f32>(uv.x, 1.0 - uv.y), op.colour.w > 0.5);
    lin = sampleProgram(suv);
  } else if (pattern == 4) {
    lin = vec3<f32>(1.0);
  } else if (pattern == 3) {
    lin = pow(bars(uv), vec3<f32>(2.2));
  } else if (pattern == 5) {
    lin = alignPattern(uv, fwp, s, fw);
  } else if (pattern == 6) {
    lin = vec3<f32>(0.0);
  } else if (pattern == 7) {
    lin = blendPattern(s, fw);
  } else if (pattern == 8) {
    lin = cornersPattern(s, fw);
  } else {
    // Grid: fine 1/16, bold 1/4, a centre cross and circle; crosshatch adds diagonals.
    var v = 0.08;
    v = max(v, 0.55 * lattice(uv, fwp, 16.0, 1.0));
    v = max(v, lattice(uv, fwp, 4.0, 2.5));
    let c = uv - 0.5;
    let fwl = length(fwp);
    v = max(v, lineDist(length(c) - 0.25, fwl, 2.0));
    if (pattern == 2) {
      v = max(v, lineDist(c.x - c.y, fwl, 1.5));
      v = max(v, lineDist(c.x + c.y, fwl, 1.5));
    }
    lin = vec3<f32>(v);
  }

  let gain  = op.colour.x;
  let gamma = max(op.colour.y, 0.01);
  let black = op.colour.z;
  // Clamp before the weight: a bright pixel must not stay saturated on both sides of an overlap.
  var light = clamp(lin * gain, vec3<f32>(0.0), vec3<f32>(1.0));
  if (pattern != 5 && pattern != 8) {
    light = blended(light, s);
  }
  var rgb = pow(light, vec3<f32>(1.0 / 2.2));
  rgb = pow(rgb, vec3<f32>(gamma));
  rgb = black + rgb * (1.0 - black);

  if (op.misc.y > 0.5) {
    // Outline: within ~2 output pixels of the surface's edge.
    let e = min(min(s.x, 1.0 - s.x) / max(fw.x, 1e-6), min(s.y, 1.0 - s.y) / max(fw.y, 1e-6));
    if (e < 2.0) {
      rgb = vec3<f32>(1.0, 0.35, 0.1);
    }
  }
  if (op.marker.z > 0.5) {
    // The mesh point being moved: a dot about 14 output pixels across, ringed in black.
    let r = length((s - op.marker.xy) / max(fw, vec2<f32>(1e-6)));
    if (r < 9.0) {
      rgb = select(vec3<f32>(0.0), vec3<f32>(1.0, 0.15, 0.9), r < 7.0);
    }
  }
  return vec4<f32>(rgb, 1.0);
}

@fragment
fn fs(in: VSOut) -> @location(0) vec4<f32> {
  let size = max(op.misc.zw, vec2<f32>(1.0));
  let ouv  = in.pos.xy / size;
  let p    = vec3<f32>(ouv, 1.0);
  let q    = vec3<f32>(dot(op.h0.xyz, p), dot(op.h1.xyz, p), dot(op.h2.xyz, p));
  let w    = select(1e-6, q.z, abs(q.z) > 1e-6);
  let s    = q.xy / w;
  // Derivatives first, in uniform control flow.
  let fw   = fwidth(s);

  let inside = q.z > 1e-6 && all(s >= vec2<f32>(0.0)) && all(s <= vec2<f32>(1.0));
  if (!inside) {
    return vec4<f32>(0.0, 0.0, 0.0, 1.0);
  }
  return shade(s, fw);
}

// ── Warped mesh ──────────────────────────────────────────────────────────────

struct MeshOut {
  @builtin(position) pos: vec4<f32>,
  @location(0) s: vec2<f32>,
};

// `h` is homogeneous output UV (x, y, w) with the homography's w, so `s` is interpolated in
// perspective: a flat mesh is the corner pin itself.
@vertex
fn vs_mesh(@location(0) h: vec3<f32>, @location(1) s: vec2<f32>) -> MeshOut {
  var out: MeshOut;
  out.pos = vec4<f32>(2.0 * h.x - h.z, h.z - 2.0 * h.y, 0.0, h.z);
  out.s = s;
  return out;
}

@fragment
fn fs_mesh(in: MeshOut) -> @location(0) vec4<f32> {
  let fw = fwidth(in.s);
  return shade(clamp(in.s, vec2<f32>(0.0), vec2<f32>(1.0)), fw);
}
