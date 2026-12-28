// ═══════════════════════════════════════════════════════════════════
//  Aurora Borealis Synthesis
//  Category: generative
//  Features: volumetric-raymarch, audio-reactive, mouse-ripples, upgraded-rgba,
//            chromatic-wavelength-split, temporal-aurora, audio-storm, depth-output
//  Complexity: High
//  Upgraded: 2026-09-27, 2026-11-01, 2026-12-13, 2026-12-28
//  Ideas: altitude emission layers (557nm green / 630nm red / blue-magenta edge); sheared curtain pleats with altitude parallax; click substorm arcs (age-based); bright thin lower-border rim; pulsating-aurora column on/off modulation; flaming aurora (brightness fronts climbing the rays); fold-edge brightening on the leaning pleats; starlight through the dark gaps
//  Ideas (2026-12-28): proton arc above the curtains (mids); one pleat drifting along the curtain (bass); green substorm afterglow (click)
//    All three are zero in silence with no click: there the picture is the one it was.
//  Rescue 2026-12-13: click substorm arcs took the pointer in top-down coordinates against y-up rows (mirrored, and the front descended)
//  A packing: aurora-glow layer (linear, base image excluded) + coverage alpha; writeTexture is ACES display
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

const PLEAT_SHIFT: f32 = 1.15;   // noise units (10 per screen width). Must stay under 1.16 * PLEAT_WIDTH, or the curtain folds over itself
const PLEAT_WIDTH: f32 = 1.5;

fn applyGenerativePrimaryControls(color: vec4<f32>) -> vec4<f32> {
  let primaryIntensity = mix(0.55, 1.45, clamp(u.zoom_params.x, 0.0, 1.0));
  let speedPulse = 0.92 + 0.16 * (0.5 + 0.5 * sin(u.config.x * mix(0.25, 5.0, clamp(u.zoom_params.y, 0.0, 1.0))));
  let detailContrast = mix(0.75, 1.6, clamp(u.zoom_params.z, 0.0, 1.0));
  let mouseDistance = length(u.zoom_config.yz - vec2<f32>(0.5));
  let mouseInfluence = mix(0.95, 1.15, clamp(u.zoom_params.w * mouseDistance * 2.0, 0.0, 1.0));
  let controlled = pow(max(color.rgb * primaryIntensity * speedPulse * mouseInfluence, vec3<f32>(0.0)), vec3<f32>(1.0 / detailContrast));
  return vec4<f32>(acesToneMap(controlled * 1.1), color.a);
}


fn hash3(p: vec3<f32>) -> f32 {
    let p2 = fract(p * 0.3183099 + vec3<f32>(0.1, 0.1, 0.1));
    let q = p2 * 17.0;
    return fract(q.x * q.y * q.z * (q.x + q.y + q.z));
}

fn noise3(x: vec3<f32>) -> f32 {
    let p = floor(x);
    let f = fract(x);
    let f2 = f * f * (vec3<f32>(3.0) - vec2<f32>(2.0).xxx * f);
    let n = p.x + p.y * 57.0 + 113.0 * p.z;
    let res = mix(
        mix(
            mix(hash3(p), hash3(p + vec3<f32>(1.0, 0.0, 0.0)), f2.x),
            mix(hash3(p + vec3<f32>(0.0, 1.0, 0.0)), hash3(p + vec3<f32>(1.0, 1.0, 0.0)), f2.x),
            f2.y
        ),
        mix(
            mix(hash3(p + vec3<f32>(0.0, 0.0, 1.0)), hash3(p + vec3<f32>(1.0, 0.0, 1.0)), f2.x),
            mix(hash3(p + vec3<f32>(0.0, 1.0, 1.0)), hash3(p + vec3<f32>(1.0, 1.0, 1.0)), f2.x),
            f2.y
        ),
        f2.z
    );
    return res;
}

