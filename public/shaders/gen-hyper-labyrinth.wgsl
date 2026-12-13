// ═══════════════════════════════════════════════════════════════
// Hyper Labyrinth - 4D Maze Visualization
// Category: generative
// Features: 4D geometry, raymarching, neon aesthetics
// Upgraded: 2026-10-17, 2026-11-08, 2026-12-13
// Ideas: maze midline; W-slice tint; cul-de-sac chambers; floor treads; W-modulated wall thickness; corridor step-count AO (§12.2E); vein-cell neon rims; wall advance/recede sheen
// Rescue 2026-11-08: noclip start (camera sat inside a wall for much of the orbit); right-side-up, un-mirrored camera basis
// Rescue 2026-12-13: click-front pow() took a negative base inside the ring (undefined in WGSL); click centre and held warp were mirrored in y under the generative flip
// A packing: persisted neon RGB + alpha
// ═══════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

// ── Color science helpers ───────────────────────────────────────
// ACES filmic approximation (HDR in, display-ready out)
fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Dynamic key-light temperature: ember amber <-> hot arc-white,
// drifting slowly and pushed warm by bass energy.
fn keyTemperature(t: f32, bass: f32) -> vec3<f32> {
    let k = 0.5 + 0.5 * sin(t * 0.23 + bass * 1.7);
    return mix(vec3<f32>(1.30, 0.82, 0.55), vec3<f32>(1.05, 1.08, 1.15), k);
}

// 4D Rotation in XW plane
fn rotate4D(p: vec4<f32>, angle: f32) -> vec4<f32> {
    let c = cos(angle);
    let s = sin(angle);
    return vec4<f32>(
        p.x * c - p.w * s,
        p.y,
        p.z,
        p.x * s + p.w * c
    );
}

// Map function (SDF) - merged best of both
fn map(pos3: vec3<f32>) -> vec2<f32> {
    // Transform 3D pos to 4D (small w for "thickness")
    var p4 = vec4<f32>(pos3, 1.0);

    // 4D rotation driven by time/params
    let speed = mix(0.1, 2.0, u.zoom_params.y); // morph speed
    let time = u.config.x * speed;
    p4 = rotate4D(p4, time);

    // Extra YZ rotation for nice 3D orbiting feel (from main)
    let rotYZ = u.config.x * 0.1;
    let cy = cos(rotYZ);
    let sy = sin(rotYZ);
    let tempY = p4.y * cy - p4.z * sy;
    let tempZ = p4.y * sy + p4.z * cy;
    p4.y = tempY;
    p4.z = tempZ;

    // Gyroid-based 4D maze
    let scale = mix(1.0, 5.0, u.zoom_params.x);
    let q = p4 * scale;
    let val = sin(q.x) * cos(q.y) + sin(q.y) * cos(q.z) + sin(q.z) * cos(q.w) + sin(q.w) * cos(q.x);

    // Wall thickness
    // ── Idea 5: W-modulated wall thickness — the slider sets the mean, the 4th
    // coordinate swells and thins the walls as the XW rotation sweeps through,
    // so the maze reads as a 4D slice, not a static 3D gyroid.
    let wSwell = 1.0 + 0.3 * sin(q.w * 0.5 + 1.3);
    let thickness = mix(0.1, 1.2, u.zoom_params.w) * wSwell;
    let d = (abs(val) - thickness * 0.5) / scale; // proper scale-corrected distance

    return vec2<f32>(d * 0.5, 1.0); // material ID = 1.0 for walls
}

// Normal calculation
fn calcNormal(p: vec3<f32>) -> vec3<f32> {
    let e = 0.001;
    let d = map(p).x;
    return normalize(vec3<f32>(
        map(p + vec3<f32>(e, 0.0, 0.0)).x - d,
        map(p + vec3<f32>(0.0, e, 0.0)).x - d,
        map(p + vec3<f32>(0.0, 0.0, e)).x - d
    ));
}

