// ═══════════════════════════════════════════════════════════════════
//  Magnetic Storm
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-10, 2026-11-19, 2026-11-29, 2026-11-30, 2026-12-07
//  Ideas: Alfvén kinks; auroral oval; whistler-chorus rising tones; plasmapause density step; reconnection X-point flares; radiation-belt drift band;
//         Shue magnetopause with Kelvin–Helmholtz billows, magnetosheath and bow shock; substorm breakup surge on the oval;
//         Birkeland current curtains on the oval edges; subauroral red (SAR) arc;
//         westward-surge afterglow (green quenches, 630 nm red lingers; C read); transpolar (theta) arc across the polar cap
//  Rescue (2026-11-29): pointer/click y was mirrored; atan2 seam across the oval (periodic theta noise);
//         treble "sparkle" was a diagonal hatch (now a per-pixel twinkle)
//  A packing: ACES display RGBA in A (read back from C as display colour by the surge afterglow)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=Field Scale, y=Flow Speed, z=Line Density, w=Storm Power

// Hash functions
fn hash12(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

fn hash22(p: vec2<f32>) -> vec2<f32> {
  var p3 = fract(vec3<f32>(p.xyx) * vec3<f32>(0.1031, 0.1030, 0.0973));
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.xx + p3.yz) * p3.zy);
}

// Value noise
fn vnoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let u = f * f * (3.0 - 2.0 * f);
  return mix(
    mix(hash12(i),                 hash12(i + vec2<f32>(1.0, 0.0)), u.x),
    mix(hash12(i + vec2<f32>(0.0, 1.0)), hash12(i + vec2<f32>(1.0, 1.0)), u.x),
    u.y
  );
}

// Value noise with an integer lattice period along x (for angular coordinates)
fn vnoiseWrap(p: vec2<f32>, per: f32) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  let x0 = i.x - per * floor(i.x / per);
  let x1 = (i.x + 1.0) - per * floor((i.x + 1.0) / per);
  return mix(
    mix(hash12(vec2<f32>(x0, i.y)),       hash12(vec2<f32>(x1, i.y)),       w.x),
    mix(hash12(vec2<f32>(x0, i.y + 1.0)), hash12(vec2<f32>(x1, i.y + 1.0)), w.x),
    w.y
  );
}

// Curl noise — approximates a divergence-free vector field for smooth flow lines
fn curl(p: vec2<f32>, eps: f32) -> vec2<f32> {
  let dx = vec2<f32>(eps, 0.0);
  let dy = vec2<f32>(0.0, eps);
  // dF/dy, -dF/dx gives divergence-free field
  let dFdy = (vnoise(p + dy) - vnoise(p - dy)) / (2.0 * eps);
  let dFdx = (vnoise(p + dx) - vnoise(p - dx)) / (2.0 * eps);
  return vec2<f32>(dFdy, -dFdx);
}

// FBM for field texture
fn fbm(p: vec2<f32>) -> f32 {
  var v = 0.0;
  var amp = 0.5;
  var pp = p;
  for (var i = 0u; i < 5u; i++) {
    v += amp * vnoise(pp);
    pp *= 2.0;
    amp *= 0.5;
  }
  return v;
}

fn fbmWrap(p: vec2<f32>, per: f32) -> f32 {
  var v = 0.0;
  var amp = 0.5;
  var pp = p;
  var pr = per;
  for (var i = 0u; i < 3u; i++) {                     // finer octaves moved the oval under a pixel
    v += amp * vnoiseWrap(pp, pr);
    pp *= 2.0;
    pr *= 2.0;
    amp *= 0.5;
  }
  return v + 0.047;                                    // mean of the two dropped octaves
}

