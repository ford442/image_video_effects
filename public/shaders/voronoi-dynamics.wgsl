// ═══════════════════════════════════════════════════════════════════
//  Voronoi Dynamics - Interactive Bubble Physics
//  Category: artistic
//  Features: interactive, depth-aware, physics, mouse-driven, audio-reactive, upgraded-rgba
//  Upgraded: 2026-11-19 (prev 2026-09-11), 2026-11-29, 2026-11-30, 2026-12-07
//  Ideas: pointer bubble inflation; pointer-ward merge; Plateau junctions; border-oriented iridescence; Young-Laplace specular; Newton black film; gravity drainage; second Newton order; swept-film wake (C read: a border that sweeps over the film leaves freshly drawn film in its hue, fading — marginal regeneration); bubble dome magnifier (each bubble refracts the photo like a shallow dome)
//  A packing: raw sim state (centroidPos.xy, nearestDist, nearestIdx + 0.45·wake) — wake 0..0.95 rides on the
//             index's fraction (round(A.w) = nearestIdx); C = last frame's state, read for the swept-film wake
// ═══════════════════════════════════════════════════════════════════
// Dynamic Voronoi cells with physics-based centroid movement

#include "_prelude.wgsl"
// zoom_params: x=CentroidCount, y=Repulsion, z=Attraction, w=EdgeWidth

const PI: f32 = 3.14159265359;
const MAX_CENTROIDS: i32 = 32;

// Third-nearest distance and the two closest site positions (Plateau border).
var<private> voronoiThird: f32;
var<private> voronoiNearestPos: vec2<f32>;
var<private> voronoiSecondPos: vec2<f32>;
// Index of the second-nearest site (Idea 9: the previous owner of a swept pixel).
var<private> voronoiSecondIdx: i32;

// Hash functions
fn hash21(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.x, p.y, p.x) * 0.1031);
  p3 = p3 + dot(p3, vec3<f32>(p3.y + 33.33, p3.z + 33.33, p3.x + 33.33));
  return fract((p3.x + p3.y) * p3.z);
}

fn hash22(p: vec2<f32>) -> vec2<f32> {
  return vec2<f32>(hash21(p), hash21(p + vec2<f32>(17.0, 31.0)));
}

// Get centroid position from seed (stored in extraBuffer or generated)
fn getCentroid(index: i32, time: f32) -> vec2<f32> {
  // Generate stable pseudo-random position
  let seed = vec2<f32>(f32(index) * 127.1, f32(index) * 311.7);
  var pos = hash22(seed);
  
  // Add gentle animation
  let phase = f32(index) * 0.7;
  pos = pos + vec2<f32>(
    sin(time * 0.3 + phase) * 0.05,
    cos(time * 0.4 + phase * 1.3) * 0.05
  );
  
  return pos;
}

