// ═══════════════════════════════════════════════════════════════════
//  Soft Vignette Bloom v3 — Lens Effects & Cinematic Lighting Enhanced
//  Category: post-processing
//  Features: bloom, cinematic, audio-reactive, depth-aware, lens-flare,
//            chromatic-aberration, bokeh-dof, starburst-diffraction,
//            anamorphic-streaks, enhanced-falloff, mouse-driven, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-05-30, 2026-06-28, 2026-11-08, 2026-11-28, 2026-12-07
//  Ideas: cursor rack-focus (focal plane = depth under the cursor); film halation (red-orange
//         wide-scale bloom fringe); lens dirt smudges lit only by bloom/flare energy;
//         highlight-priority vignette (a soft, capped ember of clipping sources survives in the border);
//         optical-axis ghost chain (dispersed reflections of real highlights mirrored through the
//         vignette centre, 12.2F); highlight lag comet tails (near-clip light retained from the previous
//         frame, C read); veiling glare (whole-frame light lifts the shadows)
//  Rescue 2026-11-28: Vignette Strength 0 still crushed the frame edges to black (now fades out
//         below 0.5; 0.5 and above unchanged)
//  A packing: rgb = graded display colour, a = max(source alpha, bloom energy × vignette × 2, ghost light);
//         C (last frame's A) is read back as the same display colour
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const PI: f32 = 3.141592653589793;

// ═══ CHUNK: aces_approx ═══
fn aces_approx(x: vec3<f32>) -> vec3<f32> {
  let a = x * (x * 2.51 + 0.03);
  let b = x * (x * 2.43 + 0.59) + 0.14;
  return clamp(a / b, vec3<f32>(0.0), vec3<f32>(1.0));
}

