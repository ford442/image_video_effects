// ═══════════════════════════════════════════════════════════════════
//  Parallax Layers RGBA
//  Category: artistic
//  Features: rgba, parallax, depth-layers, alpha-occlusion, dof, atmospheric, audio-reactive, mouse-driven
//  Upgraded: 2026-06-28, 2026-11-08, 2026-11-22, 2026-11-28, 2026-11-30, 2026-12-06
//  By: Codex
//  Ideas: slab occlusion with disocclusion fill (front-to-back over); seamless dolly crossfade (two zoom phases); rack-focus slice defocus (focus plane under the cursor); Beer-Lambert aerial perspective (§12.2F); multiplane head-parallax shear (pointer-driven, pivoted on the focus plane); head-lamp contact shadow (nearer slabs shade the farther slice radially away from the cursor); multiplane mist cels (three drifting fog panes between the slices, hidden behind nearer slabs, density = Fog); head-lamp rim catch (the lamp-facing edges of nearer slabs light up warm, opposite their contact shadows); ripple glass under the top level (a creeping sheet of ridged glass bends every cel photographed through it, while the nearest cel stays steady); cut-card side walls (the two front cels show its cut edge face toward the dolly's vanishing point, lamp-lit paper core over a shaded backing); dolly shutter streak (where the picture moved since last frame, near cels streak back toward the vanishing point from the previous frame); dust on the top glass (still specks and lint on the front pane, lit near the head lamp, dark silhouettes away from it)
//  A packing: display RGBA (A = the presented, ACES-mapped writeTexture colour + volumetric alpha >= ~0.16); C = previous A, read in display space by the dolly shutter streak
//  Rescue: the layer stack never reached the output at HEAD (baseColor unused); chroma was bass-as-uv-offset; edge glow polarity was inverted.
//  Rescue 2026-11-28: edge glow / contact shadow jumped between zoom phases at the crossfade midpoint (now blended); magnified depth was point-sampled and stair-stepped (now bilinear via textureGather).
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: 4 user params mapped 0..1

fn ping_pong(a: f32) -> f32 {
    return (1.0 - abs(((fract((a * 0.5)) * 2.0) - 1.0)));
}

fn ping_pong_v2_(v: vec2<f32>) -> vec2<f32> {
    let _e2 = ping_pong(v.x);
    let _e4 = ping_pong(v.y);
    return vec2<f32>(_e2, _e4);
}

fn hash21_(p: vec2<f32>) -> f32 {
    var p3_: vec3<f32>;

    p3_ = fract((vec3<f32>(p.x, p.y, p.x) * 0.1031));
    let _e9 = p3_;
    let _e10 = p3_;
    let _e11 = p3_;
    p3_ = (_e9 + vec3(dot(_e10, (_e11 + vec3(33.33)))));
    let _e19 = p3_.x;
    let _e21 = p3_.y;
    let _e24 = p3_.z;
    return fract(((_e19 + _e21) * _e24));
}

fn noise(p_1: vec2<f32>) -> f32 {
    var i_1: vec2<f32>;

    i_1 = floor(p_1);
    let f = fract(p_1);
    let u2_ = ((f * f) * (vec2(3.0) - (2.0 * f)));
    let _e11 = i_1;
    let _e16 = hash21_((_e11 + vec2<f32>(0.0, 0.0)));
    let _e17 = i_1;
    let _e22 = hash21_((_e17 + vec2<f32>(1.0, 0.0)));
    let _e25 = i_1;
    let _e30 = hash21_((_e25 + vec2<f32>(0.0, 1.0)));
    let _e31 = i_1;
    let _e36 = hash21_((_e31 + vec2<f32>(1.0, 1.0)));
    return mix(mix(_e16, _e22, u2_.x), mix(_e30, _e36, u2_.x), u2_.y);
}

