// ═══════════════════════════════════════════════════════════════════
//  poly-art
//  Category: interactive-mouse
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Upgraded: 2026-10-27, 2026-12-07
//  Ideas: facet edges; flat shading; detail-sized cells; lit bevel on the crease; re-cut facet glint; facet tumble
//  A packing: state — r = held re-cut glint (0..1), gb = this texel's Voronoi cell id, a = -170 - 0.99*fract(t/8)
//             (band (-171,-170] tag + frame clock). C (previous A) is read at the same texel. writeTexture = ACES display RGBA.
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"

fn aces(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Simple pseudo-random
fn hash22(p: vec2<f32>) -> vec2<f32> {
    var p3 = fract(vec3<f32>(p.xyx) * vec3<f32>(.1031, .1030, .0973));
    p3 = p3 + dot(p3, p3.yzx + 33.33);
    return fract((p3.xx + p3.yz) * p3.zy);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let resolution = u.config.zw;
  // Bug fix: this shader had no bounds guard at all.
  if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
    return;
  }
  var uv = vec2<f32>(global_id.xy) / resolution;
  var mousePos = u.zoom_config.yz;

  let bass = plasmaBuffer[0].x;

  let baseCell = u.zoom_params.x * 50.0 + 10.0; // Cells across
  // ── Idea: busy detail gets smaller facets; flat colour stays coarse.
  let detailL = dot(textureSampleLevel(readTexture, u_sampler, uv, 0.0).rgb, vec3<f32>(0.299, 0.587, 0.114));
  let detailN = dot(textureSampleLevel(readTexture, u_sampler, clamp(uv + vec2<f32>(2.0 / resolution.x, 1.0 / resolution.y), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb, vec3<f32>(0.299, 0.587, 0.114));
  let detail = clamp(abs(detailL - detailN) * 8.0, 0.0, 1.0);
  let cellSize = baseCell * mix(1.16, 0.68, detail);
  let edgeWidth = u.zoom_params.y * 0.1;
  let randomness = u.zoom_params.z;
  let influence = u.zoom_params.w;

  // Distort UV space towards mouse to create "densification"
  let aspect = resolution.x / resolution.y;
  let dVec = uv - mousePos;
  let dist = length(vec2<f32>(dVec.x * aspect, dVec.y));

  // Magnify grid near mouse (fisheye grid)
  let distortion = 1.0 - smoothstep(0.0, 0.5, dist) * influence;
  // Apply distortion to the coordinate we use for grid calculation
  let gridUV = uv * (1.0 + distortion);

  // Voronoi / Delaunay-ish approximation
  // Standard Voronoi implementation
  let scaled = gridUV * cellSize;
  let i_st = floor(scaled);
  let f_st = fract(scaled);

  var m_dist = 1.0;  // Minimum distance
  var m_point = vec2<f32>(0.0); // Closest point relative pos
  var m_id = vec2<f32>(0.0);    // Closest point grid ID

  // First pass: find closest point
  for (var y = -1; y <= 1; y++) {
    for (var x = -1; x <= 1; x++) {
       var neighbor = vec2<f32>(f32(x), f32(y));
       var point = hash22(i_st + neighbor);

       // Animate point?
       // var p = 0.5 + 0.5 * sin(u.config.x + 6.2831 * point);

       var pos = neighbor + point * randomness;
       var d = length(pos - f_st);

       if (d < m_dist) {
           m_dist = d;
           m_point = pos;
           m_id = i_st + neighbor;
       }
    }
  }

  // Second pass: Distance to borders (optional for edge drawing)
  // Actually, for poly art, we just want the color of the cell.

  // Calculate the UV of the seed point for the cell
  // m_id is the integer grid coordinate of the cell
  // We need to reconstruct the UV.
  // scaled = gridUV * cellSize. So gridUV = scaled / cellSize.
  // The seed point in scaled space is m_id + hash22(m_id) * randomness.
  let seedPointRel = hash22(m_id) * randomness;
  let seedPointScaled = m_id + seedPointRel;

  // Inverse the distortion? That's hard.
  // Let's just sample the texture at the undistorted UV corresponding to the cell center.
  // If the grid itself is distorted, the cell center is effectively at a different place in image space.
  // We can just use `seedPointScaled / cellSize` as the sampling coordinate.
  // However, since we distorted `gridUV` from `uv`, `seedPointScaled` is in `gridUV` space.
  // If we sample image using that, the image will look distorted.
  // Maybe that's what we want? "Poly Art" often abstracts the form.
  // Let's sample the original image at the *current pixel's UV*? No, that would just look like voronoi overlay.
  // We want flat shading. So we must sample at a single point per cell.

  let sampleUV = seedPointScaled / cellSize;

  // Fix: Since we distorted the gridUV, mapping back to UV linearly is "wrong" if we want the cells to match underlying image features exactly,
  // but for an effect it works fine.
  // Let's clamp to safe range.
  let safeUV = clamp(sampleUV / (1.0 + distortion), vec2<f32>(0.0), vec2<f32>(1.0)); // Approximate inverse

  // Better: Just use `sampleUV` but understand it might drift from the "real" image pixels at that location.
  // Or, don't distort the grid, just the cell size?
  // Let's stick to the distorted grid, it looks more "responsive".

  var color = textureSampleLevel(readTexture, u_sampler, clamp(sampleUV, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0);

  // Idea 2: per-facet flat-shading — a hashed pseudo-normal per cell, lit
  // from a fixed direction, gives each facet its own fixed brightness the
  // way real low-poly art is flat-shaded per triangle instead of textured.
  // ── Idea 5: re-cut facet glint — when the lattice re-cuts under the moving pointer (or moving footage), the
  // freshly cleaved facet flashes like a new crystal face and the flash dies in real time (tau 0.15 s).
  let pix = vec2<i32>(global_id.xy);
  let prevS = textureLoad(dataTextureC, pix, 0);
  let clock = fract(u.config.x / 8.0) * 8.0;
  let prevTag = -170.0 - prevS.a;
  let inBand = prevS.a <= -170.0 && prevS.a > -171.0;
  let dtS = fract((clock - clamp(prevTag, 0.0, 0.99) / 0.99 * 8.0) / 8.0) * 8.0;
  let validS = inBand && dtS <= 0.5;
  // The cleave is struck where the pointer works the lattice: the event fades out away from it.
  let recut = select(0.0, 1.0 - smoothstep(0.05, 0.3, dist), validS && any(abs(prevS.gb - m_id) > vec2<f32>(0.5)));
  let held = max(recut, select(0.0, clamp(prevS.r, 0.0, 1.0) * exp(-dtS / 0.15), validS));

  let cellHash = hash22(m_id);
  // ── Idea 6: facet tumble — a re-cut facet starts tilted and settles flat as the glint decays, so its flat shade
  // swings once and rests (state from A, not colour).
  let tumble = (hash22(m_id + vec2<f32>(7.3, 2.9)) - vec2<f32>(0.5)) * 0.8 * held;
  let facetNormal = normalize(vec3<f32>((cellHash - vec2<f32>(0.5)) * 0.7 + tumble, 1.0));
  let lightDir = normalize(vec3<f32>(0.35, 0.55, 0.75));
  let facetShade = clamp(dot(facetNormal, lightDir), 0.0, 1.0);
  // Bass adds a subtle shared pulse to the facet lighting, like a beat-lit gem.
  color = vec4<f32>(color.rgb * mix(0.6, 1.2, facetShade) * (1.0 + bass * 0.1 * facetShade), color.a);

  // Idea 1: finished facet edges — the file had abandoned a 2nd-closest-point
  // search as dead code. Finish it: the difference between the 2nd-closest
  // and closest distances is exactly the Voronoi border distance, so
  // `edgeWidth` now actually draws crisp polygon borders.
  if (edgeWidth > 0.0) {
      var m_dist2 = 1.0;
      for (var y = -1; y <= 1; y++) {
        for (var x = -1; x <= 1; x++) {
           var neighbor = vec2<f32>(f32(x), f32(y));
           var point = hash22(i_st + neighbor);
           var pos = neighbor + point * randomness;
           var d2 = length(pos - f_st);
           if (d2 > m_dist + 0.0001) {
               m_dist2 = min(m_dist2, d2);
           }
        }
      }
      let edgeVal = m_dist2 - m_dist;
      let edgeMask = smoothstep(edgeWidth, 0.0, edgeVal);
      color = vec4<f32>(mix(color.rgb, color.rgb * 0.15, edgeMask), color.a);
      // ── Idea: lit bevel. The crease facing the light catches a thin highlight.
      let toFrag = f_st - m_point;
      let edgeDir = toFrag / max(length(toFrag), 1e-4);
      let facing = dot(edgeDir, normalize(vec2<f32>(0.35, 0.55)));
      let bevel = edgeMask * clamp(facing, 0.0, 1.0);
      color = vec4<f32>(mix(color.rgb, min(color.rgb * 1.45, vec3<f32>(1.35)), bevel * 0.75), color.a);
  }

  var display = vec4<f32>(aces(max(color.rgb, vec3<f32>(0.0))), color.a);
  // Idea 5 glint drawn in display space on the light-facing facets only.
  let spark = smoothstep(0.7, 0.95, facetShade);
  display = vec4<f32>(min(display.rgb + vec3<f32>(1.0, 0.97, 0.9) * held * 0.3 * spark, vec3<f32>(1.0)), display.a);
  textureStore(writeTexture, pix, display);
  textureStore(dataTextureA, pix, vec4<f32>(held, m_id, -170.0 - 0.99 * (clock / 8.0)));

  // Pass depth
  var d = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  textureStore(writeDepthTexture, global_id.xy, vec4<f32>(d, 0.0, 0.0, 0.0));
}
