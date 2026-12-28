// ═══════════════════════════════════════════════════════════════════
//  Artistic Painterly Oil
//  Category: artistic
//  Features: mouse-driven, paint, oil, audio-viscosity, impasto, depth-brush, pigment-mix, audio-reactive, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-11-01 (prev 2026-09-09), 2026-12-28
//  Ideas: scumble skip on canvas peaks; wet-in-wet from exact C; bristle ridges along the stroke tangent catch the specular; pigment pooling in cavities
//  Ideas (2026-12-28): toned ground in the seams between colour patches; raking-light cast shadow
//         marched through the stored thickness (C.a); craquelure with a lifted lip in dry, thick paint
//  2026-12-28 rescue: the specular half vector was not normalized (highlights reached 19,660 and
//         fed back through C as white specks)
//  A packing: pre-ACES color.rgb + thickness.a
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const PI: f32 = 3.14159265359;

fn luminance(c: vec3<f32>) -> f32 {
    return dot(c, vec3<f32>(0.299, 0.587, 0.114));
}

fn sobel(uv: vec2<f32>, invRes: vec2<f32>) -> vec2<f32> {
    let sx = array<f32, 9>(-1.0, 0.0, 1.0, -2.0, 0.0, 2.0, -1.0, 0.0, 1.0);
    let sy = array<f32, 9>(-1.0, -2.0, -1.0, 0.0, 0.0, 0.0, 1.0, 2.0, 1.0);
    
    let offsets = array<vec2<f32>, 9>(
        vec2<f32>(-1.0, -1.0), vec2<f32>(0.0, -1.0), vec2<f32>(1.0, -1.0),
        vec2<f32>(-1.0,  0.0), vec2<f32>(0.0,  0.0), vec2<f32>(1.0,  0.0),
        vec2<f32>(-1.0,  1.0), vec2<f32>(0.0,  1.0), vec2<f32>(1.0,  1.0)
    );
    
    var gx = 0.0;
    var gy = 0.0;
    
    for (var i: i32 = 0; i < 9; i = i + 1) {
        let lum = luminance(textureSampleLevel(readTexture, u_sampler, uv + offsets[i] * invRes, 0.0).rgb);
        gx += lum * sx[i];
        gy += lum * sy[i];
    }
    
    return vec2<f32>(gx, gy);
}

fn kuwahara(uv: vec2<f32>, invRes: vec2<f32>, radius: i32, edgeDir: vec2<f32>) -> vec3<f32> {
    var mean = vec3<f32>(0.0);
    var variance = 0.0;
    var bestMean = vec3<f32>(0.0);
    var minVariance = 999999.0;
    
    let perp = vec2<f32>(-edgeDir.y, edgeDir.x);
    
    for (var sector: i32 = 0; sector < 4; sector = sector + 1) {
        mean = vec3<f32>(0.0);
        variance = 0.0;
        
        for (var y: i32 = 0; y < radius; y = y + 1) {
            for (var x: i32 = 0; x < radius; x = x + 1) {
                var offset: vec2<f32>;
                switch(sector) {
                    case 0: { offset = vec2<f32>( f32(x),  f32(y)); }
                    case 1: { offset = vec2<f32>(-f32(x),  f32(y)); }
                    case 2: { offset = vec2<f32>( f32(x), -f32(y)); }
                    case 3: { offset = vec2<f32>(-f32(x), -f32(y)); }
                    default: { offset = vec2<f32>(0.0); }
                }
                
                offset = edgeDir * offset.x * 2.0 + perp * offset.y * 0.5;
                
                let sampleUV = uv + offset * invRes;
                let col = textureSampleLevel(readTexture, u_sampler, sampleUV, 0.0).rgb;
                
                mean += col;
                variance += luminance(col * col);
            }
        }
        
        let sectorSamples = f32(radius * radius);
        mean /= sectorSamples;
        variance = variance / sectorSamples - luminance(mean) * luminance(mean);
        
        if (variance < minVariance) {
            minVariance = variance;
            bestMean = mean;
        }
    }
    
    return bestMean;
}

fn quantizeColor(c: vec3<f32>, levels: i32) -> vec3<f32> {
    let fLevels = f32(levels);
    return floor(c * fLevels) / fLevels;
}

fn impastoHeight(lum: f32, edgeMag: f32) -> f32 {
    return lum * 0.5 + edgeMag * 0.5;
}