// ACES tonemap
fn aces(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// HSV to RGB
fn hsv2rgb(h: f32, s: f32, v: f32) -> vec3<f32> {
  let c = v * s;
  let hh = h * 6.0;
  let x = c * (1.0 - abs(fract(hh * 0.5) * 2.0 - 1.0));
  let m = v - c;
  let idx = u32(hh) % 6u;
  var rgb = vec3<f32>(0.0);
  if (idx == 0u) { rgb = vec3<f32>(c, x, 0.0); }
  else if (idx == 1u) { rgb = vec3<f32>(x, c, 0.0); }
  else if (idx == 2u) { rgb = vec3<f32>(0.0, c, x); }
  else if (idx == 3u) { rgb = vec3<f32>(0.0, x, c); }
  else if (idx == 4u) { rgb = vec3<f32>(x, 0.0, c); }
  else { rgb = vec3<f32>(c, 0.0, x); }
  return rgb + m;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let dims = vec2<u32>(u32(u.config.z), u32(u.config.w));
  if (global_id.x >= dims.x || global_id.y >= dims.y) { return; }

  let coord = vec2<i32>(global_id.xy);
  let uv    = vec2<f32>(global_id.xy) / vec2<f32>(dims);

  let t      = u.config.x;
  let bass   = clamp(plasmaBuffer[0].x, 0.0, 1.0);
  let mids   = clamp(plasmaBuffer[0].y, 0.0, 1.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);
  let held   = clamp(u.zoom_config.w, 0.0, 1.0);

  // Parameters
  let field_scale  = mix(1.0, 8.0,  u.zoom_params.x); // spatial zoom for field
  let flow_speed   = mix(0.1, 2.0,  u.zoom_params.y) * (1.0 + bass * 0.4);
  let line_density = mix(2.0, 20.0, u.zoom_params.z) * (1.0 + mids * 0.2);
  let storm_power  = mix(0.5, 4.0,  u.zoom_params.w) * (1.0 + bass * 0.35);

  // Aspect-corrected screen coords
  let aspect = u.config.z / max(u.config.w, 1.0);
  var p = (uv * 2.0 - 1.0) * vec2<f32>(aspect, 1.0);

  // Mouse = magnetic pole position; holding the mouse strengthens the pole.
  // Generative present shows storage row 0 at the screen bottom, so mouse y is flipped.
  let pole = (vec2<f32>(u.zoom_config.y, 1.0 - u.zoom_config.z) * 2.0 - 1.0) * vec2<f32>(aspect, 1.0);
  let to_pole = pole - p;
  let pole_dist = max(length(to_pole), 0.001);
  let pole_strength = 1.0 + held * 1.2;

  // Dipole field: 1/r^2 force away from pole
  let dipole = to_pole / (pole_dist * pole_dist) * pole_strength;

  // Field coords for curl noise
  let fc = p * field_scale * 0.3 + vec2<f32>(t * flow_speed * 0.05);

  // Curl noise for turbulent storm flow
  let curl_v = curl(fc, 0.01) * storm_power;

  // FBM energy field
  let energy = fbm(fc + curl_v * 0.5);

  // Click ripples: sudden-storm-commencement shock fronts compress field lines
  var shock = 0.0;
  var shock_shift = 0.0;
  let rippleCount = min(u32(u.config.y), 50u);
  for (var i = 0u; i < rippleCount; i = i + 1u) {
    let rp = u.ripples[i];
    let age = t - rp.z;
    if (age >= 0.0 && age < 2.0) {
      let rpos = (vec2<f32>(rp.x, 1.0 - rp.y) * 2.0 - 1.0) * vec2<f32>(aspect, 1.0);
      let front = length(p - rpos) - age * 0.9;
      let env = exp(-age * 1.6);
      shock = max(shock, exp(-abs(front) * 30.0) * env);
      // behind the front the magnetosphere is compressed (bands squeezed)
      shock_shift += smoothstep(0.25, 0.0, abs(front)) * sign(front) * env * 0.6;
    }
  }

  // Field-line visualization: sin bands along the curl direction
  let field_vec = curl_v + dipole * 0.3 + vec2<f32>(0.0001);
  let field_dir = normalize(field_vec);
  let perp = vec2<f32>(-field_dir.y, field_dir.x);

  // ── IDEA 1: Alfvén-wave kinks ──
  // Transverse Alfvén waves ride along B with phase speed v_A = B/√(μ0ρ) ∝ √|B|:
  // lines near the pole (strong B) ripple fast, lines in weak gaps crawl.
  let b_mag = length(field_vec);
  let v_alfven = clamp(sqrt(b_mag), 0.2, 3.0);
  let along = dot(p, field_dir);
  let k_par = line_density * 0.6;
  let kink_amp = (0.08 + mids * 0.12) * (0.4 + u.zoom_params.w * 0.6);
  let kink = sin(along * k_par * 6.2831 - t * flow_speed * v_alfven * 3.0) * kink_amp;

  // Idea: plasmapause — cold plasma inside this radius bunches the field lines.
  let pauseR = 0.62 + (1.0 - u.zoom_params.w) * 0.25;
  let insidePause = smoothstep(pauseR + 0.05, pauseR - 0.03, pole_dist);
  let bunch = 1.0 + insidePause * (0.25 + storm_power * 0.12);
  let band_coord = dot(p, perp) * line_density * bunch + t * flow_speed * 0.3 + kink + shock_shift;
  let field_line = smoothstep(0.3, 0.0, abs(fract(band_coord) - 0.5));
  let pauseLedge = exp(-abs(pole_dist - pauseR) * 36.0);

  // Idea: whistler chorus — a rising-tone packet of beads riding along B.
  let chirp = fract(t * (0.12 + flow_speed * 0.18));
  let tone = abs(fract(along * mix(1.5, 11.0, chirp) * 0.35 - chirp * 5.0) - 0.5);
  let chirpOff = (chirp - 0.35) * 3.2;
  let packet = exp(-chirpOff * chirpOff);
  let chorus = exp(-tone * 26.0) * field_line * packet * (0.35 + treble * 0.9);

  // Corona glow around the pole
  let corona = exp(-pole_dist * 3.0) * (1.0 + bass * 0.5) * (0.8 + held * 0.5);

  // Energy rings radiating from pole
  let ring = sin(pole_dist * 12.0 - t * flow_speed * 2.0) * 0.5 + 0.5;
  let ring_band = smoothstep(0.4, 0.0, abs(ring - 0.5)) * exp(-pole_dist * 1.5);

  // Angle round the pole; theta = 0 is the night side (+x), the sun lies toward -x.
  let rel = -to_pole;
  let theta = atan2(rel.y + 1e-5, rel.x);            // never exactly on the axis row

  // ── Idea 7: magnetopause, magnetosheath and bow shock ──
  // The solar wind squeezes the dipole into a Shue-shaped boundary r0·(2/(1+cosθ))^α facing the sun.
  // Storm Power and bass push the stand-off inward (Chapman–Ferraro pressure balance). Shear along
  // the flanks rolls up Kelvin–Helmholtz billows that grow downstream; outside, shocked plasma
  // streams antisunward through the sheath and a faint bow shock stands ahead of the nose.
  let cosSun = clamp(-rel.x / pole_dist, -1.0, 1.0);
  let psi = acos(cosSun);
  let standoff = mix(1.16, 0.86, u.zoom_params.w) - bass * 0.07;
  let windRate = 1.2 + u.zoom_params.y * 4.0;
  let khPhase = psi * 15.0 - t * windRate * 1.6;
  let kh = (sin(khPhase) + 0.4 * sin(2.0 * khPhase)) * 0.055 * smoothstep(0.35, 1.3, psi);
  let mpShape = standoff * pow(2.0 / max(1.0 + cosSun, 0.12), 0.58);
  let mpD = pole_dist - mpShape - kh;                  // > 0 outside the magnetosphere
  let magIn = smoothstep(0.035, -0.035, mpD);
  let dayside = smoothstep(-0.7, 0.25, cosSun);

  // Color: cyan/blue magnetic lines, orange/red near the pole
  let hue_lines = 0.55 + mids * 0.1;               // blue-cyan
  let hue_corona = 0.05 + bass * 0.05;             // red-orange
  let hue_ring   = fract(0.7 + t * 0.04);          // shifting purple

  let line_col   = hsv2rgb(hue_lines,  0.8, field_line * energy * 2.0);
  let corona_col = hsv2rgb(hue_corona, 0.9, corona);
  let ring_col   = hsv2rgb(hue_ring,   0.7, ring_band);

  // Treble sparkle at field-line intersections: sparse pixels, each twinkling on its own phase
  let sh = hash22(vec2<f32>(global_id.xy));
  let tw = max(1.0 - abs(fract(t * (0.5 + sh.y * 0.8) + sh.y * 7.0) - 0.5) * 3.0, 0.0);
  let spark = step(0.965, sh.x) * tw * tw * treble * 1.2 * field_line;

  // Closed field lines belong to the magnetosphere: they fade in the sheath (Idea 7)
  var col = line_col * mix(0.28, 1.0, magIn) + corona_col * 0.6 + ring_col * 0.5 + spark;
  col += vec3<f32>(0.55, 0.82, 1.15) * chorus * magIn;
  col += vec3<f32>(0.45, 0.55, 0.95) * pauseLedge * field_line * (0.35 + mids * 0.4);

  // ── IDEA 2: storm-expanded auroral oval ──
  // Precipitating particles light an oval around the pole; storm intensity
  // pushes it equatorward (larger radius). The sharp inner edge glows oxygen
  // 557.7 nm green, the diffuse outer crown 630 nm red; curtains fold with the
  // curl flow and carry field-aligned ray striations.
  let oval_r = 0.28 + storm_power * 0.06 + bass * 0.05 + held * 0.05;
  // Angular noise uses an integer lattice period (13 round the circle) so there is no seam at ±π.
  let fold = (fbmWrap(vec2<f32>(theta * (13.0 / 6.2831853), t * flow_speed * 0.15), 13.0) - 0.5) * 0.18 + dot(curl_v, rel / pole_dist) * 0.01;

  // ── Idea 8: substorm breakup ──
  // Akasofu cycle: an onset on the night side, then a bright surge travelling round the oval, bulging
  // poleward and curling into folds, with a violet nitrogen fringe under the hardest precipitation.
  let subCycle = fract(t * (0.085 + u.zoom_params.y * 0.09));
  let onset = smoothstep(0.0, 0.08, subCycle) * (1.0 - smoothstep(0.62, 0.98, subCycle));
  let surgeTheta = subCycle * 3.2 - 0.2;
  let dTh = atan2(sin(theta - surgeTheta), cos(theta - surgeTheta));
  let surge = exp(-dTh * dTh * select(9.0, 1.1, dTh < 0.0)) * onset;
  let radial0 = pole_dist - (oval_r + fold - surge * 0.11);
  let radial = radial0 + sin(dTh * 22.0 + radial0 * 38.0 - t * 3.0) * 0.038 * surge;
  let green_edge = exp(-max(-radial, 0.0) * 60.0) * smoothstep(0.12, 0.0, radial) * step(-0.06, radial);
  let red_crown = exp(-abs(radial - 0.09) * 14.0);
  let rayN = vnoiseWrap(vec2<f32>(theta * (239.0 / 6.2831853), t * (0.6 + treble * 3.0)), 239.0);
  let rays = 0.45 + 0.55 * rayN * rayN;
  let aurora_gain = (0.35 + u.zoom_params.w * 0.5) * (1.0 + bass * 0.4) * (1.0 + held * 0.8) * (1.0 + surge * 2.4);
  let aurora = (green_edge + red_crown * 0.35) * rays * aurora_gain;
  col += (vec3<f32>(0.25, 1.0, 0.45) * green_edge + vec3<f32>(0.9, 0.12, 0.2) * red_crown * 0.35) * rays * aurora_gain;
  // Idea 8: the surge head fills its bulge with breakup light and carries a violet N2 border
  let bulgeFill = smoothstep(0.1, -0.02, radial) * smoothstep(-0.13, -0.03, radial) * surge;
  let fringe = exp(-abs(radial + 0.085) * 34.0) * surge;
  col += (vec3<f32>(0.35, 1.0, 0.55) * bulgeFill * 0.45 + vec3<f32>(0.8, 0.28, 1.0) * fringe * 0.75) * rays * aurora_gain;

  // ── Idea (2026-11-30): Birkeland curtains. Field-aligned current sheets on the
  // poleward and equatorward edges of the oval, rayed like the aurora, brighter at night.
  let nightSide = smoothstep(0.15, -0.55, cosSun);
  let birkPole = exp(-abs(radial + 0.045) * 70.0);
  let birkEq = exp(-abs(radial - 0.175) * 52.0);
  let birkGain = (0.4 + u.zoom_params.w * 0.7) * (0.35 + nightSide);
  col += vec3<f32>(0.72, 0.9, 1.05) * (birkPole * 0.7 + birkEq * 0.45) * rays * birkGain;

  // ── Idea (2026-11-30): SAR arc. A thin, unrayed 630 nm arc between the oval and the
  // plasmapause. It does not follow the oval's fold. Storm Power scales it.
  let sarR = mix(oval_r + 0.14, pauseR, 0.42);
  let sar = exp(-abs(pole_dist - sarR) * 62.0);
  let sarMod = 0.7 + 0.3 * max(cos(theta), 0.0);
  col += vec3<f32>(0.72, 0.04, 0.08) * sar * sarMod * (0.32 + u.zoom_params.w * 0.5);

  // ── Idea 12: transpolar (theta) arc ──
  // Under a northward solar-wind field the polar cap inside the oval carries a sun-aligned arc that
  // bridges day side to night side (the oval plus the arc reads as the letter θ). It drifts slowly
  // dawn↔dusk; mids nudge it by a bounded offset; beaded along its length, Storm Power brightens it.
  let capIn = smoothstep(oval_r + fold - 0.02, oval_r + fold - 0.09, pole_dist);
  let arcY = (oval_r * 0.5) * sin(t * 0.07 + 1.3) + mids * 0.04;
  let arcLine = exp(-abs(rel.y - arcY) * 110.0) + 0.2 * exp(-abs(rel.y - arcY) * 26.0);
  let arcBeads = 0.55 + 0.45 * vnoise(vec2<f32>(rel.x * 16.0 - t * 0.5, arcY * 5.0));
  col += vec3<f32>(0.5, 0.95, 0.62) * arcLine * arcBeads * capIn * (0.75 + u.zoom_params.w * 0.9) * (1.0 + bass * 0.3);

  // ── IDEA 5: reconnection X-point flares ──
  // Where the curl field and the pole's dipole cancel, |B| collapses to a null point (the pinched
  // "X" knots in the line pattern). Field lines reconnect there and fling plasma out along B as
  // twin jets; the flare brightens with storm power and bass.
  let nullness = exp(-b_mag * b_mag * 0.7);
  let jetAxis = abs(dot(rel, field_dir)) / pole_dist;
  let flick = 0.6 + 0.4 * sin(t * (2.0 + flow_speed * 3.0) + energy * 12.0);
  let flare = nullness * (0.5 + 0.5 * jetAxis) * flick * (0.8 + u.zoom_params.w * 1.2) * (1.0 + bass * 0.6);
  col += vec3<f32>(1.0, 0.85, 0.55) * flare * (0.35 + field_line * 0.65) * mix(0.4, 1.0, magIn);

  // ── IDEA 6: radiation-belt drift band ──
  // Trapped electrons between the plasmapause and the auroral oval drift azimuthally round the pole;
  // they mirror-bounce, so the belt is brightest at its two turning shells and beaded where bunches drift.
  let beltC = 0.5 * (pauseR + oval_r);
  let beltW = 0.05 + mids * 0.03;
  let beltX = (pole_dist - beltC) / beltW;
  let mirror = exp(-beltX * beltX * 1.2) * (0.35 + 0.65 * beltX * beltX);
  let drift = pow(0.5 + 0.5 * sin(theta * 9.0 - t * flow_speed * 1.6 + pole_dist * 14.0), 4.0);
  col += vec3<f32>(0.75, 0.55, 1.0) * mirror * (0.3 + drift * 0.9) * (0.5 + treble * 0.6);

  // Idea 7: boundary current sheet, streaming sheath turbulence and bow shock
  let windGain = (0.55 + u.zoom_params.w * 0.6) * (1.0 + bass * 0.4);
  let sheet = exp(-abs(mpD) * 42.0) * dayside;
  let sheathBand = (1.0 - magIn) * smoothstep(0.34, 0.02, mpD) * dayside;
  let bowShock = exp(-abs(pole_dist - mpShape * 1.34) * 48.0) * smoothstep(0.0, 0.8, cosSun);
  var turb = 0.0;
  if (sheathBand > 0.0 || bowShock > 0.004) {
    turb = vnoise(vec2<f32>(psi * 9.0 - t * windRate, mpD * 26.0 + rel.y * 3.0));
  }
  col += vec3<f32>(0.5, 0.92, 1.1) * sheet * windGain * 0.85;
  col += vec3<f32>(1.15, 0.45, 0.3) * sheathBand * turb * turb * windGain * 1.1;
  col += vec3<f32>(0.85, 0.7, 1.0) * bowShock * (0.4 + 0.6 * turb) * windGain * 0.55;

  // Shock fronts
  col += vec3<f32>(0.6, 0.7, 1.3) * shock * (0.7 + bass * 0.5);

  // Vignette
  let r = length(p / vec2<f32>(aspect, 1.0));
  col *= 1.0 - smoothstep(0.7, 1.3, r);

  // Single ACES tonemap
  col = aces(col * 1.1);

  // ── Idea 11: westward-surge afterglow (THE READ) ──
  // When the substorm surge has passed, the aurora it lit does not go dark at once: oxygen 557.7 nm
  // green (lifetime ~0.7 s) quenches first while 630 nm red (~110 s) lingers, so the surge leaves a
  // reddening trail behind it round the oval and flickering rays leave embers. Display space (A and C
  // are ACES display colour). Only aurora-hued history (green or red above blue — cyan field lines, white
  // flares and another effect's picture in C are rejected) inside the auroral zone; per-channel decay < 1,
  // capped near the current level and merged with max(): it can never darken or run away, zero C is a no-op
  // and a still frame is unchanged.
  let prevC = textureLoad(dataTextureC, clamp(coord, vec2<i32>(0), vec2<i32>(dims) - vec2<i32>(1)), 0);
  let auroraHue = smoothstep(0.05, 0.25, max(prevC.g, prevC.r) - prevC.b);
  let auroraZone = smoothstep(0.2, 0.08, abs(radial - 0.02));
  let afterglow = prevC.rgb * vec3<f32>(0.955, 0.84, 0.88) * (auroraHue * auroraZone);
  col = max(col, min(afterglow, col * 1.35 + vec3<f32>(0.02)));

  // Alpha: field-line brightness + corona + aurora + shock, boosted while held
  let click_burst = 1.0 + held * 0.8;
  let luma = dot(col, vec3<f32>(0.299, 0.587, 0.114));
  let alpha = clamp((luma * 0.55 + field_line * 0.3 + corona * 0.1 + aurora * 0.2 + shock * 0.3) * click_burst, 0.0, 1.0);

  // Depth: pole proximity = near (depth ~1), edges = far
  let depth = clamp(1.0 - pole_dist * 0.4, 0.0, 1.0);

  let final_color = vec4<f32>(col, alpha);
  textureStore(writeTexture,      coord, final_color);
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
  textureStore(dataTextureA,      coord, final_color);
}
