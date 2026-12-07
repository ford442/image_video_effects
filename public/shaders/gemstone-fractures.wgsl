// ═══════════════════════════════════════════════════════════════
//  Gemstone Fractures - Physical Light Transmission with Alpha
//  Category: distortion
//  Features: voronoi shards, rotation, internal fractures, audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-11-08, 2026-11-28, 2026-11-30, 2026-12-06
//  Ideas: rutile silk needles; pointer-lit star asterism; rotation pleochroism; conchoidal shell ridges; total-internal-reflection rim; dispersive fire flashes; hexagonal growth colour zoning (Beer-Lambert, §12.2F); birefringent facet doubling; pavilion facets round an octagonal table that refract wedge by wedge and scintillate with the light (Snell vector refraction, §12.2F); feather flash (barbed internal cracks that reflect silver when the light is square to them); phosphorescent afterglow (blue hold of last frame's flashes from dataTextureC, §12.9 I); included crystal with tension halo
//  A packing: ACES display RGBA (rgb = shaded shard colour, a = transmission alpha)
// ═══════════════════════════════════════════════════════════════
// Simulates fractured gemstone with variable purity/transmission. Each
// Voronoi shard shows the image rotated about its OWN cell centre (HEAD
// pivoted on the screen centre, sending far shards into repeat-sampler
// seams) by a static angle plus a bounded sin oscillation (HEAD's
// time*angle spin grew without limit).
// Audio (plasmaBuffer[0].xyz only): bass -> asterism star intensity,
// treble -> silk needle sparkle. Mouse (zoom_config.yz) is the light
// position: needle glint, star offset, facet flashes and feather flash follow
// it; held brightens stars. Bass also lifts the feather flash.

#include "_prelude.wgsl"

const IOR_QUARTZ: f32 = 1.54;
const IOR_DIAMOND: f32 = 2.42;
const PI: f32 = 3.14159265;

fn hash22(p: vec2<f32>) -> vec2<f32> {
    var p3 = fract(vec3<f32>(p.xyx) * vec3<f32>(.1031, .1030, .0973));
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.xx + p3.yz) * p3.zy);
}

