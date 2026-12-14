// ═══════════════════════════════════════════════════════════════════
//  Ethereal Anemone Bloom
//  Category: generative
//  Features: mouse-driven, audio-reactive, click-reactive, raymarching, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-12-14
//  Ideas: current eddy (held-pointer vortex centred where the cursor ray
//         meets the seabed); bass tentacle retraction (anemones flinch
//         shorter on hits);
//         peristaltic feeding pulse of light travelling up each tentacle
//         (speed from mids, bands from treble)
//         2nd pass (2026-10-10): helical coil (retraction twists each
//         tentacle into a spiral about the anemone axis instead of only
//         shortening it); geometric peristalsis (the feed pulse is now a
//         physical bulge of base/top radius, phase-locked to the emissive band)
//         3rd pass (2026-10-17): seabed light pools (each anemone's tip glow
//         pools on the sand around its base, hue-matched, dimming as the
//         tentacles flinch); fluorescent pigment rings (transverse bands that
//         stay dark until the feed pulse / tip glow excites a green Stokes glow)
//         4th pass (2026-12-14): oral disc (dark mouth and pale ring on the
//         sand at each anemone base); zooxanthellae (gold-brown speckles
//         hashed from position on tentacle tissue, not on the glowing tips)
//  Fixes 2026-10-17: extraBuffer[133..138] never persists, so the "spring eddy"
//         and retraction envelope were always raw pointer / raw bass; the dead
//         state is removed. The eddy sat at fixed world xz near the origin and
//         the camera flew away from it within seconds; it is now the cursor ray
//         hit on the seabed. The ray used screen uv.y (grows downward) as up,
//         so the seabed was drawn at the top of the frame; flipped.
//  A packing: display RGB history (pre-ACES) + semantic tissue alpha;
//             read back via exact textureLoad(dataTextureC, coord, 0)
//  Engine: zoom_config.yz = mouse, zoom_config.w = mouse-down, config.y = ripple count
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

// Anemone Tissue Properties
const TENTACLE_DENSITY: f32 = 1.8;      // Less dense than skin
const TISSUE_SCATTERING: f32 = 2.2;     // High scattering for gelatinous look
const TIP_EMISSION: f32 = 1.5;          // Bioluminescent emission strength

// Per-frame state shared with map(): eased eddy centre + bass retraction envelope
var<private> gEddy: vec2<f32> = vec2<f32>(0.0, 0.0); // world xz of the cursor on the seabed
var<private> gRetract: f32 = 0.0;

// --- Helpers ---

fn hash(p: vec2<f32>) -> f32 {
    return fract(sin(dot(p, vec2<f32>(12.9898, 78.233))) * 43758.5453);
}

fn noise(p: vec2<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let u = f * f * (vec2<f32>(3.0) - 2.0 * f);
    return mix(mix(hash(i + vec2<f32>(0.0, 0.0)),
                   hash(i + vec2<f32>(1.0, 0.0)), u.x),
               mix(hash(i + vec2<f32>(0.0, 1.0)),
                   hash(i + vec2<f32>(1.0, 1.0)), u.x), u.y);
}

fn fbm(p: vec2<f32>) -> f32 {
    var v = 0.0;
    var a = 0.5;
    var pos = p;
    let rot = mat2x2<f32>(cos(0.5), sin(0.5), -sin(0.5), cos(0.5));
    for (var i = 0; i < 5; i++) {
        v += a * noise(pos);
        pos = rot * pos * 2.0 + vec2<f32>(100.0);
        a *= 0.5;
    }
    return v;
}

fn rot2D(a: f32) -> mat2x2<f32> {
    let s = sin(a);
    let c = cos(a);
    return mat2x2<f32>(c, -s, s, c);
}

