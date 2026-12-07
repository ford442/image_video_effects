// ═══════════════════════════════════════════════════════════════════
//  Luma Topography
//  Category: interactive-mouse
//  Features: mouse-driven, lighting, audio-reactive, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-05-17, 2026-11-21, 2026-12-06, 2026-12-07
//  Ideas: spring-weighted light; click fill flashes; elevation contours; valley shade; Imhof sky-light hillshade (cartographic); hypsometric layer tint (cartographic); index contours every 5th (cartographic). REPAIR: the spring light kept its state in extraBuffer[133..138], which the engine zeroes every frame, so it never ran and the lamp was the raw pointer; the dead state is removed and the picture is pixel-identical; thermal inertia of sun-warmed slopes (C read: rock the lamp or a click flash heated keeps glowing dull red after the light moves on, real-time 0.6 s); Lehmann hachures (cartographic: fall-line strokes, darker where steeper)
//  A packing: A = state, not colour: (held lit energy E, frame clock = time mod 8 s, 0, tag -81.5 in (-82,-81]); C reads it back.
//             writeTexture = ACES display RGBA (+ heat glow), alpha unchanged; depth unchanged
//  Batch-20 polish (2026-07-31): click fill-light flashes, depth-aware
//    relief height. (Its critically-damped mouse-light spring was inert,
//    see REPAIR above: the lamp is the raw pointer.)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=ReliefHeight, y=LightIntensity, z=Shininess, w=Ambient

// Cartographic idea strengths (each one is a single knob).
const IMHOF_GAIN: f32 = 1.6;   // Idea 3: relief gain on the sky-light term (1 = plain normalised hillshade)
const LAYER_MIX: f32 = 0.28;   // Idea 4: how much of the hypsometric layer tint reaches the albedo
const INDEX_INK: f32 = 0.30;   // Idea 5: extra ink on every 5th (index) contour

fn getLuma(color: vec3<f32>) -> f32 {
    return dot(color, vec3<f32>(0.299, 0.587, 0.114));
}

