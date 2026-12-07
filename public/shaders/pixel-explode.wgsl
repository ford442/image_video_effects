// ═══════════════════════════════════════════════════════════════════
//  Pixel Explode
//  Category: interactive-mouse
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-10-26 (prev 2026-10-05), 2026-11-29, 2026-12-07
//  Ideas: tumbling shards; drop shadows of lifted tiles on the navy gap; bevelled tiles with true lift depth; throw stretch; corner chip; card tumble (printed face, slate back, side wall); torn-socket embers that cool away from the blast; residual heat (C read: each slot's blast heat, kept in A.a, cools with thermal inertia, so a crater the blast has left keeps glowing and reddening and fallen-back tiles still glow at their rims); heat shimmer (hot air over the crater wobbles the tiles' print)
//  A packing: A.rgb = ACES display RGB (= writeTexture rgb); A.a = -38 - held slot heat (0..1), band (-39,-38] = this
//             shader's history (zero C / other effects read as no heat). writeTexture alpha = coverage vs gap, unchanged.
//  Depth: 0 = near (resting tiles keep compressed source depth, lift pulls nearer, the gap is 1)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// ---------------------------------------------------

// Engine uniform truth (src/renderer/UniformBuffer.ts):
//   config      = [time, rippleCount, resW, resH]
//   zoom_config = [time, mouseX, mouseY, mouseDown]
//   zoom_params = [Intensity, Speed, Scale, Detail]  (wired below)
//   ripples[i]  = [clickX, clickY, clickTime, _]     (uv-space click points)