fn wetPaintSpecular(color: vec3<f32>, normal: vec2<f32>, lightDir: vec2<f32>) -> vec3<f32> {
    let viewDir = vec2<f32>(0.0, 1.0);
    let halfSum = lightDir + viewDir;
    let halfDir = halfSum / max(length(halfSum), 1e-4);
    let specAngle = max(dot(normalize(vec3<f32>(normal, 1.0)), normalize(vec3<f32>(halfDir, 1.0))), 0.0);
    let specular = pow(specAngle, 32.0);
    
    return vec3<f32>(specular * 0.3);
}

// Idea 3 — bristle ridges: fine hair-lines run along the stroke tangent (perp of the edge normal)
fn bristleRidge(uv: vec2<f32>, edgeDir: vec2<f32>, res: vec2<f32>) -> f32 {
    let px = uv * res;
    let across = dot(px, vec2<f32>(-edgeDir.y, edgeDir.x));
    let along = dot(px, edgeDir);
    let r = hash12(vec2<f32>(floor(across * 0.55), floor(along * 0.04)));
    return r * 0.5 + 0.5 * (0.5 + 0.5 * sin(across * 1.7 + r * 6.28));
}

fn canvasTexture(uv: vec2<f32>, scale: f32) -> f32 {
    let grid = sin(uv.x * scale * 100.0) * sin(uv.y * scale * 100.0);
    return grid * 0.5 + 0.5;
}

