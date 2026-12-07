// ═══════════════════════════════════════════════════════════════════
//  Black Hole
//  Category: distortion
//  Features: gravitational-lensing, chromatic-aberration, audio-accretion, mouse-secondary, atmospheric-depth
//  Complexity: Medium
//  Chunks From: previous black-hole work + gravitational lensing + accretion disk patterns
//  Created: 2026-05-30
//  Updated: 2026-05-31
//  By: Grok (visual flourish pass — richer lensing, accretion, and atmosphere)
//  Upgraded: 2026-10-26 (prev 2026-09-21), 2026-12-07
//  Ideas: frame-dragging swirl toward the horizon; photon-ring secondary (point-reflected) image; photon-orbit caustic; horizon reddening; frozen-star afterimage; relativistic Doppler beaming
//  A packing: state (held horizon occupancy, clock = time mod 8 s, 0, tag -183.5); C read per texel
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"

fn acesFilm(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / max(x * (2.43 * x + 0.59) + 0.14, vec3<f32>(1e-4)), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
        return;
    }
    var uv = vec2<f32>(global_id.xy) / resolution;
    let aspect = resolution.x / resolution.y;
    let audio = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(1.0));
    let bass = audio.x;
    let mids = audio.y;
    let treble = audio.z;
    let t = u.config.x;

    // Parameters
    let held = step(0.5, u.zoom_config.w);
    let gravity = u.zoom_params.x * (1.0 + bass * 0.35) * mix(0.75, 1.0, held); // Distortion strength
    let radius = u.zoom_params.y * 0.3 * (1.0 + held * 0.12);   // Event horizon size (0.0 - 0.3)
    let glow_intensity = u.zoom_params.z * (1.0 + treble * 0.4); // Accretion disk glow
    let lensing_scale = u.zoom_params.w * (1.0 + mids * 0.25);  // Lensing width factor

    // Mouse Interaction (Center of Black Hole)
    var mouse = u.zoom_config.yz;

    // Calculate vector from mouse to current pixel (aspect corrected)
    let d_vec_raw = uv - mouse;
    let d_vec_aspect = vec2<f32>(d_vec_raw.x * aspect, d_vec_raw.y);
    let dist = length(d_vec_aspect);

    var clickFront = 0.0;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i = 0u; i < rippleCount; i = i + 1u) {
        let ripple = u.ripples[i];
        let age = t - ripple.z;
        if (age >= 0.0 && age < 2.0) {
            let delta = (uv - ripple.xy) * vec2<f32>(aspect, 1.0);
            clickFront += smoothstep(0.025, 0.0, abs(length(delta) - age * 0.48)) * exp(-age * 1.4);
        }
    }

    var final_color = vec3<f32>(0.0, 0.0, 0.0);

    if (dist < radius) {
        // Event Horizon (Black Void)
        final_color = vec3<f32>(0.0, 0.0, 0.0);
    } else {
        // Gravitational Lensing
        let dist_from_surface = dist - radius;
        
        // Inverse square-ish falloff for gravity
        let distortion = (gravity * 0.1 + clickFront * 0.025) / (dist_from_surface * 5.0 + 0.1);

        // Direction from pixel towards mouse
        let pinch_factor = distortion * (0.5 + lensing_scale);

        // Chromatic gravitational lensing (different wavelengths bend differently)
        let chr_amount = distortion * 0.018;
        // Idea 1 — frame dragging. A spinning hole drags space with it: the pull gains a
        // tangential part that grows toward the horizon, so the image swirls in rather
        // than only pinching. Holding the pointer spins it harder.
        let radial_dir = d_vec_aspect / max(length(d_vec_aspect), 0.0001);
        let drag_dir = vec2<f32>(-radial_dir.y, radial_dir.x);
        let drag = 0.55 * exp(-dist_from_surface * 4.0) * (1.0 + held * 0.6);
        let offset_r = (radial_dir + drag_dir * drag) * (pinch_factor + chr_amount);
        let offset_g = (radial_dir + drag_dir * drag) * pinch_factor;
        let offset_b = (radial_dir + drag_dir * drag) * (pinch_factor - chr_amount);

        let offset_uv_r = vec2<f32>(offset_r.x / aspect, offset_r.y);
        let offset_uv_g = vec2<f32>(offset_g.x / aspect, offset_g.y);
        let offset_uv_b = vec2<f32>(offset_b.x / aspect, offset_b.y);

        let sample_r = textureSampleLevel(readTexture, u_sampler, clamp(uv - offset_uv_r, vec2<f32>(0.001,0.001), vec2<f32>(0.999,0.999)), 0.0).r;
        let sample_g = textureSampleLevel(readTexture, u_sampler, clamp(uv - offset_uv_g, vec2<f32>(0.001,0.001), vec2<f32>(0.999,0.999)), 0.0).g;
        let sample_b = textureSampleLevel(readTexture, u_sampler, clamp(uv - offset_uv_b, vec2<f32>(0.001,0.001), vec2<f32>(0.999,0.999)), 0.0).b;

        var bg_color = vec3<f32>(sample_r, sample_g, sample_b);

        // Idea 2 — photon-ring secondary image. Light that half-orbits the hole comes out
        // on the far side, so a thin band just outside the horizon holds the whole scene
        // point-reflected through the hole: the band's inner edge shows the distant frame,
        // its outer edge what sits right behind the hole. Same chromatic split as the primary.
        let ring_w = radius * 0.22 + 0.006;
        let ring_s = clamp((dist - radius * 1.04) / ring_w, 0.0, 1.0);
        let ring_mask = smoothstep(0.0, 0.15, ring_s) * (1.0 - smoothstep(0.7, 1.0, ring_s)) * step(0.001, radius);
        if (ring_mask > 0.001) {
            let mirror_dir = -(radial_dir + drag_dir * drag * 0.5);
            let mirror_reach = mix(0.9, radius * 1.1, ring_s);
            let mirror_uv = mouse + vec2<f32>(mirror_dir.x / aspect, mirror_dir.y) * mirror_reach;
            let chr_uv = vec2<f32>(mirror_dir.x / aspect, mirror_dir.y) * (0.012 + chr_amount);
            let mirror_col = vec3<f32>(
                textureSampleLevel(readTexture, u_sampler, clamp(mirror_uv + chr_uv, vec2<f32>(0.001), vec2<f32>(0.999)), 0.0).r,
                textureSampleLevel(readTexture, u_sampler, clamp(mirror_uv, vec2<f32>(0.001), vec2<f32>(0.999)), 0.0).g,
                textureSampleLevel(readTexture, u_sampler, clamp(mirror_uv - chr_uv, vec2<f32>(0.001), vec2<f32>(0.999)), 0.0).b
            );
            bg_color = mix(bg_color, mirror_col * vec3<f32>(1.25, 1.05, 0.9), ring_mask * 0.8);
        }

        // === Enhanced Accretion Disk with Visual Flourish ===
        let glow_falloff = exp(-dist_from_surface * 20.0);
        
        // Audio-reactive turbulence in the disk
        let angle = atan2(d_vec_aspect.y, d_vec_aspect.x);
        let disk_turb = sin(angle * 14.0 + t * 9.0 + bass * 5.0) * (0.12 + treble * 0.08) + 1.0;
        let orbitRunner = pow(max(0.0, sin(angle * 22.0 - t * 17.0 + dist * 31.0)), 14.0) * glow_falloff;
        let infallPacket = pow(max(0.0, sin(dist_from_surface * 95.0 - t * 15.0)), 16.0) * glow_falloff;
        
        // Rich temperature gradient in the accretion disk
        let temp = 1.0 - (dist_from_surface * 0.8);
        let disk_color = vec3<f32>(
            1.0,
            0.55 + mids * 0.35 + temp * 0.15,
            0.15 + treble * 0.45 + temp * 0.25
        ) * disk_turb;
        
        var glow_color = disk_color * glow_intensity * (3.5 * glow_falloff + orbitRunner * 0.8 + infallPacket * 0.55 + clickFront * 0.7);
        // ── Idea 6: relativistic Doppler beaming ───────────────────────
        // The disk orbits in the frame-drag sense: gas on the approaching side is beamed
        // brighter and bluer, the receding side dimmer and redder ((1+beta cos)^3, mean-normalised).
        let dop = 0.2 * cos(angle);
        let beam = (1.0 + dop) * (1.0 + dop) * (1.0 + dop) / 1.06;
        glow_color = glow_color * beam * vec3<f32>(1.0 - 0.5 * dop, 1.0, 1.0 + dop);

        // ── Idea 4: horizon reddening — green and blue fall out, and the photo dims
        let redshift = smoothstep(0.0, 0.6, dist_from_surface);
        let redden = (1.0 - redshift) * clamp(0.35 + gravity * 0.9, 0.0, 1.0);
        let final_bg = mix(bg_color, bg_color * vec3<f32>(1.05, 0.48, 0.22), redden) * mix(1.0, 0.78, redden);

        final_color = final_bg + glow_color;
        // ── Idea 3: photon-orbit caustic — a thin bright ring at 1.5× the horizon
        let photonOrbit = radius * 1.5;
        let orbitD = (dist - photonOrbit) / max(radius * 0.05 + 0.001, 0.001);
        let orbitBand = exp(-orbitD * orbitD);
        final_color += vec3<f32>(1.0, 0.78, 0.42) * orbitBand * (0.25 + glow_intensity * 0.45);
    }

    let horizonMask = 1.0 - smoothstep(radius, radius + 0.08 + lensing_scale * 0.1 + clickFront * 0.02, dist);
    // Richer alpha with atmospheric falloff and accretion contribution
    let atm = exp(-dist * 1.8);
    let finalAlpha = clamp(0.12 + horizonMask * 0.5 + glow_intensity * 0.18 + atm * 0.15, 0.06, 1.15);
    let a = clamp(finalAlpha, 0.0, 1.0);
    var display = acesFilm(max(final_color, vec3<f32>(0.0)));

    // ── Idea 5: frozen-star afterimage ─────────────────────────────────
    // Light from matter at the horizon is delayed without limit: to a far observer it never
    // quite crosses, it freezes and fades through deep red. Horizon occupancy is held per texel
    // (max(now, prev * exp(-dt/0.3 s)), real time, validity tag in A.a); where the hole has just
    // left (dragged, or shrinking on release) the deficit dims the display, green/blue first.
    let prevH = textureLoad(dataTextureC, vec2<i32>(global_id.xy), 0);
    let tNow8 = fract(t / 8.0) * 8.0;
    let occNow = 1.0 - smoothstep(radius, radius * 1.15 + 0.005, dist);
    var occHeld = occNow;
    if (prevH.w > -184.0 && prevH.w <= -183.0) {
        let dtH = fract((tNow8 - prevH.y) / 8.0) * 8.0;
        if (dtH <= 0.5) {
            occHeld = max(occNow, clamp(prevH.x, 0.0, 1.0) * exp(-dtH / 0.3));
        }
    }
    let frozen = occHeld - occNow;
    display = display * (vec3<f32>(1.0) - 0.6 * frozen * vec3<f32>(0.3, 0.75, 0.9));
    textureStore(writeTexture, vec2<i32>(global_id.xy), vec4<f32>(display, a));

    // Passthrough depth
    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    textureStore(writeDepthTexture, global_id.xy, vec4<f32>(depth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, global_id.xy, vec4<f32>(occHeld, tNow8, 0.0, -183.5));
}