fn fbm(p: vec3<f32>) -> f32 {
    var f = 0.0;
    var amp = 0.5;
    var p2 = p;
    for (var i = 0u; i < 4u; i++) {
        f += amp * noise3(p2);
        p2 *= 2.0;
        amp *= 0.5;
    }
    return f;
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// IDEA 1: altitude emission palette. alt 0 = lower edge, 1 = top of the volume.
// Replaces the plasmaBuffer[color_index] LUT (only index 0 is ever uploaded).
fn emissionAltitude(alt: f32) -> vec3<f32> {
    let wMag = 1.0 - smoothstep(0.0, 0.22, alt);                                   // blue-magenta lower edge
    let wGrn = smoothstep(0.04, 0.26, alt) * (1.0 - smoothstep(0.46, 0.78, alt));  // 557 nm green base
    let wRed = smoothstep(0.52, 0.92, alt);                                        // 630 nm red upper fringe
    return vec3<f32>(0.62, 0.10, 0.85) * wMag * 0.8
         + vec3<f32>(0.12, 1.00, 0.32) * wGrn
         + vec3<f32>(1.00, 0.07, 0.10) * wRed * 1.7; // boost: the depth fade dims the top layers
}

// 0 in silence, close to 1 once music plays. It saturates, so an idea stays in instead of flickering with the beat.
fn musicGate(level: f32) -> f32 {
    return 1.0 - exp(-7.0 * max(level, 0.0));
}

// IDEA 10: proton arc. Protons swap charge on the way down and spread sideways, so their aurora is a wide smooth
// bow with no rays, in the hydrogen lines: rose H-alpha above, blue H-beta below. It stands over the curtains.
fn protonArc(uv: vec2<f32>, time: f32) -> vec3<f32> {
    let cx = uv.x * 2.0 - 1.0;
    let crest = 0.84 - 0.13 * cx * cx + 0.012 * sin(time * 0.11 + cx * 1.6);
    let h = uv.y - crest;
    let profile = exp(-(h * h) / select(0.0065, 0.016, h > 0.0));   // firmer lower edge, long soft top
    let patchy = 0.7 + 0.3 * noise3(vec3<f32>(uv.x * 2.2 - time * 0.03, 12.5, time * 0.05));
    let hue = smoothstep(-0.16, 0.06, h);
    return mix(vec3<f32>(0.42, 0.34, 0.95), vec3<f32>(0.95, 0.24, 0.46), hue) * profile * patchy;
}

// IDEA 12: substorm afterglow. The strip of sky the arc has crossed keeps a diffuse green glow that breaks into
// slowly blinking patches and is gone ten seconds after the click. `at` is the click in storage uv (rows run up).
fn substormAfterglow(uv: vec2<f32>, at: vec2<f32>, age: f32, aspect: f32, time: f32) -> f32 {
    if (age <= 0.8 || age >= 10.0) { return 0.0; }
    let climbed = 0.12 * min(age, 4.0);
    let up = uv.y - at.y;
    // Both edges are frayed by the rays the arc lit on its way up, so the patch is never a clean slab.
    let fray = 0.16 * (noise3(vec3<f32>(uv.x * aspect * 11.0 + uv.y * 3.0, 17.9, time * 0.07)) - 0.5);
    let strip = smoothstep(-0.10, 0.10, up + fray) * (1.0 - smoothstep(climbed - 0.14, climbed + 0.12, up + fray));
    let dx = (uv.x - at.x) * aspect;
    let halfWidth = 0.14 + 0.07 * min(age, 5.0);
    let extent = exp(-(dx * dx) / (halfWidth * halfWidth));
    let cloud = noise3(vec3<f32>(uv.x * aspect * 7.0, uv.y * 9.0 - time * 0.05, 21.3));
    let blink = 0.5 + 0.5 * sin(time * 1.1 + 12.0 * noise3(vec3<f32>(uv.x * aspect * 3.0, uv.y * 4.0, 33.7)));
    let broken = smoothstep(1.2, 4.5, age);                          // smooth at first, patchy later
    let patches = mix(1.0, smoothstep(0.35, 0.65, cloud) * (0.35 + 0.65 * blink), broken);
    let life = smoothstep(0.8, 2.4, age) * exp(-max(age - 2.4, 0.0) / 4.5) * (1.0 - smoothstep(7.5, 10.0, age));
    return strip * extent * patches * life;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
    let dims = textureDimensions(readTexture);
    let uv = vec2<f32>(id.xy) / vec2<f32>(dims);

    if (id.x >= dims.x || id.y >= dims.y) {
        return;
    }

    let time = u.config.x;
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    let base_color = textureLoad(readTexture, vec2<i32>(id.xy), 0);

    var accumulated_color = vec3<f32>(0.0);
    var accumulated_alpha = 0.0;

    let storm_dir = u.zoom_config.yz;
    let swirl_speed = max(0.1, u.zoom_params.y);
    let volume_height = max(0.5, u.zoom_params.x);
    let brightness_scale = max(0.1, u.zoom_params.z);

    let storm = storm_dir * (u.zoom_params.w * 2.0); // w=0.5 default -> unchanged drift
    let motion_offset = time * swirl_speed * 0.5 + vec3<f32>(storm.x * time, bass * 2.0, storm.y * time);

    let ray_dir = normalize(vec3<f32>(uv * 2.0 - 1.0, 1.0));
    let steps = 20;
    let step_size = volume_height / f32(steps);
    var p = vec3<f32>(uv * 10.0, 0.0) + motion_offset;
    let lift = volume_height * 6.0; // parallax of one full altitude, in noise units
    let pleatShift = PLEAT_SHIFT * musicGate(bass);
    let pleatAt = mix(-4.0, 14.0, fract(time / 64.0));  // both ends are off the screen, so the wrap is never seen

    for (var i = 0; i < steps; i++) {
        p += ray_dir * step_size;
        let alt = f32(i) / f32(steps - 1);

        // IDEA 2: curtain pleats. Fold x by a slow sine of y, compress y so features
        // stretch into vertical rays, and lift y with altitude so each layer sees a
        // different noise slice (parallax) instead of the same 2D pattern.
        let foldArg = 0.4 * p.y + 0.2 * p.x;
        let fold = 1.5 * sin(foldArg);
        // IDEA 8: fold-edge brightening. The pleat leans most where cos(foldArg) is largest; seen nearly
        // edge-on there the line of sight crosses more emitting gas, so the steep part of each fold glows.
        let foldEdge = cos(foldArg) * cos(foldArg);
        // IDEA 11: drifting pleat. One fold works loose and slides along the curtain. The shift is a bump measured
        // along the curtain itself, so folds ahead of it are pushed together and folds behind it open. The same
        // gas then fills less or more sky, so the light follows the squeeze.
        var pleatPull = 0.0;
        var pleatLight = 1.0;
        if (pleatShift > 0.0) {
            let along = (p.x - motion_offset.x + fold - pleatAt) / PLEAT_WIDTH;
            pleatPull = pleatShift * exp(-along * along);
            pleatLight = 1.0 + 0.8 * (2.0 * along * pleatPull / PLEAT_WIDTH);
        }
        let q = vec3<f32>(p.x + fold - pleatPull, p.y * 0.3 + alt * lift, p.z);
        // IDEA 5: pulsating aurora. Each ray column switches on/off slowly (~8-12 s period)
        // with its own phase, as in the pulsating patches of the diffuse aurora.
        let column = floor(q.x * 5.0);
        let pulse = smoothstep(0.2, 0.8, 0.5 + 0.5 * sin(time * (0.5 + 0.2 * hash3(vec3<f32>(column, 1.7, 0.0))) + 6.2832 * hash3(vec3<f32>(column, 4.1, 2.3))));
        // IDEA 7: flaming aurora. Brightness fronts climb the rays (screen up = higher rows): a soft but quick
        // leading edge and a long tail below. The phase is smooth across x, so patches of rays flare together
        // and the fronts lean with the curtain, plus a per-ray jitter so the fronts fray at the rays.
        // Constant rate; bass shifts the phase by a bounded offset only.
        let flamePhase = uv.y * 2.4 - time * 0.18 + 4.0 * noise3(vec3<f32>(q.x * 0.7, 5.5, 0.0))
                       + 0.7 * hash3(vec3<f32>(column, 9.1, 4.4)) + bass * 0.3;
        let flameG = fract(flamePhase);
        let flame = 0.7 + 1.1 * pow(flameG, 3.0) * smoothstep(1.0, 0.88, flameG);
        let rays = (0.65 + 0.7 * noise3(vec3<f32>(q.x * 5.0, 7.3, p.z * 2.0))) * mix(0.6, 1.25, pulse) * flame * pleatLight; // constant in y -> vertical rays

        // Chromatic wavelength splitting: R and B sample at different heights
        let nR = fbm(q + vec3<f32>(0.0, treble * 0.8, 0.0));
        let nG = fbm(q + vec3<f32>(0.0, mids * 0.5, 0.0));
        let nB = fbm(q + vec3<f32>(0.0, bass * 0.3, 0.0));

        var intensityR = smoothstep(0.4, 0.8, nR);
        var intensityG = smoothstep(0.4, 0.8, nG);
        var intensityB = smoothstep(0.4, 0.8, nB);
        let fade = (1.0 - (f32(i) / f32(steps))) * rays * (0.55 + 0.9 * foldEdge);
        intensityR *= fade;
        intensityG *= fade;
        intensityB *= fade;

        if (max(intensityR, max(intensityG, intensityB)) > 0.0) {
            let mapped_color = emissionAltitude(alt); // IDEA 1
            accumulated_color += vec3<f32>(mapped_color.r * intensityR, mapped_color.g * intensityG, mapped_color.b * intensityB) * brightness_scale * step_size * 10.0;
            accumulated_alpha += intensityG * 0.1;
            // IDEA 4: lower-border rim. Curtains are brightest on a thin lower edge where the
            // density first crosses threshold (just above 0.4); strongest at low altitude.
            let rim = exp(-((nG - 0.43) / 0.045) * ((nG - 0.43) / 0.045)) * (1.0 - alt) * fade;
            accumulated_color += vec3<f32>(0.35, 1.0, 0.55) * rim * 0.5 * brightness_scale * step_size * 10.0;
        }

        if (accumulated_alpha >= 1.0) { break; }
    }

    // Temporal aurora persistence: previous frame's aurora glow (A excludes the base image)
    let prev = textureLoad(dataTextureC, vec2<i32>(id.xy), 0).rgb;
    accumulated_color = mix(accumulated_color, prev * 0.9, 0.08 + bass * 0.02);

    // IDEA 3: click substorm arcs. Each click launches an east-west brightening
    // front that rises poleward (screen up): sharp lower edge, diffuse upper edge,
    // coloured by the altitude palette (magenta below, green at, red above).
    let aspect = f32(dims.x) / f32(dims.y);
    // Generative rows run bottom-up while the pointer's y runs top-down: use the pointer's frame here, so a
    // click lands where it was made and the arc (written to rise poleward) climbs the screen.
    let uvTop = vec2<f32>(uv.x, 1.0 - uv.y);
    let rippleCount = min(u32(u.config.y), 50u);
    var arc_light = vec3<f32>(0.0);
    var afterglow = 0.0;
    for (var i = 0u; i < rippleCount; i++) {
        let ripple = u.ripples[i];
        let age = time - ripple.z;
        afterglow += substormAfterglow(uv, genRippleUv(i), age, aspect, time); // IDEA 12
        if (age >= 0.0 && age < 4.0) {
            let d = uvTop - ripple.xy;
            let wavy = 0.02 * sin(d.x * aspect * 14.0 + age * 3.0);
            let s = ((ripple.y - age * 0.12 + wavy) - uvTop.y) / 0.05; // >0 above the front
            let profile = exp(-s * s * select(4.0, 0.5, s > 0.0));   // sharp below, diffuse above
            let width = 0.06 + age * 0.05;
            let extent = exp(-(d.x * aspect) * (d.x * aspect) / (width * width * 4.0));
            let ray = 0.6 + 0.8 * noise3(vec3<f32>(uv.x * 40.0, 3.1, time * 0.3));
            let life = (1.0 - age * 0.25) * smoothstep(0.0, 0.15, age);
            arc_light += emissionAltitude(clamp(0.28 + s * 0.3, 0.0, 1.0)) * profile * extent * ray * life;
        }
    }
    accumulated_color += arc_light * 0.9 * brightness_scale * 2.0;

    // IDEAS 10 and 12 join the glow layer. The proton arc is behind the curtains, so bright folds hide most of it.
    let protonGate = musicGate(mids);
    if (protonGate > 0.0 || afterglow > 0.0) {
        let curtain = dot(accumulated_color, vec3<f32>(0.299, 0.587, 0.114));
        let behind = 0.3 + 0.7 * exp(-1.6 * max(curtain, 0.0));
        let quiet = protonArc(uv, time) * protonGate * behind * 0.30
                  + vec3<f32>(0.10, 0.85, 0.34) * min(afterglow, 1.2) * 0.42;
        let quietLight = min(quiet * brightness_scale * 2.0, vec3<f32>(2.0));
        accumulated_color += quietLight;
        accumulated_alpha += 0.35 * dot(quietLight, vec3<f32>(0.299, 0.587, 0.114));
    }

    // IDEA 9: starlight through the veil. Sparse twinkling stars, extinguished where the aurora is bright;
    // not part of the aurora glow layer (A below stays aurora only).
    let starCell = vec2<f32>(id.xy) / 7.0;
    let starId = floor(starCell);
    let starH = hash3(vec3<f32>(starId, 3.7));
    let starPos = vec2<f32>(0.2) + 0.6 * vec2<f32>(hash3(vec3<f32>(starId, 8.1)), hash3(vec3<f32>(starId, 1.9)));
    let starD = length(fract(starCell) - starPos);
    let twinkle = 0.65 + 0.35 * sin(time * (1.5 + 3.0 * starH) + starH * 60.0);
    let starVeil = 1.0 - smoothstep(0.0, 0.1, dot(accumulated_color, vec3<f32>(0.299, 0.587, 0.114)));
    let starLight = vec3<f32>(0.82, 0.9, 1.0) * step(0.98, starH) * smoothstep(0.32, 0.0, starD) * twinkle * starVeil * 0.8;

    let final_color = base_color.rgb + accumulated_color + starLight;
    let alpha = clamp(accumulated_alpha + base_color.a * 0.5, 0.0, 1.0);

    textureStore(writeTexture, vec2<i32>(id.xy), applyGenerativePrimaryControls(vec4<f32>(final_color, alpha)));
    textureStore(dataTextureA, vec2<i32>(id.xy), vec4<f32>(accumulated_color, clamp(accumulated_alpha, 0.0, 1.0)));
    textureStore(writeDepthTexture, vec2<i32>(id.xy), vec4<f32>(clamp(accumulated_alpha, 0.0, 1.0), 0.0, 0.0, 0.0));
}
