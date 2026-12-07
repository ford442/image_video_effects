// ═══════════════════════════════════════════════════════════════
//  Crystal Illuminator - Physical Light Transmission with Alpha
//  Category: interactive-mouse
//  Features: mouse-driven, audio-reactive, upgraded-rgba, alpha-transmission, physical-refraction
//  Complexity: High
//  Upgraded: 2026-11-09, 2026-11-29, 2026-11-30, 2026-12-07
//  Ideas: Snell vector refraction through the facet (§12.2F); total internal reflection past the critical angle (ior sets the TIR share); arris bevel glints along facet seams; click glint front per whole facet; pavilion star seen through the crown (soft per-triangle share of TIR); Cauchy dispersion fire (§12.2F); culet pin; rutile silk; phosphorescence after the lamp (C read: lamp excitation the stone held, kept in A.a, fades out as a blue glow); birefringent doubling (ordinary + extraordinary image per facet, none for diamond)
//  A packing: A.rgb = ACES display RGB (= writeTexture rgb); A.a = -7 - (lamp excitation E, 0..2) = phosphorescence
//             history (C.a in [-9.1, -6.99] = ours). writeTexture alpha = transmission, unchanged.
//  Simulates faceted glass/gemstone with physical transmission
//  Rescue: HEAD did not compile (duplicate `aspect`, `__finalRGB`); full-screen rainbow clock rings cut (not a crystal artifact)
// ═══════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

// Refractive indices
const IOR_QUARTZ: f32 = 1.54;
const IOR_DIAMOND: f32 = 2.42;
const IOR_SAPPHIRE: f32 = 1.77;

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

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Fresnel-Schlick approximation
fn fresnelSchlick(cosTheta: f32, F0: f32) -> f32 {
    return F0 + (1.0 - F0) * pow(1.0 - cosTheta, 5.0);
}