fn hsv2rgb(h: f32, s: f32, v_1: f32) -> vec3<f32> {
    var rgb: vec3<f32> = vec3(0.0);

    let c = (v_1 * s);
    let h6_ = (h * 6.0);
    let x = (c * (1.0 - abs(((fract(h6_) * 2.0) - 1.0))));
    if (h6_ < 1.0) {
        rgb = vec3<f32>(c, x, 0.0);
    } else {
        if (h6_ < 2.0) {
            rgb = vec3<f32>(x, c, 0.0);
        } else {
            if (h6_ < 3.0) {
                rgb = vec3<f32>(0.0, c, x);
            } else {
                if (h6_ < 4.0) {
                    rgb = vec3<f32>(0.0, x, c);
                } else {
                    if (h6_ < 5.0) {
                        rgb = vec3<f32>(x, 0.0, c);
                    } else {
                        rgb = vec3<f32>(c, 0.0, x);
                    }
                }
            }
        }
    }
    let _e40 = rgb;
    return (_e40 + vec3((v_1 - c)));
}

fn reconstruct_normal(uv_1: vec2<f32>, depth: f32) -> vec3<f32> {
    var resolution_1: vec2<f32>;

    let _e5 = u.config.z;
    let _e9 = u.config.w;
    resolution_1 = vec2<f32>(_e5, _e9);
    let _e14 = resolution_1.x;
    let _e18 = resolution_1.y;
    let offset = vec2<f32>((1.0 / _e14), (1.0 / _e18));
    let _e28 = textureSampleLevel(readDepthTexture, non_filtering_sampler, (uv_1 + vec2<f32>(offset.x, 0.0)), 0.0);
    let _e37 = textureSampleLevel(readDepthTexture, non_filtering_sampler, (uv_1 - vec2<f32>(offset.x, 0.0)), 0.0);
    let dx = (_e28.x - _e37.x);
    let _e47 = textureSampleLevel(readDepthTexture, non_filtering_sampler, (uv_1 + vec2<f32>(0.0, offset.y)), 0.0);
    let _e56 = textureSampleLevel(readDepthTexture, non_filtering_sampler, (uv_1 - vec2<f32>(0.0, offset.y)), 0.0);
    let dy = (_e47.x - _e56.x);
    let n = vec3<f32>(-(dx), -(dy), 1.0);
    return normalize(n);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51;
    let b = 0.03;
    let c = 2.43;
    let d = 0.59;
    let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn schlickFresnel(cosTheta: f32, F0_: f32) -> f32 {
    return (F0_ + ((1.0 - F0_) * pow((1.0 - cosTheta), 5.0)));
}

fn calculateVolumetricAlpha(layerDepth: f32, fogDensity: f32, viewDotNormal: f32, accumulatedWeight: f32) -> f32 {
    let _e7 = schlickFresnel(max(0.0, viewDotNormal), 0.03);
    let fogAmount = exp(((-(layerDepth) * fogDensity) * 3.0));
    let depthAlpha = mix(0.95, 0.4, fogAmount);
    let weightAlpha = mix(0.5, 0.9, smoothstep(0.0, 1.0, accumulatedWeight));
    let alpha = ((depthAlpha * weightAlpha) * (1.0 - (_e7 * 0.2)));
    return clamp(alpha, 0.0, 1.0);
}

// Idea 3 helper: one slice sample with a depth-scaled R/B split (HEAD's chromatic
// split, now applied to the slice itself) and a 3-tap rotated defocus gather.
// coc is a uv-space radius (0 = pinhole sharp). Colour only; depth is read separately.
fn sliceColor(uv: vec2<f32>, coc: f32, off: vec2<f32>, rot: f32) -> vec3<f32> {
    let c0 = textureSampleLevel(readTexture, u_sampler, uv, 0.0).rgb;
    let r = textureSampleLevel(readTexture, u_sampler, ping_pong_v2_(uv + off), 0.0).r;
    let b = textureSampleLevel(readTexture, u_sampler, ping_pong_v2_(uv - off), 0.0).b;
    let split = vec3<f32>(r, c0.g, b);
    // 3 taps 120 deg apart, rotated per slice so the slices do not stack the same footprint
    let asp = vec2<f32>(u.config.w / u.config.z, 1.0);
    let d0 = vec2<f32>(cos(rot), sin(rot)) * coc * asp;
    let d1 = vec2<f32>(cos(rot + 2.0943951), sin(rot + 2.0943951)) * coc * asp;
    let d2 = vec2<f32>(cos(rot + 4.1887902), sin(rot + 4.1887902)) * coc * asp;
    let t0 = textureSampleLevel(readTexture, u_sampler, ping_pong_v2_(uv + d0), 0.0).rgb;
    let t1 = textureSampleLevel(readTexture, u_sampler, ping_pong_v2_(uv + d1), 0.0).rgb;
    let t2 = textureSampleLevel(readTexture, u_sampler, ping_pong_v2_(uv + d2), 0.0).rgb;
    let blur = (split + t0 + t1 + t2) * 0.25;
    // blend toward the gathered disc as the circle of confusion opens (~1.5 px = fully soft)
    let k = clamp(coc * u.config.z * 0.6, 0.0, 1.0);
    return mix(split, blur, k);
}

// Bilinear depth in one gather: x = value, yz = change per source texel. The depth map is magnified
// 1-5x by the dolly, and point-sampled reads stair-stepped every silhouette in zoom-sized blocks.
// A bilinear derivative steps at each cell border, so yz is windowed by 6f(1-f), which is zero at
// the borders and integrates to 1 (continuous in space and time, same edge-line energy).
fn depthBilinear(uv: vec2<f32>, dim: vec2<f32>) -> vec3<f32> {
    let q = uv * dim - vec2<f32>(0.5);
    let f = fract(q);
    // gather at the shared corner of the 2x2 the weights assume
    let g = textureGather(0, readDepthTexture, non_filtering_sampler, (floor(q) + vec2<f32>(1.0)) / dim);
    let top = mix(g.w, g.z, f.x);
    let bottom = mix(g.x, g.y, f.x);
    let diff = vec2<f32>(mix(g.z - g.w, g.y - g.x, f.y), bottom - top);
    return vec3<f32>(mix(top, bottom, f.y), diff * f * (vec2<f32>(1.0) - f) * 6.0);
}

struct EdgeTerms {
    grad: f32,
    shadow: f32,
    rim: f32,
    wallLit: f32,
    wallDark: f32,
}

// Every silhouette term of ONE dolly phase: edge gradient, head-lamp contact shadow, rim catch and card
// side wall. centre is depthBilinear(uvD), already sampled for this slice; vp is the dolly's centre.
fn edgeTerms(uvD: vec2<f32>, centre: vec3<f32>, zf: f32, lampDir: vec2<f32>, vp: vec2<f32>, dim: vec2<f32>,
             cut: bool) -> EdgeTerms {
    // (HEAD) depth-gradient edge, measured on the slice's OWN zoomed sample (HEAD read it at the
    // unzoomed uv, which would draw rings at the original silhouettes on top of the zoomed
    // picture). One screen pixel in zoomed space = 1 / zoom source texels.
    let gC = centre.x;

    // ── Idea 6: head-lamp contact shadow ───────────────────────────
    // The cursor is the viewer's head (Idea 5) and carries the lamp: a pixel whose sampled depth is
    // farther than the map one step TOWARD the cursor sits in the shadow of that nearer slab. The offset
    // is divided by the slice zoom so the shadow stays ~4.6 px wide (at 256) at every dolly phase. One extra probe.
    let lampStep = lampDir * (0.018 / zf);
    let gO = depthBilinear(uvD + lampStep, dim).x;

    // ── Idea 8: head-lamp rim catch ────────────────────────────────
    // The other end of the same light: if the map one step TOWARD the lamp is clearly farther, this
    // pixel is the lamp-facing rim of a nearer slab, so the lamp catches it. Reuses the shadow probe.
    let rim = smoothstep(0.05, 0.22, gO - gC);

    // ── Idea 10: cut-card side walls ───────────────────────────────
    // Each front cel is a cut card with thickness. Seen in perspective from the dolly's vanishing point, its
    // edge face reaches from the silhouette toward that point, longer the farther the edge is from it.
    // A pixel is on the face if the map a fraction farther from the point is clearly nearer. The step is
    // proportional to (uvD - vp), so the screen thickness holds at every dolly phase. Two probes split
    // the face into the lit paper core next to the card and the shaded backing behind it.
    var lit = 0.0;
    var dark = 0.0;
    if (cut) { // the two front cels carry it; they cover most of what the farther three would show
        let out1 = uvD - vp;
        let g1 = depthBilinear(uvD + out1 * 0.06, dim).x;
        let g2 = depthBilinear(uvD + out1 * 0.14, dim).x;
        lit = smoothstep(0.06, 0.13, gC - g1);
        dark = smoothstep(0.06, 0.13, gC - g2) * (1.0 - lit);
    }

    return EdgeTerms(length(centre.yz) / zf, smoothstep(0.05, 0.22, gC - gO), rim, lit, dark);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let resolution = vec2<f32>(u.config.z, u.config.w);
    if (gid.x >= u32(resolution.x) || gid.y >= u32(resolution.y)) {
        return;
    }
    let uv = vec2<f32>(gid.xy) / resolution;
    let time = u.config.x;
    let zoom_time = u.zoom_config.x;
    let zoom_center = u.zoom_config.yz;
    let mouseDown = u.zoom_config.w;

    // Audio from plasmaBuffer[0] (extraBuffer[0] is bass at 0..1 — not a uv offset).
    let bass = plasmaBuffer[0].x;

    // clickIntensity: HEAD fed FFT bin 5 (extraBuffer[10]) into the vortex; keep that drive and let
    // a held pointer spin the slices too (the name always meant click).
    var fftSpin = 0.0;
    if (arrayLength(&extraBuffer) > 10u) {
        fftSpin = extraBuffer[10];
    }
    let clickIntensity = max(fftSpin, 0.6 * mouseDown);

    // Saved slider roles (unchanged): x Parallax = near speed, y Layer Density = far speed,
    // z Depth of Field = aperture (was dead), w Fog = density.
    let dofAmt = u.zoom_params.z;
    let fogDensity = u.zoom_params.w;

    // Idea 3: the focal plane sits at the depth under the cursor (zoom_center, idle 0.5,0.5).
    let focusDepth = textureSampleLevel(readDepthTexture, non_filtering_sampler,
                                        clamp(zoom_center, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).x;

    // Small, bass-pulsed fringe (HEAD: raw bass 0..1 as a uv offset). Depth-scaled per slice below.
    let chroma = 0.004 + bass * 0.012;

    var accumulatedColor = vec3<f32>(0.0);
    var accumulatedDepth = 0.0;
    var accumulatedGrad = 0.0;
    var transmittance = 1.0; // Idea 1: light not yet blocked by nearer slices
    var mist = 0.0;          // Idea 7: opacity gathered from the mist panes
    // Idea 7: one drifting bank field (stretched horizontally, riding the mid-plane head shear),
    // sampled once and reused by every pane.
    let midShear = -(zoom_center - vec2<f32>(0.5)) * 0.12 * (0.5 - focusDepth);
    let bankField = noise((uv + midShear) * vec2<f32>(2.4, 6.5) + vec2<f32>(time * 0.12, 3.1));

    let depthDim = vec2<f32>(textureDimensions(readDepthTexture));
    // The head lamp sits at the pointer; its reach falls off across the frame.
    let toHead = zoom_center - uv;
    let headDist = length(toHead);
    let lampDir = toHead / max(headDist, 0.001);
    let reach = 1.0 - 0.6 * smoothstep(0.15, 0.9, headDist);

    // ── Idea 9: ripple glass under the top level ───────────────────
    // Multiplane stands slid a sheet of rippled glass between two levels to make water and air shimmer.
    // Here it lies under the nearest cel, which stays rock steady while every cel photographed through
    // it bends. The ridges run roughly level, wander and creep; the bend is added in screen space before
    // the dolly divide, so it keeps one size at every zoom. Three sines per pixel, no extra taps.
    let ridge = uv.y * 30.0 + 1.4 * sin(uv.x * 5.0 + time * 0.23) - time * 1.0;
    let glassBend = vec2<f32>(sin(ridge), 0.3 * sin(ridge * 0.57 + uv.x * 8.0)) * 0.0065;

    for (var i: i32 = 0; i < 5; i = i + 1) {
        let layerDepth_1 = f32(i) / 4.0;
        let layerSpeed = mix(u.zoom_params.x, u.zoom_params.y, layerDepth_1);

        // (HEAD) vortex spin + noise flow jitter, per slice
        let toCenter = uv - zoom_center;
        let dist = length(toCenter);
        let vortexStrength = (clickIntensity * 0.3) / (dist + 0.1);
        let spinAngle = vortexStrength * layerDepth_1 * (1.0 - layerDepth_1);
        let rotatedUV = vec2<f32>(cos(spinAngle) * toCenter.x - sin(spinAngle) * toCenter.y,
                                  sin(spinAngle) * toCenter.x + cos(spinAngle) * toCenter.y) + zoom_center;
        var jitter = vec2<f32>(0.0); // the nearest slice takes none (its weight, the layer depth, is 0)
        if (i > 0) {
            jitter = vec2<f32>(noise(rotatedUV * 6.0 + vec2<f32>(time * 0.15, 0.0)),
                               noise(rotatedUV * 6.0 + vec2<f32>(0.0, time * 0.15)));
        }
        // ── Idea 5: multiplane head-parallax shear ─────────────────────
        // The pointer is the viewer's head: slices slide against the cursor when nearer than the focus
        // plane and with it when farther, so the slice under the cursor stays registered and the gaps the
        // shear opens are filled by the slab-occlusion composite below. Added before the zoom divide, so
        // the screen-space shift is the same at every dolly phase. Pointer at rest (0.5, 0.5) = no shear.
        let head = zoom_center - vec2<f32>(0.5);
        let shear = -head * 0.12 * (layerDepth_1 - focusDepth);
        let underGlass = f32(min(i, 1)); // Idea 9 (apply): all but the top cel are seen through the glass
        let flowUV = rotatedUV + jitter * 0.015 * layerDepth_1 + shear + glassBend * underGlass;

        // ── Idea 2: seamless dolly crossfade ───────────────────────────
        // HEAD zoomed each slice 1x -> 5x with fract() and snapped back to 1x (a visible pop per
        // slice per period). Two phases half a period apart, weighted sin^2 / cos^2 (they sum to
        // exactly 1), are each at weight 0 at their own reset, so the loop has no seam.
        let ph = zoom_time * layerSpeed;
        let f0 = fract(ph);
        let f1 = fract(ph + 0.5);
        let s0 = sin(3.14159265 * f0);
        let w0 = s0 * s0;
        let w1 = 1.0 - w0;
        let uvA = ping_pong_v2_((flowUV - zoom_center) / vec2<f32>(1.0 + f0 * 4.0) + zoom_center);
        let uvB = ping_pong_v2_((flowUV - zoom_center) / vec2<f32>(1.0 + f1 * 4.0) + zoom_center);

        // ── Idea 3: rack-focus slice defocus ───────────────────────────
        // Circle of confusion grows with the slice's distance from the focal plane; the Depth of
        // Field slider is the aperture. dof = 0 -> pinhole sharp (every slice), as before.
        let coc = dofAmt * abs(layerDepth_1 - focusDepth) * 0.05;
        let off = vec2<f32>(chroma * (0.25 + 0.75 * layerDepth_1), 0.0);
        let rot = f32(i) * 2.39996323;

        // Phases whose weight is ~0 are skipped (the condition is uniform across the dispatch).
        var sliceCol = vec3<f32>(0.0);
        var sampleDepth = 0.0;
        var wSum = 0.0;
        var depthA = vec3<f32>(0.0); // value + per-texel change, reused by the edge terms
        var depthB = vec3<f32>(0.0);
        if (w0 > 0.02) {
            sliceCol += sliceColor(uvA, coc, off, rot) * w0;
            depthA = depthBilinear(uvA, depthDim);
            sampleDepth += depthA.x * w0;
            wSum += w0;
        }
        if (w1 > 0.02) {
            sliceCol += sliceColor(uvB, coc, off, rot + 1.0) * w1;
            depthB = depthBilinear(uvB, depthDim);
            sampleDepth += depthB.x * w1;
            wSum += w1;
        }
        sliceCol = sliceCol / max(wSum, 0.0001);
        sampleDepth = sampleDepth / max(wSum, 0.0001);

        // Edge glow, lamp shadow and rim follow the dominant phase. HEAD switched phase with a
        // hard select at w0 = 0.5, so the lines and shadows jumped; now both are blended through a
        // short window (the second evaluation only runs inside it; w0 is uniform across the dispatch).
        let blendA = smoothstep(0.42, 0.58, w0);
        var sliceGrad = 0.0;
        var contactShadow = 0.0;
        var rim = 0.0;
        var wallLit = 0.0;
        var wallDark = 0.0;
        if (blendA > 0.0) {
            let e = edgeTerms(uvA, depthA, 1.0 + f0 * 4.0, lampDir, zoom_center, depthDim, i < 2);
            sliceGrad += e.grad * blendA;
            contactShadow += e.shadow * blendA;
            rim += e.rim * blendA;
            wallLit += e.wallLit * blendA;
            wallDark += e.wallDark * blendA;
        }
        if (blendA < 1.0) {
            let e = edgeTerms(uvB, depthB, 1.0 + f1 * 4.0, lampDir, zoom_center, depthDim, i < 2);
            sliceGrad += e.grad * (1.0 - blendA);
            contactShadow += e.shadow * (1.0 - blendA);
            rim += e.rim * (1.0 - blendA);
            wallLit += e.wallLit * (1.0 - blendA);
            wallDark += e.wallDark * (1.0 - blendA);
        }
        sliceCol = sliceCol * (1.0 - 0.55 * contactShadow);
        // ── Idea 10 (apply): pale cut core facing the lamp, shaded backing behind it ──
        sliceCol = mix(sliceCol, sliceCol * 0.35 + vec3<f32>(0.62, 0.5, 0.36) * (0.45 + 0.55 * reach), wallLit * 0.85);
        sliceCol = mix(sliceCol, sliceCol * 0.28 + vec3<f32>(0.035, 0.022, 0.016), wallDark * 0.85);
        // ── Idea 8 (apply): warm lamp light, lifting the slab's own colour, weaker far from the lamp ──
        sliceCol += (sliceCol * 0.5 + vec3<f32>(0.36, 0.21, 0.07)) * (rim * reach);

        // ── Idea 7: multiplane mist cels ───────────────────────────────
        // Fog painted on its own glass between the art planes (the multiplane forest-mist cel): panes
        // at depths 0.30 / 0.55 / 0.80. A pane shows only where the slice's own sample lies behind it,
        // so nearer slabs stand in front of the mist, and it pools just behind its pane (thinning
        // toward the far plane, which keeps the sky's colour). The middle pane takes the complement of
        // the bank field, so its banks fill the others' gaps. Density is the Fog slider.
        if (i >= 1 && i <= 3) {
            let paneDepth = layerDepth_1 + 0.05;
            let bank = smoothstep(0.30, 0.78, select(bankField, 1.0 - bankField, i == 2));
            let behind = smoothstep(paneDepth - 0.06, paneDepth + 0.10, sampleDepth)
                       * (1.0 - 0.75 * smoothstep(paneDepth + 0.14, paneDepth + 0.40, sampleDepth));
            let paneA = clamp(fogDensity * 1.5 * bank * behind, 0.0, 0.75);
            mist += (1.0 - mist) * paneA;
        }

        // ── Idea 1: slab occlusion with disocclusion fill ──────────────
        // A slice covers a pixel strongly where the sampled scene depth belongs to its plane and
        // weakly elsewhere (floor 0.35 so a flat or missing depth map still shows every slice).
        // Front-to-back: nearer slices occlude, and where a nearer slice's sample belongs to a
        // different depth the farther slice shows through (the disocclusion fill).
        let density = exp(-layerDepth_1 * 1.5);
        let slab = 1.0 - smoothstep(0.0, 0.25, abs(sampleDepth - layerDepth_1));
        let cover = clamp(density * (1.0 + sampleDepth * 0.5) * mix(0.35, 1.0, slab), 0.0, 0.95);
        let wgt = transmittance * cover;
        accumulatedColor += sliceCol * wgt;
        accumulatedDepth += sampleDepth * wgt;
        accumulatedGrad += sliceGrad * wgt;
        transmittance = transmittance * (1.0 - cover);
    }
    let coverage = 1.0 - transmittance;
    let baseColor = accumulatedColor / max(coverage, 0.0001);
    let baseDepth = accumulatedDepth / max(coverage, 0.0001);

    // (HEAD) depth-gradient edge glow — polarity fixed: HEAD's exp(-k*grad) was brightest on FLAT
    // depth; the glow belongs on the discontinuity (gradient gathered per slice above).
    let depthGrad = accumulatedGrad / max(coverage, 0.0001);
    let edgeGlow = (1.0 - exp(-depthGrad * 30.0)) * (0.15 + 0.35 * baseDepth);
    let litColor = baseColor + vec3<f32>(edgeGlow, edgeGlow * 0.8, edgeGlow * 0.6);
    // Idea 7 (composite): pale mist over the stack, then the aerial perspective below acts on both.
    let finalColor = mix(litColor, vec3<f32>(0.44, 0.52, 0.68), mist);

    // ── Idea 4: Beer-Lambert aerial perspective (§12.2F) ────────────────
    // T_c = exp(-sigma_c * d). The green channel keeps HEAD's scalar exactly (sigma = fog*3);
    // red is eaten faster and blue slower, so distance drifts into the existing navy haze.
    let sigma = fogDensity * 3.0 * vec3<f32>(1.25, 1.0, 0.75);
    let trans = exp(-baseDepth * sigma);
    let fogColor = vec3<f32>(0.02, 0.05, 0.1);
    // Display ACES (clamped first: the catalog fit maps negatives to bright). The additive edge glow
    // can exceed 1; A mirrors the presented colour.
    let outColor = acesToneMap(max(finalColor * trans + fogColor * (vec3<f32>(1.0) - trans), vec3<f32>(0.0)));

    // ── Idea 12: dust on the top glass ──────────────────────────────
    // The front pane of the stand is never perfectly clean. Its specks sit still on screen (the glass does
    // not dolly): near the head lamp they catch the light, away from it they are faint dark silhouettes.
    let dustCell = floor(uv * vec2<f32>(resolution.x / resolution.y, 1.0) * 70.0);
    let dustSeed = hash21_(dustCell);
    // jittered inside its cell so the specks do not read as a grid
    let dustJit = vec2<f32>(hash21_(dustCell + vec2<f32>(3.0, 41.0)), hash21_(dustCell + vec2<f32>(29.0, 7.0))) - vec2<f32>(0.5);
    let dustLocal = fract(uv * vec2<f32>(resolution.x / resolution.y, 1.0) * 70.0) - vec2<f32>(0.5) - dustJit * 0.4;
    let dustR = 0.12 + 0.26 * hash21_(dustCell + vec2<f32>(17.0, 5.0));
    let speck = step(0.86, dustSeed) * smoothstep(dustR, dustR * 0.4, length(dustLocal));
    let lampLit = 1.0 - smoothstep(0.1, 0.6, headDist);
    var shown = mix(outColor * (1.0 - 0.45 * speck), min(outColor + vec3<f32>(0.55, 0.5, 0.42) * speck, vec3<f32>(1.0)), lampLit);

    // ── Idea 11: dolly shutter streak (C read) ──────────────────────
    // The rostrum shutter is open while the dolly pushes in, so wherever the picture changed since last
    // frame the near cels (which zoom fastest) streak back toward the vanishing point. History is the
    // previous A one step back toward zoom_center (an exact textureLoad), clamped to the current colour +-0.2 (no ghost of a
    // foreign picture, no runaway), mixed at most 0.5 and only where it moved. Zero C has alpha 0: no-op.
    let pxf = vec2<f32>(gid.xy);
    let backPx = clamp(pxf - (pxf - zoom_center * resolution) * 0.04, vec2<f32>(0.0), resolution - vec2<f32>(1.0));
    let prevS = textureLoad(dataTextureC, vec2<i32>(backPx), 0);
    // Motion mask at the SAME texel, so a still picture is never streaked (only real change counts).
    let prevHere = textureLoad(dataTextureC, vec2<i32>(gid.xy), 0);
    let moved = smoothstep(0.01, 0.06, length(prevHere.rgb - shown)) * step(0.1, prevHere.a);
    let nearCel = 1.0 - smoothstep(0.2, 0.7, baseDepth);
    let streakW = 0.5 * moved * nearCel * step(0.1, prevS.a);
    let prevClamped = clamp(prevS.rgb, shown - vec3<f32>(0.2), shown + vec3<f32>(0.2));
    shown = clamp(mix(shown, prevClamped, streakW), vec3<f32>(0.0), vec3<f32>(1.0));

    let viewDotNormal_1 = dot(vec3<f32>(0.0, 0.0, 1.0), reconstruct_normal(uv, baseDepth));
    // Alpha is semantic: slice coverage + atmosphere (HEAD passed a constant 0.5 as the depth).
    let slabAlpha = calculateVolumetricAlpha(baseDepth, fogDensity, viewDotNormal_1, coverage);
    let alpha = slabAlpha + (1.0 - slabAlpha) * mist * 0.5; // mist adds its own coverage

    let px = vec2<i32>(gid.xy);
    textureStore(writeTexture, px, vec4<f32>(shown, alpha));
    textureStore(writeDepthTexture, px, vec4<f32>(baseDepth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, px, vec4<f32>(shown, alpha));
}
