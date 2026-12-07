// ═══════════════════════════════════════════════════════════════════
//  Hybrid SDF Plasma Field (ink-edge halftone print)
//  Category: hybrid
//  Features: mouse-driven, audio-reactive (plasmaBuffer[0]: bass -> slur, mid -> ghosting)
//  Complexity: Medium
//  Upgraded: 2026-11-01, 2026-11-22, 2026-12-06, 2026-12-07
//  Ideas: 45-degree rotated anti-aliased halftone screen with dot gain; Sobel-hypot magnitude-weighted ink line; paper-tooth ink starvation; plate misregistration (the black key plate - outlines and dots - prints off the colour plate, scaled by screen coarseness); ink squash (dot rim denser than its core); press slur (dots smear along the paper-feed axis, bass shakes the press); mechanical ghosting (key plate starves below heavy solids, mid deepens it); print doubling along the feed; highlight scum from the paper tooth; hickeys; fountain streaks; form-roller ink memory (C read); ink-fountain key zones
//  A packing: writeTexture = display RGBA (alpha = ink coverage); no ACES (print output is display-referred, <= 1)
//             A = state, not colour: (held key-plate coverage H, frame clock = time mod 8 s, 0, tag -65.5); C reads it back
//  Rescue 2026-11-22: posterize was floor(c*L)/L, which never reaches white (flat 0.97 -> 0.86 at L=7, Glow=0 -> {0,0.5}); now floor(c*L)/(L-1)
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"

fn getLuma(color_1: vec3<f32>) -> f32 {
    return dot(color_1, vec3<f32>(0.299, 0.587, 0.114));
}

fn hash12_(p: vec2<f32>) -> f32 {
    var p3_: vec3<f32>;

    p3_ = fract((vec3<f32>(p.xyx) * 0.1031));
    let _e7 = p3_;
    let _e8 = p3_;
    let _e14 = p3_;
    p3_ = (_e14 + vec3(dot(_e7, (_e8.yzx + vec3(33.33)))));
    let _e18 = p3_.x;
    let _e20 = p3_.y;
    let _e23 = p3_.z;
    return fract(((_e18 + _e20) * _e23));
}