fn hash21(p: vec2<f32>) -> f32 {
    var p3 = fract(vec3<f32>(p.xyx) * .1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

fn rot2(a: f32) -> mat2x2<f32> {
    let c = cos(a);
    let s = sin(a);
    return mat2x2<f32>(c, -s, s, c);
}

fn fresnelSchlick(cosTheta: f32, F0: f32) -> f32 {
    return F0 + (1.0 - F0) * pow(1.0 - cosTheta, 5.0);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Idea 1 — rutile silk needles. pc is the pixel in the shard's crystal frame
// (st units, cell ~1). Three needle families 60° apart; each family tiles its
// own (along, across) frame and hash-places at most one short segment per tile,
// fully inside the tile so no neighbour search is needed. Lines are ~1.5 px
// (AA band is pixel-sized, never sub-pixel). Glint = sheen when the light
// direction Lc (crystal frame) is perpendicular to the needle; twinkle phase is
// per needle and treble sharpens it into sparkle.
// Returns (needle coverage, glinting light).
fn rutileSilk(pc: vec2<f32>, cellId: vec2<f32>, Lc: vec2<f32>, px: f32,
              density: f32, time: f32, treble: f32) -> vec2<f32> {
    let sB = max(0.09, 7.0 * px);   // across-needle spacing
    let sA = sB * 3.3;              // along-needle tile length
    var cover = 0.0;
    var light = 0.0;
    for (var k = 0; k < 3; k++) {
        let phi = f32(k) * PI / 3.0;
        let dir = vec2<f32>(cos(phi), sin(phi));
        let nrm = vec2<f32>(-dir.y, dir.x);
        let fk = f32(k);
        let a = dot(pc, dir) + fk * 1.37;
        let b = dot(pc, nrm) + fk * 2.11;
        let tile = floor(vec2<f32>(a / sA, b / sB));
        let fr = fract(vec2<f32>(a / sA, b / sB));
        let n = hash22(tile + cellId * 17.0 + vec2<f32>(fk * 31.7, fk * 13.3));
        if (n.x < density) {
            let halfLen = sA * (0.18 + 0.27 * n.y);
            let acrossPos = (0.3 + 0.4 * fract(n.x * 7.13 + n.y * 3.7)) * sB;
            let over = max(abs(fr.x * sA - 0.5 * sA) - halfLen, 0.0);
            let dB = abs(fr.y * sB - acrossPos);
            let dist = length(vec2<f32>(over, dB));
            let line = 1.0 - smoothstep(0.5 * px, 1.5 * px, dist);
            let sheen = pow(abs(dot(Lc, nrm)), 6.0);
            let tw = 0.5 + 0.5 * sin(time * (1.5 + 3.0 * n.y) + n.x * 40.0);
            let sparkle = 0.45 + 0.55 * tw + treble * 2.0 * tw * tw * tw;
            cover = max(cover, line);
            light += line * (0.25 + 0.75 * sheen) * sparkle;
        }
    }
    return vec2<f32>(cover, light);
}

// Idea 2 — star asterism. Silk needles scatter light into bands perpendicular
// to themselves, so the six rays run along the three needle NORMALS (crystal
// frame, rotating with the shard). q is the pixel relative to the star centre
// in crystal frame; rays are ~1–3 px wide (width floored at 1.2 px).
fn asterism(qc: vec2<f32>, px: f32) -> f32 {
    let w = max(1.2 * px, 0.012);
    var rays = 0.0;
    for (var k = 0; k < 3; k++) {
        let phi = f32(k) * PI / 3.0;
        let dir = vec2<f32>(cos(phi), sin(phi));
        let nrm = vec2<f32>(-dir.y, dir.x);
        let along = dot(qc, nrm);
        let across = dot(qc, dir);
        rays += exp(-abs(across) / w) * exp(-abs(along) * 3.5);
    }
    let core = exp(-dot(qc, qc) * 60.0);
    return rays * 0.6 + core * 0.8;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) { return; }
    let coord = vec2<i32>(global_id.xy);
    var uv = vec2<f32>(global_id.xy) / resolution;
    let aspect = resolution.x / resolution.y;
    let time = u.config.x;

    // ═══════════════════════════════════════════════════════════════
    // Parameters:
    // x: scale (facet size)
    // y: refraction + IOR
    // z: rotationBase
    // w: fractureDensity (affects transmission)
    // ═══════════════════════════════════════════════════════════════
    
    let scale = u.zoom_params.x * 20.0 + 2.0;
    let iorMix = u.zoom_params.y;
    let refraction = u.zoom_params.y * 0.05;
    let rotationBase = u.zoom_params.z;
    let fractureDensity = u.zoom_params.w; // 0 = pure, 1 = heavily fractured

    let audio = plasmaBuffer[0].xyz;
    let bass = clamp(audio.x, 0.0, 1.5);
    let treble = clamp(audio.z, 0.0, 1.5);
    let mouse = u.zoom_config.yz;           // 0..1, y=0 top (same as uv)
    let held = u.zoom_config.w > 0.5;
    
    let ior = mix(IOR_QUARTZ, IOR_DIAMOND, iorMix);
    let F0 = pow((ior - 1.0) / (ior + 1.0), 2.0);

    let aspectVec = vec2<f32>(aspect, 1.0);
    let st = uv * aspectVec * scale;
    let i_st = floor(st);
    let f_st = fract(st);
    let px = scale / resolution.y;          // one pixel in st units

    // Voronoi / Cellular logic. F1/F2 start far away: an animated point can sit
    // more than 1 cell from the pixel, and HEAD's 1.0 start left ~6 % of pixels
    // with a clamped F2 (false facet edges) and ~0.2 % with no owning shard.
    var m_dist = 8.0;
    var second_dist = 8.0;
    var m_point = vec2<f32>(0.0);
    var cell_id = vec2<f32>(0.0);
    var m_rel = vec2<f32>(0.0);             // pixel minus cell centre (st)
    var s_rel = vec2<f32>(0.0);             // pixel minus 2nd-nearest centre (st)

    for (var y = -1; y <= 1; y++) {
        for (var x = -1; x <= 1; x++) {
            let neighbor = vec2<f32>(f32(x), f32(y));
            let point = hash22(i_st + neighbor);
            // Animate point
            let animPoint = 0.5 + 0.5 * sin(time * 0.5 + 6.2831 * point);
            let diff = neighbor + animPoint - f_st;
            let dist = length(diff);

            if (dist < m_dist) {
                second_dist = m_dist;
                s_rel = m_rel;
                m_dist = dist;
                m_point = point;
                cell_id = i_st + neighbor;
                m_rel = -diff;
            } else if (dist < second_dist) {
                second_dist = dist;
                s_rel = -diff;
            }
        }
    }

    // Refraction based on cell ID. HEAD FIX: static tilt kept (±5z rad),
    // but the spin is now a bounded oscillation (±1.5z rad) instead of the
    // unbounded time * angle ramp.
    let cellHash = m_point; // == hash22(cell_id)
    let spin = (cellHash.y - 0.5) * rotationBase * 3.0 * sin(time * 0.35 + 6.2831 * cellHash.x);
    let rotAngle = (cellHash.x - 0.5) * rotationBase * 10.0 + spin;
    let c = cos(rotAngle);
    let s = sin(rotAngle);

    // HEAD FIX: rotate the UV space locally around the SHARD's own centre
    // (aspect-corrected), so every shard stays on its own patch of image.
    let centerSt = st - m_rel;
    let centerUV = centerSt / (scale * aspectVec);
    let fromCenter = (uv - centerUV) * aspectVec;
    let rotFromCenter = vec2<f32>(
        fromCenter.x * c - fromCenter.y * s,
        fromCenter.x * s + fromCenter.y * c
    );
    var sampleUV = centerUV + rotFromCenter / aspectVec;

    // Per-cell fracture amount (also drives purity below).
    let cellFracture = hash21(cell_id);

    // Pointer-as-light: direction from this shard's centre to the mouse,
    // expressed in the shard's crystal frame (rotates with the shard).
    let mouseSt = mouse * aspectVec * scale;
    let md = mouseSt - centerSt;
    let L = md / max(length(md), 1e-3);
    let crystal = rot2(rotAngle);
    let Lc = crystal * L;
    let pc = crystal * m_rel;

    // ── Idea 9: pavilion facets (§12.2F Snell vector refraction) ─────────
    // A cut stone does not refract as one flat window: eight pavilion facets
    // sit round a central table. Each wedge has its own tilted normal, so the
    // view ray bends by Snell's law with the slider's IOR and the picture
    // breaks wedge by wedge. The wedges flash or fall dark as the light angle
    // sweeps across them (scintillation), with a thin arris between them.
    let turn = atan2(pc.y, pc.x + 1e-6) * (8.0 / (2.0 * PI)) + 8.0;
    let wedge = floor(turn);
    let wedgeAng = (wedge + 0.5) * (2.0 * PI / 8.0);
    let wedgeDir = vec2<f32>(cos(wedgeAng), sin(wedgeAng));
    let pr = length(pc);
    // Distance measured square to the wedge's own table edge (an octagon).
    let tableR = pr * cos((turn - wedge - 0.5) * (2.0 * PI / 8.0));
    let girdle = smoothstep(0.16 - px, 0.16 + px, tableR);      // 0 on the table
    let facetN = normalize(vec3<f32>(wedgeDir * 0.75, 1.0));
    let bent = refract(vec3<f32>(0.0, 0.0, -1.0), facetN, 1.0 / ior);
    let facetShiftSt = (bent.xy / max(-bent.z, 0.2)) * 0.30 * girdle * crystal; // back to screen frame
    let facetShift = facetShiftSt / (scale * aspectVec);

    // Chromatic aberration with dispersion
    let dispersion = (ior - 1.0) * 0.3;
    sampleUV += facetShift;          // Idea 9: the facet's refracted offset
    let uvR = clamp(sampleUV + vec2<f32>(refraction * (1.0 + dispersion), 0.0), vec2<f32>(0.0), vec2<f32>(1.0));
    let uvG = clamp(sampleUV, vec2<f32>(0.0), vec2<f32>(1.0));
    let uvB = clamp(sampleUV - vec2<f32>(refraction * (1.0 - dispersion), 0.0), vec2<f32>(0.0), vec2<f32>(1.0));
    let r = textureSampleLevel(readTexture, u_sampler, uvR, 0.0).r;
    let g = textureSampleLevel(readTexture, u_sampler, uvG, 0.0).g;
    let b = textureSampleLevel(readTexture, u_sampler, uvB, 0.0).b;

    var color = vec3<f32>(r, g, b);

    // Per-cell fracture amount, purity (inverse of fracture) and optical path
    // length through the shard (longer near edges).
    let effectiveFracture = fractureDensity * (0.5 + 0.5 * cellFracture);
    let purity = 1.0 - effectiveFracture;
    let pathLength = mix(0.05, 0.4, m_dist) / max(purity, 0.1);

    // Shard c-axis (per-cell hash plus its rotation angle).
    let axisAngle = hash21(cell_id + vec2<f32>(19.1, 7.3)) * PI + rotAngle;
    let pleoMix = 0.5 + 0.5 * cos(2.0 * axisAngle);
    let pleoStrength = 0.3 + 0.45 * iorMix;

    // ── Idea 8: birefringent facet doubling ──────────────────────────────
    // An anisotropic gem splits the view into two rays. The extraordinary ray
    // lands displaced along the projected c-axis (further for higher IOR and a
    // longer path) and carries the OTHER pleochroic colour, so image edges
    // inside a clean shard double with a two-tone fringe. Shards viewed near
    // their optic axis (low inclination) barely double.
    let cAxis = vec2<f32>(cos(axisAngle), sin(axisAngle));
    let inclination = hash21(cell_id + vec2<f32>(41.3, 2.7));
    let split = (0.011 + 0.022 * iorMix) * (0.6 + 1.2 * min(pathLength, 0.8)) * (0.3 + 0.7 * inclination);
    let eUV = clamp(sampleUV + cAxis * split / aspectVec, vec2<f32>(0.0), vec2<f32>(1.0));
    let eHue = mix(vec3<f32>(1.10, 0.97, 0.76), vec3<f32>(0.78, 0.86, 1.14), pleoMix);
    let eRay = textureSampleLevel(readTexture, u_sampler, eUV, 0.0).rgb * eHue;
    color = mix(color, eRay, 0.5 * clamp(purity, 0.0, 1.0) * smoothstep(0.0, 0.5, inclination));

    // ═══════════════════════════════════════════════════════════════
    // Idea 3 — pleochroism: body tint swings between two hues (iolite:
    // violet-blue vs honey) by cos(2θ) of the c-axis. Strength follows IOR
    // (zoomParam2).
    // ═══════════════════════════════════════════════════════════════
    let pleoHue = mix(vec3<f32>(0.80, 0.84, 1.10), vec3<f32>(1.08, 0.97, 0.78), pleoMix);
    color *= mix(vec3<f32>(1.0), pleoHue, pleoStrength);

    // ═══════════════════════════════════════════════════════════════
    // Physical Transmission & Fracture Effects
    // ═══════════════════════════════════════════════════════════════
    
    // Distance from cell center affects angle
    let cosTheta = 1.0 - m_dist; // Approximate
    let fresnel = fresnelSchlick(clamp(cosTheta, 0.0, 1.0), F0);
    
    // Absorption increases with fractures
    let absorptionCoeff = mix(0.2, 4.0, effectiveFracture);
    let absorption = exp(-absorptionCoeff * pathLength);
    
    // Edge distance for highlighting
    let edgeDist = second_dist - m_dist;
    let edgeFactor = smoothstep(0.02, 0.0, edgeDist);
    
    // Transmission coefficient
    let transmission = absorption * (1.0 - fresnel) * purity;
    
    // Add fracture lines (reduce transmission at cell boundaries)
    let fractureLine = smoothstep(0.01, 0.0, edgeDist) * effectiveFracture;

    // ── Idea 7: hexagonal growth colour zoning (Beer-Lambert, §12.2F) ────
    // Corundum and quartz grow in hexagonal shells, richer or poorer in the
    // colouring ion, and only some stones show it. The shells sit on the same
    // three axes as the silk. Each channel is absorbed by exp(-k · zone ·
    // path); k follows the shard's pleochroic axis (violet-blue stones eat
    // red/green, honey eats blue). `zone` swings about 0, so the mean
    // brightness stays put.
    let gp = pc - (hash22(cell_id + vec2<f32>(11.9, 5.3)) - 0.5) * 0.5;
    let hexR = max(abs(gp.x), max(abs(dot(gp, vec2<f32>(0.5, 0.8660254))),
                                  abs(dot(gp, vec2<f32>(-0.5, 0.8660254)))));
    let zoneFreq = 2.2 + 1.8 * hash21(cell_id + vec2<f32>(8.2, 23.4));
    let zonePhase = 6.2831853 * (hexR * zoneFreq + cellHash.x * 7.0);
    let zoneWave = sin(zonePhase) + 0.6 * sin(zonePhase * 2.3 + 2.0);  // uneven shell widths
    let zoneAA = smoothstep(4.0, 9.0, 1.0 / max(px * zoneFreq * 2.3, 1e-4)); // fade when shells near pixel size
    let zoned = smoothstep(0.2, 0.65, hash21(cell_id + vec2<f32>(27.5, 13.1)));
    let zone = (smoothstep(-0.7, 0.9, zoneWave) - 0.5) * zoned * zoneAA;
    let zoneK = mix(vec3<f32>(0.90, 0.75, 0.12), vec3<f32>(0.08, 0.40, 1.00), pleoMix);
    let zonePath = 0.55 + 1.2 * min(pathLength, 0.8);
    color *= exp(-zoneK * (zone * zonePath * (0.35 + 0.85 * pleoStrength)));

    // Idea 9 applied: facet scintillation. The flash pattern turns three times
    // as fast as the light and alternates between neighbouring wedges; the
    // arris is a ~1 px bevel line from the table to the wall.
    let odd = wedge - 2.0 * floor(wedge * 0.5);
    let lightAng = atan2(Lc.y, Lc.x + 1e-6);
    let flash = sin(3.0 * (wedgeAng - lightAng) + odd * PI + cellHash.x * 6.2831853);
    let blaze = clamp(flash * 1.7, -1.0, 1.0);                  // flat bright / dark wedges
    let facetGain = 0.98 + (0.17 + 0.12 * iorMix) * blaze + 0.09 * max(blaze, 0.0);
    let tableGain = 1.04;
    color *= mix(tableGain, facetGain, girdle);
    let arrisAng = min(fract(turn), 1.0 - fract(turn)) * (2.0 * PI / 8.0);
    let arrisD = min(arrisAng * pr + (1.0 - girdle) * 8.0, abs(tableR - 0.16));
    let arris = (1.0 - smoothstep(0.3 * px, 1.1 * px, arrisD)) * smoothstep(0.02, 0.12, edgeDist);
    color += vec3<f32>(0.75, 0.85, 1.0) * arris * (0.012 + 0.075 * max(blaze, 0.0));

    // Idea 1 — rutile silk needles (density rises with fractureDensity).
    let needleDensity = 0.25 + 0.6 * fractureDensity;
    let silk = rutileSilk(pc, cell_id, Lc, px, needleDensity, time, treble);
    let silkCol = vec3<f32>(1.0, 0.86, 0.55); // golden rutile
    color = color * (1.0 - 0.12 * silk.x) + silkCol * silk.y * 0.35;

    // Idea 2 — star asterism: centre offset toward the light (bounded to
    // 0.35 cell), so each shard's star glides with the mouse. Bass and a
    // held pointer brighten it; fades before the fracture line.
    let starOff = md / (1.0 + length(md)) * 0.35;
    let qc = crystal * (m_rel - starOff);
    var starGain = (0.2 + 0.6 * needleDensity) * (0.7 + 0.9 * bass) * (0.6 + 0.4 * cellHash.y);
    if (held) { starGain *= 1.35; }
    let star = asterism(qc, px) * starGain * smoothstep(0.0, 0.08, edgeDist);
    color += vec3<f32>(1.0, 0.95, 0.85) * star;
    
    // ── Idea 10: feather flash ───────────────────────────────────────────
    // A "feather" is a flat internal crack. Some shards hold one (more as
    // Fracture Density rises): a lens-shaped, finely stepped veil that is only
    // faintly milky until the light is square to it, when the whole plane
    // reflects like silver. It also blocks transmission (alpha).
    let featherSeed = hash22(cell_id + vec2<f32>(53.1, 17.7));
    var feather = 0.0;
    var featherGlow = 0.0;
    if (hash21(cell_id + vec2<f32>(6.4, 61.2)) < 0.08 + 0.62 * fractureDensity) {
        let fAng = featherSeed.x * PI;
        let fAxis = vec2<f32>(cos(fAng), sin(fAng));
        let fNorm = vec2<f32>(-fAxis.y, fAxis.x);
        let rel = pc - (featherSeed - 0.5) * 0.36;
        let fa = dot(rel, fAxis);
        let fb = dot(rel, fNorm) + 0.9 * fa * fa * (featherSeed.y - 0.5);   // gently curved
        let halfLen = 0.30 + 0.16 * featherSeed.y;
        let lens = 1.0 - (fa * fa) / (halfLen * halfLen);
        let halfW = max(lens, 0.0) * (0.11 + 0.07 * featherSeed.x);
        // Chevron barbs run off the midrib (the crack's cleavage steps); faded out
        // when their period nears the pixel size.
        let barbFreq = 58.0;
        let barbAA = smoothstep(2.5, 4.5, 6.2831853 / max(px * barbFreq * 1.7, 1e-4));
        let barbPhase = (fa - abs(fb) * 1.35) * barbFreq + featherSeed.y * 20.0;
        let barbs = 0.5 + 0.5 * cos(barbPhase) * barbAA;
        // Ragged edge: barbs poke past the lens by different lengths.
        let ragged = (barbs - 0.5) * 0.05 + 0.014 * sin(fa * 33.0 + featherSeed.x * 30.0);
        feather = (1.0 - smoothstep(0.25, 1.15, abs(fb) / max(halfW + ragged, 1e-3)))
            * smoothstep(0.0, 0.35, lens);
        let rib = (1.0 - smoothstep(0.4 * px, 1.6 * px, abs(fb))) * smoothstep(0.0, 0.35, lens);
        let square = abs(dot(Lc, fNorm));
        featherGlow = pow(square, 8.0);
        let veil = (0.13 + 0.50 * featherGlow * (0.85 + 0.3 * bass)) * (0.25 + 1.15 * barbs * barbs);
        let silver = mix(vec3<f32>(0.78, 0.86, 0.92), vec3<f32>(1.30, 1.24, 1.10), featherGlow);
        color = mix(color, silver, clamp(feather * veil, 0.0, 0.85));
        color += silver * rib * (0.05 + 0.18 * featherGlow);
    }

    // ── Idea 12: included crystal with tension halo ──────────────────────
    // Some shards trapped a tiny prismatic crystal (garnet / zircon) while
    // growing. It expanded more than its host and cracked a flat disc round
    // itself: a dark hexagonal speck inside a bright halo ring that lights up
    // when the light is square to the disc.
    let incSeed = hash22(cell_id + vec2<f32>(71.3, 29.9));
    if (incSeed.x < 0.35 + 0.3 * fractureDensity) {
        let ip = pc - (incSeed - 0.5) * 0.5;
        let ir = 0.022 + 0.02 * incSeed.y;
        let ihex = max(abs(ip.x), max(abs(dot(ip, vec2<f32>(0.5, 0.8660254))),
                                       abs(dot(ip, vec2<f32>(-0.5, 0.8660254)))));
        let speck = 1.0 - smoothstep(ir - px, ir + px, ihex);
        let haloR = ir * 3.2;
        let haloD = length(ip * vec2<f32>(1.0, 1.0 + 0.6 * incSeed.y));
        let halo = exp(-abs(haloD - haloR) / max(1.2 * px, ir * 0.35)) * smoothstep(ir, ir * 1.6, haloD);
        let discLit = 0.35 + 0.65 * pow(abs(dot(Lc, vec2<f32>(cos(incSeed.y * 9.0), sin(incSeed.y * 9.0)))), 4.0);
        color = color * (1.0 - 0.75 * speck) + vec3<f32>(0.18, 0.02, 0.03) * speck;
        color += vec3<f32>(0.95, 0.92, 0.85) * halo * discLit * 0.55 * (1.0 - speck);
    }

    // ═══════════════════════════════════════════════════════════════
    // Idea 4 — total-internal-reflection rim. Light hitting the shard wall
    // past the critical angle (asin(1/ior)) reflects back inside, so a band
    // just inside each boundary shows the shard interior MIRRORED back off the
    // wall. Wall normal = direction between the two nearest centres (st);
    // band width grows with IOR (diamond keeps more light trapped).
    // ═══════════════════════════════════════════════════════════════
    let wallN = normalize(s_rel - m_rel + vec2<f32>(1e-5));   // inward wall normal (neighbour → this centre)
    let wallD = edgeDist * 0.5;                               // ≈ distance to the wall (st)
    let tirBand = (0.05 + 0.08 * iorMix);
    let tirW = smoothstep(tirBand, tirBand * 0.25, edgeDist) * smoothstep(0.0, 0.012, edgeDist);
    let mirrorUV = clamp(sampleUV + (wallN * wallD * 2.0 + wallN * tirBand) / (scale * aspectVec),
                         vec2<f32>(0.0), vec2<f32>(1.0));
    let mirrorCol = textureSampleLevel(readTexture, u_sampler, mirrorUV, 0.0).rgb;
    color = mix(color, mirrorCol * (0.75 + 0.5 * fresnel) * mix(vec3<f32>(1.0), pleoHue, pleoStrength), tirW * (0.45 + 0.4 * iorMix));

    // ═══════════════════════════════════════════════════════════════
    // Idea 5 — conchoidal shell ridges. Fractured quartz breaks in curved,
    // shell-like ripples radiating from an impact point on the wall. Each
    // shard gets a hashed impact point; ridges are concentric arcs from it,
    // fading away from the fracture line. Count/contrast follow fractureDensity.
    // ═══════════════════════════════════════════════════════════════
    let impact = (hash22(cell_id + vec2<f32>(3.7, 9.1)) - 0.5) * 0.6 + wallN * 0.35;
    let shellR = length(m_rel - impact);
    let ridge = 0.5 + 0.5 * cos(shellR * (28.0 + 30.0 * cellFracture));
    let shellFade = smoothstep(0.25, 0.0, edgeDist) * effectiveFracture;
    let ridgeAA = smoothstep(2.5, 5.0, 6.2831 / max(px * (28.0 + 30.0 * cellFracture), 1e-4)); // fade when period < ~3 px
    let shell = (ridge - 0.5) * shellFade * ridgeAA;
    color *= 1.0 + 0.3 * shell;
    color += vec3<f32>(0.9, 0.95, 1.0) * max(shell, 0.0) * 0.25 * fresnel * 4.0;

    // ═══════════════════════════════════════════════════════════════
    // Idea 6 — dispersive fire. Facet edges facing the light (pointer) split
    // white light into a short spectral flash (IOR raises dispersion). Hue is
    // the angle between the wall normal and the light; bass makes it flare.
    // ═══════════════════════════════════════════════════════════════
    let facing = max(dot(wallN, -L), 0.0);
    let fireHue = fract(dot(wallN, L) * 0.5 + 0.5 + cellHash.x * 0.3 + time * 0.05);
    let fireCol = clamp(abs(fract(fireHue + vec3<f32>(0.0, 0.667, 0.333)) * 6.0 - 3.0) - 1.0, vec3<f32>(0.0), vec3<f32>(1.0));
    let fireW = smoothstep(0.035, 0.0, edgeDist) * pow(facing, 3.0) * dispersion * (1.2 + 1.5 * bass);
    color += fireCol * fireW;

    // Specular on edges
    let specular = edgeFactor * fresnel * 0.5;
    color += vec3<f32>(specular);
    
    // Fracture tint (internal scattering)
    let fractureTint = mix(vec3<f32>(1.0), vec3<f32>(0.9, 0.85, 0.8), effectiveFracture);
    color = color * fractureTint;

    color = acesToneMap(max(color, vec3<f32>(0.0)));

    // ── Idea 11: phosphorescent afterglow (§12.9 I chroma-preserving decay)
    // Some diamonds glow blue for a moment after strong light. C is last
    // frame's A (ACES display colour), so the hold happens in display space:
    // only last frame's bright flashes (star cores, fire, feather flash,
    // glinting silk) are kept, decayed per channel (r x0.70, g x0.86, b x0.95: the blue lingers), and
    // combined by max(). A static texel is never smeared (max(c, k c) = c),
    // the gain stays below 1, and an all-zero or foreign C fades within ~0.4 s.
    let prevA = textureLoad(dataTextureC, coord, 0);
    let prevL = dot(prevA.rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
    let glowMask = smoothstep(0.42, 0.75, prevL);
    let afterglow = clamp(prevA.rgb * vec3<f32>(0.70, 0.86, 0.95), vec3<f32>(0.0), vec3<f32>(1.0)) * glowMask;
    color = max(color, afterglow);

    // Alpha based on transmission
    let alpha = clamp(transmission * (1.0 - fractureLine) * (1.0 - feather * (0.2 + 0.25 * featherGlow)),
                      0.3, 1.0);

    textureStore(writeTexture, coord, vec4<f32>(color, alpha));
    // A: display RGBA (nothing reads it back; this effect has no feedback)
    textureStore(dataTextureA, coord, vec4<f32>(color, alpha));
    
    // Pass depth
    let d = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    textureStore(writeDepthTexture, coord, vec4<f32>(d, 0.0, 0.0, 0.0));
}