fn aces(x: vec3<f32>) -> vec3<f32> {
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
    var uv = vec2<f32>(global_id.xy) / resolution;

    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
        return;
    }

    let time = u.config.x;

    // Audio reactivity
    let bass   = plasmaBuffer[0].x;
    let mids   = plasmaBuffer[0].y;

    // Parameters — bass boosts light intensity
    let heightScale = u.zoom_params.x * 20.0 + 1.0;
    let lightIntensity = u.zoom_params.y * 2.0 * (1.0 + bass * 0.4);
    let shininess = u.zoom_params.z * 32.0 + 1.0;
    let ambient = u.zoom_params.w;
    let relief01 = clamp(u.zoom_params.x, 0.0, 1.0);
    // Contour count (HEAD formula), shared by the contours, the layer tint and the index lines.
    let bands = mix(5.0, 16.0, relief01);

    let mousePos = u.zoom_config.yz; // raw cursor = spring goal
    let aspect = resolution.x / max(resolution.y, 0.001);

    // ── Critically-damped spring: the light sweeps with weight ──────
    // extraBuffer map (persistent state in [133..255] ONLY):
    //   [133..134] = sprung light position (uv),
    //   [135..136] = spring velocity,
    //   [137]      = last frame time,
    //   [138]      = init flag.
    //   [0..4] reserved, [5..132] = engine FFT bins — untouched.
    var lightUV = mousePos;
    let hasState = arrayLength(&extraBuffer) > 138u;
    if (hasState) {
        if (extraBuffer[138] > 0.5) {
            lightUV = vec2<f32>(extraBuffer[133], extraBuffer[134]);
        }
    }
    if (global_id.x == 0u && global_id.y == 0u && hasState) {
        var sPos = lightUV;
        var sVel = vec2<f32>(extraBuffer[135], extraBuffer[136]);
        if (extraBuffer[138] < 0.5) {
            sPos = mousePos;
            sVel = vec2<f32>(0.0, 0.0);
        }
        let dt = clamp(time - extraBuffer[137], 0.0001, 0.05);
        let stiffness = 48.0;
        let damping = 2.0 * sqrt(stiffness); // critical damping
        let accel = (mousePos - sPos) * stiffness - sVel * damping;
        sVel = sVel + accel * dt;
        sPos = sPos + sVel * dt;
        extraBuffer[133] = sPos.x;
        extraBuffer[134] = sPos.y;
        extraBuffer[135] = sVel.x;
        extraBuffer[136] = sVel.y;
        extraBuffer[137] = time;
        extraBuffer[138] = 1.0;
        lightUV = sPos;
    }

    let colorSample = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
    let color = colorSample.rgb;
    let luma = getLuma(color);

    // Depth is sampled BEFORE lighting so near geometry rides higher
    // on the relief and catches more specular.
    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;

    let texelSize = 1.0 / resolution;

    let lumaRight = getLuma(textureSampleLevel(readTexture, u_sampler, clamp(uv + vec2<f32>(texelSize.x, 0.0), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb);
    let lumaTop   = getLuma(textureSampleLevel(readTexture, u_sampler, clamp(uv + vec2<f32>(0.0, texelSize.y), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb);

    let dX = lumaRight - luma;
    let dY = lumaTop - luma;

    let normal = normalize(vec3<f32>(-dX * heightScale, -dY * heightScale, 1.0));

    // ── Idea 3: Imhof sky-light hillshade ────────────────────────────
    // HEAD's ambient is one flat constant, so away from the lamp the relief vanishes. A
    // cartographer lights terrain from several azimuths, NW-heavy (Imhof; multi-directional
    // hillshade): four fixed lights at 45 deg altitude, weights NW .4 / W .2 / N .2 / NE .2.
    // Each is normalised so a flat pixel reads exactly 1, which keeps HEAD's ambient there;
    // slopes facing the sky lights brighten, slopes facing away fall into shadow.
    // (Image space: +y is down, so "north" is -y.)
    let sky = 0.4 * max(normal.z + dot(normal.xy, vec2<f32>(-0.7071, -0.7071)), 0.0)
            + 0.2 * max(normal.z + dot(normal.xy, vec2<f32>(-1.0, 0.0)), 0.0)
            + 0.2 * max(normal.z + dot(normal.xy, vec2<f32>(0.0, -1.0)), 0.0)
            + 0.2 * max(normal.z + dot(normal.xy, vec2<f32>(0.7071, -0.7071)), 0.0);
    let skyShade = clamp(1.0 + IMHOF_GAIN * (sky - 1.0), 0.15, 2.0);

    // ── Idea 4: hypsometric layer tint ───────────────────────────────
    // Map layer colours: cool lowland, warm ochre uplands, pale peaks, stepped by the same
    // elevation bands as the contour lines (the steps sit under the ink). The step is eased
    // over the last 12 % of a band so a noisy video pixel on a boundary does not flip tints.
    let layerPos = floor(luma * bands) + smoothstep(0.88, 1.0, fract(luma * bands));
    let layerT = clamp(layerPos / bands, 0.0, 1.0);
    let layerTint = mix(mix(vec3<f32>(0.70, 0.88, 0.84), vec3<f32>(1.00, 0.93, 0.72), smoothstep(0.0, 0.5, layerT)),
                        vec3<f32>(0.98, 0.86, 0.84), smoothstep(0.5, 1.0, layerT));
    let albedo = color * mix(vec3<f32>(1.0), layerTint * 1.08, LAYER_MIX);

    let lightHeight = 0.2;
    let pixelPos3D = vec3<f32>(uv.x * aspect, uv.y, luma * 0.2 + depth * 0.1);
    let lightPos3D = vec3<f32>(lightUV.x * aspect, lightUV.y, lightHeight);

    let L = normalize(lightPos3D - pixelPos3D);
    let V = vec3<f32>(0.0, 0.0, 1.0);

    let diff = max(dot(normal, L), 0.0);
    let H = normalize(L + V);
    let spec = pow(max(dot(normal, H), 0.0), shininess);

    // Attenuation falloff measured from the SPRUNG light position.
    let dist = distance(vec2<f32>(uv.x * aspect, uv.y), vec2<f32>(lightUV.x * aspect, lightUV.y));
    let atten = 1.0 / (1.0 + dist * 5.0);

    // Mids add warm shimmer to specular
    let lightColor = vec3<f32>(1.0, 0.95 + mids * 0.05, 0.8);

    let finalDiffuse  = diff * lightColor * lightIntensity * atten;
    let finalSpecular = spec * lightColor * lightIntensity * atten;

    // ── Click fill-light flashes: matches struck across the terrain ──
    // Each live ripple adds a decaying warm point light on the same
    // Blinn-Phong path (diff + spec), fading out over ~1.5s.
    var clickDiffuse  = vec3<f32>(0.0);
    var clickSpecular = vec3<f32>(0.0);
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i: u32 = 0u; i < rippleCount; i = i + 1u) {
        let ripple = u.ripples[i];
        let age = time - ripple.z;
        if (age > 0.0 && age < 1.5) {
            let fade = 1.0 - age / 1.5;
            let clickPos3D = vec3<f32>(ripple.x * aspect, ripple.y, lightHeight * 1.5);
            let Lc = normalize(clickPos3D - pixelPos3D);
            let Hc = normalize(Lc + V);
            let diffC = max(dot(normal, Lc), 0.0);
            let specC = pow(max(dot(normal, Hc), 0.0), shininess);
            let distC = distance(vec2<f32>(uv.x * aspect, uv.y), vec2<f32>(ripple.x * aspect, ripple.y));
            let attenC = 1.0 / (1.0 + distC * 5.0);
            let clickColor = vec3<f32>(1.0, 0.75, 0.45); // warm match-strike tint
            clickDiffuse  = clickDiffuse  + diffC * clickColor * attenC * fade * fade;
            clickSpecular = clickSpecular + specC * clickColor * attenC * fade * fade;
        }
    }

    let litColor = clamp(albedo * (vec3<f32>(ambient * skyShade) + finalDiffuse + clickDiffuse * 0.8) + finalSpecular + clickSpecular * 0.8, vec3<f32>(0.0), vec3<f32>(1.0));

    // ── Idea 1: elevation contours ───────────────────────────────────
    // Luma is the elevation. Ink sits on its level sets; Relief Height
    // chooses how many bands, the same slider that scales the normal.
    let elev = fract(luma * bands);
    let contour = 1.0 - smoothstep(0.0, 0.07, min(elev, 1.0 - elev));
    // ── Idea 2: valley shade ─────────────────────────────────────────
    // A pocket is a local minimum of the same luma. Neighbors brighter
    // than the center darken after the light, scaled by Relief Height.
    let lumaLeft = getLuma(textureSampleLevel(readTexture, u_sampler, clamp(uv - vec2<f32>(texelSize.x, 0.0), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb);
    let lumaBot = getLuma(textureSampleLevel(readTexture, u_sampler, clamp(uv - vec2<f32>(0.0, texelSize.y), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb);
    let lap = lumaLeft + lumaRight + lumaTop + lumaBot - 4.0 * luma;
    let valley = smoothstep(0.012, 0.08, lap) * relief01;
    let creased = litColor * (1.0 - valley * 0.42);
    // ── Idea 5: index contours ───────────────────────────────────────
    // Every fifth contour is an index contour: heavier and a little wider, so the
    // intermediate lines can be counted. The line number is the nearest band edge.
    let lineNo = floor(luma * bands + 0.5);
    let isIndex = select(0.0, 1.0, (u32(lineNo) % 5u) == 0u);
    let indexLine = (1.0 - smoothstep(0.0, 0.12, min(elev, 1.0 - elev))) * isIndex;
    // ── Idea 7: Lehmann hachures ─────────────────────────────────────
    // Before contours, maps showed relief with short strokes drawn down the fall line, darker
    // and heavier where the slope is steeper (Lehmann's rule). One stroke per 6 px cell, its
    // direction from the central-difference gradient of the four neighbour taps already fetched
    // for the valley shade (no extra fetch); scaled by Relief Height, absent on flat ground.
    let pixF = vec2<f32>(global_id.xy);
    let hCell = floor(pixF / 6.0);
    let hGrad = vec2<f32>(lumaRight - lumaLeft, lumaTop - lumaBot) * 0.5;
    let hLen = length(hGrad);
    let hDir = hGrad / max(hLen, 1e-6);
    let hP = (pixF - (hCell * 6.0 + vec2<f32>(2.5))) / 6.0;
    let across = abs(dot(hP, vec2<f32>(-hDir.y, hDir.x)));
    let along = abs(dot(hP, hDir));
    let stroke = (1.0 - smoothstep(0.06, 0.13, across)) * (1.0 - smoothstep(0.32, 0.42, along));
    let hachure = stroke * smoothstep(0.002, 0.014, hLen) * relief01;
    let ink = clamp(contour * (0.22 + relief01 * 0.4) + indexLine * INDEX_INK * (0.6 + relief01 * 0.6) + hachure * 0.6, 0.0, 0.95);
    let shaded = mix(creased, creased * vec3<f32>(0.18, 0.13, 0.08), ink);
    let display = aces(max(shaded, vec3<f32>(0.0)));

    // Meaningful alpha: specular highlight + diffuse strength + click
    // flash energy + contour ink + original alpha
    let clickEnergy = (clickSpecular.r + clickDiffuse.r) * 0.25;
    let alpha = clamp(spec * atten * 0.6 + diff * atten * 0.3 + clickEnergy + contour * 0.12 + indexLine * 0.05 + colorSample.a * 0.15 + bass * 0.05, 0.0, 1.0);

    // ── Idea 6: thermal inertia of sun-warmed slopes (THE READ) ──────
    // Rock the lamp (or a click flash) has been heating keeps radiating after the light moves
    // on. The held lit energy E lives in A (state, not colour): E = max(now, E_prev x
    // exp(-dt / 0.6 s)), dt from the frame clock in A.y, so the cooling runs in real time. Only
    // the deficit E - now glows (dull red-orange, after ACES, writeTexture only): a still lamp
    // over a still photo changes nothing, and zero / foreign C (tag outside (-82,-81]) or a
    // stale clock reads E_prev = 0, so frame 1 is HEAD. Gain < 1, clamped: bounded.
    let prevHeat = textureLoad(dataTextureC, vec2<i32>(global_id.xy), 0);
    let clockNow = time - 8.0 * floor(time / 8.0);
    let dtHeat = fract((time - prevHeat.y) / 8.0) * 8.0;
    let heatOk = prevHeat.w <= -81.0 && prevHeat.w > -82.0 && dtHeat <= 0.5;
    let heatNow = clamp(dot(finalDiffuse + clickDiffuse * 0.8, vec3<f32>(0.3333)), 0.0, 4.0);
    let heatPrev = select(0.0, clamp(prevHeat.x, 0.0, 4.0), heatOk);
    let heatHeld = max(heatNow, heatPrev * exp(-dtHeat / 0.6));
    let glow = smoothstep(0.06, 0.5, heatHeld - heatNow);
    let shown = clamp(display + vec3<f32>(0.42, 0.1, 0.02) * glow, vec3<f32>(0.0), vec3<f32>(1.0));

    textureStore(writeTexture, vec2<i32>(global_id.xy), vec4<f32>(shown, alpha));
    textureStore(writeDepthTexture, vec2<i32>(global_id.xy), vec4<f32>(depth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, vec2<i32>(global_id.xy), vec4<f32>(heatHeld, clockNow, 0.0, -81.5));
}