// Find nearest centroid and distance
fn findNearestCentroid(uv: vec2<f32>, time: f32, centroidCount: i32, mouse: vec2<f32>) -> vec3<f32> {
  var nearestDist = 1e10;
  var secondDist = 1e10;
  var third = 1e10;
  var nearestIdx = 0;
  var nearestPos = vec2<f32>(0.5);
  var secondPos = vec2<f32>(0.5);
  var secondIdx = 0;

  // Check regular centroids
  for (var i = 0; i < centroidCount; i = i + 1) {
    if (i >= MAX_CENTROIDS) { break; }
    let centroid = getCentroid(i, time);
    let dist = length(uv - centroid);

    if (dist < nearestDist) {
      third = secondDist;
      secondDist = nearestDist;
      secondPos = nearestPos;
      secondIdx = nearestIdx;
      nearestDist = dist;
      nearestPos = centroid;
      nearestIdx = i;
    } else if (dist < secondDist) {
      third = secondDist;
      secondDist = dist;
      secondPos = centroid;
      secondIdx = i;
    } else if (dist < third) {
      third = dist;
    }
  }

  // Mouse as dynamic centroid
  let mouseDist = length(uv - mouse);
  if (mouseDist < nearestDist) {
    third = secondDist;
    secondDist = nearestDist;
    secondPos = nearestPos;
    secondIdx = nearestIdx;
    nearestDist = mouseDist;
    nearestPos = mouse;
    nearestIdx = -1; // Special index for mouse
  } else if (mouseDist < secondDist) {
    third = secondDist;
    secondDist = mouseDist;
    secondPos = mouse;
    secondIdx = -1;
  } else if (mouseDist < third) {
    third = mouseDist;
  }

  // Check ripple positions as temporary centroids
  for (var r = 0; r < 50; r = r + 1) {
    let ripple = u.ripples[r];
    if (ripple.z > 0.0) {
      let rippleAge = time - ripple.z;
      if (rippleAge > 0.0 && rippleAge < 2.0) {
        let dist = length(uv - ripple.xy);
        if (dist < nearestDist) {
          third = secondDist;
          secondDist = nearestDist;
          secondPos = nearestPos;
          secondIdx = nearestIdx;
          nearestDist = dist;
          nearestPos = ripple.xy;
          nearestIdx = 100 + r; // Ripple indices
        } else if (dist < secondDist) {
          third = secondDist;
          secondDist = dist;
          secondPos = ripple.xy;
          secondIdx = 100 + r;
        } else if (dist < third) {
          third = dist;
        }
      }
    }
  }

  voronoiThird = third;
  voronoiNearestPos = nearestPos;
  voronoiSecondPos = secondPos;
  voronoiSecondIdx = secondIdx;
  return vec3<f32>(nearestDist, secondDist, f32(nearestIdx));
}