@compute @workgroup_size(16, 16, 1) 
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    var uv: vec2<f32>;
    var mousePos: vec2<f32>;
    var gx: vec3<f32> = vec3(0.0);
    var gy: vec3<f32> = vec3(0.0);
    var i: i32 = -1;
    var j: i32;
    var wx: f32;
    var wy: f32;
    var color: vec3<f32>;
    var finalColor: vec3<f32>;
    var ink_alpha: f32 = 0.0;
    var lumK: f32 = 0.0;
    var d: f32;

    let _e3 = u.config;
    let resolution = _e3.zw;
    if ((global_id.x >= u32(resolution.x)) || (global_id.y >= u32(resolution.y))) {
        return;
    }
    uv = (vec2<f32>(global_id.xy) / resolution);
    let _e20 = u.zoom_config;
    mousePos = _e20.yz;
    let _e30 = u.zoom_params.x;
    let dotSize = ((_e30 * 20.0) + 2.0);
    let _e40 = u.zoom_params.y;
    let edgeThresh = max(0.01, ((1.0 - _e40) * 0.5));
    let _e48 = u.zoom_params.z;
    let levels = (floor((_e48 * 10.0)) + 2.0);
    let inkDensity = u.zoom_params.w;
    let pixelSize = (vec2(1.0) / resolution);
    // ── Idea 4: plate misregistration ───────────────────────────────────
    // The key plate (outline taps, dot lattice, dot luma) prints off the colour
    // plate by a fixed press error that grows with the screen coarseness; the
    // colour plate stays at uv. One press run: static, no strobing.
    let regPx = vec2<f32>(0.32, -0.2) * dotSize;
    let uvK = uv + regPx * pixelSize;
    loop {
        let _e69 = i;
        if (_e69 <= 1) {
        } else {
            break;
        }
        {
            j = -1;
            loop {
                let _e74 = j;
                if (_e74 <= 1) {
                } else {
                    break;
                }
                {
                    let _e77 = i;
                    let _e79 = j;
                    let offset = (vec2<f32>(f32(_e77), f32(_e79)) * pixelSize);
                    let _e85 = uvK;
                    let _e88 = textureSampleLevel(readTexture, u_sampler, (_e85 + offset), 0.0);
                    let s = _e88.xyz;
                    let _e90 = getLuma(s);
                    if ((i == 0) && (j == 0)) {
                        lumK = _e90;
                    }
                    wx = 0.0;
                    wy = 0.0;
                    let _e95 = i;
                    if (_e95 == -1) {
                        wx = -1.0;
                    }
                    let _e99 = i;
                    if (_e99 == 1) {
                        wx = 1.0;
                    }
                    let _e103 = j;
                    if (_e103 == -1) {
                        wy = -1.0;
                    }
                    let _e107 = j;
                    if (_e107 == 1) {
                        wy = 1.0;
                    }
                    let _e111 = j;
                    if (_e111 == 0) {
                        let _e115 = wx;
                        wx = (_e115 * 2.0);
                    }
                    let _e117 = i;
                    if (_e117 == 0) {
                        let _e121 = wy;
                        wy = (_e121 * 2.0);
                    }
                    let _e123 = wx;
                    let _e126 = gx;
                    gx = (_e126 + vec3((_e90 * _e123)));
                    let _e128 = wy;
                    let _e131 = gy;
                    gy = (_e131 + vec3((_e90 * _e128)));
                }
                continuing {
                    let _e134 = j;
                    j = (_e134 + 1);
                }
            }
        }
        continuing {
            let _e137 = i;
            i = (_e137 + 1);
        }
    }
    // ── Idea 2: Sobel-hypot magnitude-weighted ink line ─────────────────
    // HEAD summed the two gradient vectors (axis-biased). True hypot is
    // isotropic; the continuous weight makes strong edges heavy, weak thin.
    let gxs = gx.x;
    let gys = gy.x;
    let edge = length(vec2<f32>(gxs, gys)) * 1.5;
    let inkLine = smoothstep(edgeThresh, edgeThresh * 1.6, edge);
    let isEdge = select(0.0, 1.0, (edge > edgeThresh));
    let lineWeight = isEdge * mix(0.55, 1.0, inkLine);
    let _e149 = uv;
    let _e151 = textureSampleLevel(readTexture, u_sampler, _e149, 0.0);
    color = _e151.xyz;
    // ── Idea 1: 45-degree rotated screen, anti-aliased dots, dot gain ───
    // A real black-plate halftone screen sits at 45 degrees; ink spreads, so
    // shadow dots grow a little and edges are soft instead of stair-stepped.
    let screenPos = (vec2<f32>(global_id.xy) + regPx) / vec2(dotSize);
    let gridPos = vec2<f32>(
        0.70710678 * (screenPos.x - screenPos.y),
        0.70710678 * (screenPos.x + screenPos.y));
    let gridCenter = (floor(gridPos) + vec2(0.5));
    // ── Idea 6: press slur ─────────────────────────────────────────────
    // Blanket/drum slip smears each dot along the paper-feed axis (screen y):
    // the in-cell offset is rotated back to screen space and its feed component
    // compressed, so dots print as short ovals. Bass shakes the press (bounded).
    let audio = clamp(plasmaBuffer[0].xyz, vec3(0.0), vec3(1.0));
    let slur = (0.3 + 0.25 * audio.x) * (0.5 + inkDensity);
    let q = gridPos - gridCenter;
    let qs = vec2<f32>(0.70710678 * (q.x + q.y), 0.70710678 * (q.y - q.x));
    let dist = length(vec2<f32>(qs.x, qs.y / (1.0 + slur)));
    // ── Idea 8: print doubling. A faint second hit of this same dot, shifted
    // along the feed (qs.y). Ink density opens the gap. Not the plate offset
    // (that moves the whole key once) and not the ghost (that starves a region).
    let feedShift = 0.28 + 0.18 * inkDensity;
    let distDbl = length(vec2<f32>(qs.x, (qs.y - feedShift) / (1.0 + slur)));
    let _e169 = color;
    // Rescue: HEAD divided by levels, so the top band was (L-1)/L and white was lost.
    color = clamp(floor((_e169 * levels)) / vec3(levels - 1.0), vec3(0.0), vec3(1.0));
    let lumKey = lumK;
    let dotRadius = ((1.0 - lumKey) * 0.7) * (1.0 + 0.15 * (1.0 - lumKey));
    let dotAA = max(0.5 / dotSize, 0.02);
    // ── Idea 3: paper-tooth ink starvation (static fibre, no strobing) ──
    let tooth = hash12_(floor(vec2<f32>(global_id.xy) * 0.5) + vec2(37.0));
    let starve = 1.0 - 0.35 * inkDensity * smoothstep(0.55, 0.95, tooth);
    // ── Idea 7: mechanical ghosting ────────────────────────────────────
    // A heavy solid one drum-repeat up the sheet depletes the form roller, so the
    // key plate prints lighter below it (one extra key-plate tap). Mid deepens it.
    let lumG = getLuma(textureSampleLevel(readTexture, u_sampler, uvK - vec2<f32>(0.0, 0.22), 0.0).xyz);
    let ghost = 1.0 - 0.6 * inkDensity * (1.0 + 0.6 * audio.y) * smoothstep(0.05, 0.4, lumK - lumG);
    let dotCovMain = (1.0 - smoothstep(dotRadius - dotAA, dotRadius + dotAA, dist)) * starve * ghost;
    let dotCovDbl = (1.0 - smoothstep(dotRadius - dotAA, dotRadius + dotAA, distDbl)) * starve * ghost * 0.7;
    // ── Idea 11: ink-fountain key zones ───────────────────────────────
    // The fountain meters ink through a row of keys across the sheet width, each set a little
    // differently: fixed density bands run down the feed. Static (one hash per zone).
    let keyZone = 1.0 + (hash12_(vec2<f32>(floor(uv.x * 14.0), 61.0)) - 0.5) * 0.3 * (0.5 + inkDensity);
    let dotCov = min(max(dotCovMain, dotCovDbl) * keyZone, 1.0);
    let _e182 = color;
    finalColor = _e182;
    if (lineWeight > 0.0) {
        let line_density = ((inkDensity * 0.9) + 0.05) * starve * ghost;
        ink_alpha = line_density * lineWeight;
        let _e192 = finalColor;
        finalColor = mix(_e192, vec3<f32>(0.02, 0.02, 0.04), clamp(lineWeight * starve * ghost * inkDensity * keyZone, 0.0, 1.0));
    }
    if (dotCov > 0.0) {
        let dot_coverage = smoothstep(0.0, 0.7, (1.0 - lumKey));
        // ── Idea 5: ink squash. Pressure pushes ink to the dot's periphery: the
        // rim prints denser than the core (doughnut dots on coarse screens). ──
        let rim = smoothstep(dotRadius * 0.55, dotRadius + 0.001, dist);
        let dot_alpha = min(((dot_coverage * inkDensity) * 0.85) * dotCov * (1.0 + 0.2 * rim), 1.0);
        let _e213 = finalColor;
        let _e214 = finalColor;
        finalColor = mix(_e213, (_e214 * (0.7 - 0.13 * rim)), (dotCov * 0.8));
        let _e220 = ink_alpha;
        ink_alpha = max(_e220, dot_alpha);
    }
    let _e222 = ink_alpha;
    if (_e222 < 0.01) {
        ink_alpha = mix(0.15, 0.45, (lumKey * inkDensity));
    }
    // Rescue: paper grain was hash(uv * time), so the tooth scale grew with
    // uptime and the sheet crawled. Static, like the starvation tooth.
    let paper_tex = (0.95 + (0.05 * hash12_((floor(vec2<f32>(global_id.xy) * 0.5) + vec2<f32>(100.0, 9.0)))));
    // ── Idea 9: scum. Wet ink peppers the highlights. The tooth hash is static.
    // Dots and the ink line stay clean.
    let scum = (1.0 - max(dotCov, lineWeight)) * smoothstep(0.45, 0.85, lumKey) * smoothstep(0.55, 0.82, tooth) * inkDensity * 0.85;
    finalColor = mix(finalColor, vec3<f32>(0.1, 0.08, 0.07), clamp(scum, 0.0, 1.0));
    ink_alpha = max(ink_alpha, scum * 0.45);
    let _e241 = ink_alpha;
    ink_alpha = (_e241 * paper_tex);
    let _e244 = mousePos.x;
    if (_e244 >= 0.0) {
        let _e247 = uv;
        let _e248 = mousePos;
        let dVec = (_e247 - _e248);
        d = length(dVec);
        let _e254 = d;
        // reversed smoothstep edges are undefined in WGSL (rendered black); same falloff, defined
        let vignette = 1.0 - smoothstep(0.2, 0.8, (_e254 * 0.5));
        let _e258 = finalColor;
        finalColor = (_e258 * vignette);
        let _e260 = ink_alpha;
        let _e262 = ink_alpha;
        ink_alpha = mix(_e260, min(1.0, (_e262 * 1.2)), (vignette * 0.5));
    }
    // ── Idea 10: hickeys. A speck on the blanket refuses ink and shows the plate.
    let hickeyCell = floor(vec2<f32>(global_id.xy) / 9.0);
    let hickeyH = hash12_(hickeyCell + vec2<f32>(2.0, 19.0));
    let hickeyLocal = fract(vec2<f32>(global_id.xy) / 9.0) - vec2<f32>(0.5);
    let hickey = step(0.94, hickeyH) * exp(-dot(hickeyLocal, hickeyLocal) * 12.0);
    let hickeyMask = clamp(hickey, 0.0, 1.0);
    finalColor = mix(finalColor, color, hickeyMask);
    ink_alpha = ink_alpha * (1.0 - hickeyMask);
    // ── Idea 11: fountain streaks. Dampener bands along the feed lighten ink
    // that actually printed. Bare paper (no dot, no line) stays put.
    let damp = 0.5 + 0.5 * sin(uv.x * 46.0 + 1.7);
    let printed = max(dotCov, lineWeight) * (1.0 - hickeyMask);
    let dampAmt = smoothstep(0.78, 0.96, damp) * printed;
    finalColor = mix(finalColor, mix(finalColor, vec3<f32>(0.93, 0.94, 0.91), 0.55), dampAmt);
    // ── Idea 10: form-roller ink memory (THE READ) ──────────────────────
    // The form rollers still carry the last sheet's ink film: where the previous impression's key
    // plate (dots + outline) was heavier than this one's, the excess film prints a faint ghost of it,
    // worked off over a few sheets (real time, exp(-dt/0.15 s), clock in A.g). A holds STATE
    // (held key coverage H, clock, 0, tag -65.5), never colour: a still photo prints identical
    // sheets, so it stays exactly HEAD. Zero C / another effect's C (tag outside (-66,-65]) / a
    // stale clock hold nothing (frame 1 = HEAD). Gain < 1: bounded.
    let keyNow = clamp(max(dotCov * 0.8, lineWeight * inkDensity), 0.0, 1.0);
    let prevRoll = textureLoad(dataTextureC, vec2<i32>(global_id.xy), 0);
    let clockNow = u.config.x - 8.0 * floor(u.config.x / 8.0);
    let dtRoll = fract((u.config.x - prevRoll.g) / 8.0) * 8.0;
    let okRoll = prevRoll.a <= -65.0 && prevRoll.a > -66.0 && dtRoll <= 0.5;
    let heldKey = max(keyNow, select(0.0, clamp(prevRoll.r, 0.0, 1.0), okRoll) * exp(-dtRoll / 0.15));
    let rollerGhost = clamp((heldKey - keyNow) * 0.55 * (0.3 + inkDensity), 0.0, 0.6);
    finalColor = mix(finalColor, finalColor * 0.55 + vec3<f32>(0.02, 0.02, 0.04), rollerGhost);
    ink_alpha = max(ink_alpha, rollerGhost * 0.5);
    textureStore(dataTextureA, vec2<i32>(global_id.xy), vec4<f32>(heldKey, clockNow, 0.0, -65.5));
    let _e272 = finalColor;
    let _e273 = ink_alpha;
    textureStore(writeTexture, vec2<i32>(global_id.xy), vec4<f32>(_e272, _e273));
    let _e277 = ink_alpha;
    let _e280 = ink_alpha;
    textureStore(writeDepthTexture, global_id.xy, vec4<f32>(_e277, 0.0, 0.0, _e280));
    return;
}