// ACES filmic tone mapping — keeps bioluminescent tips from blowing to white
fn acesToneMapping(color: vec3<f32>) -> vec3<f32> {
    let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
    return clamp((color * (a * color + b)) / (color * (c * color + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn fogAmountEarly(t: f32, murk: f32) -> f32 {
    return 1.0 - exp(-t * 0.02 * murk);
}

// --- SDF Primitives ---

fn smin(a: f32, b: f32, k: f32) -> f32 {
    let h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

fn sdCappedCone(p: vec3<f32>, h: f32, r1: f32, r2: f32) -> f32 {
    let q = vec2<f32>(length(p.xz), p.y);
    let k1 = vec2<f32>(r2, h);
    let k2 = vec2<f32>(r2 - r1, 2.0 * h);
    let ca = vec2<f32>(q.x - min(q.x, select(r2, r1, q.y < 0.0)), abs(q.y) - h);
    let cb = q - k1 + k2 * clamp(dot(k1 - q, k2) / dot(k2, k2), 0.0, 1.0);
    let s = select(1.0, -1.0, cb.x < 0.0 && ca.y < 0.0);
    return s * sqrt(min(dot(ca, ca), dot(cb, cb)));
}

// Calculate tissue thickness at a point
fn calculateTissueThickness(p: vec3<f32>, n: vec3<f32>, baseRadius: f32) -> f32 {
    // Tentacles are thinner at tips, thicker at base
    let normalizedHeight = clamp(p.y / 5.0, 0.0, 1.0);
    // Tips are very thin (0.1), base is thicker (0.4 relative to radius)
    let relativeThickness = mix(0.4, 0.08, normalizedHeight);
    return relativeThickness * baseRadius;
}

// Subsurface scattering for gelatinous tissue
fn gelatinousSSS(n: vec3<f32>, l: vec3<f32>, v: vec3<f32>, thickness: f32, 
                 baseColor: vec3<f32>, glowIntensity: f32) -> vec3<f32> {
    // Forward scattering (rim light transmission)
    let rimDot = 1.0 - max(0.0, dot(n, v));
    let forwardScatter = pow(rimDot, 4.0) * TISSUE_SCATTERING;
    
    // Back scattering (translucency through tissue)
    let backDot = max(0.0, dot(n, -l));
    let backScatter = pow(backDot, 2.0) * 0.8;
    
    // Combine scatterings
    let scatter = forwardScatter + backScatter;
    
    // Tissue color absorption - anemones have cyan/green tint
    let tissueTint = vec3<f32>(0.6, 0.9, 0.95);
    
    return baseColor * tissueTint * scatter * (1.0 + glowIntensity * 0.5);
}

// Calculate alpha for gelatinous tissue
fn calculateGelatinousAlpha(thickness: f32, n: vec3<f32>, l: vec3<f32>, 
                            isTip: bool, glowIntensity: f32) -> f32 {
    // Base alpha from thickness using Beer-Lambert
    // Thinner = more translucent
    let absorption = exp(-thickness * TENTACLE_DENSITY);
    var alpha = 0.25 + absorption * 0.7;
    
    // Tips are very translucent
    if (isTip) {
        alpha = mix(alpha, 0.35, 0.6);
    }
    
    // Backlit areas more translucent
    let backlit = max(0.0, dot(n, -l));
    alpha = mix(alpha, alpha * 0.7, backlit * 0.5);
    
    // Bioluminescent emission reduces alpha for glow effect
    let glowAlpha = mix(alpha, 0.5, glowIntensity * 0.3);
    
    return clamp(glowAlpha, 0.25, 0.9);
}

// Idea 2nd-pass B: one shared peristaltic wave. Both the geometry (radius bulge in map)
// and the emissive feed band (main) read this, so the glow rides a real swelling.
fn peristalsis(y: f32, t: f32, speed: f32, mid: f32, high: f32) -> f32 {
    // Default current-speed 1 and silence keep t * 1.5. Speed and mids are phase.
    let climb = y * (1.2 + high * 2.5) - (t * 1.5 + (speed - 1.0) * 2.4 + mid * 1.8);
    return pow(max(0.0, sin(climb)), 12.0);
}

// World y of an anemone's tip region for the cell centred at cc (matches map's
// local_ground + mean tentacle height) — used to hue-match the seabed light pools.
fn groundTipY(cc: vec2<f32>) -> f32 {
    return -4.0 + fbm(cc * 0.2) * 2.0 + 4.0;
}

// --- Map Function ---

fn map(p: vec3<f32>) -> vec2<f32> {
    // 1. Seabed (Infinite Organic Topography)
    let groundBase = -4.0;
    let groundNoise = fbm(p.xz * 0.2) * 2.0;
    let groundHeight = groundBase + groundNoise;
    let d_floor = p.y - groundHeight;

    // 2. Anemones (Domain Repetition)
    let tentacle_density = u.zoom_params.y;
    let cell_size = mix(8.0, 2.0, tentacle_density);

    let id = floor(p.xz / cell_size);
    let q_xz = (fract(p.xz / cell_size) - vec2<f32>(0.5)) * cell_size;
    let h = hash(id);

    let cell_center = (id + 0.5) * cell_size;
    let local_ground = groundBase + fbm(cell_center * 0.2) * 2.0;

    var q = vec3<f32>(q_xz.x, p.y - local_ground, q_xz.y);

    // Mouse Interaction (Vortex/Eddy)
    // Idea 1: vortex centre is the eddy (cursor ray ∩ seabed)
    let mouseWorld = vec3<f32>(gEddy.x, 0.0, gEddy.y);

    let distToMouse = length(p - mouseWorld);
    let mouseForce = exp(-distToMouse * 0.15) * 5.0 * select(0.0, 1.0, u.zoom_config.w > 0.5);

    // Swaying Logic
    let time = u.config.x;
    // ═══ AUDIO REACTIVITY (fixed: plasmaBuffer, not u.config.y/z/w = mouse/resolution) ═══
    let audioBass = plasmaBuffer[0].x;
    let audioMid = plasmaBuffer[0].y;
    let audioHigh = plasmaBuffer[0].z;
    let current_speed = u.zoom_params.x;
    let sway_amt = (q.y * 0.2) * current_speed;
    // Silence keeps time*1.5 and time*1.2. Bass adds phase, not a rate.
    var sway = vec3<f32>(
        sin(time * 1.5 + audioBass * 1.15 + h * 6.28 + p.y * 0.1) * sway_amt,
        0.0,
        cos(time * 1.2 + audioBass * 0.9 + h * 6.28 + p.y * 0.1) * sway_amt
    );

    if (distToMouse > 0.1) {
        let dirToMouse = normalize(p - mouseWorld);
        sway += dirToMouse * mouseForce * (q.y * 0.1);
    }

    q.x -= sway.x;
    q.z -= sway.z;

    // Build multiple tentacles using smin
    var d_tentacles = 1000.0;
    let num_tentacles = 4;
    for(var i = 0; i < num_tentacles; i++) {
        let th = hash(id + vec2<f32>(f32(i), 0.0));
        // Idea 2: bass envelope retracts tentacles (staggered per tentacle)
        let height = (3.0 + th * 2.0) * (1.0 - gRetract * (0.25 + th * 0.2));

        let angle = th * 6.28 + f32(i) * 1.57;
        let radius = 0.5 + th * 0.5;
        let offset = vec3<f32>(cos(angle)*radius, 0.0, sin(angle)*radius);

        // Idea 2nd-pass A: helical coil. A cone is axially symmetric, so the twist is applied
        // about the anemone's own axis (before the per-tentacle offset): the tentacle axis
        // becomes a helix whose winding grows with the bass flinch and with height.
        let coil = gRetract * (0.35 + th * 0.3) * clamp(q.y, 0.0, 6.0);
        let q_coil = rot2D(coil) * q.xz;
        let q_c = vec3<f32>(q_coil.x, q.y, q_coil.y);

        let p_cone = q_c - offset - vec3<f32>(0.0, height * 0.5, 0.0);
        // Idea 2nd-pass B: peristaltic swell of both radii (mids/treble widen and speed it up)
        let bulge = 1.0 + (0.05 + audioMid * 0.3 + audioHigh * 0.15) *
                    peristalsis(p.y, time, current_speed, audioMid, audioHigh);
        let base_r = (0.4 + th * 0.2) * bulge;
        let top_r = 0.05 * bulge;

        let d = sdCappedCone(p_cone, height * 0.5, base_r, top_r);
        d_tentacles = smin(d_tentacles, d, 0.6);
    }

    var d = d_floor;
    var mat = 1.0;

    if (d_tentacles < d) {
        d = d_tentacles;
        mat = 2.0;
        // Check if we are near the top of the tentacles
        if (q.y > 2.0) {
            mat = 3.0; // Glowing tip
        }
    }

    // Blend floor and tentacles to make it organic
    d = smin(d_floor, d_tentacles, 1.0);

    return vec2<f32>(d, mat);
}

fn calcNormal(p: vec3<f32>) -> vec3<f32> {
    let e = 0.005;
    let d = map(p).x;
    return normalize(vec3<f32>(
        map(p + vec3<f32>(e, 0.0, 0.0)).x - d,
        map(p + vec3<f32>(0.0, e, 0.0)).x - d,
        map(p + vec3<f32>(0.0, 0.0, e)).x - d
    ));
}

fn raymarch(ro: vec3<f32>, rd: vec3<f32>) -> vec2<f32> {
    var t = 0.1;
    var mat = 0.0;
    for(var i=0; i<100; i++) {
        let p = ro + rd * t;
        let res = map(p);
        let d = res.x;
        mat = res.y;
        if(d < 0.002 || t > 80.0) { break; }
        t += d * 0.8; // peristaltic bulge can push the SDF gradient above 1
    }
    return vec2<f32>(t, mat);
}

// --- Compute Entry Point ---

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
        return;
    }

    let uv = (vec2<f32>(global_id.xy) - 0.5 * resolution) / resolution.y;
    let uv01 = vec2<f32>(global_id.xy) / resolution;
    let fullTime = u.config.x;
    // Audio reactivity from plasmaBuffer (was u.config.y = MouseClickCount)
    let audioBass = plasmaBuffer[0].x;
    let audioMid = plasmaBuffer[0].y;
    let audioHigh = plasmaBuffer[0].z;
    // Silence keeps drift fullTime*0.4 and look fullTime*0.1. Audio is phase.
    let listen = audioBass * 0.5 + audioMid * 0.2;
    let hueClock = fullTime * 0.4 + listen * 1.1;

    // Stateless retraction (extraBuffer does not persist across frames)
    let rawMouse = u.zoom_config.yz;
    gRetract = clamp(audioBass, 0.0, 1.0);

    // 1. Ray setup and camera matrix
    let drift = fullTime * 0.4 + listen * 1.6;
    let ro = vec3<f32>(drift, -1.0, drift);
    let look = fullTime * 0.1 + listen * 0.45;
    let targetPos = ro + vec3<f32>(cos(look), -0.2, sin(look));

    let forward = normalize(targetPos - ro);
    let right = normalize(cross(vec3<f32>(0.0, 1.0, 0.0), forward));
    let up = cross(forward, right);
    // screen uv.y grows downward; world up is +y
    let rd = normalize(forward + right * uv.x - up * uv.y);

    // Eddy centre: the cursor ray's hit on the mean seabed plane, so the vortex
    // stays under the pointer while the camera drifts (gated on mouse-down in map).
    let um = (rawMouse - vec2<f32>(0.5)) * vec2<f32>(resolution.x / resolution.y, 1.0);
    let mdir = normalize(forward + right * um.x - up * um.y);
    var mt = 40.0;
    if (mdir.y < -0.01) { mt = min((-3.0 - ro.y) / mdir.y, 40.0); }
    gEddy = ro.xz + mdir.xz * mt;

    // 2. Raymarching loop
    let res = raymarch(ro, rd);
    let t = res.x;
    let mat = res.y;

    // 3. Shading and color accumulation
    var color = vec3<f32>(0.0);
    var alpha = 0.0;
    let fogColor = vec3<f32>(0.0, 0.05, 0.12);
    let water_murkiness = u.zoom_params.w;
    let lightDir = normalize(vec3<f32>(0.5, 1.0, 0.2));

    if (t < 80.0) {
        let p = ro + rd * t;
        let n = calcNormal(p);

        let diff = max(dot(n, lightDir), 0.0);
        let ambient = 0.1;

        var baseColor = vec3<f32>(0.05, 0.08, 0.1);
        var thickness = 0.2;
        var isTip = false;

        if (mat == 2.0 || mat == 3.0) {
            baseColor = vec3<f32>(0.1, 0.3, 0.4);
            
            // Calculate tissue thickness based on position
            // Thicker at base, thinner at tips
            let relativeHeight = clamp((p.y + 4.0) / 5.0, 0.0, 1.0);
            thickness = mix(0.35, 0.08, relativeHeight);
            
            // Sample SDF for actual thickness approximation
            let sss_d = map(p - n * 0.4).x;
            let sss = clamp(0.5 + sss_d * 2.0, 0.0, 1.0);
            let sss_color = vec3<f32>(0.0, 0.5, 0.8) * sss;

            baseColor += sss_color;
        }

        var emissive = vec3<f32>(0.0);
        var glowIntensity = 0.0;

        // Idea 3rd-pass A: seabed light pools. Each anemone's tips glow down onto the
        // sand around its base (3x3 neighbour cells so pools cross cell borders),
        // hue-matched to the tip colour cycle; flinched (retracted) tips dim them.
        if (mat == 1.0) {
            let cs = mix(8.0, 2.0, u.zoom_params.y);
            let cid = floor(p.xz / cs);
            var pool = vec3<f32>(0.0);
            for (var oy = -1; oy <= 1; oy++) {
                for (var ox = -1; ox <= 1; ox++) {
                    let nid = cid + vec2<f32>(f32(ox), f32(oy));
                    let cc = (nid + 0.5) * cs;
                    let r2 = dot(p.xz - cc, p.xz - cc);
                    let tipY = groundTipY(cc);
                    let hue = fract(tipY * 0.1 - hueClock);
                    let pk = vec3<f32>(1.0, 2.0/3.0, 1.0/3.0);
                    let pc = clamp(abs(fract(vec3<f32>(hue) + pk) * 6.0 - vec3<f32>(3.0)) - vec3<f32>(1.0), vec3<f32>(0.0), vec3<f32>(1.0));
                    pool += pc * exp(-r2 * 0.45);
                }
            }
            emissive += pool * u.zoom_params.z * 0.08 * (1.0 - gRetract * 0.5) * (1.0 + audioMid * 0.5);
            // Oral disc: dark mouth and a pale ring on the sand at this anemone's base.
            let baseCC = (cid + 0.5) * cs;
            let discR = length(p.xz - baseCC);
            let mouthHole = smoothstep(1.55, 0.2, discR);
            let mouthRing = exp(-pow((discR - 1.15) * 3.2, 2.0));
            baseColor = mix(baseColor, vec3<f32>(0.004, 0.008, 0.014), mouthHole);
            emissive += vec3<f32>(0.45, 1.05, 1.2) * mouthRing * 1.6;
        }
        
        if (mat == 3.0) {
            isTip = true;
            glowIntensity = u.zoom_params.z;
            let audio_pulse = plasmaBuffer[0].x; // was u.config.y (MouseClickCount)

            // Shift colors between deep cyan and electric magenta
            let hue = fract(p.y * 0.1 - hueClock);
            let k = vec3<f32>(1.0, 2.0/3.0, 1.0/3.0);
            let p_col = abs(fract(vec3<f32>(hue) + k) * 6.0 - vec3<f32>(3.0));
            let shiftColor = clamp(p_col - vec3<f32>(1.0), vec3<f32>(0.0), vec3<f32>(1.0));

            let pulse_factor = 1.0 + sin(audio_pulse * 10.0) * 0.5;
            emissive = shiftColor * glowIntensity * 2.0 * pulse_factor;
        }

        // Idea 3: peristaltic feeding pulse climbing the tentacle body
        if (mat == 2.0 || mat == 3.0) {
            let band = peristalsis(p.y, fullTime, u.zoom_params.x, audioMid, audioHigh);
            let feedCol = vec3<f32>(0.2, 0.95, 0.85) * (0.5 + audioMid);
            let clearWater = 1.0 - fogAmountEarly(t, water_murkiness);
            emissive += feedCol * band * u.zoom_params.z * 0.35 * clearWater;

            // Idea 3rd-pass B: fluorescent pigment rings. Thin transverse bands that are
            // dark in plain light and re-emit green (Stokes shift) only where the feed
            // band passes or the tip glow is lit; treble sharpens the rings.
            let ringPhase = 0.5 + 0.5 * sin(p.y * 7.0);
            let ring = smoothstep(0.86 - audioHigh * 0.08, 0.98, ringPhase);
            let excite = band + glowIntensity * 0.15 + 0.04;
            emissive += vec3<f32>(0.3, 1.0, 0.35) * ring * excite * u.zoom_params.z * 0.3 * clearWater;

            glowIntensity = max(glowIntensity, band * u.zoom_params.z * 0.4);
        }

        // Apply gelatinous subsurface scattering for tentacles
        if (mat == 2.0 || mat == 3.0) {
            let sss = gelatinousSSS(n, lightDir, -rd, thickness, baseColor, glowIntensity);
            baseColor += sss * 0.5;
        }

        color = baseColor * (diff + ambient) + emissive;

        // 4. Volumetric fog application
        let fogAmount = 1.0 - exp(-t * 0.02 * water_murkiness);
        color = mix(color, fogColor, fogAmount);

        // Zooxanthellae sit on the lit body, after fog, so the gold reads in the murk.
        if (mat == 2.0) {
            let zq = floor(p * 2.6);
            let zh = fract(sin(dot(zq, vec3<f32>(127.1, 311.7, 74.7))) * 43758.5453);
            let zoox = smoothstep(0.22, 0.58, zh);
            color = mix(color, vec3<f32>(0.62, 0.28, 0.05), zoox * 0.78);
        }
        
        // Calculate organic alpha for gelatinous tissue
        if (mat == 2.0 || mat == 3.0) {
            alpha = calculateGelatinousAlpha(thickness, n, lightDir, isTip, glowIntensity);
        } else {
            alpha = 0.95; // Seabed is mostly opaque
        }

    } else {
        color = fogColor;
        alpha = clamp(0.6 + 0.3 * u.zoom_params.w, 0.0, 1.0); // open-water fog density
    }

    // Pointer drag excites a local bloom; clicks send bioluminescent food fronts.
    let aspect = resolution.x / resolution.y;
    let pointerDelta = (uv01 - u.zoom_config.yz) * vec2<f32>(aspect, 1.0);
    let dragBloom = exp(-length(pointerDelta) * 8.0) * u.zoom_config.w;
    color += vec3<f32>(0.1, 0.8, 1.3) * dragBloom * (0.4 + audioBass);
    color += vec3<f32>(0.85, 0.18, 1.0) * dragBloom * audioMid * 0.45;

    let rippleCount = min(u32(u.config.y), 50u);
    for (var i: u32 = 0u; i < rippleCount; i++) {
        let ripple = u.ripples[i];
        let age = fullTime - ripple.z;
        if (age < 0.0 || age > 4.0) { continue; }
        let d = length((uv01 - ripple.xy) * vec2<f32>(aspect, 1.0));
        let front = exp(-abs(d - age * 0.22) * 70.0) * exp(-age * 0.9);
        color += vec3<f32>(0.55, 0.15 + audioBass * 0.4, 1.0) * front;
        color += vec3<f32>(0.25, 0.9, 1.2) * front * audioHigh * 0.5;
        alpha += front * 0.12;
    }

    let previous = textureLoad(dataTextureC, vec2<i32>(global_id.xy), 0).rgb;
    let display = mix(previous * 0.94, color, 0.3 + u.zoom_config.w * 0.14);
    textureStore(dataTextureA, vec2<i32>(global_id.xy), vec4<f32>(display, clamp(alpha, 0.0, 1.0)));
    color = display;

    // ACES filmic tone mapping (was gamma-only — bioluminescent tips clipped to white)
    color = acesToneMapping(color);
    // The present blit applies display gamma. A second encode here washes the plate.

    // IGN dither — suppresses banding in the murky deep-sea fog gradient
    let ign = fract(52.9829189 * fract(dot(vec2<f32>(global_id.xy), vec2<f32>(0.06711056, 0.00583715))));
    color = clamp(color + (ign - 0.5) * (1.0 / 255.0), vec3<f32>(0.0), vec3<f32>(1.0));

    // 5. writeTexture update with alpha
    textureStore(writeTexture, global_id.xy, vec4<f32>(color, clamp(alpha, 0.0, 1.0)));
    textureStore(writeDepthTexture, global_id.xy, vec4<f32>(t / 80.0, 0.0, 0.0, 0.0));
}
