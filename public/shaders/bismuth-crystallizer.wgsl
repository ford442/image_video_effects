// ═══════════════════════════════════════════════════════════════════
//  Bismuth Crystallizer
//  Category: image
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-10-16, 2026-11-20, 2026-12-07
//  Ideas: terrace rims; tarnish wells; stair riser; oxide graded across the stair; fresh-oxide wake; growth striations
//  A packing: state (held terrace lip, clock = time mod 8 s, 0, tag -151.5 in band (-152,-151]); C reads it back
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const IOR_BISMUTH: f32 = 1.8; // Approximate for oxide layer

fn hueShift(color: vec3<f32>, shift: f32) -> vec3<f32> {
    let k = vec3<f32>(0.57735, 0.57735, 0.57735);
    let cos_angle = cos(shift);
    return vec3<f32>(color * cos_angle + cross(k, color) * sin(shift) + k * dot(k, color) * (1.0 - cos_angle));
}

// Fresnel for metals (complex IOR approximation)
fn fresnelMetal(cosTheta: f32, F0: vec3<f32>) -> vec3<f32> {
    return F0 + (vec3<f32>(1.0) - F0) * pow(clamp(1.0 - cosTheta, 0.0, 1.0), 5.0);
}

fn aces(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
        return;
    }
    var uv = vec2<f32>(global_id.xy) / resolution;
    let aspect = resolution.x / resolution.y;

    // ═══════════════════════════════════════════════════════════════
    // Parameters:
    // x: steps_param (crystal depth/complexity)
    // y: offset_param (hopper offset)
    // z: color_freq (iridescence frequency)
    // w: mix_amt + metallic/purity
    // ═══════════════════════════════════════════════════════════════
    
    let steps_param = u.zoom_params.x * 20.0 + 5.0;
    let offset_param = u.zoom_params.y * 0.8;
    let color_freq = u.zoom_params.z * 10.0 + 2.0;
    let mix_amt = u.zoom_params.w;
    let metallic = 0.8 + u.zoom_params.w * 0.2;
    let oxidePurity = 1.0 - u.zoom_params.x * 0.3; // More steps = more oxide variation

    var mouse = u.zoom_config.yz * vec2<f32>(aspect, 1.0);
    var p = uv * vec2<f32>(aspect, 1.0) - mouse;

    // Rotate slightly over time
    let time = u.config.x * 0.2;
    let s = sin(time);
    let c = cos(time);
    p = vec2<f32>(p.x * c - p.y * s, p.x * s + p.y * c);

    var height = 0.0;
    var size = 1.0;
    var current_offset = vec2<f32>(0.0);
    var terraceEdge = 1.0;
    var hitTerrace = 0.0;

    // Iterative box SDF-like approach for hopper crystals
    for (var i = 0.0; i < steps_param; i = i + 1.0) {
        let d = max(abs(p.x - current_offset.x), abs(p.y - current_offset.y));

        if (d < size) {
            height = i;
            hitTerrace = 1.0;
            terraceEdge = (size - d) / max(size, 0.0001);
            let shrink = 0.1;
            size = size - shrink;

            let mod_i = i % 4.0;
            var dir = vec2<f32>(0.0);
            if (mod_i < 1.0) { dir = vec2<f32>(1.0, 1.0); }
            else if (mod_i < 2.0) { dir = vec2<f32>(-1.0, 1.0); }
            else if (mod_i < 3.0) { dir = vec2<f32>(-1.0, -1.0); }
            else { dir = vec2<f32>(1.0, -1.0); }

            current_offset = current_offset + dir * offset_param * shrink;
        }

        if (size <= 0.0) { break; }
    }

    // ═══════════════════════════════════════════════════════════════
    // Iridescence / Thin-film interference
    // ═══════════════════════════════════════════════════════════════
    
    let phase = height * 0.5 + u.config.x;
    // Bismuth oxide iridescence: magenta, gold, cyan, blue
    let irid = 0.5 + 0.5 * cos(vec3<f32>(0.0, 2.0, 4.0) + phase * color_freq);

    // Sample texture
    let img_color = textureSampleLevel(readTexture, u_sampler, uv, 0.0).rgb;

    // Displace UV based on crystal structure
    let refraction_scale = 0.01;
    let uv_refracted = clamp(uv + vec2<f32>(sin(height), cos(height)) * refraction_scale, vec2<f32>(0.0), vec2<f32>(1.0));
    let refracted_color = textureSampleLevel(readTexture, u_sampler, uv_refracted, 0.0).rgb;

    // ═══════════════════════════════════════════════════════════════
    // Metallic Reflection & Transmission
    // ═══════════════════════════════════════════════════════════════
    
    // Calculate angle for Fresnel
    let distFromCenter = length(uv - vec2<f32>(0.5));
    let cosTheta = 1.0 - distFromCenter;
    
    // Bismuth metal F0 (approximate)
    let F0_bismuth = vec3<f32>(0.8, 0.85, 0.9); // Slightly bluish metal
    let fresnel = fresnelMetal(max(cosTheta, 0.0), F0_bismuth * metallic);
    
    // Oxide layer thickness varies with height and purity
    let oxideThickness = height * 0.1 * oxidePurity;
    
    // Thin-film interference color shift
    // ── Idea 2: oxide graded across the stair ─────────────────────
    // terraceEdge is the position inside the current step. Color runs
    // from the lip toward the well. Iridescence Freq still sets the rate.
    let interferencePhase = oxideThickness * color_freq + time * 0.1 + terraceEdge * hitTerrace * 1.7;
    let interferenceColor = vec3<f32>(
        0.5 + 0.5 * cos(interferencePhase),
        0.5 + 0.5 * cos(interferencePhase + 2.0),
        0.5 + 0.5 * cos(interferencePhase + 4.0)
    );
    
    // Mix iridescence with refracted image
    let crystal_look = mix(refracted_color, irid * interferenceColor, 0.6);
    
    // Apply metallic reflection
    let reflected = img_color * fresnel * metallic;
    let transmitted = crystal_look * (vec3<f32>(1.0) - fresnel) * oxidePurity;
    
    var final_color = mix(img_color, reflected + transmitted, mix_amt);

    // Grok: Audio drives crystal "growth temperature" and iridescence
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;
    let crystalTemp = 1.0 + mids * 0.5 + treble * 0.4;
    final_color = final_color * mix(vec3<f32>(0.9, 0.95, 1.1), vec3<f32>(1.15, 0.95, 0.75), crystalTemp * 0.6);

    // Idea 1 — terrace rim. Idea 2 — tarnish well in the open center of the stair.
    let inCrystal = hitTerrace;
    let rim = smoothstep(0.22, 0.0, terraceEdge) * inCrystal;
    let tarnish = smoothstep(0.35, 0.9, terraceEdge) * inCrystal;
    final_color = mix(final_color, final_color * vec3<f32>(0.42, 0.52, 0.36), tarnish * 0.55);
    final_color = final_color + vec3<f32>(1.0, 0.9, 0.68) * rim * (0.35 + treble * 0.15);
    // ── Idea 1: stair riser ───────────────────────────────────────
    // Just inward of the bright lip, the vertical face of the step is dark.
    let riser = smoothstep(0.04, 0.14, terraceEdge) * (1.0 - smoothstep(0.16, 0.32, terraceEdge)) * inCrystal;
    final_color = final_color * (1.0 - riser * 0.5);

    // ── Idea 6: growth striations — hopper faces carry fine growth bands parallel to the step edge
    let faceMask = smoothstep(0.28, 0.36, terraceEdge) * (1.0 - smoothstep(0.70, 0.85, terraceEdge)) * inCrystal;
    final_color = final_color * (1.0 + 0.07 * cos(terraceEdge * 31.4159) * faceMask);

    let transmission = (1.0 - metallic * 0.7) * oxidePurity * (1.0 - distFromCenter * 0.5);
    let alpha = clamp(transmission * (0.55 + rim * 0.45) + tarnish * 0.12 + riser * 0.15, 0.0, 1.0);
    var display = aces(max(final_color, vec3<f32>(0.0)));
    let pixel = vec2<i32>(global_id.xy);

    // ── Idea 5: fresh-oxide wake — as the crystal turns or is dragged, the bright terrace lip moves on and the
    // metal it just bared flashes the first thin-oxide colour (straw gold), fading as the film thickens.
    // Held lip in C, real-time decay (τ 0.22 s), valid only with this file's tag and dt ≤ 0.5 s; deficit only.
    let prevLip = textureLoad(dataTextureC, pixel, 0);
    let tNow8 = fract(u.config.x / 8.0) * 8.0;
    var heldLip = rim;
    if (prevLip.a > -152.0 && prevLip.a <= -151.0) {
        let dtLip = fract((tNow8 - prevLip.g) / 8.0) * 8.0;
        if (dtLip <= 0.5) {
            heldLip = max(rim, clamp(prevLip.r, 0.0, 1.0) * exp(-dtLip / 0.22));
        }
    }
    let freshOxide = max(heldLip - rim, 0.0);
    display = clamp(display + vec3<f32>(0.85, 0.66, 0.30) * freshOxide * 0.4 * mix_amt, vec3<f32>(0.0), vec3<f32>(1.0));

    textureStore(writeTexture, pixel, vec4<f32>(display, alpha));
    textureStore(dataTextureA, pixel, vec4<f32>(heldLip, tNow8, 0.0, -151.5));
    
    // Pass depth
    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    textureStore(writeDepthTexture, global_id.xy, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
