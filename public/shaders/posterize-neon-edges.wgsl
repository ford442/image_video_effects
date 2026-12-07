// ═══════════════════════════════════════════════════════════════════
//  Posterize Neon Edges
//  Category: image
//  Features: upgraded-rgba, edge-detect, neon, audio-reactive, mouse-driven
//  Complexity: High
//  Upgraded: 2026-09-09, 2026-11-02, 2026-12-07
//  Ideas: band-hold flats; Sobel-ridge neon; cel filament; tangent ink waver; neon tube afterglow
//  A packing: state — r = held neon emission, g = held neon hue (0..1), b = 0,
//             a = -209 - 0.99*fract(t/8) (band (-210,-209] tag + clock). C (previous A) is read at the same texel.
//             writeTexture = ACES display RGB + coverage alpha.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn hash12(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

fn fbm(p: vec2<f32>) -> f32 {
  var v = 0.0;
  var a = 0.5;
  var shift = vec2<f32>(1.2, 0.7);
  var pp = p;
  for (var i = 0; i < 4; i = i + 1) {
    v += a * hash12(pp);
    pp = pp * 2.03 + shift;
    a *= 0.5;
  }
  return v;
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn neonHue(h: f32) -> vec3<f32> {
  return vec3<f32>(
    abs(sin(h * 6.28318)),
    abs(sin((h + 0.333) * 6.28318)),
    abs(sin((h + 0.666) * 6.28318))
  );
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let res = vec2<f32>(u.config.zw);
  if (global_id.x >= u32(res.x) || global_id.y >= u32(res.y)) { return; }

  let coords = vec2<i32>(global_id.xy);
  let uv = vec2<f32>(global_id.xy) / res;
  let texel = 1.0 / res;
  let time = u.config.x;

  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;

  let baseLevels = u.zoom_params.x;
  let edgeThreshold = u.zoom_params.y;
  let glowIntensity = u.zoom_params.z;
  let hueShift = u.zoom_params.w;

  let levels = max(baseLevels * (1.0 + bass * 0.4), 2.0);
  let focus = u.zoom_config.yz;
  let focusDist = length((uv - focus) * vec2<f32>(res.x / res.y, 1.0));
  let focusFactor = smoothstep(0.6, 0.0, focusDist);

  let tl = textureSampleLevel(readTexture, u_sampler, uv + vec2<f32>(-texel.x,  texel.y), 0.0).rgb;
  let tm = textureSampleLevel(readTexture, u_sampler, uv + vec2<f32>( 0.0,       texel.y), 0.0).rgb;
  let tr = textureSampleLevel(readTexture, u_sampler, uv + vec2<f32>( texel.x,  texel.y), 0.0).rgb;
  let ml = textureSampleLevel(readTexture, u_sampler, uv + vec2<f32>(-texel.x,  0.0),      0.0).rgb;
  let mc = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
  let mr = textureSampleLevel(readTexture, u_sampler, uv + vec2<f32>( texel.x,  0.0),      0.0).rgb;
  let bl = textureSampleLevel(readTexture, u_sampler, uv + vec2<f32>(-texel.x, -texel.y), 0.0).rgb;
  let bm = textureSampleLevel(readTexture, u_sampler, uv + vec2<f32>( 0.0,      -texel.y), 0.0).rgb;
  let br = textureSampleLevel(readTexture, u_sampler, uv + vec2<f32>( texel.x, -texel.y), 0.0).rgb;

  let gx = (tl + 2.0 * ml + bl) - (tr + 2.0 * mr + br);
  let gy = (tl + 2.0 * tm + tr) - (bl + 2.0 * bm + br);
  let edgeMag = length(gx) + length(gy);
  let edgeMaskEarly = smoothstep(edgeThreshold * 0.4, edgeThreshold, edgeMag);
  let lgx = dot(gx, vec3<f32>(0.299, 0.587, 0.114));
  let lgy = dot(gy, vec3<f32>(0.299, 0.587, 0.114));
  let tangentLen = max(length(vec2<f32>(lgx, lgy)), 1e-4);
  let inkTangent = vec2<f32>(-lgy, lgx) / tangentLen;

  let lum = dot(mc.rgb, vec3<f32>(0.299, 0.587, 0.114));
  // Idea 1: band-hold flats — FBM dies in the band interior so cel cells stay flat.
  // ── Idea 2: tangent ink waver ──
  // That same FBM slides along the contour, so the poster edge wobbles along the line.
  let waverUV = uv + inkTangent * (0.012 * edgeMaskEarly);
  let noiseBoundRaw = fbm(waverUV * 8.0 + time * 0.2) * 0.08;
  let bandProbe = fract(lum * levels);
  let holdFlat = smoothstep(0.18, 0.0, abs(bandProbe - 0.5));
  let noiseBound = noiseBoundRaw * (1.0 - holdFlat);
  let bandEdge = fract(lum * levels + noiseBound);
  let quantize = select(floor(lum * levels) / levels, ceil(lum * levels) / levels, bandEdge > 0.5);

  var col = mc.rgb * (quantize / max(lum, 0.001));
  col = clamp(col, vec3<f32>(0.0), vec3<f32>(1.0));
  let snap = floor(mc.rgb * levels + vec3<f32>(0.0001)) / levels;
  col = mix(col, snap, holdFlat * 0.45);

  let edgeMask = edgeMaskEarly;
  // Idea 2: ridge neon — glow is a thin Sobel-magnitude ridge, not isotropic bloom.
  let ridge = smoothstep(edgeThreshold, edgeThreshold * 1.7, edgeMag)
            * (1.0 - smoothstep(edgeThreshold * 1.7, edgeThreshold * 3.2, edgeMag));
  let dynamicHue = fract(hueShift * 0.1 + edgeMag * 0.5 + mids * 0.3);
  let neonColor = neonHue(dynamicHue) * (1.5 + focusFactor * 0.5);

  let hdrEdge = neonColor * glowIntensity * (1.0 + treble * 0.6);
  col = mix(col, hdrEdge, ridge * glowIntensity);

  // ── Idea 1: cel filament ──
  // The posterize step is a luma level set. Light that boundary beside the Sobel ridge.
  let celDist = min(bandProbe, 1.0 - bandProbe);
  let celEdge = smoothstep(0.055, 0.0, celDist);
  col = col + neonColor * celEdge * glowIntensity * (0.35 + focusFactor * 0.2);

  let bright = smoothstep(0.4, 0.9, lum);
  col = col + neonColor * bright * ridge * glowIntensity * 0.4;

  let sparkle = hash12(uv * 200.0 + time * 30.0) * treble * ridge * 2.0;
  col = col + vec3<f32>(sparkle);

  let shadow = smoothstep(0.5, 0.0, lum);
  let highlight = smoothstep(0.5, 1.0, lum);
  col = mix(col, vec3<f32>(0.0, 0.3, 0.4) * col, shadow * 0.35);
  col = mix(col, vec3<f32>(1.0, 0.2, 0.6) * col * 1.2, highlight * 0.25);

  col = acesToneMap(col * 1.2);

  // ── Idea 5: neon tube afterglow ──
  // The gas in a neon tube keeps glowing for a moment after the discharge moves
  // on. Hold the two neon layers' emission (Sobel ridge + cel filament) and its
  // hue in real time (tau 0.1 s); draw only the deficit (held - now) in the
  // held hue, after ACES, so a static edge adds nothing.
  let emitNow = clamp((ridge + celEdge * 0.35) * glowIntensity, 0.0, 2.0);
  let prevS = textureLoad(dataTextureC, coords, 0);
  let clock = fract(time / 8.0) * 8.0;
  let inBand = prevS.a <= -209.0 && prevS.a > -210.0;
  let prevClock = clamp(-209.0 - prevS.a, 0.0, 0.99) / 0.99 * 8.0;
  let dtS = fract((clock - prevClock) / 8.0) * 8.0;
  let decayed = select(0.0, clamp(prevS.r, 0.0, 2.0) * exp(-dtS / 0.1), inBand && dtS <= 0.5);
  let emitHeld = max(emitNow, decayed);
  let heldHue = select(fract(prevS.g), dynamicHue, emitNow >= decayed);
  let afterglow = clamp(emitHeld - emitNow, 0.0, 1.0);
  let glowOut = min(col + neonHue(heldHue) * afterglow * 0.25, vec3<f32>(1.0));

  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  let alpha = ridge * (0.6 + 0.4 * depth) + mc.a * 0.3 + edgeMask * 0.15 + celEdge * 0.2;

  textureStore(writeTexture, coords, vec4<f32>(glowOut, clamp(alpha, 0.0, 1.0)));
  textureStore(writeDepthTexture, coords, vec4<f32>(depth, 0.0, 0.0, 0.0));
  textureStore(dataTextureA, coords, vec4<f32>(emitHeld, heldHue, 0.0, -209.0 - 0.99 * (clock / 8.0)));
}
