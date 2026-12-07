// ═══════════════════════════════════════════════════════════════════
//  Honey Melt
//  Category: image
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-09-08, 2026-10-26, 2026-12-06, 2026-12-07
//  Ideas: gravity sag on melted cells; comb-wall capillary; melt-front meniscus (§12.2D); wax cappings; hanging drip; set-back hysteresis (C read: a cell the heat leaves stays runny and re-sets in real time, 0.55 s); granulation on re-setting cells
//  A packing: A = state, not colour: (held melt M, frame clock = time mod 8 s, 0, tag -84.5); C reads it back.
//             writeTexture = ACES display RGBA (alpha = honey opacity), unchanged; depth unchanged
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=Scale, y=Radius, z=Distort, w=Softness

// Honey Material Properties
const HONEY_DENSITY: f32 = 1.4;           // Honey is denser than water
const HONEY_SCATTERING: f32 = 2.0;        // Strong forward scattering
const AMBER_ABSORPTION: vec3<f32> = vec3<f32>(0.3, 0.15, 0.5); // Amber absorbs blue most
const THICK_HONEY_ALPHA: f32 = 0.82;      // Thick honey is semi-opaque
const THIN_HONEY_ALPHA: f32 = 0.45;       // Thin honey is translucent

fn hash2(p: vec2<f32>) -> vec2<f32> {
    var p2 = vec2<f32>(dot(p, vec2<f32>(127.1, 311.7)), dot(p, vec2<f32>(269.5, 183.3)));
    return -1.0 + 2.0 * fract(sin(p2) * 43758.5453123);
}

fn noise(p: vec2<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let u = f * f * (3.0 - 2.0 * f);
    return mix(mix(dot(hash2(i + vec2<f32>(0.0, 0.0)), f - vec2<f32>(0.0, 0.0)),
                   dot(hash2(i + vec2<f32>(1.0, 0.0)), f - vec2<f32>(1.0, 0.0)), u.x),
               mix(dot(hash2(i + vec2<f32>(0.0, 1.0)), f - vec2<f32>(0.0, 1.0)),
                   dot(hash2(i + vec2<f32>(1.0, 1.0)), f - vec2<f32>(1.0, 1.0)), u.x), u.y);
}

// Calculate honey thickness from hex cell bulge
fn calculateHoneyThickness(len: f32, bulge: f32) -> f32 {
    // Honey thickness is highest at center of hex, thins at edges
    let centerThickness = (1.0 - len * 0.5) * bulge;
    return max(0.05, centerThickness);
}

// Honey subsurface scattering (amber glow)
fn honeySSS(viewDir: vec3<f32>, lightDir: vec3<f32>, thickness: f32) -> vec3<f32> {
    // Strong forward scattering through honey
    let forwardDot = max(0.0, dot(viewDir, -lightDir));
    let forwardScatter = pow(forwardDot, 3.0) * HONEY_SCATTERING;
    
    // Amber honey color
    let honeyColor = vec3<f32>(1.0, 0.7, 0.15);
    
    // Beer-Lambert absorption (amber absorbs blue most)
    let absorption = exp(-thickness * HONEY_DENSITY * AMBER_ABSORPTION);
    
    // Backlit honey glows golden
    let backlit = vec3<f32>(1.0, 0.85, 0.3) * absorption * forwardScatter;
    
    return honeyColor * absorption + backlit * 0.5;
}

// Calculate alpha for honey based on thickness
fn calculateHoneyAlpha(thickness: f32, meltFactor: f32) -> f32 {
    // Solid honeycomb is more opaque, melted honey varies
    let solidAlpha = mix(0.9, THICK_HONEY_ALPHA, meltFactor * 0.5);
    
    // Melted honey transparency varies with thickness
    let meltedAlpha = mix(THIN_HONEY_ALPHA, THICK_HONEY_ALPHA, thickness * 2.0);
    
    // Blend based on melt state
    let alpha = mix(solidAlpha, meltedAlpha, meltFactor);
    
    // Beer-Lambert absorption
    let absorption = exp(-thickness * HONEY_DENSITY * 0.3);
    let finalAlpha = mix(THIN_HONEY_ALPHA, alpha, absorption);
    
    return clamp(finalAlpha, 0.35, 0.92);
}