fn aces_tonemap(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Rotate an aspect-space offset into a tile's frame and back to uv units.
// stretch > 1 lengthens the tile along throwAxis (aspect space) before the spin.
fn thrown_rel(d_uv: vec2<f32>, aspect: f32, throwAxis: vec2<f32>, stretch: f32, cs: vec2<f32>) -> vec2<f32> {
    let p = d_uv * vec2<f32>(aspect, 1.0);
    let along = dot(p, throwAxis);
    let lateral = p - throwAxis * along;
    let stretched = throwAxis * (along / max(stretch, 0.001)) + lateral;
    let spun = vec2<f32>(stretched.x * cs.y + stretched.y * cs.x, -stretched.x * cs.x + stretched.y * cs.y);
    return spun / vec2<f32>(aspect, 1.0);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let resolution = u.config.zw;
    if (gid.x >= u32(resolution.x) || gid.y >= u32(resolution.y)) {
        return;
    }
    let uv = vec2<f32>(gid.xy) / resolution;
    let aspect = resolution.x / max(resolution.y, 0.001);
    let time = u.config.x;

    // ── Slider wiring (u.zoom_params — previously all 4 dead) ─────────
    // x 'Intensity' -> explosion force:  mix(0.0, 0.16, x)  (default 0.5 -> 0.08)
    // y 'Speed'     -> wobble speed:     mix(0.0, 4.0,  y)  (default 0.5 -> 2.0)
    // z 'Scale'     -> grid density:     mix(16.0, 64.0, z) (default 0.5 -> 40.0)
    // w 'Detail'    -> neighbor search:  mix(2.0, 10.0, w)  (default 0.5 -> 6)
    let intensity    = u.zoom_params.x;
    let wobble_speed = mix(0.0, 4.0, u.zoom_params.y);
    let grid_size    = mix(16.0, 64.0, u.zoom_params.z);
    let range        = clamp(i32(mix(2.0, 10.0, u.zoom_params.w)), 2, 10);

    // Audio reactivity
    let bass   = plasmaBuffer[0].x;
    let mids   = plasmaBuffer[0].y;

    // Grid Setup — bass widens explosion radius
    let grid_dims = vec2<f32>(grid_size * aspect, grid_size);
    let cell_size = 1.0 / grid_dims;

    let mouse = u.zoom_config.yz;
    let treble = plasmaBuffer[0].z;
    let explosion_radius = 0.5 * (1.0 + bass * 0.2);
    let explosion_force  = mix(0.0, 0.16, intensity) * (1.0 + mids * 0.3);

    var final_color = vec4<f32>(0.0);
    var closest_z   = 1000.0;
    var hit         = 0.0;
    var hit_lift    = 0.0;
    var hit_depth   = 0.0;
    var shadow      = 0.0;
    var shadow_lift = 0.0;
    var best_tex_uv = vec2<f32>(0.0);
    var best_local  = vec2<f32>(0.5);
    var best_crack  = 0.0;
    var best_str    = 0.0;
    var best_flip   = vec2<f32>(1.0, 0.0); // (cos, sin) of the winning tile's tumble
    var best_side   = 0.0;
    var home_heat   = 0.0;                 // blast strength of this pixel's own slot
    var home_hash   = 0.0;

    let current_cell = floor(uv * grid_dims);

    // Neighbor search — 'Detail' widens the search radius so enlarged
    // particles (high 'Scale') still get z-buffer coverage; bounds are a
    // runtime var (WGSL allows var loop bounds) clamped to [2, 10].
    for (var x = -range; x <= range; x++) {
        for (var y = -range; y <= range; y++) {
            let neighbor_cell = current_cell + vec2<f32>(f32(x), f32(y));
            let orig_center   = (neighbor_cell + 0.5) * cell_size;

            // Stable per-cell hash in [0, 1): drives wobble phase + treble bin
            let cellHash = fract(sin(dot(neighbor_cell, vec2<f32>(12.9898, 78.233))) * 43758.5453);

            let to_mouse        = orig_center - mouse;
            let to_mouse_aspect = to_mouse * vec2<f32>(aspect, 1.0);
            let dist            = length(to_mouse_aspect);

            let strength = smoothstep(explosion_radius, 0.0, dist);
            let safeDir  = normalize(to_mouse + vec2<f32>(0.0001));
            var offset   = safeDir * strength * explosion_force;

            // Click detonations — each live ripple acts as a decaying second
            // explosion center at its click point (same smoothstep(radius, 0,
            // dist) strength form, force decaying as exp(-age * 2.5), ~1.5 s),
            // so clicks scatter pixels without holding the cursor still.
            var click_strength = 0.0;
            let ripple_count = min(u32(u.config.y), 50u);
            for (var r = 0u; r < ripple_count; r = r + 1u) {
                let ripple = u.ripples[r];
                let age = time - ripple.z;
                if (age > 0.0 && age < 1.5) {
                    let to_click = orig_center - ripple.xy;
                    let cdist = length(to_click * vec2<f32>(aspect, 1.0));
                    let cs = smoothstep(explosion_radius, 0.0, cdist) * exp(-age * 2.5);
                    click_strength = click_strength + cs;
                    offset = offset + normalize(to_click + vec2<f32>(0.0001)) * cs * explosion_force;
                }
            }
            let total_strength = clamp(strength + click_strength, 0.0, 1.0);
            if (x == 0 && y == 0) {
                home_heat = total_strength;
                home_hash = cellHash;
            }

            // 'Speed' wobble — gentle per-cell sinusoidal drift, still at y = 0.
            // Two phase-shifted sines give a 2D drift; amplitude scales with
            // blast strength so untouched background pixels never swim.
            let wphase     = time * wobble_speed + cellHash * 6.28;
            let wobble_dir = vec2<f32>(sin(wphase), sin(wphase + 2.0944));
            offset = offset + wobble_dir * 0.01 * total_strength;

            let new_center        = orig_center + offset;
            let scale             = 1.0 + strength * 2.0;
            let particle_half_size = (cell_size * 0.5) * scale * 0.9;

            // Idea 1: tumbling shards — each blown tile spins by its own hash,
            // scaled by blast strength (still tiles stay square and upright);
            // 'Speed' keeps them turning slowly while airborne.
            let flutter = sin(wphase * 0.5);
            let spin  = (cellHash - 0.5) * 2.4 * total_strength + flutter * 0.25 * total_strength;
            let cs    = vec2<f32>(sin(spin), cos(spin));
            // ── Idea 4: throw stretch — airborne tiles lengthen along the blast
            let throwVec = offset * vec2<f32>(aspect, 1.0);
            let throwLen = length(throwVec);
            let throwAxis = select(vec2<f32>(1.0, 0.0), throwVec / max(throwLen, 1e-5), throwLen > 1e-5);
            let stretch = 1.0 + total_strength * 1.35;
            let rel   = thrown_rel(uv - new_center, aspect, throwAxis, stretch, cs);

            // ── Idea 6: card tumble — a blown tile also turns out of plane about
            // one of its own axes: the face foreshortens, past edge-on it shows
            // its unprinted back, and its thickness shows on the receding side.
            // Resting tiles have flip = 0 and are exactly square.
            // (|flip| stays under pi: cos is a cubic fit, sine follows from it.)
            let flip  = clamp((fract(cellHash * 17.31 + 0.37) - 0.5) * 6.0 * total_strength * total_strength
                      + flutter * 0.2 * total_strength, -3.1, 3.1);
            let turn  = abs(flip) * 0.3183099;
            let flipC = 1.0 - 2.0 * turn * turn * (3.0 - 2.0 * turn);
            let flipS = sign(flip) * sqrt(max(1.0 - flipC * flipC, 0.0));
            let alongX = select(0.0, 1.0, fract(cellHash * 7.13) > 0.5);
            let axisSel = vec2<f32>(alongX, 1.0 - alongX);
            let squash = vec2<f32>(1.0) - axisSel * (1.0 - max(abs(flipC), 0.2));
            let faceHalf = particle_half_size * squash;
            let diff  = abs(rel);

            // Branchless z-buffer and pixel coverage check
            let onFace = diff.x < faceHalf.x && diff.y < faceHalf.y;
            let sideQ = dot(rel, axisSel) * select(-1.0, 1.0, flipS >= 0.0);
            let axisHalf = dot(faceHalf, axisSel);
            let thick = dot(particle_half_size, axisSel) * 0.45 * abs(flipS) * total_strength;
            let onSide = !onFace && sideQ > 0.0 && sideQ < axisHalf + thick
                      && dot(diff, vec2<f32>(1.0) - axisSel) < dot(faceHalf, vec2<f32>(1.0) - axisSel);
            let inParticle = select(0.0, 1.0, onFace || onSide);
            // ── Idea 5: corner chip — the corner facing the throw is missing
            let localFromCenter = rel / max(faceHalf * 2.0, vec2<f32>(0.0001));
            let throwLocal = vec2<f32>(throwAxis.x * cs.y + throwAxis.y * cs.x, -throwAxis.x * cs.x + throwAxis.y * cs.y);
            let facing = dot(localFromCenter, throwLocal) / max(length(localFromCenter) * max(length(throwLocal), 1e-4), 1e-4);
            let chip = smoothstep(0.55, 0.92, length(localFromCenter) * 2.0) * smoothstep(0.35, 0.8, facing) * smoothstep(0.4, 0.85, total_strength);
            let covered = inParticle * (1.0 - step(0.62, chip));
            let z_depth    = dist;
            let lift       = total_strength;

            // Idea 2: drop shadow — the same stretched tile, offset down-right by
            // its lift (light from the top-left), with a soft box edge.
            let shadow_off = vec2<f32>(1.0, 1.4) * cell_size * (0.35 + 1.1 * lift) * lift;
            let srel = abs(thrown_rel(uv - new_center - shadow_off, aspect, throwAxis, stretch, cs)) - faceHalf;
            let sbox = max(srel.x / cell_size.x, srel.y / cell_size.y);
            let s_cov = (1.0 - smoothstep(-0.15, 0.25, sbox)) * smoothstep(0.02, 0.2, lift);
            if (s_cov > shadow) {
                shadow = s_cov;
                shadow_lift = lift;
            }

            if (covered > 0.5 && z_depth < closest_z) {
                closest_z = z_depth;
                hit = 1.0;
                hit_lift = lift;

                let local_uv = clamp(localFromCenter + 0.5, vec2<f32>(0.0), vec2<f32>(1.0));
                best_tex_uv  = clamp(neighbor_cell * cell_size + local_uv * cell_size, vec2<f32>(0.0), vec2<f32>(1.0));
                best_local   = local_uv;
                best_str     = strength;
                best_flip    = vec2<f32>(flipC, flipS);
                best_side    = select(0.0, 1.0, onSide);
                // Treble crackle — cells inside the explosion zone flash with
                // plasmaBuffer[0].z (HEAD read never-written bins 1..8), gated
                // per cell by its hash so the blast edge sparkles.
                best_crack   = treble * total_strength * 0.3 * step(0.45, cellHash);
            }
        }
    }

    // ── Idea 9 (2026-12-07): heat shimmer — hot air rising off the crater refracts the print of the
    // tiles above it: a small travelling sinusoid wobbles the texture lookup, scaled by the blast
    // heat of this pixel's own slot (cold tiles are untouched).
    let shimmerHeat = smoothstep(0.22, 1.0, home_heat) * smoothstep(0.0, 0.05, explosion_force);
    let shimmer = vec2<f32>(sin(uv.y * 140.0 + time * 9.0 + home_hash * 6.0),
                            sin(uv.x * 120.0 - time * 7.3 + uv.y * 30.0)) * 0.007 * shimmerHeat;
    var tileRim = 0.0;   // Idea 8: bevel rim of the winning tile face, for the residual glow

    // Shade the winning tile once (2 texture taps per pixel, whatever the overlap).
    if (hit > 0.5) {
        final_color = textureSampleLevel(readTexture, u_sampler, clamp(best_tex_uv + shimmer, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0);
        hit_depth   = textureSampleLevel(readDepthTexture, non_filtering_sampler, best_tex_uv, 0.0).r;
        final_color = vec4<f32>(final_color.rgb * (1.0 + best_str * 0.5), final_color.a);

        // Idea 6: the back of a tile is blank slate with a faint print-through;
        // both faces dim as they turn away from the top-left light (flip = 0
        // leaves the colour untouched).
        let lum  = dot(final_color.rgb, vec3<f32>(0.299, 0.587, 0.114));
        let back = vec3<f32>(0.17, 0.15, 0.16) * (0.7 + 1.1 * lum) + final_color.rgb * 0.2;
        let turned = clamp(0.5 + 0.5 * abs(best_flip.x) + 0.22 * best_flip.y, 0.25, 1.2);
        let face = mix(back, final_color.rgb, smoothstep(-0.05, 0.05, best_flip.x)) * turned;

        // Idea 3: bevel — tile edges darken and the top-left rim catches
        // light, more so the higher the tile is lifted.
        let edge  = min(min(best_local.x, 1.0 - best_local.x), min(best_local.y, 1.0 - best_local.y));
        let bevel = 1.0 - smoothstep(0.0, 0.12, edge);
        let lit   = select(-1.0, 1.0, best_local.x + best_local.y < 1.0);
        let bevel_gain = 1.0 + bevel * (0.35 * lit - 0.15) * (0.4 + hit_lift);
        tileRim = bevel * (1.0 - best_side);
        // Idea 6: the side wall is the broken core of the tile, lit from one side.
        let wall = final_color.rgb * (0.42 + 0.18 * max(best_flip.y, 0.0)) + vec3<f32>(0.055, 0.04, 0.035);
        final_color = vec4<f32>(select(face * bevel_gain + vec3<f32>(best_crack), wall, best_side > 0.5), final_color.a);
    }

    // Background — navy gap where no tile covers the pixel (coverage flag,
    // not source alpha, so transparent source texels are not mistaken for gaps)
    let isBg = 1.0 - hit;
    // Idea 2: shadows fall on the gap, and on lower tiles under a higher one.
    let shade = shadow * select(0.0, 1.0, isBg > 0.5 || shadow_lift > hit_lift + 0.05) * 0.65;
    var rgb = mix(final_color.rgb, vec3<f32>(0.05, 0.05, 0.1), isBg);
    rgb = rgb * (1.0 - shade);

    // ── Idea 7: torn-socket embers — the slot a tile was ripped from glows
    // along its ragged rim, white-hot at the blast core and cooling to dull red
    // toward the edge of the blast; click craters cool with their own decay.
    let slot = uv * grid_dims;
    let slotQ = abs(slot - current_cell - 0.5) * 2.0;             // 0 centre → 1 rim
    let tear = fract(sin(dot(floor(slot * 5.0), vec2<f32>(41.7, 289.3))) * 24634.6);
    let rim = smoothstep(0.5, 1.05, max(slotQ.x, slotQ.y) + (tear - 0.5) * 0.7);
    let heat = smoothstep(0.22, 1.0, home_heat) * smoothstep(0.0, 0.05, explosion_force);
    let flicker = 0.85 + 0.15 * sin(time * wobble_speed * 2.3 + home_hash * 40.0)
                + treble * 0.3 * step(0.6, home_hash);
    // Each slot holds its own share of the heat, so the crater reads broken, not tiled.
    let share = 0.35 + 0.65 * fract(home_hash * 29.7);
    let slotHeatNow = heat * share;

    // ── Idea 8 (2026-12-07): residual heat (THE READ) ─────────────────────────
    // Struck material does not go cold the moment the blast moves on. Last frame's held heat of
    // this pixel's slot is read from C.a (same pixel: a scalar field, nothing is advected, so the
    // picture cannot smear) and cools x0.965 per frame; the slot shows the hotter of now and held.
    // On the gap, a crater the pointer has left keeps glowing and reddens as it cools (the ember
    // hue below already runs white-hot -> orange -> dull red with heat). On a tile that has fallen
    // back into its socket, only the residual (held - now) glows, along the tile's bevel rim.
    // Zero C or another effect's C (a outside (-39, -38]) reads as no heat; gain < 1 -> bounded.
    let prevA = textureLoad(dataTextureC, vec2<i32>(gid.xy), 0).a;
    let prevHeat = select(0.0, -prevA - 38.0, prevA <= -38.0 && prevA > -39.0);
    let slotHeat = max(slotHeatNow, min(prevHeat, 1.0) * 0.965);
    let residual = slotHeat - slotHeatNow;
    let emberHue = mix(mix(vec3<f32>(0.45, 0.02, 0.0), vec3<f32>(1.15, 0.28, 0.02), smoothstep(0.1, 0.6, slotHeat)),
                       vec3<f32>(1.5, 0.8, 0.22), smoothstep(0.65, 0.98, slotHeat));
    let ember = isBg * slotHeat * (0.06 + 0.94 * rim * smoothstep(0.15, 0.75, tear)) * flicker;
    rgb = rgb + emberHue * ember * (1.0 - 0.5 * shade) * (1.0 + bass * 0.25);
    rgb = rgb + emberHue * (hit * tileRim * residual * 1.6) * (0.85 + 0.15 * flicker);
    rgb = aces_tonemap(max(rgb, vec3<f32>(0.0)));

    // Idea 3: true lift depth (0 = near) — tiles carry their source depth pulled
    // toward the viewer by their lift; the gap sits behind everything.
    let depth = select(clamp(hit_depth * 0.8 - hit_lift * 0.3, 0.0, 1.0), 1.0, isBg > 0.5);

    // Semantic alpha: tile coverage (source alpha) vs the gap, which is
    // denser under a shadow or a hot socket; bass still thickens the gap slightly.
    let alpha = select(clamp(final_color.a * (0.92 + 0.08 * hit_lift), 0.0, 1.0),
                       clamp(0.75 + shade * 0.2 + ember * 0.2 + bass * 0.05, 0.0, 1.0), isBg > 0.5);
    let fc = vec4<f32>(rgb, alpha);

    textureStore(writeTexture, vec2<i32>(gid.xy), fc);
    textureStore(writeDepthTexture, vec2<i32>(gid.xy), vec4<f32>(depth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, vec2<i32>(gid.xy), vec4<f32>(rgb, -38.0 - min(slotHeat, 1.0) * 0.999));
}
