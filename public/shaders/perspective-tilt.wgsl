// ═══════════════════════════════════════════════════════════════════
//  Perspective Tilt
//  Category: distortion
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Upgraded: 2026-10-27, 2026-12-06, 2026-12-07
//  Ideas: vanishing falloff; grazing Scheimpflug; cos⁴ field falloff (§12.2A); card-edge bevel; mount board; cylinder bow;
//         (2026-12-07) glossy-coat glare: a softbox lobe on the bowed card normal, so tilting the print sweeps the
//         glare across it; catch-light shading: the same softbox lights the card diffusely, so tilting toward it
//         brightens and away darkens (flat card untouched); footprint-aware smear: HEAD's two smear taps also reach
//         the pixel's true footprint on a tilted or shrunk card. Audio: bass sways the card on its hanger, mids swing
//         the softbox, treble roughens the coat (broader lobe + paper-tooth sparkle).
//         RESCUES: off-canvas pointer no longer collapses the card to a sliver; the back of the card is drawn
//         instead of the photo mirrored through it; texel-centre uv
//  A packing: ACES display RGBA
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"
// zoom_params: x=Tilt Sensitivity, y=Distance, z=Pitch Enable, w=PlaneScale

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Copied verbatim from _std/_std_hash.wgsl (pcg2d, u32ToUnit): the paper tooth under the glare.
fn pcg2d(v_in: vec2<u32>) -> vec2<u32> {
  var v = v_in * 1664525u + 1013904223u;
  v.x += v.y * 1664525u;
  v.y += v.x * 1664525u;
  v = v ^ (v >> vec2<u32>(16u));
  v.x += v.y * 1664525u;
  v.y += v.x * 1664525u;
  v = v ^ (v >> vec2<u32>(16u));
  return v;
}
fn u32ToUnit(x: u32) -> f32 {
  return f32(x >> 8u) * (1.0 / 16777216.0);
}