fn acesTonemap(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51;
    let b = 0.03;
    let c = 2.43;
    let d = 0.59;
    let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
        return;
    }
    var uv = vec2<f32>(global_id.xy) / resolution;
    let aspect = resolution.x / resolution.y;
    let aspectVec = vec2<f32>(aspect, 1.0);
    var mousePos = u.zoom_config.yz;

    // Params
    let gridSize = mix(10.0, 80.0, u.zoom_params.x);
    let meltRadius = u.zoom_params.y * 0.5;
    let distortStr = u.zoom_params.z;
    let softness = u.zoom_params.w;
    let time = u.config.x;

    // --- Hex Grid Logic ---
    let r = vec2<f32>(1.0, 1.7320508);
    let h = r * 0.5;
    let uvScaled = uv * aspectVec * gridSize;
    let uvA = uvScaled / r;
    let idA = floor(uvA + 0.5);
    let uvB = (uvScaled - h) / r;
    let idB = floor(uvB + 0.5);
    let centerA = idA * r;
    let centerB = idB * r + h;
    let distA = distance(uvScaled, centerA);
    let distB = distance(uvScaled, centerB);
    var center = select(centerB, centerA, distA < distB);
    let localVec = uvScaled - center;

    // Grid UV (Center of hex)
    let gridUV = center / gridSize / aspectVec;

    // --- Melt Interaction ---
    let centerScreen = gridUV * aspectVec;
    let mouseScreen = mousePos * aspectVec;
    let distToMouse = distance(centerScreen, mouseScreen);

    // Melt Factor: 1.0 = Fully Melted (Near mouse), 0.0 = Solid (Far)
    let meltNow = 1.0 - smoothstep(meltRadius, meltRadius + softness + 0.01, distToMouse);

    // ── Idea 5: set-back hysteresis (THE READ) ─────────────────────────
    // Warm honey liquefies at once but stiffens back slowly as it cools: a cell the pointer's heat has
    // just left stays runny and re-sets over ~0.5 s. C holds last frame's melt at this texel (A = state:
    // melt, frame clock, 0, tag -84.5), so the set-back runs in REAL time whatever the frame rate. Zero C,
    // another effect's C (tag outside (-85,-84]) or a stale clock start from the live melt: no fade-in,
    // and no colour is ever reused, so a still pointer over a still photo is exactly HEAD.
    let prevMelt = textureLoad(dataTextureC, vec2<i32>(global_id.xy), 0);
    let clockNow = time - 8.0 * floor(time / 8.0);
    let dtMelt = fract((time - prevMelt.g) / 8.0) * 8.0;
    let meltOk = prevMelt.a <= -84.0 && prevMelt.a > -85.0 && dtMelt <= 0.5;
    let melt = select(meltNow, max(meltNow, clamp(prevMelt.r, 0.0, 1.0) * exp(-dtMelt / 0.55)), meltOk);
    // Cooling = how far this cell is behind the live melt (Idea 6 reads it).
    let cooling = melt - meltNow;

    // --- Rendering ---

    // 1. Solid State: Distorted UV inside hex to look like a lens/honey drop
    let len = length(localVec);
    let bulge = localVec * (1.0 - len * 0.8);
    let solidUV = (center + bulge) / gridSize / aspectVec;

    // Golden rim/highlight for honeycomb look
    let rim = smoothstep(0.4, 0.5, len);
    let meltHeld = melt * (1.0 - rim * 0.65);

    // ── Idea 1: comb-wall capillary ────────────────────────────────
    // Honey wicks along the shared wall while the cell is only partly
    // melted. Distortion still scales how far the wick pulls the sample.
    let wall = smoothstep(0.32, 0.46, len) * (1.0 - smoothstep(0.46, 0.55, len));
    let partial = smoothstep(0.05, 0.35, melt) * (1.0 - smoothstep(0.55, 0.95, melt));
    let wick = wall * partial * (0.65 + distortStr * 0.5);
    let wallTangent = vec2<f32>(-localVec.y, localVec.x) / max(len, 0.001);

    // 2. Melted State: Fluid distortion with gravity sag
    let audio = plasmaBuffer[0].xyz;
    let noiseVal = noise(uv * 10.0 + time * 0.5);
    let sag = meltHeld * (0.045 + 0.035 * audio.x) * distortStr;
    let capillaryUV = wallTangent * wick * 0.55 / max(gridSize, 1.0) / aspectVec;
    let fluidUV = clamp(uv + vec2<f32>(noiseVal * 0.018 * distortStr, abs(noiseVal) * 0.07 * distortStr + sag) + capillaryUV, vec2<f32>(0.0), vec2<f32>(1.0));

    // Sample colors
    var colSolid = textureSampleLevel(readTexture, u_sampler, solidUV, 0.0);
    let input_alpha = colSolid.a;
    // Golden tint for solid honey
    colSolid = mix(colSolid, vec4<f32>(1.0, 0.75, 0.15, input_alpha), 0.25);
    colSolid = mix(colSolid, vec4<f32>(0.3, 0.15, 0.0, input_alpha), rim * 0.6);
    colSolid = mix(colSolid, vec4<f32>(0.42, 0.20, 0.04, colSolid.a), wick);

    let colFluid = textureSampleLevel(readTexture, u_sampler, fluidUV, 0.0);

    // Calculate honey thickness at this point
    let honeyThickness = max(calculateHoneyThickness(len, 1.0 - rim * 0.5), wick * 0.65);
    
    // Apply honey SSS to solid cells
    let lightDir = normalize(vec3<f32>(0.5, 0.8, 0.3));
    let viewDir = vec3<f32>(0.0, 0.0, 1.0);
    let honeyColor = honeySSS(viewDir, lightDir, honeyThickness);
    
    // Blend honey color with solid
    colSolid = mix(colSolid, vec4<f32>(honeyColor, colSolid.a), 0.4 * (1.0 - meltHeld));

    // ── Idea: wax cappings. Unmelted cells wear a pale lid that breaks as they melt.
    let cap = (1.0 - smoothstep(0.05, 0.28, len)) * (1.0 - smoothstep(0.15, 0.65, melt));
    colSolid = mix(colSolid, vec4<f32>(0.98, 0.91, 0.62, colSolid.a), cap * 0.62);

    // Final Mix — walls hold until meltHeld
    var finalColor = mix(colSolid, colFluid, meltHeld);

    // ── Idea 6: granulation on re-setting cells ─────────────────────────
    // Honey cooling out of the melt starts to crystallise: glucose seeds a pale, opaque, grainy haze
    // through the setting cell. Only while it is setting (cooling > 0), so the live melt is untouched.
    let grain = fract(sin(dot(floor(vec2<f32>(global_id.xy) * 0.5), vec2<f32>(12.9898, 78.233))) * 43758.5453);
    let granule = smoothstep(0.08, 0.45, cooling) * grain * grain;
    finalColor = vec4<f32>(mix(finalColor.rgb, vec3<f32>(0.96, 0.86, 0.56) * (0.88 + 0.24 * grain), granule * 0.35), finalColor.a);

    // ── Idea 2: melt-front meniscus (§12.2D) ───────────────────────
    // Surface tension holds a golden bead on the melt contour.
    // Edge softness still widens that front.
    let front = smoothstep(0.08, 0.42, melt) * (1.0 - smoothstep(0.42, 0.78 + softness * 0.2, melt));
    let meniscus = front * (0.45 + softness);
    var beaded = finalColor.rgb + vec3<f32>(1.0, 0.78, 0.28) * meniscus * 0.28;

    // ── Idea: hanging drip. A narrow strand of sagged honey falls below the pointer.
    let dripDy = uv.y - mousePos.y;
    let dripDx = abs((uv.x - mousePos.x) * aspect);
    let drip = smoothstep(0.012, 0.045, dripDy)
             * (1.0 - smoothstep(0.08, 0.40, dripDy))
             * (1.0 - smoothstep(0.010, 0.042, dripDx))
             * smoothstep(0.08, 0.40, meltRadius + distortStr * 0.4);
    let dripUV = clamp(uv + vec2<f32>(0.0, 0.07 * distortStr), vec2<f32>(0.0), vec2<f32>(1.0));
    let dripCol = textureSampleLevel(readTexture, u_sampler, dripUV, 0.0).rgb;
    beaded = mix(beaded, dripCol * vec3<f32>(1.15, 0.78, 0.26), drip * 0.82);

    // Calculate honey alpha
    let honeyAlpha = calculateHoneyAlpha(honeyThickness, meltHeld);

    // Blend alpha between solid (more opaque) and melted (varies)
    let finalAlpha = clamp(mix(honeyAlpha, mix(honeyAlpha, 0.7, 0.3), meltHeld * 0.5) + meniscus * 0.08 + drip * 0.12 + cap * 0.06, 0.0, 1.0);

    let mapped = acesTonemap(beaded);
    let display = vec4<f32>(mapped, finalAlpha);
    textureStore(writeTexture, vec2<i32>(global_id.xy), display);
    let depth_in = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    textureStore(writeDepthTexture, global_id.xy, vec4<f32>(depth_in, 0.0, 0.0, 0.0));
    // A carries the set-back state (Idea 5), not colour: nothing but this shader reads it.
    textureStore(dataTextureA, vec2<i32>(global_id.xy), vec4<f32>(melt, clockNow, 0.0, -84.5));
}
