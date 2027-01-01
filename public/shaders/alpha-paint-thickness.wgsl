// ═══════════════════════════════════════════════════════════════════
//  Alpha Paint Thickness
//  Category: artistic
//  Features: mouse-driven, temporal, rgba-state-machine, audio-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-09-09, 2026-11-20, 2027-01-01
//  Ideas: palette-knife ridge; canvas tooth in thin wash; wet edge (§12.2C); directional impasto shadow
//  Ideas (2027-01-01): underdrawing of the photo that thin paint lets through; bristle furrows in the
//         laid thickness; slump above a yield stress, with a heavy lower lip
//  A packing: raw pigment.rgb + thickness.a; texel (0,0) = (last pointer.xy, pressed,
//  ownership mark: a negative thickness)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn loadC(p: vec2<i32>, res: vec2<f32>) -> vec4<f32> {
    let hi = vec2<i32>(res) - vec2<i32>(1);
    return textureLoad(dataTextureC, clamp(p, vec2<i32>(0), hi), 0);
}

// Texel (0,0) says who wrote C. Paint is never thinner than 0, so no stroke can look like this.
const PAINT_MARK: f32 = -3.5;

fn hash21(p: vec2<f32>) -> f32 {
    var q = fract(vec3<f32>(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

fn valueNoise(p: vec2<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let w = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash21(i), hash21(i + vec2<f32>(1.0, 0.0)), w.x),
               mix(hash21(i + vec2<f32>(0.0, 1.0)), hash21(i + vec2<f32>(1.0, 1.0)), w.x), w.y);
}

fn photoLuma(uv: vec2<f32>) -> f32 {
    return dot(textureSampleLevel(readTexture, u_sampler, uv, 0.0).rgb, vec3<f32>(0.299, 0.587, 0.114));
}

// Paint at a texel of C, or bare canvas where C is not this shader's.
fn paintAt(p: vec2<i32>, res: vec2<f32>, own: bool) -> vec4<f32> {
    return select(vec4<f32>(0.0), max(loadC(p, res), vec4<f32>(0.0)), own && any(p != vec2<i32>(0)));
}

// Paint that slides out of a cell of thickness h into the cell below it, which holds hBelow.
// Both cells work out the same number, so paint is moved and never made.
fn slumpFlux(h: f32, hBelow: f32, yieldStress: f32, rate: f32) -> f32 {
    return min(max(h - yieldStress, 0.0) * rate, max(3.0 - hBelow, 0.0) * 0.25);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let res = u.config.zw;
    if (f32(gid.x) >= res.x || f32(gid.y) >= res.y) { return; }

    let uv = (vec2<f32>(gid.xy) + 0.5) / res;
    let ps = 1.0 / res;
    let coord = vec2<i32>(i32(gid.x), i32(gid.y));
    let time = u.config.x;
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    // C is paint only if this shader wrote it: after a switch, or behind another effect in the
    // stack, it holds that effect's picture.
    let mark = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
    let own = mark.a == PAINT_MARK;
    let isMark = gid.x == 0u && gid.y == 0u;
    let prevState = paintAt(coord, res, own);
    var pigment = prevState.rgb;
    var thickness = prevState.a;

    if (time < 0.1) {
        pigment = vec3<f32>(0.0);
        thickness = 0.0;
    }

    let brushSize = mix(0.02, 0.1, u.zoom_params.x);
    let paintColorMix = u.zoom_params.y;
    let specPower = mix(8.0, 64.0, u.zoom_params.z);
    let dryingRate = mix(0.9999, 0.997, u.zoom_params.w);
    let lightDir = normalize(vec2<f32>(0.3, -0.5));

    let mousePos = u.zoom_config.yz;
    let mouseDown = u.zoom_config.w;
    // Round brush with the area the old ellipse had.
    let aspect = res / sqrt(max(res.x * res.y, 1.0));
    // The brush covers the whole way it came since the last frame, so a fast stroke has no gaps.
    let here = mousePos * aspect;
    let wasDown = own && mark.z > 0.5;
    let wayStart = select(here, mark.xy * aspect, wasDown);
    let way = here - wayStart;
    let wayLen = length(way);
    let along = clamp(dot(uv * aspect - wayStart, way) / max(wayLen * wayLen, 1e-9), 0.0, 1.0);
    let brushLocal = uv * aspect - (wayStart + way * along);
    let mouseDist = length(brushLocal);
    let mouseBrush = smoothstep(brushSize, 0.0, mouseDist) * mouseDown;

    let hue = fract(time * 0.05 + mousePos.x);
    let h6 = hue * 6.0;
    let c = 1.0;
    let x = c * (1.0 - abs(h6 - floor(h6 / 2.0) * 2.0 - 1.0));
    var brushColor: vec3<f32>;
    if (h6 < 1.0) { brushColor = vec3(c, x, 0.0); }
    else if (h6 < 2.0) { brushColor = vec3(x, c, 0.0); }
    else if (h6 < 3.0) { brushColor = vec3(0.0, c, x); }
    else if (h6 < 4.0) { brushColor = vec3(0.0, x, c); }
    else if (h6 < 5.0) { brushColor = vec3(x, 0.0, c); }
    else { brushColor = vec3(c, 0.0, x); }

    pigment = mix(pigment, brushColor, mouseBrush * paintColorMix);
    // ── Idea (2027-01-01): bristle furrows ────────────────────────
    // Hair sits in tufts fixed to the brush, so the pattern lives in brush space: dragged, each
    // tuft ploughs one groove along the path; at rest, the tufts leave a stipple.
    let wayDir = way / max(wayLen, 1e-6);
    let across = dot(uv * aspect - wayStart, vec2<f32>(-wayDir.y, wayDir.x)) / brushSize;
    var tuft = 0.5;
    if (mouseBrush > 0.0) {
        let groove = valueNoise(vec2<f32>(across * 8.0 + 20.0, 3.5));
        let stipple = valueNoise(brushLocal / brushSize * 7.0 + 40.0);
        tuft = mix(stipple, groove, smoothstep(0.4, 2.0, wayLen * res.y));
    }
    let bristleLoad = mix(0.2, 2.0, smoothstep(0.25, 0.75, tuft));
    thickness += mouseBrush * 0.15 * bristleLoad * (1.0 + bass * 0.2);

    let rippleCount = min(u32(u.config.y), 50u);
    for (var i = 0u; i < rippleCount; i = i + 1u) {
        let ripple = u.ripples[i];
        let rDist = length((uv - ripple.xy) * aspect);
        let age = time - ripple.z;
        if (age < 1.0 && rDist < 0.06) {
            let splatter = smoothstep(0.06, 0.0, rDist) * max(0.0, 1.0 - age);
            let rHue = fract(f32(i) * 0.618);
            let rh6 = rHue * 6.0;
            var rColor: vec3<f32>;
            let rc = 1.0;
            let rx = rc * (1.0 - abs(rh6 - floor(rh6 / 2.0) * 2.0 - 1.0));
            if (rh6 < 1.0) { rColor = vec3(rc, rx, 0.0); }
            else if (rh6 < 2.0) { rColor = vec3(rx, rc, 0.0); }
            else if (rh6 < 3.0) { rColor = vec3(0.0, rc, rx); }
            else if (rh6 < 4.0) { rColor = vec3(0.0, rx, rc); }
            else if (rh6 < 5.0) { rColor = vec3(rx, 0.0, rc); }
            else { rColor = vec3(rc, 0.0, rx); }
            pigment = mix(pigment, rColor, splatter * 0.5);
            thickness += splatter * 0.2;
        }
    }

    let left = paintAt(coord + vec2<i32>(-1, 0), res, own);
    let right = paintAt(coord + vec2<i32>(1, 0), res, own);
    let down = paintAt(coord + vec2<i32>(0, -1), res, own);
    let up = paintAt(coord + vec2<i32>(0, 1), res, own);

    // ── Idea (2027-01-01): slump ──────────────────────────────────
    // Above its yield stress paint slides down the canvas ("down" here is the row above, row y - 1).
    // The stress differs a little from column to column, so the lip breaks into drips.
    if (max(prevState.a, down.a) > 1.05) {
        let column = valueNoise(vec2<f32>(f32(coord.x) * 90.0 / res.y, 7.0));
        let yieldStress = mix(1.05, 1.55, column) + u.zoom_params.w * 0.35;
        let slideRate = 0.22 * clamp(res.y / 1080.0, 0.35, 1.5);
        let atTop = coord.y == 0;
        let atBottom = coord.y >= i32(res.y) - 1;
        let slideOut = select(slumpFlux(prevState.a, up.a, yieldStress, slideRate), 0.0, atBottom);
        let slideIn = select(slumpFlux(down.a, prevState.a, yieldStress, slideRate), 0.0, atTop);
        thickness = thickness - slideOut + slideIn;
        pigment = mix(pigment, down.rgb, slideIn / max(thickness, 0.0001));
    }

    thickness = clamp(thickness, 0.0, 3.0);

    let slope = vec2<f32>(right.a - left.a, up.a - down.a) / (2.0 * max(ps, vec2<f32>(0.0001)));
    // Light and ridges take only the direction of the slope, so differences of a thousandth between
    // texels on a flat patch showed as white speckle. Slopes that small now count as flat.
    let relief = smoothstep(2.0, 9.0, length(slope));
    let thicknessGradX = slope.x * relief;
    let thicknessGradY = slope.y * relief;
    let thicknessNormal = normalize(vec2<f32>(-thicknessGradX, -thicknessGradY) + vec2<f32>(0.0, 1.0));
    // ── Idea 1: wet edge (§12.2C) ─────────────────────────────────
    // Pigment parks where this pixel is thicker than its neighbors.
    let lapT = (left.a + right.a + up.a + down.a) * 0.25 - thickness;
    let wetEdge = max(-lapT, 0.0);

    let canvasColor = vec3<f32>(0.95, 0.92, 0.88);
    let washMix = smoothstep(0.0, 0.3, thickness);
    // ── Idea (2027-01-01): underdrawing ───────────────────────────
    // The photo is on the bare canvas in charcoal over a thin umber wash. Paint hides it by its
    // thickness, so it shows through a thin layer and comes back as the paint goes.
    let showThrough = exp(-thickness * 4.5);
    var drawing = vec3<f32>(1.0);
    if (showThrough > 0.004) {
        let pen = vec2<f32>(1.3) * max(res.y / 1080.0, 0.6) / res;
        let lumaL = photoLuma(uv - vec2<f32>(pen.x, 0.0));
        let lumaR = photoLuma(uv + vec2<f32>(pen.x, 0.0));
        let lumaT = photoLuma(uv - vec2<f32>(0.0, pen.y));
        let lumaB = photoLuma(uv + vec2<f32>(0.0, pen.y));
        let lineInk = smoothstep(0.03, 0.20, length(vec2<f32>(lumaR - lumaL, lumaB - lumaT)));
        let grain = valueNoise(vec2<f32>(gid.xy) * 0.55);
        let charcoal = lineInk * mix(0.45, 1.0, grain);
        let tone = smoothstep(0.0, 0.9, (lumaL + lumaR + lumaT + lumaB) * 0.25);
        let umberWash = mix(vec3<f32>(0.34, 0.23, 0.15), vec3<f32>(1.0), tone);
        drawing = umberWash * mix(vec3<f32>(1.0), vec3<f32>(0.06, 0.05, 0.05), charcoal * 0.9);
    }
    let ground = canvasColor * mix(vec3<f32>(1.0), drawing, showThrough);
    // An unpainted texel has black pigment; it must not tint the canvas.
    let painted = smoothstep(0.0, 0.10, thickness);
    var displayColor = mix(ground * mix(vec3<f32>(1.0), pigment, painted), pigment, washMix);

    let mediumMix = smoothstep(0.3, 0.7, thickness);
    let paintTexture = 1.0 - mediumMix * 0.05 * fract(sin(dot(uv, vec2<f32>(73.0, 37.0))) * 1000.0);
    displayColor *= paintTexture;

    let thickMix = smoothstep(0.7, 1.5, thickness);
    let specular = pow(max(0.0, dot(thicknessNormal, lightDir)), specPower);
    displayColor += vec3<f32>(1.0, 0.98, 0.95) * specular * thickMix * 0.4;

    let shadow = smoothstep(1.0, 2.0, thickness) * 0.15;
    displayColor *= 1.0 - shadow;

    // ── Idea 2: directional impasto shadow ────────────────────────
    // The existing light throws a shadow where the thickness gradient faces it.
    let gradLen = length(vec2<f32>(thicknessGradX, thicknessGradY));
    let gradDir = vec2<f32>(thicknessGradX, thicknessGradY) / max(gradLen, 0.0001);
    let facing = max(dot(gradDir, lightDir), 0.0);
    let impastoOcc = facing * smoothstep(0.15, 1.6, gradLen) * 0.28;
    displayColor *= 1.0 - impastoOcc;

    let ridge = smoothstep(1.5, 2.5, thickness);
    // A hash per texel made this white speckle; it is now a grain a few texels wide.
    var ridgeNoise = 0.0;
    if (ridge > 0.0) { ridgeNoise = valueNoise(vec2<f32>(gid.xy) * 0.3 + 11.0); }
    displayColor += vec3<f32>(1.0, 1.0, 0.9) * ridge * ridgeNoise * 0.1;

    // Idea 1 — palette-knife ridge along the thickness gradient
    let knifeLen = length(vec2<f32>(thicknessGradX, thicknessGradY));
    // The bands step with the paint's height, so they run across the slope. They used to hang on
    // the slope's direction times uv, where a one-degree change between texels jumps a whole band.
    let knifeBand = abs(sin(thickness * 7.0));
    let knifeRidge = pow(knifeBand, 6.0) * smoothstep(0.4, 1.8, thickness) * smoothstep(0.15, 1.2, knifeLen);
    displayColor += vec3<f32>(1.0, 0.97, 0.9) * knifeRidge * 0.22 * (1.0 + mids * 0.25);

    // Idea 2 — canvas tooth through thin wash
    let weave = 0.5 + 0.5 * sin(uv.x * 140.0) * sin(uv.y * 140.0);
    let thinWash = 1.0 - smoothstep(0.05, 0.45, thickness);
    displayColor = mix(displayColor, ground * (0.92 + weave * 0.12), thinWash * 0.28);
    displayColor = displayColor * (1.0 - clamp(wetEdge * 2.2, 0.0, 0.4));

    displayColor = clamp(displayColor, vec3<f32>(0.0), vec3<f32>(1.0));
    thickness *= dryingRate;

    textureStore(dataTextureA, coord, select(vec4<f32>(pigment, thickness), vec4<f32>(mousePos, mouseDown, PAINT_MARK), isMark));

    let sourceA = textureSampleLevel(readTexture, u_sampler, uv, 0.0).a;
    let outAlpha = clamp(thickness * 0.3 + knifeRidge * 0.15 + wetEdge * 0.25 + impastoOcc * 0.2 + sourceA * 0.1 + treble * 0.03, 0.0, 1.0);
    displayColor = acesToneMap(displayColor);
    textureStore(writeTexture, coord, vec4<f32>(displayColor, outAlpha));

    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    textureStore(writeDepthTexture, coord, vec4<f32>(clamp(depth + thickness * 0.04, 0.0, 1.0), 0.0, 0.0, 0.0));
}
