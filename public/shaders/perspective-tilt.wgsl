// ═══════════════════════════════════════════════════════════════════
//  Perspective Tilt
//  Category: distortion
//  Features: mouse-driven, upgraded-rgba
//  Upgraded: 2026-10-27, 2026-12-06, 2026-12-07
//  Ideas: vanishing falloff; grazing Scheimpflug; cos⁴ field falloff (§12.2A); card-edge bevel; mount board; cylinder bow; hand-held card inertia (C read); print gloss highlight
//  A packing: uniform state — xy = held pointer offset (-1..1), z = clock (time mod 8 s), w = tag -157.5 (band (-158,-157]); C read at texel (0,0)
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"
// zoom_params: x=Tilt Sensitivity, y=Distance, z=Pitch Enable, w=PlaneScale

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
        return;
    }
    var uv = vec2<f32>(global_id.xy) / resolution;
    var mouse = u.zoom_config.yz; // 0..1

    // Parameters
    let tiltStrength = u.zoom_params.x * 2.0; // Max tilt angle multiplier
    let dist = max(0.5, u.zoom_params.y + 1.0); // Camera distance
    let enablePitch = u.zoom_params.z;

    // Center is (0.5, 0.5)
    let mouseTarget = (mouse - vec2<f32>(0.5)) * 2.0; // -1 to 1

    // ── Idea: hand-held card inertia (C read) ───────────────────────
    // A card tilted by hand has rotational inertia: its orientation follows
    // the pointer with a first-order lag (τ 0.15 s, real time; no overshoot).
    // Uniform state lives in C texel (0,0). Invalid or stale state snaps to
    // the pointer, so there is no fade-in and a still pointer is exact.
    let time = u.config.x;
    let clock = time - floor(time / 8.0) * 8.0;
    let prevState = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
    let dtCard = fract((clock - prevState.z) / 8.0) * 8.0;
    let stateOk = prevState.w > -158.0 && prevState.w <= -157.0 && dtCard > 0.0 && dtCard <= 0.5;
    let prevOffset = clamp(prevState.xy, vec2<f32>(-1.0), vec2<f32>(1.0));
    let follow = 1.0 - exp(-dtCard / 0.15);
    let mouseOffset = select(mouseTarget, mix(prevOffset, mouseTarget, follow), stateOk);

    // Angles in radians
    let yaw = -mouseOffset.x * tiltStrength;
    let pitch = mouseOffset.y * tiltStrength * enablePitch;

    let aspect = resolution.x / resolution.y;
    let screenUV = uv - vec2<f32>(0.5);

    // Camera Setup
    // Camera at (0, 0, -dist)
    // Looking at (0, 0, 0)
    // Ray Direction per pixel:
    let rayOrigin = vec3<f32>(0.0, 0.0, -dist);
    var rayDir = normalize(vec3<f32>(screenUV.x * aspect, -screenUV.y, dist));

    // Plane Setup (Rotated)
    // Original Plane: Center (0,0,0), Normal (0,0,1)
    // Basis Vectors: Right (1,0,0), Up (0,1,0)

    // Rotation Matrices
    let cY = cos(yaw);
    let sY = sin(yaw);
    let cP = cos(pitch);
    let sP = sin(pitch);

    // Rotate Normal (0,0,1)
    // Pitch (X): y' = y*cP - z*sP, z' = y*sP + z*cP -> z' = cP, y' = -sP
    // Yaw (Y): x'' = x'*cY + z'*sY, z'' = -x'*sY + z'*cY -> x'' = cP*sY, z'' = cP*cY

    // Actually let's just rotate basis vectors

    // Rotated Basis
    // Right (1,0,0) -> Pitch (unchanged) -> Yaw (cY, 0, -sY)
    let planeRight = vec3<f32>(cY, 0.0, -sY);

    // Up (0,1,0) -> Pitch (0, cP, -sP) -> Yaw (0, cP, -sP) *Yaw only mixes X and Z* -> (-sP*-sY, cP, -sP*cY)?
    // Wait, let's do full rotation of (0,1,0)
    // P: (0, cP, sP) ? No, rotX(theta) on (0,1,0): y' = c*1 - s*0 = c. z' = s*1 + c*0 = s.
    // So (0, cP, sP).
    // Y: rotY(phi) on (0, cP, sP): x' = 0*c + sP*s, z' = -0*s + sP*c.
    // So (sP*sY, cP, sP*cY).
    let planeUp = vec3<f32>(sP * sY, cP, sP * cY);

    // Normal (0,0,1) -> Pitch (0, -sP, cP) -> Yaw (-cP*sY, -sP, cP*cY) ??
    // Cross product Right x Up to be sure.
    let planeNormal = cross(planeRight, planeUp);

    // Plane Equation: dot(P - PlaneCenter, Normal) = 0
    // PlaneCenter = (0,0,0)
    // dot(P, Normal) = 0

    // Ray Intersect Plane
    // P = O + t*D
    // dot(O + t*D, Normal) = 0
    // dot(O, N) + t * dot(D, N) = 0
    // t = -dot(O, N) / dot(D, N)

    let denom = dot(rayDir, planeNormal);

    var color = vec4<f32>(0.0);
    var depth_val = 0.0;

    // Check if ray is parallel or pointing away (backface culling optional, but if denom approx 0 -> parallel)
    if (abs(denom) > 0.0001) {
        let t = -dot(rayOrigin, planeNormal) / denom;

        if (t > 0.0) {
            let hitPoint = rayOrigin + rayDir * t;

            // Project Hit Point onto Plane Basis to get UV
            // P = u * Right + v * Up + Center
            // u = dot(P, Right) (if normalized)
            // v = dot(P, Up)

            let u_plane = dot(hitPoint, planeRight);
            let v_plane = dot(hitPoint, planeUp);

            // Map back to 0..1
            // Original plane width/height matches screen at z=0?
            // Our standard image is -0.5*aspect to 0.5*aspect in X?
            // Let's assume texture covers the square -0.5 to 0.5?
            // Or matches aspect?
            // Usually texture is mapped to 0..1.
            // Let's assume the plane is a unit square centered at origin if aspect=1.
            // If aspect != 1, we need to handle it.
            // Let's say u maps to [-aspect/2, aspect/2] and v to [-0.5, 0.5].

            // ── Idea: cylinder bow ──────────────────────────────────
            // A print bows along its horizontal axis once it is actually
            // tilted. A centered pointer leaves the card flat, so an
            // untilted frame matches the previous picture.
            let tiltMag = length(mouseOffset) * tiltStrength;
            let bow = sin(u_plane * 3.14159265 / max(aspect, 0.5)) * 0.04 * tiltMag;
            let texU = (u_plane / aspect) * u.zoom_params.w + 0.5;
            let texV = -(v_plane + bow) * u.zoom_params.w + 0.5; // Flip Y back
            let vanish = mix(1.0, 0.42, smoothstep(dist * 0.6, dist * 2.4, t));

            let inPrint = texU >= 0.0 && texU <= 1.0 && texV >= 0.0 && texV <= 1.0;
            let margin = max(max(-texU, texU - 1.0), max(-texV, texV - 1.0));
            if (inPrint) {
                let texUV = vec2<f32>(texU, texV);
                let hit = textureSampleLevel(readTexture, u_sampler, texUV, 0.0);
                // Vanishing falloff: farther plane hits dim like aerial perspective.
                // Grazing Scheimpflug: near-parallel rays soften along the plane.
                let graze = 1.0 - abs(denom);
                let smear = vec2<f32>(planeRight.x, -planeUp.y) * graze * 0.012;
                let softA = textureSampleLevel(readTexture, u_sampler, clamp(texUV + smear, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0);
                let softB = textureSampleLevel(readTexture, u_sampler, clamp(texUV - smear, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0);
                // ── Idea: cos⁴ of the angle off the optical axis (§12.2A). rayDir.z is that cosine.
                let cos4 = pow(clamp(rayDir.z, 0.0, 1.0), 4.0);
                // ── Idea: card edge — a dark bevel where the print meets the void.
                let edgePx = min(min(texU, 1.0 - texU), min(texV, 1.0 - texV));
                let cardEdge = smoothstep(0.0, 0.02, edgePx);
                let rgb = mix(hit.rgb, (softA.rgb + softB.rgb) * 0.5, clamp(graze * 1.4, 0.0, 0.75)) * vanish * mix(0.62, 1.0, cos4) * mix(0.28, 1.0, cardEdge);
                let cover = 0.55 + vanish * 0.45;
                // ── Idea: print gloss highlight ─────────────────────────
                // A glossy print catches the overhead lamp: a Blinn lobe of a
                // nearby upper-left lamp on the tilted plane normal, scaled by
                // tilt so an untilted card matches the previous picture. It
                // sweeps across the card as the card swings (lagging with it).
                let lampPos = vec3<f32>(-0.35, 0.42, -dist * 0.8);
                let lampDir = normalize(lampPos - hitPoint);
                let halfV = normalize(lampDir - rayDir);
                let nFace = select(planeNormal, -planeNormal, dot(planeNormal, rayDir) > 0.0);
                let gloss = pow(clamp(dot(nFace, halfV), 0.0, 1.0), 90.0) * clamp(tiltMag, 0.0, 1.0) * 0.35 * cardEdge;
                let disp = clamp(acesToneMap(rgb) + vec3<f32>(gloss) * vec3<f32>(1.0, 0.97, 0.9), vec3<f32>(0.0), vec3<f32>(1.0));
                color = vec4<f32>(disp, clamp(cover * hit.a + graze * 0.15, 0.12, 1.0));
                let texDepth = textureSampleLevel(readDepthTexture, non_filtering_sampler, texUV, 0.0).r;
                depth_val = mix(texDepth, clamp(1.0 / max(t, 0.001) * 0.35, 0.0, 1.0), 0.35);
            }
            // ── Idea: mount board ───────────────────────────────────
            // A hit just outside the print is the card around the photo,
            // not more void. Plane Scale still sizes the print; the
            // margin is a fraction of that square.
            let onMount = (!inPrint) && margin >= 0.0 && margin < 0.04;
            if (onMount) {
                let lip = smoothstep(0.0, 0.04, margin);
                let board = vec3<f32>(0.22, 0.16, 0.12) * mix(1.0, 0.42, lip) * vanish;
                color = vec4<f32>(acesToneMap(board), 0.92);
                depth_val = clamp(1.0 / max(t, 0.001) * 0.35, 0.0, 1.0);
            }
        }
    }

    let pixel = vec2<i32>(global_id.xy);
    textureStore(writeTexture, pixel, color);
    textureStore(dataTextureA, pixel, vec4<f32>(mouseOffset, clock, -157.5));
    textureStore(writeDepthTexture, pixel, vec4<f32>(depth_val, 0.0, 0.0, 0.0));
}