fn hash12(p: vec2<f32>) -> f32 {
    var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

fn hash22(p: vec2<f32>) -> vec2<f32> {
    return vec2<f32>(hash12(p), hash12(p + vec2<f32>(37.2, 91.7)));
}

// Distance to the nearest Voronoi wall (x) and the unit vector across it (yz).
fn crackWall(p: vec2<f32>) -> vec3<f32> {
    let n = floor(p);
    let f = fract(p);
    var mr = vec2<f32>(0.0);
    var mg = vec2<f32>(0.0);
    var md = 8.0;
    for (var j: i32 = -1; j <= 1; j = j + 1) {
        for (var i: i32 = -1; i <= 1; i = i + 1) {
            let g = vec2<f32>(f32(i), f32(j));
            let r = g + hash22(n + g) - f;
            let d = dot(r, r);
            let closer = d < md;
            md = select(md, d, closer);
            mr = select(mr, r, closer);
            mg = select(mg, g, closer);
        }
    }
    var wall = vec3<f32>(8.0, 0.0, 0.0);
    for (var j: i32 = -2; j <= 2; j = j + 1) {
        for (var i: i32 = -2; i <= 2; i = i + 1) {
            let g = mg + vec2<f32>(f32(i), f32(j));
            let r = g + hash22(n + g) - f;
            let dv = r - mr;
            let across = dv / max(length(dv), 1e-5);
            let d = dot(0.5 * (mr + r), across);
            wall = select(wall, vec3<f32>(d, across), dot(dv, dv) > 1e-5 && d < wall.x);
        }
    }
    return wall;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    let coord = vec2<i32>(global_id.xy);
    
    if (f32(coord.x) >= resolution.x || f32(coord.y) >= resolution.y) {
        return;
    }
    
    let uv = vec2<f32>(global_id.xy) / resolution;
    let invRes = 1.0 / resolution;
    let time = u.config.x;
    
    // Parameters
    let brushSize = i32(3.0 + u.zoom_params.x * 8.0);
    let paintWetness = u.zoom_params.y;
    let colorLevels = i32(2.0 + u.zoom_params.z * 6.0);
    let impastoStrength = u.zoom_params.w;
    
    // Edge detection for anisotropic direction
    let edge = sobel(uv, invRes);
    let edgeMag = length(edge);
    let edgeDir = normalize(edge + vec2<f32>(0.001));
    
    // Apply anisotropic Kuwahara filter
    var color = kuwahara(uv, invRes, brushSize, edgeDir);

    // Color quantization
    // The remainder says how close this pixel is to the next colour patch (Idea 5)
    let remainder = fract(color * f32(colorLevels));
    let toSeam = min(remainder, 1.0 - remainder);
    let seam = 1.0 - smoothstep(0.0, 0.07, min(toSeam.r, min(toSeam.g, toSeam.b)));
    color = quantizeColor(color, colorLevels);

    // ── Idea 5: toned ground in the seams ─────────────────────────────
    // Two patches are never quite butted together: a sliver of the burnt-sienna
    // ground shows between them, broken up by the canvas tooth. Only at real
    // patch borders (edgeMag), so flat areas that sit on a step stay covered.
    let tooth = hash12(floor(vec2<f32>(coord) * 0.5));
    let groundShow = seam * smoothstep(0.02, 0.12, edgeMag) * smoothstep(0.15, 0.75, tooth);
    color = mix(color, vec3<f32>(0.42, 0.20, 0.10), groundShow * 0.7);

    // Idea 2 — wet-in-wet: mix previous body where paint is still wet
    let prevBody = textureLoad(dataTextureC, coord, 0);
    color = mix(color, prevBody.rgb, paintWetness * 0.28 * smoothstep(0.15, 0.9, prevBody.a));
    
    // Impasto effect - calculate physical paint height
    let lum = luminance(color);
    let ridgeK = 0.07 * (0.4 + impastoStrength);
    let height = impastoHeight(lum, edgeMag) + bristleRidge(uv, edgeDir, resolution) * ridgeK;
    
    // Normal from height for lighting
    let heightR = impastoHeight(luminance(kuwahara(uv + vec2<f32>(invRes.x, 0.0), invRes, brushSize, edgeDir)), edgeMag)
        + bristleRidge(uv + vec2<f32>(invRes.x, 0.0), edgeDir, resolution) * ridgeK;
    let heightU = impastoHeight(luminance(kuwahara(uv + vec2<f32>(0.0, invRes.y), invRes, brushSize, edgeDir)), edgeMag)
        + bristleRidge(uv + vec2<f32>(0.0, invRes.y), edgeDir, resolution) * ridgeK;
    let normal = normalize(vec2<f32>(height - heightR, height - heightU) * 10.0);
    
    // Idea 4 — pigment pools in cavities: valleys between ridges sit darker and richer
    let cavity = clamp((heightR + heightU) * 0.5 - height, 0.0, 0.25) * 4.0;
    color *= 1.0 - cavity * (0.12 + impastoStrength * 0.2);

    // Wet paint specular
    let lightDir = normalize(vec2<f32>(cos(time * 0.5), sin(time * 0.5)));

    // ── Idea 6: raking-light cast shadow ──────────────────────────────
    // March toward the light through last frame's thickness. Paint that rises
    // above the ray shades this pixel, so thick strokes throw a short shadow
    // over thinner paint and the shadow turns with the highlight.
    let bodyScale = 0.5 + impastoStrength;
    let hereH = height * bodyScale;
    let maxPx = vec2<i32>(resolution) - vec2<i32>(1);
    let reachPx = max(resolution.y * 0.0045, 1.5);
    var occl = 0.0;
    for (var s: i32 = 1; s <= 6; s = s + 1) {
        let q = clamp(coord + vec2<i32>(round(lightDir * f32(s) * reachPx)), vec2<i32>(0), maxPx);
        let rise = textureLoad(dataTextureC, q, 0).a - hereH - f32(s) * 0.035 * bodyScale;
        occl = max(occl, rise * (1.0 - f32(s) / 8.0));
    }
    let castShadow = smoothstep(0.01, 0.14, occl) * (0.35 + impastoStrength * 0.45);
    color *= mix(vec3<f32>(1.0), vec3<f32>(0.52, 0.55, 0.66), castShadow);

    // ── Idea 7: craquelure ────────────────────────────────────────────
    // Dry, thick paint splits into an age-crack net. One lip of each crack
    // lifts and catches the light; the gap itself holds dark varnish.
    let crackP = uv * vec2<f32>(resolution.x / resolution.y, 1.0) * 40.0;
    let crackWarp = vec2<f32>(sin(crackP.y * 1.9 + 0.7), sin(crackP.x * 2.3)) * 0.12;
    let wall = crackWall(crackP + crackWarp);
    let crackPx = 40.0 / resolution.y;
    let dryBody = (1.0 - smoothstep(0.35, 0.95, paintWetness)) * smoothstep(0.16, 0.42, hereH);
    let crackW = max(crackPx * 0.6, 0.022);
    let gap = (1.0 - smoothstep(crackW * 0.4, crackW * 1.5, wall.x)) * dryBody;
    let lip = smoothstep(crackW, crackW * 2.0, wall.x) * (1.0 - smoothstep(crackW * 2.0, crackW * 4.5, wall.x)) * dryBody;
    color *= 1.0 - gap * 0.62;
    color += color * lip * dot(wall.yz, lightDir) * 0.16;

    let specular = wetPaintSpecular(color, normal, lightDir);
    color += specular * paintWetness;
    
    // Canvas texture
    let canvas = canvasTexture(uv, 1.0);
    color = mix(color, color * (0.9 + canvas * 0.2), 0.15);
    
    // Vignette
    let vignette = 1.0 - length(uv - 0.5) * 0.4;
    color *= vignette;
    
    // OIL PAINT PHYSICAL MEDIA ALPHA CALCULATION
    // Oil paint has unique transparency characteristics:
    // - Impasto (thick): opaque, texture visible (alpha ~0.9-0.98)
    // - Medium body: semi-opaque (alpha ~0.6-0.85)
    // - Glaze (thin): translucent, allows underlayers (alpha ~0.3-0.6)
    // - Canvas showing through: substrate visible
    
    // Canvas texture for paint interaction
    let canvas_tex = hash12(uv * 100.0) * 0.1 + 0.9;
    
    // PAINT THICKNESS → ALPHA MAPPING
    // Height map from impasto calculation
    let paint_thickness = height * (0.5 + impastoStrength);
    
    // Base alpha from thickness
    // Thick paint = more pigment = more opaque
    var paint_alpha = mix(0.35, 0.96, paint_thickness * paint_thickness);
    
    // Wet paint is more translucent than dry paint
    // (Light penetrates wet paint, bounces within, exits)
    let dry_factor = 1.0 - paintWetness * 0.3;
    paint_alpha *= dry_factor;
    
    // Canvas weave creates variation in paint coverage
    // Valleys hold more paint, peaks may show through in thin areas
    let weave_effect = mix(0.92, 1.0, canvas_tex);
    paint_alpha *= weave_effect;
    
    // Edge areas of brush strokes have thinner paint
    let stroke_edge = smoothstep(0.0, 0.4, edgeMag);
    paint_alpha *= mix(0.85, 1.0, stroke_edge);
    
    // Pigment density affects opacity
    // Darker colors often have more pigment and are more opaque
    let pigment_density = 1.0 - lum;
    let opacity_boost = mix(0.0, 0.1, pigment_density * impastoStrength);
    paint_alpha = min(1.0, paint_alpha + opacity_boost);
    
    // Color modification based on thickness
    // Thick impasto = deeper, richer color
    // Thin glaze = lighter, more luminous
    let thickness_luma = mix(1.15, 0.9, paint_thickness);
    color *= thickness_luma;
    
    // Add slight warmth to thick areas (oil medium yellowing)
    let warm_tint = vec3<f32>(1.02, 1.0, 0.95);
    color = mix(color, color * warm_tint, paint_thickness * 0.3);
    
    // === Visual Flourish: Richer wet oil behavior ===
    let audio = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(1.0));
    let bass = audio.x;
    let mids = audio.y;
    let treble = audio.z;

    // Bass makes thick paint feel heavier and more reflective
    let heavyPaint = smoothstep(0.4, 1.0, paint_thickness) * bass * 0.15;
    color = mix(color, color * vec3<f32>(0.95, 0.97, 1.0), heavyPaint);

    // Mids add subtle color bleeding / glazing when paint is still wet
    let glaze = paintWetness * mids * 0.08;
    color = mix(color, color * vec3<f32>(1.02, 0.98, 0.96), glaze);

    // Treble adds fine surface texture / broken color (classic oil technique)
    let brokenColor = (hash12(vec2<f32>(coord) + time * 3.0) - 0.5) * treble * 0.06 * paintWetness;
    color += brokenColor;

    // Idea 1 — scumble: thin paint misses canvas peaks
    let peak = canvasTexture(uv, 1.35);
    let scumble = (1.0 - smoothstep(0.15, 0.55, paint_thickness)) * smoothstep(0.55, 0.9, peak);
    color = mix(color, color * vec3<f32>(0.93, 0.90, 0.84) + vec3<f32>(0.06), scumble * 0.45);

    // Specular highlight contributes to perceived solidity
    let spec_alpha = luminance(specular) * paintWetness * 0.5;
    paint_alpha = min(1.0, paint_alpha + spec_alpha + scumble * 0.08);

    let preAces = color;
    color = clamp((color * (2.51 * color + 0.03)) / (color * (2.43 * color + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));

    textureStore(writeTexture, coord, vec4<f32>(color, paint_alpha));
    textureStore(writeDepthTexture, coord, vec4<f32>(paint_thickness, 0.0, 0.0, 0.0));

    // Store filtered result with thickness for temporal continuity — never ACES A
    textureStore(dataTextureA, coord, vec4<f32>(preAces, paint_thickness));
}