// Where the ray through `screenUV` meets the card, in the card's own 0..1 uv (bow left out).
// Used on the pixel and its two neighbours: their difference is the pixel's footprint on the card.
fn planeHitUV(screenUV: vec2<f32>, aspect: f32, dist: f32, right: vec3<f32>, up: vec3<f32>, nrm: vec3<f32>, scale: f32) -> vec2<f32> {
    let d = normalize(vec3<f32>(screenUV.x * aspect, -screenUV.y, dist));
    let dn = dot(d, nrm);
    let safeDn = select(dn, 0.0001, abs(dn) < 0.0001);
    let t = dist * nrm.z / safeDn; // -dot(origin, nrm) / dn with origin = (0, 0, -dist)
    let hp = vec3<f32>(0.0, 0.0, -dist) + d * t;
    return vec2<f32>((dot(hp, right) / aspect) * scale + 0.5, -dot(hp, up) * scale + 0.5);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
        return;
    }
    // Rescue: texel-centre uv (HEAD sampled the texel corner).
    var uv = (vec2<f32>(global_id.xy) + vec2<f32>(0.5)) / resolution;
    // Rescue: the app parks the pointer at (-1,-1) when it leaves the canvas. HEAD read that as a
    // pointer 3 half-widths off centre and tilted the card edge-on. Off-canvas = no pointer = flat card.
    let rawMouse = u.zoom_config.yz;
    let hasPointer = all(rawMouse >= vec2<f32>(0.0)) && all(rawMouse <= vec2<f32>(1.0));
    var mouse = select(vec2<f32>(0.5), rawMouse, hasPointer); // 0..1

    let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
    let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
    let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);
    let time = u.config.x;

    // Parameters
    let tiltStrength = u.zoom_params.x * 2.0; // Max tilt angle multiplier
    let dist = max(0.5, u.zoom_params.y + 1.0); // Camera distance
    let enablePitch = u.zoom_params.z;

    // Center is (0.5, 0.5)
    let mouseOffset = (mouse - vec2<f32>(0.5)) * 2.0; // -1 to 1

    // Angles in radians
    // Audio (bass): the card sways on its hanger. The carriers run at a fixed rate on absolute time
    // and bass only sets the amplitude (at most 0.045 rad, about 2.6 degrees), so there is no phase jump.
    // Pitch sway respects Pitch Enable.
    let swayYaw = 0.045 * bass * sin(time * 5.3);
    let swayPitch = 0.045 * bass * sin(time * 4.1 + 1.3) * enablePitch;
    let yaw = -mouseOffset.x * tiltStrength + swayYaw;
    let pitch = mouseOffset.y * tiltStrength * enablePitch + swayPitch;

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
            // Rescue: the front face has denom > 0. Past 90 degrees of yaw denom turns negative and the
            // ray meets the BACK of the card; HEAD still drew the photo there, mirrored, as if the card
            // were glass. A card is opaque: that face is drawn as board below.
            let back = denom < 0.0;
            if (inPrint && !back) {
                let texUV = vec2<f32>(texU, texV);
                let hit = textureSampleLevel(readTexture, u_sampler, texUV, 0.0);
                // Vanishing falloff: farther plane hits dim like aerial perspective.
                // Grazing Scheimpflug: near-parallel rays soften along the plane.
                let graze = 1.0 - abs(denom);
                let smearHead = vec2<f32>(planeRight.x, -planeUp.y) * graze * 0.012;
                // ── Idea 3 (2026-12-07): footprint-aware smear ──────────────────────────
                // HEAD's two smear taps sit along a fixed axis and only know the grazing angle. A screen pixel
                // on a tilted (or shrunk) card covers a long thin ellipse of the photo, and one bilinear tap
                // aliases it. The two neighbouring rays meet the card at hx and hy; the longer difference, in
                // texels, is the footprint's major axis. The same two taps now also reach half of the footprint
                // beyond the texel the bilinear tap already covers, and the blend weight grows with it. No
                // extra texture load. On a flat card at 1:1 or magnified (Plane Scale <= 1) the excess is
                // zero and the picture is HEAD's.
                let hc = planeHitUV(screenUV, aspect, dist, planeRight, planeUp, planeNormal, u.zoom_params.w);
                let hx = planeHitUV(screenUV + vec2<f32>(1.0 / resolution.x, 0.0), aspect, dist, planeRight, planeUp, planeNormal, u.zoom_params.w);
                let hy = planeHitUV(screenUV + vec2<f32>(0.0, 1.0 / resolution.y), aspect, dist, planeRight, planeUp, planeNormal, u.zoom_params.w);
                let fpx = hx - hc;
                let fpy = hy - hc;
                let lenX = length(fpx * resolution);
                let lenY = length(fpy * resolution);
                let majorUV = select(fpy, fpx, lenX >= lenY);
                let majorPx = max(lenX, lenY);
                let spanPx = clamp(majorPx - 1.0, 0.0, 7.0);
                let fpVec = majorUV * (spanPx / max(majorPx, 1e-4)) * 0.5;
                let smear = smearHead + fpVec * select(-1.0, 1.0, dot(fpVec, smearHead) >= 0.0);
                let softA = textureSampleLevel(readTexture, u_sampler, clamp(texUV + smear, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0);
                let softB = textureSampleLevel(readTexture, u_sampler, clamp(texUV - smear, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0);
                // ── Idea: cos⁴ of the angle off the optical axis (§12.2A). rayDir.z is that cosine.
                let cos4 = pow(clamp(rayDir.z, 0.0, 1.0), 4.0);
                // ── Idea: card edge — a dark bevel where the print meets the void.
                let edgePx = min(min(texU, 1.0 - texU), min(texV, 1.0 - texV));
                let cardEdge = smoothstep(0.0, 0.02, edgePx);
                var rgb = mix(hit.rgb, (softA.rgb + softB.rgb) * 0.5, clamp(graze * 1.4 + spanPx * 0.3, 0.0, 0.75)) * vanish * mix(0.62, 1.0, cos4) * mix(0.28, 1.0, cardEdge);
                // ── Idea 1 (2026-12-07): glossy-coat glare ──────────────────────────────
                // A print carries a gloss coat; you tilt it to "catch the glare". Blinn lobe of one softbox
                // (upper left, in front of the card) against the card's normal. The bow tilts that normal
                // by its own slope, so the glare is a band that follows the curl instead of a flat patch.
                // The lobe peak is off-frame for a flat card; tilting sweeps it across. Print only: the mount
                // board is matte. Audio: mids swing the softbox (a bounded offset on its azimuth, no phase),
                // treble roughens the coat (broader lobe + paper-tooth sparkle, static per texel).
                let invAsp = 3.14159265 / max(aspect, 0.5);
                let bowSlope = cos(u_plane * invAsp) * invAsp * 0.04 * tiltMag;
                let nBow = normalize(-planeNormal - planeRight * (bowSlope * 0.5));
                let swing = 0.35 * mids;
                let cs = cos(swing);
                let sn = sin(swing);
                let lRaw = vec3<f32>(-1.1, 0.95, -1.0);
                let lightDir = normalize(vec3<f32>(lRaw.x * cs + lRaw.z * sn, lRaw.y, -lRaw.x * sn + lRaw.z * cs));
                // ── Idea 2 (2026-12-07): catch-light shading ────────────────────────────
                // The same softbox lights the card diffusely: tilted toward it the print brightens, tilted away
                // it darkens (Lambert, normalised to the flat card under THIS light, so an untilted card is
                // untouched whatever the mids do to the light). Tilting now reads as a lit object, not only a
                // warped picture.
                let lam = clamp(dot(nBow, lightDir) / max(-lightDir.z, 0.2), 0.0, 1.7);
                rgb *= mix(1.0, lam, 0.2);
                let ndh = max(dot(nBow, normalize(lightDir - rayDir)), 0.0);
                let tooth = u32ToUnit(pcg2d(global_id.xy).x);
                let sparkle = max(1.0 + treble * 0.9 * (tooth - 0.5), 0.0);
                // pow(ndh, k) = exp2(k * log2(ndh)): one log2 shared by the three lobes (ndh = 0 gives 0).
                let lnd = log2(max(ndh, 1e-6));
                let tight = exp2(lnd * mix(360.0, 220.0, treble));
                let veil = exp2(lnd * 40.0);
                // Treble also lifts a broad matte sheen: a rougher coat scatters the lamp over a wide cone, so
                // the card shows it even when the pointer is nowhere near the spot.
                let sheen = exp2(lnd * 8.0) * 0.14 * treble;
                rgb += vec3<f32>(1.0, 0.97, 0.92) * (tight * 0.7 * sparkle + veil * 0.05 + sheen) * vanish * cardEdge;
                let cover = 0.55 + vanish * 0.45;
                color = vec4<f32>(acesToneMap(rgb), clamp(cover * hit.a + graze * 0.15, 0.12, 1.0));
                let texDepth = textureSampleLevel(readDepthTexture, non_filtering_sampler, texUV, 0.0).r;
                depth_val = mix(texDepth, clamp(1.0 / max(t, 0.001) * 0.35, 0.0, 1.0), 0.35);
            }
            // ── Idea: mount board ───────────────────────────────────
            // A hit just outside the print is the card around the photo,
            // not more void. Plane Scale still sizes the print; the
            // margin is a fraction of that square.
            // The same board is the back of the card (rescue above): flat, a little darker, with a
            // paper tooth, and it covers the print area too.
            let onMount = ((!inPrint) && margin >= 0.0 && margin < 0.04) || (back && margin < 0.04);
            if (onMount) {
                let lip = smoothstep(0.0, 0.04, max(margin, 0.0));
                let backShade = select(1.0, 0.82 * (0.94 + 0.06 * u32ToUnit(pcg2d(global_id.xy).x)), back);
                let board = vec3<f32>(0.22, 0.16, 0.12) * mix(1.0, 0.42, lip) * vanish * backShade;
                color = vec4<f32>(acesToneMap(board), 0.92);
                depth_val = clamp(1.0 / max(t, 0.001) * 0.35, 0.0, 1.0);
            }
        }
    }

    let pixel = vec2<i32>(global_id.xy);
    textureStore(writeTexture, pixel, color);
    textureStore(dataTextureA, pixel, color);
    textureStore(writeDepthTexture, pixel, vec4<f32>(depth_val, 0.0, 0.0, 0.0));
}