// HSV to RGB
fn hsv2rgb(h: f32, s: f32, v: f32) -> vec3<f32> {
  let c = v * s;
  let x = c * (1.0 - abs((h * 6.0) % 2.0 - 1.0));
  let m = v - c;
  
  var rgb: vec3<f32>;
  let hi = i32(floor(h * 6.0)) % 6;
  if (hi == 0) { rgb = vec3<f32>(c, x, 0.0); }
  else if (hi == 1) { rgb = vec3<f32>(x, c, 0.0); }
  else if (hi == 2) { rgb = vec3<f32>(0.0, c, x); }
  else if (hi == 3) { rgb = vec3<f32>(0.0, x, c); }
  else if (hi == 4) { rgb = vec3<f32>(x, 0.0, c); }
  else { rgb = vec3<f32>(c, 0.0, x); }
  
  return rgb + vec3<f32>(m);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let size = vec2<u32>(u32(u.config.z), u32(u.config.w));
  let coord = gid.xy;
  if (coord.x >= size.x || coord.y >= size.y) { return; }
  
  var uv = vec2<f32>(f32(coord.x), f32(coord.y)) / vec2<f32>(f32(size.x), f32(size.y));
  let texelSize = 1.0 / vec2<f32>(f32(size.x), f32(size.y));
  let time = u.config.x;
  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;

  // Parameters
  let centroidCount = i32(mix(4.0, f32(MAX_CENTROIDS), u.zoom_params.x));
  let repulsion = mix(0.0, 0.1, u.zoom_params.y);
  let attraction = mix(0.0, 0.05, u.zoom_params.z);
  let edgeWidth = mix(0.001, 0.02, u.zoom_params.w);
  
  var mouse = vec2<f32>(u.zoom_config.y, u.zoom_config.z);
  
  // Find nearest centroid
  let nearest = findNearestCentroid(uv, time, centroidCount, mouse);
  var nearestDist = nearest.x;
  var secondDist = nearest.y;
  var nearestIdx = i32(nearest.z);
  
  // Get source color at this position
  let sourceColor = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;

  // Mouse interaction - cells near mouse expand (computed early so
  // repulsion/attraction below can use it)
  let toMouse = length(uv - mouse);
  let mouseInfluence = 1.0 - smoothstep(0.0, 0.2, toMouse);

  // Get color from nearest centroid position
  var centroidPos: vec2<f32>;
  if (nearestIdx == -1) {
    centroidPos = mouse;
  } else if (nearestIdx >= 100) {
    let rippleIdx = nearestIdx - 100;
    centroidPos = u.ripples[rippleIdx].xy;
  } else {
    centroidPos = getCentroid(nearestIdx, time);
    // Attraction: this was computed from its slider and then discarded.
    // Nearby non-mouse centroids now ooze their sample position toward the
    // pointer, a gooey merge look near the cursor.
    centroidPos = mix(centroidPos, mouse, clamp(attraction * mouseInfluence * 8.0, 0.0, 0.9));
  }

  let centroidColor = textureSampleLevel(readTexture, u_sampler, centroidPos, 0.0);

  // Edge detection - difference between nearest and second nearest
  let edgeDist = secondDist - nearestDist;
  let edge = smoothstep(0.0, edgeWidth, edgeDist);

  // Repulsion: also dead before this pass. When the pointer itself is the
  // nearest centroid, repulsion inflates its cell — a bigger bubble grows
  // under the cursor instead of a fixed-size Voronoi cell. Bass adds a
  // pulse on top so the bubble breathes with the track.
  let bubblePulse = 1.0 + bass * 0.6;
  let mouseCellBoost = select(0.0, repulsion * 3.0 * bubblePulse, nearestIdx == -1);
  let effDist = max(nearestDist - mouseCellBoost, 0.0);

  // Cell shading
  var cellColor = centroidColor.rgb;

  // Add subtle gradient within cell
  let gradient = 1.0 - effDist * 2.0;
  cellColor = cellColor * (0.8 + gradient * 0.2);

  // Iridescent edge coloring — mids speed the hue cycle.
  // ── Idea: border-oriented iridescence, the angle of the shared edge ──
  let border = voronoiNearestPos - voronoiSecondPos;
  let borderAng = atan2(border.y, border.x) * 0.15915494;
  let edgeHue = fract(f32(nearestIdx) * 0.1 + time * (0.1 + mids * 0.35) + borderAng * 0.35);
  let edgeColor = hsv2rgb(edgeHue, 0.7, 1.0);

  // ── Idea: Young-Laplace specular. Closer sites mean a smaller bubble and a
  // tighter highlight. The spacing is the distance between the two nearest sites.
  let siteGap = length(voronoiNearestPos - voronoiSecondPos);
  let tight = clamp(0.12 / max(siteGap, 0.02), 0.55, 2.6);
  let bubbleHighlight = pow(max(1.0 - effDist * 3.0 * tight, 0.0), 8.0) * bubblePulse;
  let highlightPos = centroidPos + vec2<f32>(-0.02, -0.02);
  let highlightDist = length(uv - highlightPos);
  let highlight = exp(-highlightDist * 50.0) * 0.5;

  // Ripple influence - waves through cells
  var rippleWave = 0.0;
  for (var i = 0; i < 50; i = i + 1) {
    var ripple = u.ripples[i];
    if (ripple.z > 0.0) {
      var rippleAge = time - ripple.z;
      if (rippleAge > 0.0 && rippleAge < 2.0) {
        var dist = length(uv - ripple.xy);
        let wave = sin(dist * 30.0 - rippleAge * 10.0);
        let fade = 1.0 - rippleAge / 2.0;
        rippleWave = rippleWave + wave * fade * 0.02 / (dist + 0.1);
      }
    }
  }
  
  // Compose final color
  var finalColor = cellColor;
  
  // Blend with edge
  finalColor = mix(edgeColor * 0.3, finalColor, edge);
  // ── Idea: Newton black film. Just inside the border the soap thins to a dark
  // band. Edge Width still sets how wide that border is (it shapes `edge`).
  let blackFilm = smoothstep(0.02, 0.28, edge) * (1.0 - smoothstep(0.28, 0.72, edge));
  finalColor = finalColor * (1.0 - blackFilm * 0.62);
  // ── Idea (2026-11-30): gravity drainage. Within the cell the film thins upward
  // (uv y = 0 is the top of the frame).
  let rise = smoothstep(-0.01, 0.05, centroidPos.y - uv.y);
  finalColor = finalColor * (1.0 - blackFilm * rise * 0.4);
  // ── Idea (2026-11-30): second Newton order. The next thicker ring, just inward
  // of the black band, takes the border hue.
  let order2 = smoothstep(0.48, 0.68, edge) * (1.0 - smoothstep(0.68, 0.88, edge));
  finalColor = mix(finalColor, edgeColor, order2 * 0.5);

  // ── Idea: Plateau junctions — the third site collapses onto the border ──
  let junction = exp(-abs(voronoiThird - secondDist) / max(edgeWidth * 3.0, 1e-4));
  let triple = junction * (1.0 - edge);
  finalColor = finalColor + vec3<f32>(0.8, 0.9, 1.0) * triple * 0.6;
  
  // ── Idea 10 (2026-12-07): bubble dome magnifier. A bubble is a shallow dome of
  // film: it refracts what lies under it, magnified about its centre. A faint copy
  // of the photo, 1.6x about the cell's site, shows through the cell interior and
  // fades out toward the border (edge -> 0 there).
  let domeUV = clamp(centroidPos + (uv - centroidPos) / 1.6, vec2<f32>(0.0), vec2<f32>(1.0));
  let domeCol = textureSampleLevel(readTexture, u_sampler, domeUV, 0.0).rgb;
  let domeW = 0.22 * smoothstep(0.3, 0.9, edge) * (1.0 - smoothstep(0.05, 0.25, effDist));
  finalColor = mix(finalColor, domeCol, domeW);

  // ── Idea 9 (2026-12-07): swept-film wake (THE READ). When a Plateau border sweeps
  // over a patch of film it leaves freshly drawn, thinner film behind it (marginal
  // regeneration), which shows the border's interference hue for a moment and fades.
  // C is last frame's sim state at this pixel. An ownership change counts only if
  // the previous owner is THIS frame's second-nearest site (the border really moved
  // across the pixel) and the nearest distance is continuous; the wake then rides on
  // A.w's fraction, x0.9 per frame. Zero C (C.z = 0) and another effect's colour
  // fail those tests, so they never light the film.
  let prevS = textureLoad(dataTextureC, vec2<i32>(coord), 0);
  let prevIdx = i32(round(prevS.w));
  let prevWake = clamp((prevS.w - f32(prevIdx)) / 0.45, 0.0, 0.95);
  let distOk = prevS.z > 1e-5 && abs(prevS.z - nearestDist) < 0.08;
  let swept = distOk && prevIdx != nearestIdx && prevIdx == voronoiSecondIdx;
  let kept = select(0.0, prevWake * 0.9, distOk && prevIdx == nearestIdx);
  let wake = select(kept, 0.95, swept);
  finalColor = mix(finalColor, edgeColor * 0.9, wake * 0.35 * edge);

  // Add highlight
  finalColor = finalColor + vec3<f32>(highlight + bubbleHighlight * 0.2);
  
  // Ripple displacement
  let displacedUV = uv + vec2<f32>(rippleWave);
  let displacedColor = textureSampleLevel(readTexture, u_sampler, displacedUV, 0.0).rgb;
  finalColor = mix(finalColor, displacedColor, abs(rippleWave) * 5.0);
  
  // Depth influence - foreground cells are sharper
  let depthSharpness = 0.5 + depth * 0.5;
  finalColor = mix(sourceColor.rgb, finalColor, depthSharpness);
  
  // Store cell info for potential physics
  textureStore(dataTextureA, vec2<i32>(coord), vec4<f32>(centroidPos, nearestDist, f32(nearestIdx) + 0.45 * wake));

  // Semantic alpha: edge/highlight/bubble coverage instead of a hardcoded 1.0
  let alpha = clamp(0.55 + (1.0 - edge) * 0.2 + highlight * 0.4 + bubbleHighlight * 0.3 + order2 * 0.2, 0.0, 1.0);

  textureStore(writeTexture, vec2<i32>(coord), vec4<f32>(acesToneMap(finalColor), alpha));
  textureStore(writeDepthTexture, vec2<i32>(coord), vec4<f32>(depth, 0.0, 0.0, 0.0));
}