// ── Idea 6: corridor step-count AO (§12.2E) ─────────────────────
// 5 taps along the normal; wall mass converging on a crevice eats the
// ambient/rim light there. map() returns d*0.5, so x2 restores world distance.
fn corridorAO(p: vec3<f32>, n: vec3<f32>) -> f32 {
    var occ = 0.0;
    var sca = 1.0;
    for (var i = 1; i <= 5; i = i + 1) {
        let h = 0.04 + 0.26 * f32(i) / 5.0;
        occ += max(h - map(p + n * h).x * 2.0, 0.0) * sca;
        sca *= 0.6;
    }
    return clamp(1.0 - 2.2 * occ, 0.0, 1.0);
}

// Raymarch with material support + bounded volumetric proximity glow.
// Returns (t, material, glowAccum). Glow accumulates near walls along the
// whole ray, approximating volumetric neon haze / god-ray bleed.
fn raymarch(ro: vec3<f32>, rd: vec3<f32>, tStart: f32) -> vec3<f32> {
    var t = tStart;
    var m = 0.0; // 0 = miss
    var glow = 0.0;
    for (var i = 0; i < 100; i++) {
        let p = ro + rd * t;
        let res = map(p);
        let d = res.x;
        // Proximity inscatter, bounded: exp(-|d|*k) <= 1, 100 steps -> <= 2.0
        glow += exp(-abs(d) * 9.0) * 0.02;
        if (d < 0.001 || t > 50.0) {
            if (d < 0.001) { m = res.y; }
            break;
        }
        t += d;
    }
    return vec3<f32>(t, m, glow);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
        return;
    }
    let px = vec2<i32>(global_id.xy);

    let uv = (vec2<f32>(global_id.xy) - 0.5 * resolution) / resolution.y;

    // === AUDIO (canonical plasma bands only) ===
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    // === CAMERA (best of both: main's clean spherical + feature's organic drift) ===
    let mouse = u.zoom_config.yz;
    let angleX = (mouse.x - 0.5) * 6.2832;
    let angleY = (mouse.y - 0.5) * 3.1416;  // y=0 top -> mouse up = look up
    let camDist = 8.0;

    var ro = vec3<f32>(
        camDist * cos(angleY) * sin(angleX),
        camDist * sin(angleY),
        camDist * cos(angleY) * cos(angleX)
    );

    // Gentle camera drift for more life
    let time = u.config.x;
    let drift = vec3<f32>(sin(time * 0.1), cos(time * 0.15), sin(time * 0.07)) * 0.6;
    ro += drift;

    let target_pos = vec3<f32>(0.0);
    let fwd = normalize(target_pos - ro);
    // Rescue: true right-handed basis (+x right, +y up for the camera on +z) and
    // pixel-space uv.y runs DOWN, so it is subtracted from the up vector.
    let right = normalize(cross(fwd, vec3<f32>(0.0, 1.0, 0.0)));
    let up = cross(right, fwd);
    var rd = normalize(fwd + right * uv.x - up * uv.y);

    // Hover aims the orbit; held input twists rays around the pointer.
    // Rescue: generative input presents storage row 0 at the screen bottom while the pointer's
    // y runs from the screen top, so the pointer sits at shader row 1 - y (as do click centres below).
    let mouseP = (vec2<f32>(mouse.x, 1.0 - mouse.y) - 0.5) * vec2<f32>(resolution.x / max(resolution.y, 1.0), 1.0);
    let pointerDelta = uv - mouseP;
    let pointerDist = length(pointerDelta);
    if (u.zoom_config.w > 0.5) {
        let swirl = vec2<f32>(-pointerDelta.y, pointerDelta.x) / max(pointerDist, 1e-4);
        let heldWarp = exp(-pointerDist * pointerDist * 4.5) * 0.28;
        rd = normalize(rd + right * swirl.x * heldWarp - up * swirl.y * heldWarp);
    }

    // Clicks emit finite wall fronts with angular vein pulses.
    let rippleCount = min(u32(u.config.y), 50u);
    var wallPulse = 0.0;
    var veinPulse = 0.0;
    for (var ri = 0u; ri < rippleCount; ri = ri + 1u) {
        let ripple = u.ripples[ri];
        let age = time - ripple.z;
        if (age < 0.0 || age > 3.5) { continue; }
        let center = (vec2<f32>(ripple.x, 1.0 - ripple.y) - 0.5) * vec2<f32>(resolution.x / max(resolution.y, 1.0), 1.0);
        let delta = uv - center;
        let radius = age * mix(0.12, 0.48, u.zoom_params.y);
        let frontR = (length(delta) - radius) * 28.0;   // pow(negative, 2.0) is undefined: square it directly
        let front = exp(-frontR * frontR) * exp(-age * 0.72);
        wallPulse += front;
        veinPulse += front * (0.5 + 0.5 * cos(atan2(delta.y, delta.x) * mix(6.0, 18.0, u.zoom_params.x)));
    }

    // Rescue: noclip start. Gyroid walls fill space and the corridors are only
    // ~0.5 wide, so the orbiting camera sits inside a wall ~20% of the loop and
    // within 0.15 of one ~50% of it; a ray that starts in solid hits at t~0 and
    // paints one flat dark-metal colour. (1) a soft near plane that only opens
    // when the camera is cramped, (2) march out through any wall the ray starts
    // in (|d| steps), so the picture is always the maze beyond.
    let clearance = map(ro).x * 2.0;
    var tStart = 0.9 * (1.0 - smoothstep(0.1, 0.6, clearance));
    for (var k = 0; k < 24; k = k + 1) {
        let dIn = map(ro + rd * tStart).x;
        if (dIn > 0.01) { break; }
        tStart += max(-dIn, 0.02);
    }

    // Raymarch (+ volumetric proximity glow)
    let res = raymarch(ro, rd, tStart);
    let t = res.x;
    let mat = res.y;
    let volGlow = res.z;

    var color = vec3<f32>(0.0);
    var neon = vec3<f32>(0.0); // HDR emissive, persisted across frames
    var alpha = clamp(0.08 + volGlow * 0.55, 0.0, 0.85); // void: semi-transparent haze

    if (mat > 0.0) {
        let p = ro + rd * t;
        let n = calcNormal(p);

        // === 3-POINT LIGHTING (two different temperatures + rim) ===
        let keyDir = normalize(vec3<f32>(0.5, 0.8, -0.5));
        let keyCol = keyTemperature(time, bass);           // dynamic warm<->white
        let keyDiff = max(dot(n, keyDir), 0.0);
        let fillDir = normalize(vec3<f32>(-0.65, -0.25, 0.55));
        let fillCol = vec3<f32>(0.22, 0.42, 0.85);         // cool cyan-blue fill
        let fillDiff = max(dot(n, fillDir), 0.0);
        let amb = vec3<f32>(0.10, 0.09, 0.14);             // violet ambient

        // Blinn-style key specular (HDR sparkle on metallic walls)
        let halfV = normalize(keyDir - rd);
        let spec = pow(max(dot(n, halfV), 0.0), 32.0) * keyCol * 0.7;

        // Dark metallic base lit by the rig
        let baseCol = vec3<f32>(0.06, 0.05, 0.09);
        var surfCol = baseCol * (keyCol * keyDiff * 1.15 + fillCol * fillDiff * 0.55 + amb) + spec * keyDiff;

        // === NEON GLOW / VEINS (feature's beautiful pattern + main's consistency) ===
        let glowIntensity = mix(0.6, 3.5, u.zoom_params.z);

        let speed = mix(0.1, 2.0, u.zoom_params.y);
        let time4d = u.config.x * speed;

        var p4 = vec4<f32>(p, 1.0);
        p4 = rotate4D(p4, time4d);

        // Match the map's extra rotation
        let rotYZ = u.config.x * 0.1;
        let cy = cos(rotYZ);
        let sy = sin(rotYZ);
        let tempY = p4.y * cy - p4.z * sy;
        let tempZ = p4.y * sy + p4.z * cy;
        p4.y = tempY;
        p4.z = tempZ;

        let scale = mix(1.0, 5.0, u.zoom_params.x);
        let q = p4 * scale * 2.0;
        let pattern = sin(q.x) * sin(q.y) * sin(q.z) * sin(q.w);

        // Bass-driven pulse: veins breathe with the low end
        let pulse = (0.5 + 0.5 * sin(time * 2.2 + p.x * 1.3 + p.z * 0.7)) * (0.75 + bass * 0.6);

        var glowCol = vec3<f32>(0.0, 0.85, 1.0); // cyan
        if (pattern > 0.0) {
            glowCol = vec3<f32>(1.0, 0.25, 0.9); // magenta
        }

        let patternFactor = smoothstep(0.35, 0.55, abs(pattern));
        // HDR raw emissive veins; mids modulate topology brightness.
        neon = glowCol * patternFactor * glowIntensity * pulse * (1.0 + mids * 0.45);
        // Idea 7 — vein-cell neon rims. The soft vein discs get a hot, thin outline at the very
        // threshold where a cell begins (|pattern| = 0.35), like glass tubing bent around each cell;
        // the persisted neon trails it as the cells drift. Extends the vein field, adds no new motif.
        let rimR = (abs(pattern) - 0.35) * 22.0;
        let veinRim = exp(-rimR * rimR);
        neon += mix(glowCol, vec3<f32>(1.0), 0.55) * veinRim * glowIntensity * 0.5 * pulse;
        neon += mix(vec3<f32>(0.15, 0.9, 1.4), vec3<f32>(1.4, 0.2, 0.85), veinPulse) * veinPulse * (0.8 + glowIntensity * 0.35);
        // Idea 1 — gyroid zero ridge (maze midline)
        let gyroidVal = sin(q.x * 0.5) * cos(q.y * 0.5) + sin(q.y * 0.5) * cos(q.z * 0.5)
                      + sin(q.z * 0.5) * cos(q.w * 0.5) + sin(q.w * 0.5) * cos(q.x * 0.5);
        let zeroRidge = exp(-abs(gyroidVal) * 10.0);
        neon += glowCol * zeroRidge * glowIntensity * 0.28;
        // Idea 2 — W-slice hue from the rotated 4th coordinate
        let wHue = 0.5 + 0.5 * sin(p4.w * 2.4);
        neon = mix(neon, neon.bgr * vec3<f32>(0.85 + wHue * 0.4, 1.0, 1.25 - wHue * 0.35), 0.22);
        // Idea 3 — cul-de-sac chambers where the gyroid gradient vanishes on the wall
        let hx = q.x * 0.5;
        let hy = q.y * 0.5;
        let hz = q.z * 0.5;
        let hw = q.w * 0.5;
        let gx = cos(hx) * cos(hy) - sin(hw) * sin(hx);
        let gy = -sin(hx) * sin(hy) + cos(hy) * cos(hz);
        let gz = -sin(hy) * sin(hz) + cos(hz) * cos(hw);
        let gw = -sin(hz) * sin(hw) + cos(hw) * cos(hx);
        let gradMag = length(vec4<f32>(gx, gy, gz, gw));
        let culDeSac = exp(-gradMag * gradMag * 2.4) * zeroRidge;
        neon += vec3<f32>(1.05, 0.72, 0.32) * culDeSac * glowIntensity * 0.5;
        // Idea 8 — wall advance/recede sheen. The XW (and slow YZ) rotation drags this surface point
        // through the gyroid field. d|val|/dt says whether the wall is closing over it (advancing,
        // amber) or opening away from it (receding, ice): the 4D motion read off the 3D slice.
        // Uses the gradient and q that idea 3 built; the rate is normalised by Cauchy-Schwarz so
        // it lies in (-1, 1) at any scale.
        let sweep = mix(0.1, 2.0, u.zoom_params.y);
        let dValDt = sweep * (gw * hx - gx * hw) + 0.1 * (gz * hy - gy * hz);
        let closing = -sign(gyroidVal) * dValDt;
        let qSpeed = sqrt(sweep * sweep * (hx * hx + hw * hw) + 0.01 * (hy * hy + hz * hz));
        let wallRate = closing / (gradMag * qSpeed + 0.25);
        let sheen = smoothstep(0.55, 0.95, abs(wallRate)) * smoothstep(0.1, 0.8, sweep);
        let leading = 0.35 + 0.65 * pow(1.0 - max(dot(n, -rd), 0.0), 2.0);
        let sheenCol = mix(vec3<f32>(0.25, 0.75, 1.30), vec3<f32>(1.35, 0.62, 0.16), smoothstep(-0.12, 0.12, wallRate));
        neon += sheenCol * sheen * leading * glowIntensity * 0.22;
        // Idea 4 — floor treads: world-up faces darken into worn walkways
        let floorFace = pow(max(n.y, 0.0), 5.0);
        let tread = floorFace * (0.45 + 0.55 * sin(dot(p.xz, vec2<f32>(7.5, 5.2))));
        surfCol = surfCol * (1.0 - tread * 0.38);

        // Cyber Fresnel rim, treble-reactive, cool electric tint
        let fresnel = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);
        let rim = vec3<f32>(0.35, 0.60, 1.30) * fresnel * (2.2 + treble * 1.5);

        // ── Idea 6: crevice AO on the lit base + rim (neon stays emissive)
        let corridorOcc = corridorAO(p, n);
        color = (surfCol + rim) * mix(0.35, 1.0, corridorOcc);
        alpha = clamp(0.68 + patternFactor * 0.22 + wallPulse * 0.2 + fresnel * 0.08, 0.0, 0.98);
    } else {
        // Deep void background, tinted by nearby neon haze
        color = vec3<f32>(0.0, 0.0, 0.045) + volGlow * vec3<f32>(0.04, 0.10, 0.20);
    }

    neon += vec3<f32>(0.35 + treble * 0.25, 0.65, 1.35) * wallPulse * mix(0.5, 2.0, u.zoom_params.z);
    alpha = clamp(max(alpha, wallPulse * 0.65 + veinPulse * 0.25), 0.02, 0.98);

    // === EMISSIVE PERSISTENCE (dataTextureA = neon history) ===
    // Previous frame's veins decay 10%/frame and are re-excited by the
    // current frame -> afterglow smear while orbiting the labyrinth.
    let prevNeon = textureLoad(dataTextureC, px, 0).rgb;
    let persistedNeon = max(neon, prevNeon * 0.90);
    color += persistedNeon;

    // === ATMOSPHERE: depth fog + neon inscatter (volumetric haze) ===
    let fogAmount = 1.0 - exp(-t * 0.065);
    let scatterCol = vec3<f32>(0.010, 0.014, 0.035)
                   + persistedNeon * 0.05
                   + volGlow * vec3<f32>(0.05, 0.12, 0.22);
    color = mix(color, scatterCol, fogAmount);

    // === GRADE: ACES tone map, mids-driven exposure ===
    color = acesToneMap(color * (0.85 + mids * 0.25));

    // Near-is-one hit depth (miss ray t=50 -> ~0.0025, effectively far plane)
    let depth = exp(-t * 0.12);

    textureStore(dataTextureA, px, vec4<f32>(persistedNeon, alpha));
    textureStore(writeTexture, px, vec4<f32>(color, alpha));
    textureStore(writeDepthTexture, px, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