// ═══ CHUNK: hash12 ═══
fn hash12(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
  p3 = p3 + dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

// ═══ Chromatic Aberration at Edges ═══
fn chromaticAberration(uv: vec2<f32>, center: vec2<f32>, strength: f32) -> vec3<f32> {
  let d = uv - center;
  let radialDist = length(d);
  let offset = radialDist * strength;
  let rUV = uv + d * offset * 1.5;
  let gUV = uv + d * offset * 0.8;
  let bUV = uv + d * offset * 2.2;
  return vec3<f32>(
    textureSampleLevel(readTexture, u_sampler, clamp(rUV, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r,
    textureSampleLevel(readTexture, u_sampler, clamp(gUV, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).g,
    textureSampleLevel(readTexture, u_sampler, clamp(bUV, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).b
  );
}

// ═══ Lens Flare: Ghost Images from Internal Reflections ═══
fn lensFlare(uv: vec2<f32>, lightPos: vec2<f32>, intensity: f32) -> vec3<f32> {
  let d = uv - lightPos;
  let dist = length(d);
  var flare = vec3<f32>(0.0);

  // Main flare halo
  let halo = exp(-dist * dist * 8.0) * 0.5;
  flare = flare + vec3<f32>(1.0, 0.95, 0.8) * halo * intensity;

  // Ghost images (internal reflections) - multiple flips around light source
  let ghosts = array<vec2<f32>, 3>(
    lightPos + d * 0.5,
    lightPos - d * 0.3,
    lightPos + d * 1.2
  );
  let ghostColors = array<vec3<f32>, 3>(
    vec3<f32>(0.8, 0.9, 1.0),
    vec3<f32>(1.0, 0.7, 0.5),
    vec3<f32>(0.6, 0.8, 1.0)
  );
  for (var i = 0; i < 3; i = i + 1) {
    let gDist = length(uv - ghosts[i]);
    let gSize = 0.03 + f32(i) * 0.01;
    let ghost = exp(-gDist * gDist / (gSize * gSize)) * 0.3;
    flare = flare + ghostColors[i] * ghost * intensity;
  }

  return flare;
}

// ═══ Starburst Diffraction Spikes (8-pointed) ═══
fn starburstSpikes(uv: vec2<f32>, center: vec2<f32>, intensity: f32, time: f32) -> f32 {
  let d = uv - center;
  let r = length(d);
  let angle = atan2(d.y, d.x);
  var spikes = 0.0;
  // 8-pointed starburst
  for (var i = 0; i < 8; i = i + 1) {
    let spikeAngle = f32(i) * PI / 4.0 + time * 0.05;
    let angleDiff = angle - spikeAngle;
    let spike = pow(max(0.0, cos(angleDiff * 2.0)), 10.0) * exp(-r * 8.0);
    spikes = spikes + spike;
  }
  return spikes * intensity;
}

// ═══ Bokeh Depth-of-Field (hexagonal aperture SDF) ═══
fn hexagonSDF(p: vec2<f32>, r: f32) -> f32 {
  let k = vec3<f32>(-0.8660254, 0.5, 0.57735);
  let q = abs(p);
  let h = q - r * vec2<f32>(0.866, 0.5);
  let a = dot(k.xy, h);
  let b = max(h.y, 0.0);
  let c = max(a, b);
  return length(max(vec2<f32>(c, h.x), vec2<f32>(0.0))) * sign(c);
}

fn vnoiseSVB(p: vec2<f32>) -> f32 {
  let i = floor(p); let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash12(i), hash12(i + vec2<f32>(1.0, 0.0)), w.x),
             mix(hash12(i + vec2<f32>(0.0, 1.0)), hash12(i + vec2<f32>(1.0, 1.0)), w.x), w.y);
}

// ═══ Lens dirt: fixed smudges + specks on the front element (static, screen-space) ═══
fn lensDirt(uv: vec2<f32>) -> f32 {
  let smudge = smoothstep(0.55, 0.85, vnoiseSVB(uv * 5.0 + 3.1) * 0.65 + vnoiseSVB(uv * 13.0) * 0.35);
  let cell = floor(uv * 48.0);
  let h = hash12(cell);
  let sp = fract(uv * 48.0) - vec2<f32>(hash12(cell + 7.0), hash12(cell + 13.0));
  let speck = step(0.93, h) * smoothstep(0.35, 0.0, length(sp));
  return smudge * 0.6 + speck;
}

// ── Idea 5: optical-axis ghost chain (12.2F lens-flare ghosts) ──────────
// Internal reflections re-image the real bright sources mirrored through the optical axis:
// uv_g = c + (c - uv) * s, with each colour at a slightly different s (Cauchy: blue bends most).
// A ghost is out of focus, so each channel averages two taps across the aperture before the
// bright-pass: broad sources (sun, lamps) ghost, thin bright detail does not.
fn lensGhosts(uv: vec2<f32>, axis: vec2<f32>, aspect: f32) -> vec3<f32> {
  let scale = array<f32, 3>(0.62, 1.30, 2.30);
  let tint = array<vec3<f32>, 3>(
    vec3<f32>(0.55, 0.85, 1.0),
    vec3<f32>(1.0, 0.65, 0.35),
    vec3<f32>(0.75, 0.55, 1.0)
  );
  let cauchy = vec3<f32>(0.955, 1.0, 1.065); // 650 / 550 / 450 nm
  // half-aperture per channel: three directions 60 deg apart, 0.016 of frame height
  let apR = vec2<f32>(0.016 / aspect, 0.0);
  let apG = vec2<f32>(0.008 / aspect, 0.01386);
  let apB = vec2<f32>(-0.008 / aspect, 0.01386);
  var ghosts = vec3<f32>(0.0);
  for (var i = 0; i < 3; i = i + 1) {
    let ray = (axis - uv) * scale[i];
    let uvR = clamp(axis + ray * cauchy.r, vec2<f32>(0.0), vec2<f32>(1.0));
    let uvG = axis + ray * cauchy.g;
    let uvB = clamp(axis + ray * cauchy.b, vec2<f32>(0.0), vec2<f32>(1.0));
    // fade out where the mirrored source leaves the frame (no clamped-edge streaks)
    let inset = min(uvG, vec2<f32>(1.0) - uvG);
    let window = smoothstep(0.0, 0.08, min(inset.x, inset.y));
    if (window <= 0.0) { continue; }
    let src = vec3<f32>(
      textureSampleLevel(readTexture, u_sampler, uvR + apR, 0.0).r + textureSampleLevel(readTexture, u_sampler, uvR - apR, 0.0).r,
      textureSampleLevel(readTexture, u_sampler, uvG + apG, 0.0).g + textureSampleLevel(readTexture, u_sampler, uvG - apG, 0.0).g,
      textureSampleLevel(readTexture, u_sampler, uvB + apB, 0.0).b + textureSampleLevel(readTexture, u_sampler, uvB - apB, 0.0).b
    ) * 0.5;
    // bright-pass on the three channel samples together: saturated mid-bright paint does not ghost,
    // sources do, and their edges keep the channel separation as a colour fringe
    let flux = smoothstep(0.58, 0.92, (src.r + src.g + src.b) / 3.0);
    ghosts = ghosts + src * flux * tint[i] * window;
  }
  return ghosts;
}

fn bokehDOF(uv: vec2<f32>, center: vec2<f32>, depth: f32, focusDepth: f32, blurAmount: f32) -> vec3<f32> {
  let coc = abs(depth - focusDepth) * blurAmount; // Circle of confusion
  if (coc < 0.001) {
    return textureSampleLevel(readTexture, u_sampler, uv, 0.0).rgb;
  }
  var bokeh = vec3<f32>(0.0);
  var weight = 0.0;
  let texel = vec2<f32>(1.0) / u.config.zw;
  // Hexagonal kernel sampling
  let hexDirs = array<vec2<f32>, 6>(
    vec2<f32>(1.0, 0.0), vec2<f32>(0.5, 0.866),
    vec2<f32>(-0.5, 0.866), vec2<f32>(-1.0, 0.0),
    vec2<f32>(-0.5, -0.866), vec2<f32>(0.5, -0.866)
  );
  for (var ring = 0; ring < 3; ring = ring + 1) {
    let r = f32(ring + 1) * 0.3;
    let ringWeight = 1.0 / f32(ring + 1);
    for (var i = 0; i < 6; i = i + 1) {
      let sampleUV = uv + hexDirs[i] * texel * coc * r * 10.0;
      // HEAD measured the hex SDF against the cursor, so every pixel away from the
      // mouse got weight 0 and went black. Aperture shape belongs to the tap offset.
      let hexWeight = 1.0 - hexagonSDF(hexDirs[i] * r, 0.95);
      let samp = textureSampleLevel(readTexture, u_sampler, clamp(sampleUV, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
      let luma = dot(samp, vec3<f32>(0.299, 0.587, 0.114));
      let brightWeight = 0.25 + 3.0 * smoothstep(0.3, 0.8, luma);
      bokeh = bokeh + samp * ringWeight * max(hexWeight, 0.0) * brightWeight;
      weight = weight + ringWeight * max(hexWeight, 0.0) * brightWeight;
    }
  }
  if (weight > 0.0) {
    bokeh = bokeh / weight;
  }
  return mix(textureSampleLevel(readTexture, u_sampler, uv, 0.0).rgb, bokeh, smoothstep(0.0, 0.1, coc));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let res = vec2<f32>(u.config.zw);
  if (global_id.x >= u32(res.x) || global_id.y >= u32(res.y)) { return; }

  let coord = vec2<i32>(global_id.xy);
  let uv = vec2<f32>(global_id.xy) / res;
  let texel = 1.0 / res;
  let time = u.config.x;
  let mouse = u.zoom_config.yz;
  let bass = plasmaBuffer[0].x;
  let treble = plasmaBuffer[0].z;
  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;

  let zp_x = u.zoom_params.x; let zp_y = u.zoom_params.y; let zp_z = u.zoom_params.z; let zp_w = u.zoom_params.w; let zp = clamp(vec4<f32>(zp_x, zp_y, zp_z, zp_w), vec4<f32>(0.0), vec4<f32>(1.0));
  let vignetteStrength = zp.x;
  let bloomRadius = zp.y;
  let hazeAmount = zp.z;
  let bloomIntensity = zp.w;

  // ═══ BOKEH DEPTH OF FIELD ═══
  // Idea 1: rack focus — the focal plane is whatever depth sits under the cursor.
  let focusDepth = textureSampleLevel(readDepthTexture, non_filtering_sampler, clamp(mouse, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r;
  var col = bokehDOF(uv, mouse, depth, focusDepth, bloomRadius * 0.5);
  let baseAlpha = textureSampleLevel(readTexture, u_sampler, uv, 0.0).a;

  // Multi-scale Gaussian bloom pyramid (3 scales) with enhanced threshold
  var bloom = vec3<f32>(0.0);
  var bloomEnergy = 0.0;
  var clipCov = 0.0; // Idea 4: how much clipping light the tight bloom scale sees nearby
  let scales = array<f32, 3>(1.0, 2.5, 5.0);
  let weights = array<f32, 3>(0.5, 0.3, 0.2);

  for (var level: u32 = 0u; level < 3u; level = level + 1u) {
    // HEAD: max(bloomRadius*scale, 1) ≈ 1 px at default — slider did nothing.
    let r = 1.0 + bloomRadius * 4.0 * scales[level];
    var lvlBloom = vec3<f32>(0.0);
    var lvlWeight = 0.0;
    for (var dy = -2; dy <= 2; dy = dy + 1) {
      for (var dx = -2; dx <= 2; dx = dx + 1) {
        let off = vec2<f32>(f32(dx), f32(dy)) * texel * r;
        let samp = textureSampleLevel(readTexture, u_sampler, clamp(uv + off, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
        let luma = dot(samp, vec3<f32>(0.299, 0.587, 0.114));
        // Bass lowers bloom threshold, treble adds sparkle
        let thresh = 0.5 - bass * 0.25 + treble * 0.05;
        let brightMask = smoothstep(thresh, thresh + 0.2, luma);
        lvlBloom = lvlBloom + samp * brightMask;
        lvlWeight = lvlWeight + brightMask;
        if (level == 0u) {
          // quadratic knee above 0.86, tapered over the 5x5 grid; wider scales would print copies
          let over = max(luma - 0.86, 0.0);
          clipCov = clipCov + over * over * (1.0 - 0.11 * f32(dx * dx + dy * dy));
        }
      }
    }
    if (lvlWeight > 0.0) {
      lvlBloom = lvlBloom / lvlWeight;
    }
    bloom = bloom + lvlBloom * weights[level];
    bloomEnergy = bloomEnergy + dot(lvlBloom, vec3<f32>(0.299, 0.587, 0.114)) * weights[level];
  }

  // Anamorphic streaks on bright highlights (horizontal stretch)
  var streak = vec3<f32>(0.0);
  let streakSamples = 8;
  for (var i = -streakSamples; i <= streakSamples; i = i + 1) {
    let off = vec2<f32>(f32(i) * texel.x * bloomRadius * 3.0, 0.0);
    let samp = textureSampleLevel(readTexture, u_sampler, clamp(uv + off, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
    let luma = dot(samp, vec3<f32>(0.299, 0.587, 0.114));
    let weight = smoothstep(0.6, 0.9, luma) * exp(-abs(f32(i)) * 0.3);
    streak = streak + samp * weight;
  }
  bloom = bloom + streak * 0.15 * bloomIntensity;

  // Idea 2: halation — light scattering off the film base returns red-shifted and wider.
  var halo = 0.0;
  for (var k = 0; k < 8; k = k + 1) {
    let a = f32(k) * PI * 0.25;
    let off = vec2<f32>(cos(a), sin(a)) * texel * (6.0 + bloomRadius * 18.0);
    let samp = textureSampleLevel(readTexture, u_sampler, clamp(uv + off, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
    halo = halo + smoothstep(0.55, 0.95, max(samp.r, max(samp.g, samp.b)));
  }
  halo = halo / 8.0;
  let selfHot = smoothstep(0.55, 0.95, max(col.r, max(col.g, col.b)));
  let halation = vec3<f32>(1.0, 0.32, 0.1) * max(halo - selfHot * 0.7, 0.0) * bloomIntensity * (0.45 + bass * 0.3);

  col = col + bloom * bloomIntensity * 0.4;

  // ═══ LENS FLARE (ghost images from bright areas) ═══
  // Find bright spot center (mouse-driven + audio reactive)
  let flareCenter = mix(vec2<f32>(0.5), mouse, 0.6 + bass * 0.2);
  let flareIntensity = bloomEnergy * 0.3 * (1.0 + bass * 0.5) * bloomIntensity;
  let flare = lensFlare(uv, flareCenter, flareIntensity);
  col = col + flare * 0.5;
  col = col + halation;

  // Idea 3: lens dirt — smudges only show where bloom / flare light passes through them.
  let dirtLight = bloomEnergy * 0.9 + exp(-dot(uv - flareCenter, uv - flareCenter) * 6.0) * flareIntensity * 2.0;
  col = col + vec3<f32>(1.0, 0.92, 0.8) * lensDirt(uv) * dirtLight * bloomIntensity * 0.35 * (1.0 + bass * 0.6);

  // ═══ STARBURST DIFFRACTION SPIKES ═══
  // 8-pointed star from the bright flare center
  let starburst = starburstSpikes(uv, flareCenter, flareIntensity * 0.6, time);
  let starburstColor = vec3<f32>(1.0, 0.95, 0.85) * starburst;
  col = col + starburstColor * 0.3;

  // Superellipse vignette with mouse center
  let vignetteCenter = mix(vec2<f32>(0.5), mouse, 0.5);
  let d = uv - vignetteCenter;
  let aspect = res.x / res.y;
  let dist = pow(pow(abs(d.x) * aspect, 2.5) + pow(abs(d.y), 2.5), 1.0 / 2.5);
  // Below 0.5 the superellipse fades out (HEAD kept black edges at Strength 0); >= 0.5 is unchanged.
  let vignetteShape = smoothstep(0.8, 0.25, dist * (1.0 + vignetteStrength));
  let vignette = mix(1.0, vignetteShape, clamp(vignetteStrength * 2.0, 0.0, 1.0));

  // ═══ ENHANCED LIGHT FALLOFF ═══
  // Realistic light attenuation: 1/(1 + kd + qd^2)
  let falloffDist = length(d) * 2.0;
  let lightFalloff = 1.0 / (1.0 + 1.5 * falloffDist + 3.0 * falloffDist * falloffDist);
  col = col * (0.5 + lightFalloff * 0.5 + vignette * 0.5);

  // Depth-driven haze
  let haze = mix(vec3<f32>(0.6, 0.65, 0.75), vec3<f32>(1.0), depth);
  col = mix(col, col * haze, hazeAmount * (1.0 - depth));

  // Split-tone shadows
  let shadowMask = 1.0 - dot(col, vec3<f32>(0.299, 0.587, 0.114));
  let shadowTint = vec3<f32>(0.15, 0.08, 0.25);
  col = col + shadowTint * shadowMask * 0.15;

  // ═══ CHROMATIC ABERRATION AT EDGES ═══
  let radialDist = length(d);
  let chromaticStrength = smoothstep(0.4, 0.9, radialDist) * 0.025 * (1.0 + bass * 0.1);
  if (chromaticStrength > 0.001) {
    let chromaticColor = chromaticAberration(uv, vignetteCenter, chromaticStrength);
    col = mix(col, chromaticColor, chromaticStrength * 4.0);
  }

  // Film grain
  let grain = hash12(uv * 43758.5453 + fract(time * 0.1)) * 0.04 - 0.02;
  col = col + grain * vignette;

  // Apply vignette and tone map
  col = col * vignette;
  // ── Idea 4: highlight-priority vignette ─────────────────────────────
  // As in a raw converter's "highlight priority", only light near clipping resists the darkening, and
  // only partly: a soft ember (at most 0.15 scene-linear, about 0.22 after ACES) built from the
  // tight bloom taps, dying away the deeper it sits past the iris edge. The border stays a vignette.
  let pastIris = 1.0 - smoothstep(0.6, 1.2, dist * (1.0 + vignetteStrength));
  // clipCov x 5.8 reaches 1 inside a clipping area; clipping light is near white, so the ember is too.
  let ember = min(clipCov * 5.8, 1.0) * (0.15 * (1.0 - vignette) * pastIris);
  col = col + vec3<f32>(1.0, 0.97, 0.93) * ember;
  // ── Idea 5: ghosts are reflections inside the lens, so they sit on top of the vignette ──
  let ghosts = lensGhosts(uv, vignetteCenter, aspect) * bloomIntensity * (0.24 + bass * 0.08);
  col = col + ghosts;

  // ── Idea 7: veiling glare ───────────────────────────────────────────
  // Light scattered inside the barrel spreads over the whole frame, so a bright scene loses contrast
  // in the shadows. 3×3 stratified taps estimate how much bright light the frame holds; the lift is
  // warm (coated glass), shadow-weighted, and tied to Bloom Intensity like the other lens light.
  var veil = 0.0;
  for (var vy = 0; vy < 3; vy = vy + 1) {
    for (var vx = 0; vx < 3; vx = vx + 1) {
      let vuv = (vec2<f32>(f32(vx), f32(vy)) + 0.5) / 3.0;
      let vs = textureSampleLevel(readTexture, u_sampler, vuv, 2.0).rgb;
      veil = veil + smoothstep(0.35, 0.95, dot(vs, vec3<f32>(0.299, 0.587, 0.114)));
    }
  }
  veil = veil / 9.0;
  let shadowW = 1.0 - smoothstep(0.0, 0.35, dot(col, vec3<f32>(0.299, 0.587, 0.114)));
  col = col + vec3<f32>(1.0, 0.9, 0.78) * veil * shadowW * 0.3 * bloomIntensity * (1.0 + bass * 0.5);

  col = aces_approx(max(col, vec3<f32>(0.0)));

  // ── Idea 6: highlight lag (comet tails) — THE C READ ────────────────
  // Pickup tubes and slow sensors keep a clipped highlight for a few frames, so a moving light source
  // (the cursor-driven flare and starburst, a lamp in video) drags a short warm comet tail. Last frame's
  // display colour is held only where it was near clipping, cooled toward amber and decayed per frame
  // (gain < 1, bounded); max() means a still frame is unchanged (prev == now) and zero C does nothing.
  let prev = textureLoad(dataTextureC, clamp(coord, vec2<i32>(0), vec2<i32>(res) - vec2<i32>(1)), 0);
  let prevL = dot(prev.rgb, vec3<f32>(0.299, 0.587, 0.114));
  let lagGate = smoothstep(0.5, 0.75, prevL) * (0.75 + 0.25 * bloomIntensity);
  let lagged = clamp(prev.rgb, vec3<f32>(0.0), vec3<f32>(1.0)) * vec3<f32>(0.86, 0.80, 0.70) * lagGate;
  col = max(col, lagged);

  // Alpha: source coverage, raised where bloom spills past it. HEAD premultiplied
  // col by an alpha that was ~0.3 on non-bloom pixels, dimming the frame to a third.
  let ghostCover = max(ghosts.r, max(ghosts.g, ghosts.b));
  let alpha = clamp(max(max(baseAlpha, bloomEnergy * vignette * 2.0), ghostCover), 0.0, 1.0);
  let outC = vec4<f32>(col, alpha);
  textureStore(writeTexture, coord, outC);
  textureStore(dataTextureA, coord, outC);
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