// Fresnel reflectance with IOR
fn fresnelIOR(cosTheta: f32, ior: f32) -> f32 {
    let F0 = pow((ior - 1.0) / (ior + 1.0), 2.0);
    return fresnelSchlick(cosTheta, F0);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
        return;
    }
    let coord = vec2<i32>(global_id.xy);
    let uv = vec2<f32>(global_id.xy) / resolution;
    let aspect = resolution.x / resolution.y;
    let mouse = u.zoom_config.yz;
    let time = u.config.x;
    let bass = plasmaBuffer[0].x;
    let treble = plasmaBuffer[0].z;

    // ═══════════════════════════════════════════════════════════════
    // Parameters:
    // x: cell_density (facet size)
    // y: refraction_strength + IOR mix
    // z: light_power
    // w: crystal purity
    // ═══════════════════════════════════════════════════════════════
    let cell_density = mix(5.0, 30.0, u.zoom_params.x);
    let iorMix = u.zoom_params.y; // 0 = quartz, 1 = diamond
    let light_power = u.zoom_params.z * 2.0 * (1.0 + bass * 0.3);
    let purity = u.zoom_params.w;
    let roughness = (1.0 - purity) * 0.5;

    // Calculate IOR
    let ior = mix(IOR_QUARTZ, IOR_DIAMOND, iorMix);

    // Voronoi Grid
    let uv_scaled = uv * cell_density;
    let uv_id = floor(uv_scaled);
    let uv_st = fract(uv_scaled);

    var min_dist = 100.0;
    var second_min_dist = 100.0;
    var cell_center = vec2<f32>(0.0);
    var second_center = vec2<f32>(0.0);
    var cell_id = vec2<f32>(0.0);

    // Search 3x3 neighbors (also remember the 2nd-nearest site: it gives the seam direction)
    for (var y = -1; y <= 1; y++) {
        for (var x = -1; x <= 1; x++) {
            let neighbor = vec2<f32>(f32(x), f32(y));
            let seed = hash22(uv_id + neighbor);

            // Animate seeds slightly for organic feel
            let anim = 0.5 + 0.5 * sin(time * 0.5 + 6.2831 * seed);
            let p = neighbor + seed * anim;

            let dist = length(uv_st - p);

            if (dist < min_dist) {
                second_min_dist = min_dist;
                second_center = cell_center;
                min_dist = dist;
                cell_center = p;
                cell_id = uv_id + neighbor;
            } else if (dist < second_min_dist) {
                second_min_dist = dist;
                second_center = p;
            }
        }
    }

    // Facet Normal Calculation
    let n_hash = hash22(cell_id + vec2<f32>(12.34, 56.78));
    var facet_normal = normalize(vec3<f32>(n_hash.x - 0.5, n_hash.y - 0.5, 0.5));

    // Mix with smooth normal based on distance from center
    let local_uv = uv_st - cell_center;
    let curvature = vec3<f32>(local_uv, sqrt(max(0.0, 1.0 - dot(local_uv, local_uv))));
    facet_normal = normalize(mix(facet_normal, curvature, roughness));

    // Distance to the seam between this facet and its neighbour
    let edge_dist = second_min_dist - min_dist;

    // ── Idea 3: arris bevel ───────────────────────────────────────────
    // A cut gem's facets meet in chamfered ridges (arrises). Inside a narrow band
    // of edge_dist the normal tilts toward the neighbouring site, so each seam is
    // a small V-groove: it refracts hard and one slope catches the lamp.
    let seam_dir = normalize(second_center - cell_center + vec2<f32>(1e-5, 0.0));
    let bevel = 1.0 - smoothstep(0.0, 0.16, edge_dist);
    let bevel_n = normalize(vec3<f32>(seam_dir * 0.95, 1.0));
    facet_normal = normalize(mix(facet_normal, bevel_n, bevel * 0.85));

    // ═══════════════════════════════════════════════════════════════
    // Light & Physical Transmission Calculation
    // ═══════════════════════════════════════════════════════════════

    // Mouse is the light source (z=0.2 above surface); aspect-corrected so the pool is round
    let light_vec = vec3<f32>((mouse.x - uv.x) * aspect, mouse.y - uv.y, 0.2);
    let light_dist = length(light_vec);
    let light_dir = light_vec / max(light_dist, 1e-4);

    // View direction
    let view_dir = vec3<f32>(0.0, 0.0, 1.0);

    // Angle between view and facet normal for Fresnel
    let cosTheta = max(dot(facet_normal, view_dir), 0.0);

    // Fresnel reflection at surface
    let fresnel = fresnelIOR(cosTheta, ior);

    // Diffuse / Specular lighting
    let diffuse = max(0.0, dot(facet_normal, light_dir));
    let mirror_dir = reflect(-light_dir, facet_normal);
    let specular = pow(max(0.0, dot(mirror_dir, view_dir)), 32.0);

    // Light attenuation
    let attenuation = 1.0 / (1.0 + light_dist * light_dist * 10.0);
    let lighting = (diffuse + specular) * light_power * attenuation;

    // Ambient light
    let ambient = 0.5;

    // ── Idea 1: Snell vector refraction through the facet (§12.2F) ───
    // The view ray enters the facet with eta = 1/ior and travels a slab
    // thickness; where it comes out is the sample point. Facet slope and ior
    // both bend it the way glass does (HEAD used one small-angle tap).
    let in_ray = refract(vec3<f32>(0.0, 0.0, -1.0), facet_normal, 1.0 / ior);
    let slab = 0.16;
    let bent = in_ray.xy / max(-in_ray.z, 0.3);
    let refract_offset = bent * slab;

    // ── Idea 6: Cauchy dispersion (§12.2F) ───────────────────────────
    // n(lambda) = A + B/lambda^2 at 650/550/450 nm, green pinned to the slider's
    // ior and B set so nB - nR = spread (low for quartz, high for diamond).
    // The vector is (1/lambda^2 - 1/lambda_g^2) * B; blue - red = 2.571 um^-2.
    let spread = mix(0.03, 0.10, iorMix);
    let cauchy = vec3<f32>(-0.939, 0.0, 1.632) * (spread / 2.571);
    // shorter wavelengths bend further, so the three images separate along the offset
    let disp = vec3<f32>(1.0) + cauchy * 1.5;
    let read_uv = clamp(uv + refract_offset, vec2<f32>(0.0), vec2<f32>(1.0));
    let tex_g = textureSampleLevel(readTexture, u_sampler, read_uv, 0.0).g;
    let tex_r = textureSampleLevel(readTexture, u_sampler, clamp(uv + refract_offset * disp.r, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r;
    let tex_b = textureSampleLevel(readTexture, u_sampler, clamp(uv + refract_offset * disp.b, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).b;
    let tex_o = vec3<f32>(tex_r, tex_g, tex_b);

    // ── Idea 10: birefringent doubling ────────────────────────────────
    // Quartz and sapphire are doubly refracting: the photo seen through a facet splits
    // into an ordinary and an extraordinary image along that crystal's optic axis (one
    // axis per cell). Diamond is cubic and does not double, so the effect fades out as
    // the IOR slider goes toward diamond; thicker facet centres split further.
    let axisA = hash21(cell_id + vec2<f32>(17.9, 3.3)) * 3.14159265;
    let optic = vec2<f32>(cos(axisA), sin(axisA));
    let biref = (1.0 - iorMix) * (1.0 - iorMix);
    let eShift = optic * (0.010 + 0.016 * clamp(1.0 - min_dist * 1.6, 0.0, 1.0)) * biref;
    let tex_e = textureSampleLevel(readTexture, u_sampler, clamp(read_uv + eShift, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
    let tex_rgb = mix(tex_o, tex_e, 0.5 * step(0.001, biref));

    // ── Idea 5: pavilion star seen through the crown ─────────────────
    // Under every crown facet sit 5-7 flat pavilion mains meeting at a culet.
    // The refracted ray is carried down to them, so the star shifts with the
    // slope of the face you look through and breaks at every crown seam.
    let pav_h = hash22(cell_id + vec2<f32>(91.7, 13.3));
    let local_q = (uv_st - cell_center) * vec2<f32>(aspect, 1.0);
    let pav_p = local_q + bent * 0.4 - (pav_h - 0.5) * 0.25;
    let mains = 5.0 + floor(hash21(cell_id + vec2<f32>(5.3, 19.1)) * 3.0);
    let turn = pav_h.x * 6.2831853;
    let sector_f = (atan2(pav_p.y, pav_p.x) + turn) * mains / 6.2831853;
    let sector_raw = floor(sector_f);
    // wrapped so the triangle across the atan2 seam keeps one identity
    let sector_id = sector_raw - mains * floor(sector_raw / mains);
    let main_angle = (sector_id + 0.5) * 6.2831853 / mains - turn;
    let main_h = hash21(cell_id + vec2<f32>(sector_id * 7.13 + 1.7, sector_id * 3.71 + 4.2));
    // the stone's own pavilion tilt (one per cell), and this main leaning out from the culet
    let cell_n = normalize(vec3<f32>(pav_h.x - 0.5, pav_h.y - 0.5, 0.5));
    let main_lean = vec2<f32>(cos(main_angle), sin(main_angle)) * (0.08 + 0.42 * main_h);
    let main_n = normalize(cell_n + vec3<f32>(main_lean, 0.0));
    // junction between two mains, one-pixel-aware width (cell units)
    let pav_r = length(pav_p);
    let across_f = fract(sector_f);
    let junction_d = min(across_f, 1.0 - across_f) * 6.2831853 / mains * pav_r;
    let footprint = cell_density / resolution.y;
    // the star shows inside the facet, mostly on the lamp side, and fades out at the crown seams
    let interior = smoothstep(0.03, 0.28, edge_dist) * mix(0.45, 1.0, clamp(attenuation * 1.8, 0.0, 1.0));
    let junction = (1.0 - smoothstep(0.0, footprint * 1.1 + 0.012, junction_d))
                 * smoothstep(0.03, 0.12, pav_r) * interior;
    // a main's own optics ramp in over about 2 px from each junction (soft triangle edges)
    // and stay well under half of the way from the whole-cell value, so the picture stays readable
    let star_w = 0.4 * interior * smoothstep(0.0, footprint * 2.2 + 0.004, junction_d);
    let pav_n = normalize(mix(cell_n, main_n, star_w));

    // ── Idea 2: total internal reflection at the critical angle ──────
    // The refracted ray inside meets the pavilion. Past sin(theta_c) = 1/n it
    // is mirrored back out instead of leaving: quartz theta_c = 40.5 deg,
    // diamond 24.4 deg, so the ior slider sets how many facets go
    // bright-and-dark (brilliance) rather than clear; each pavilion main shifts
    // that share inside the facet. Each colour has its own theta_c (Idea 6),
    // exaggerated 2.5x so the straddling ones show.
    let cos_cell = clamp(-dot(in_ray, cell_n), 0.0, 1.0);
    let cos_main = clamp(-dot(in_ray, main_n), 0.0, 1.0);
    let n_rgb = vec3<f32>(ior) + cauchy * 2.5;
    let cos_crit = sqrt(max(vec3<f32>(1.0) - 1.0 / (n_rgb * n_rgb), vec3<f32>(0.0)));
    let tir_cell = vec3<f32>(1.0) - smoothstep(cos_crit - 0.05, cos_crit + 0.05, vec3<f32>(cos_cell));
    let tir_main = vec3<f32>(1.0) - smoothstep(cos_crit - 0.05, cos_crit + 0.05, vec3<f32>(cos_main));
    let tir = mix(tir_cell, tir_main, star_w);
    let tir_w = dot(tir, vec3<f32>(0.33333));
    // the mirrored ray leaves through another part of the crystal: a second,
    // energy-reduced sample, plus a second lamp glint off the pavilion facet
    let bounce = reflect(in_ray, normalize(mix(cell_n, pav_n, 0.5)));   // per-main image shift kept small
    let bounce_uv = clamp(read_uv + bounce.xy / max(bounce.z, 0.5) * 0.06, vec2<f32>(0.0), vec2<f32>(1.0));
    let bounce_rgb = textureSampleLevel(readTexture, u_sampler, bounce_uv, 0.0).rgb * 0.55;
    let pav_spec = pow(max(0.0, dot(reflect(-light_dir, pav_n), view_dir)), 24.0);
    let tir_glint = tir * (0.15 + 0.85 * pav_spec) * attenuation * light_power * 0.6;

    // ═══════════════════════════════════════════════════════════════
    // Transmission & Alpha Calculation
    // ═══════════════════════════════════════════════════════════════

    // Path length through facet (thicker at center)
    let path_length = mix(0.05, 0.3, clamp(min_dist * 2.0, 0.0, 1.0)) / max(purity, 0.1);

    // Per-cell purity variation
    let cell_purity = purity * (0.6 + 0.4 * hash21(cell_id));

    // Absorption based on path length and purity
    let absorptionCoeff = mix(0.3, 2.0, 1.0 - cell_purity);
    let absorption = exp(-absorptionCoeff * path_length);

    // Transmission coefficient (alpha)
    // Face-on: mostly transmitted (high alpha)
    // Edge-on/grazing and TIR facets: mostly reflected (low alpha)
    let transmission = absorption * (1.0 - fresnel) * cell_purity * (1.0 - 0.3 * tir_w);

    // Combine lighting with transmission
    var rgb = mix(tex_rgb, bounce_rgb, tir_w) * (ambient + lighting);
    // each pavilion main returns its own share of the lamp; junctions read as fine cuts
    rgb = rgb * (1.0 + 0.9 * dot(pav_n - cell_n, light_dir)) * (1.0 - 0.14 * junction);

    // Add specular highlight
    rgb = rgb + vec3<f32>(specular * attenuation * light_power);

    // Add edge reflections
    rgb = rgb + vec3<f32>(fresnel * 0.3);

    // second glint of the TIR facets
    rgb = rgb + tir_glint;
    rgb = rgb + vec3<f32>(junction * (0.022 + 0.25 * pav_spec * attenuation * light_power));
    // fire: where only some wavelengths are trapped, the triangle flashes that colour,
    // strongest on the mains that catch the lamp
    let fire = tir - vec3<f32>(min(tir.r, min(tir.g, tir.b)));
    let fire_gain = (0.03 + (0.12 + 0.5 * pav_spec) * attenuation * light_power) * (0.7 + treble * 0.8);
    rgb = rgb + fire * fire_gain;

    // ── Idea (2026-11-30): culet. The pavilion mains meet in a small unpolished pin.
    let culetDisc = (1.0 - smoothstep(0.02, 0.048, pav_r)) * interior;
    let culetRing = exp(-abs(pav_r - 0.04) * 90.0) * interior;
    rgb = mix(rgb, rgb * vec3<f32>(0.16, 0.17, 0.2), culetDisc);
    rgb = rgb + vec3<f32>(0.8, 0.84, 0.92) * culetRing * attenuation * 0.4;

    // ── Idea (2026-11-30): rutile silk. Needles catch the lamp as Crystal Purity falls.
    let silkAng = hash21(cell_id + vec2<f32>(2.2, 8.8)) * 6.2831853;
    let silkN = vec2<f32>(cos(silkAng), sin(silkAng));
    let silkS = max(0.5 + 0.5 * sin(dot(local_q, silkN) * (68.0 + cell_density * 0.35)), 0.0);
    let silkS2 = silkS * silkS;
    let silk = silkS2 * silkS2 * silkS2;
    let silkAmt = (1.0 - purity) * (0.45 + 0.55 * hash21(cell_id + vec2<f32>(4.4, 1.2))) * interior;
    rgb = mix(rgb, rgb * 0.78, silk * silkAmt * 0.4);
    rgb = rgb + vec3<f32>(1.0, 0.96, 0.88) * silk * silkAmt * attenuation * light_power * 0.5;

    // arris glint: the seam slope that faces the lamp (treble sharpens it)
    let arris_spec = pow(max(0.0, dot(mirror_dir, view_dir)), 12.0);
    rgb = rgb + vec3<f32>(1.0, 0.97, 0.9) * bevel * arris_spec * attenuation * light_power * (0.6 + treble * 1.2);

    // ── Idea 4: a click strikes the gem, facet by facet ──────────────
    // HEAD painted a rainbow ring over the picture here. The same front (timing and
    // decay kept) is now evaluated at each cell's SITE, so a whole facet flashes once
    // as the front passes it, with a per-facet strength.
    let site_uv = (uv_id + cell_center) / cell_density;
    var click = 0.0;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i = 0u; i < rippleCount; i = i + 1u) {
        let event = u.ripples[i];
        let age = max(time - event.z, 0.0);
        let d = length((site_uv - event.xy) * vec2<f32>(aspect, 1.0));
        click += exp(-age * 1.8) * exp(-abs(d - age * 0.38) * 14.0) * step(age, 3.5);
    }
    let facet_flash = min(click, 1.5) * (0.55 + 0.45 * hash21(cell_id + vec2<f32>(3.1, 7.7)));
    rgb = rgb + vec3<f32>(1.0, 0.97, 0.92) * facet_flash * 0.5;

    // Apply transmission as alpha (a flashing facet is lit from within: more opaque)
    let alpha = clamp(transmission + facet_flash * 0.25, 0.2, 1.0);

    var display = acesToneMap(clamp(rgb, vec3<f32>(0.0), vec3<f32>(4.0)));

    // ── Idea 9: phosphorescence after the lamp (THE READ) ──────────────
    // Diamond (and many quartz) phosphoresce: once the lamp leaves a part of the stone it
    // keeps a faint blue glow that fades over a second or two. The lamp's excitation of
    // this pixel (the smooth lamp pool) is carried through A.a as
    // E = max(excitation now, 0.985 x E last frame), stored as -7 - E (E <= 2). Only C.a in
    // [-9.1, -6.99] is ours: a zero C, an opaque picture, or another effect's negative-alpha
    // trace (those sit in (-1, 0)) reads as no history. The glow is what E holds above the current excitation, so a still lamp
    // shows nothing, a moving lamp leaves a fading blue pool behind it and a bass dip lets
    // the pool after-glow. Bounded: E <= max excitation, decay 0.985 < 1 (~0.75 s half-life at 60 fps). Display space.
    let cMax = vec2<i32>(resolution) - vec2<i32>(1);
    let prevC = textureLoad(dataTextureC, clamp(coord, vec2<i32>(0), cMax), 0);
    let ePrev = select(0.0, -prevC.a - 7.0, prevC.a < -6.99 && prevC.a > -9.1);
    let excite = clamp(attenuation * light_power, 0.0, 2.0);
    let eNow = max(excite, min(ePrev, 2.0) * 0.985);
    let afterGlow = (eNow - excite) * mix(0.65, 0.95, iorMix) * (0.5 + 0.5 * transmission);
    let phosphor = vec3<f32>(0.42, 0.62, 1.0);
    display = min(display + phosphor * afterGlow, vec3<f32>(1.0));
    let outCol = vec4<f32>(display, alpha);
    textureStore(writeTexture, coord, outCol);
    textureStore(dataTextureA, coord, vec4<f32>(display, -7.0 - eNow));

    // Depth
    let d = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    textureStore(writeDepthTexture, global_id.xy, vec4<f32>(d, 0.0, 0.0, 0.0));
}
