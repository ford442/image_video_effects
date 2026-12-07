// ═══════════════════════════════════════════════════════════════════
//  Cooperative Edge Linking
//  Category: image
//  Features: cooperative-workgroup, edge-linking, segmentation, mouse-driven,
//            audio-reactive, upgraded-rgba, semantic-alpha
//  Complexity: High
//  Upgraded: 2026-11-09, 2026-11-29, 2026-12-07
//  Ideas: gap bridging (link_radius enables diagonal + distance-2 links, 3→9 passes, bridge pixels drawn); chain-size confidence via workgroup atomic member count; per-chain strobe on its own hash(id) rhythm driven by mids; chain terminals (open-end nodes where linking stopped, 8-neighbour count == 1); held-pointer chain pick (atomic flag per root lights the whole linked chain); Canny hysteresis (faint ridge pixels survive only on a chain with a strong member); contrast-polarity shading (bright side lifted, dark side deepened); event-camera contour events (ON/OFF flashes where a kept edge appeared/vanished since the previous frame's field in C — §12.9 I motion mask); junction nodes (crossing number ≥ 3 in the 8-ring)
//  Floor: race-free union-find (double buffer + pointer jump); Edge Glow also scales the chain colour in modes 0/1
//  A packing: diagnostic (gradMag, chainId/256, isEdge = kept edge, alpha); C read back as that field
// ═══════════════════════════════════════════════════════════════════
// Workgroup-Cooperative Edge Linking
// After detecting edges, uses workgroup shared memory to trace edge
// chains across the tile. Connected edges get the same edge ID.
// Audio reactivity modulates edge sensitivity and glow intensity.
// Chunks From: noise.wgsl · Created 2026-04-18
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

var<workgroup> edgeFlags: array<u32, 256>;
// Two label buffers (0..255 and 256..511): each union pass reads one and writes the other, so no
// pass races itself. The final labels end up in the first.
var<workgroup> edgeIds: array<u32, 512>;
// Idea 6: 1 when the chain (root id) holds at least one above-threshold pixel.
var<workgroup> chainStrong: array<atomic<u32>, 256>;
// Idea 2: members per root id, filled after the union passes.
var<workgroup> chainCount: array<atomic<u32>, 256>;
// Idea 5: 1 when any member of the chain (root id) lies under the held pointer.
var<workgroup> chainPicked: array<atomic<u32>, 256>;

// ═══ CHUNK: hash3 (from noise.wgsl) ═══
fn hash3(p: vec2<f32>) -> vec3<f32> {
  let q = vec3<f32>(dot(p, vec2<f32>(127.1, 311.7)),
                    dot(p, vec2<f32>(269.5, 183.3)),
                    dot(p, vec2<f32>(419.2, 371.9)));
  return fract(sin(q) * 43758.5453);
}
// ════════════════════════════════════════

fn hash12(p: vec2<f32>) -> f32 {
    return hash3(p).x;
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

const TAU: f32 = 6.28318530718;

@compute @workgroup_size(16, 16, 1)
fn main(
    @builtin(global_invocation_id) gid: vec3<u32>,
    @builtin(local_invocation_id) lid: vec3<u32>,
    @builtin(local_invocation_index) lidx: u32
) {
    let res = u.config.zw;
    // FIX: no early return before the barriers — out-of-bounds threads take
    // part in every barrier as non-edges and skip only the final stores.
    let inBounds = gid.x < u32(res.x) && gid.y < u32(res.y);
    let uv = (vec2<f32>(gid.xy) + 0.5) / res;
    let texel = 1.0 / res;
    let time = u.config.x;

    // Audio — read from plasmaBuffer[0].xyz as standard (bass, mids, treble)
    let audio  = plasmaBuffer[0].xyz;
    let bass   = audio.x;
    let mid    = audio.y;
    let treble = audio.z;

    // Params — audio-reactive modulation
    let edgeThreshold = mix(0.05, 0.4, u.zoom_params.x) * (1.0 - bass * 0.15);
    let linkRadius = mix(1.0, 3.0, u.zoom_params.y);
    let colorMode = u.zoom_params.z;
    let glowAmount = mix(0.0, 1.0, u.zoom_params.w) * (1.0 + treble * 0.2);

    // Idea 1 (gap bridging): Link Radius was unused. >= 1.5 adds the four
    // diagonal neighbours, >= 2.0 (default) adds distance-2 links across a
    // one-pixel break, and the union passes scale 3 -> 9 with the slider.
    let linkDiag = linkRadius >= 1.5;
    let linkTwo = linkRadius >= 2.0;
    let linkPasses = i32(round(mix(3.0, 9.0, clamp(u.zoom_params.y, 0.0, 1.0))));

    let mousePos = u.zoom_config.yz;
    let isMouseDown = u.zoom_config.w > 0.5;

    // Sobel edge detection
    let src = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
    let c = src.rgb;
    let cxp = textureSampleLevel(readTexture, u_sampler, uv + vec2<f32>(texel.x, 0.0), 0.0).rgb;
    let cxm = textureSampleLevel(readTexture, u_sampler, uv - vec2<f32>(texel.x, 0.0), 0.0).rgb;
    let cyp = textureSampleLevel(readTexture, u_sampler, uv + vec2<f32>(0.0, texel.y), 0.0).rgb;
    let cym = textureSampleLevel(readTexture, u_sampler, uv - vec2<f32>(0.0, texel.y), 0.0).rgb;

    let gx = (cxp - cxm) * 0.5;
    let gy = (cyp - cym) * 0.5;
    let gradMag = length(gx) + length(gy);

    // ── Idea 6: hysteresis, first half. Strong = above the slider threshold (HEAD's edge test). Weak =
    // a ridge pixel above a lower threshold; Link Radius lowers that floor (a longer reach for linking).
    let lowThreshold = edgeThreshold * mix(0.78, 0.32, clamp(u.zoom_params.y, 0.0, 1.0));
    let isStrong = (gradMag > edgeThreshold) && inBounds;
    var isWeak = false;
    if (!isStrong && inBounds && gradMag > lowThreshold) {
        // Non-maximum suppression along the dominant gradient axis: the central difference here beats
        // the ones one pixel either way (>= one side, > the other, so a 2 px step edge keeps exactly
        // one) and stands clear of them, so the plateau of a smooth ramp (a specular highlight, a
        // banded sky) is not a contour. Taps come from the texture: no tile seams.
        let alongX = length(gx) >= length(gy);
        let axis = select(vec2<f32>(0.0, texel.y), vec2<f32>(texel.x, 0.0), alongX);
        let fwd2 = textureSampleLevel(readTexture, u_sampler, uv + axis * 2.0, 0.0).rgb;
        let bwd2 = textureSampleLevel(readTexture, u_sampler, uv - axis * 2.0, 0.0).rgb;
        let gHere = select(length(gy), length(gx), alongX);
        let gFwd = length(fwd2 - c) * 0.5;
        let gBwd = length(c - bwd2) * 0.5;
        isWeak = gHere >= gFwd && gHere > gBwd && gHere - 0.5 * (gFwd + gBwd) > 0.2 * gHere;
    }
    let isCandidate = isStrong || isWeak;

    // Store in shared memory
    edgeFlags[lidx] = select(0u, 1u, isCandidate);
    edgeIds[lidx] = lidx; // Initially each edge is its own component
    atomicStore(&chainStrong[lidx], 0u);
    atomicStore(&chainCount[lidx], 0u);
    atomicStore(&chainPicked[lidx], 0u);
    workgroupBarrier();

    let lx = lid.x;
    let ly = lid.y;
    let r = lidx + 1u;
    let l = lidx - 1u;
    let u_idx = lidx - 16u;
    let d = lidx + 16u;

    // Union-Find style linking within workgroup
    // Iteratively link connected candidates (4-connectivity, plus the bridging
    // neighbours when Link Radius enables them). Fixed 10-iteration loop so
    // the barriers sit in uniform control flow; passes beyond linkPasses just carry labels over.
    // Each pass only READS buffer `rd` and only WRITES the other one: the result no longer
    // depends on the order the GPU runs the threads in.
    for (var iter = 0u; iter < 10u; iter = iter + 1u) {
        let rd = (iter & 1u) * 256u;
        var minId = edgeIds[rd + lidx];
        if (isCandidate && i32(iter) < linkPasses) {

            // Check neighbors
            if (lx < 15u && edgeFlags[r] == 1u) { minId = min(minId, edgeIds[rd + r]); }
            if (lx > 0u && edgeFlags[l] == 1u) { minId = min(minId, edgeIds[rd + l]); }
            if (ly > 0u && edgeFlags[u_idx] == 1u) { minId = min(minId, edgeIds[rd + u_idx]); }
            if (ly < 15u && edgeFlags[d] == 1u) { minId = min(minId, edgeIds[rd + d]); }

            if (linkDiag) {
                if (lx < 15u && ly > 0u && edgeFlags[u_idx + 1u] == 1u) { minId = min(minId, edgeIds[rd + u_idx + 1u]); }
                if (lx > 0u && ly > 0u && edgeFlags[u_idx - 1u] == 1u) { minId = min(minId, edgeIds[rd + u_idx - 1u]); }
                if (lx < 15u && ly < 15u && edgeFlags[d + 1u] == 1u) { minId = min(minId, edgeIds[rd + d + 1u]); }
                if (lx > 0u && ly < 15u && edgeFlags[d - 1u] == 1u) { minId = min(minId, edgeIds[rd + d - 1u]); }
            }
            if (linkTwo) {
                if (lx < 14u && edgeFlags[lidx + 2u] == 1u) { minId = min(minId, edgeIds[rd + lidx + 2u]); }
                if (lx > 1u && edgeFlags[lidx - 2u] == 1u) { minId = min(minId, edgeIds[rd + lidx - 2u]); }
                if (ly > 1u && edgeFlags[lidx - 32u] == 1u) { minId = min(minId, edgeIds[rd + lidx - 32u]); }
                if (ly < 14u && edgeFlags[lidx + 32u] == 1u) { minId = min(minId, edgeIds[rd + lidx + 32u]); }
            }

            // Pointer jump: adopt the label my label already holds (doubles the reach per pass).
            minId = min(minId, edgeIds[rd + minId]);
        }
        edgeIds[(256u - rd) + lidx] = minId;
        workgroupBarrier();
    }

    // A weak pixel must also be a continuation (two linked candidates around it, one at a tile
    // border), not a one-neighbour spur hanging off a strong pixel: that is what sensor noise makes.
    // (Counted here, while every thread still sees the candidate flags.)
    var support = 0u;
    if (isWeak) {
        for (var dy = -1; dy <= 1; dy = dy + 1) {
            for (var dx = -1; dx <= 1; dx = dx + 1) {
                let n = vec2<i32>(i32(lx) + dx, i32(ly) + dy);
                if ((dx != 0 || dy != 0) && all(n >= vec2<i32>(0)) && all(n < vec2<i32>(16))) {
                    support += edgeFlags[u32(n.y) * 16u + u32(n.x)];
                }
            }
        }
    }
    let onBorder = lx == 0u || lx == 15u || ly == 0u || ly == 15u;
    let continues = support >= select(2u, 1u, onBorder);

    // ── Idea 6: hysteresis, second half. A strong member flags its root; weak members survive only
    // on a flagged chain, so faint continuations of a real contour are kept and faint noise is not.
    let rootId = edgeIds[lidx];
    if (isStrong) { atomicStore(&chainStrong[rootId], 1u); }
    workgroupBarrier();
    let kept = isStrong || (isWeak && continues && atomicLoad(&chainStrong[rootId]) == 1u);
    let isEdge = select(0u, 1u, kept);
    edgeFlags[lidx] = isEdge;   // nobody reads the flags between this barrier pair
    workgroupBarrier();

    // Idea 1: a non-edge pixel sitting in a one-pixel break between two edges
    // (left+right or up+down) is a bridge pixel; it is drawn at half strength
    // in the chain colour so the join is visible, not just an id merge.
    let hasL = lx > 0u && edgeFlags[l] == 1u;
    let hasR = lx < 15u && edgeFlags[r] == 1u;
    let hasU = ly > 0u && edgeFlags[u_idx] == 1u;
    let hasD = ly < 15u && edgeFlags[d] == 1u;
    let isBridge = linkTwo && isEdge == 0u && inBounds && ((hasL && hasR) || (hasU && hasD));

    // A bridge pixel borrows the id of the chain it joins; a dropped candidate is a plain non-edge.
    var myEdgeId = select(lidx, rootId, kept);
    if (isBridge) {
        myEdgeId = select(edgeIds[u_idx], edgeIds[l], hasL && hasR);
    }

    // Idea 2 (chain-size confidence): count members per root id, then read the
    // size of this pixel's chain. Long chains glow fully, fragments are dim.
    // Pointer test moved up so the pick can ride the same barrier as the count.
    let mouseDist = length(uv - mousePos);
    let mouseInfluence = exp(-mouseDist * mouseDist * 1000.0);
    if (isEdge == 1u) {
        atomicAdd(&chainCount[myEdgeId], 1u);
        // ── Idea 5: chain pick — a held pointer touching any member flags the
        // whole linked chain, so the selection follows the union-find result
        // instead of lighting only a disc of pixels.
        if (isMouseDown && mouseInfluence > 0.01) {
            atomicStore(&chainPicked[myEdgeId], 1u);
        }
    }
    workgroupBarrier();
    let chainSize = f32(atomicLoad(&chainCount[myEdgeId]));
    let confidence = smoothstep(2.0, 16.0, chainSize);
    let confGain = mix(0.35, 1.0, confidence);
    let picked = atomicLoad(&chainPicked[myEdgeId]) == 1u && (isEdge == 1u || isBridge);

    // ── Idea 4: chain terminals — an edge pixel with exactly one linked
    // neighbour (8-connected) is an open end of its chain, i.e. where linking
    // stopped. Ends get a bright node so the topology of each chain is visible.
    var nbr = 0u;
    if (hasL) { nbr += 1u; }
    if (hasR) { nbr += 1u; }
    if (hasU) { nbr += 1u; }
    if (hasD) { nbr += 1u; }
    if (lx < 15u && ly > 0u && edgeFlags[u_idx + 1u] == 1u) { nbr += 1u; }
    if (lx > 0u && ly > 0u && edgeFlags[u_idx - 1u] == 1u) { nbr += 1u; }
    if (lx < 15u && ly < 15u && edgeFlags[d + 1u] == 1u) { nbr += 1u; }
    if (lx > 0u && ly < 15u && edgeFlags[d - 1u] == 1u) { nbr += 1u; }
    // Tile-border pixels are skipped: their neighbours sit in another workgroup,
    // so every seam would otherwise read as a false open end.
    let interior = lx > 0u && lx < 15u && ly > 0u && ly < 15u;
    // Nodes mark where a strong chain stops; faint recovered ends are left to fade out.
    let isTerminal = isEdge == 1u && isStrong && nbr == 1u && interior;

    // ── Idea 9: junction nodes. The other topological feature of a linked contour: where it branches.
    // Crossing number = 0->1 transitions walking the 8-ring; a line (even a 2 px thick one) gives 2,
    // a T / Y junction or a crossing gives >= 3. Interior strong pixels only (the ring is in-tile).
    var crossings = 0u;
    if (interior && isEdge == 1u && isStrong) {
        var ringX = array<i32, 8>(-1, 0, 1, 1, 1, 0, -1, -1);
        var ringY = array<i32, 8>(-1, -1, -1, 0, 1, 1, 1, 0);
        var last = edgeFlags[u32(i32(ly) + ringY[7]) * 16u + u32(i32(lx) + ringX[7])];
        for (var k = 0; k < 8; k = k + 1) {
            let cur = edgeFlags[u32(i32(ly) + ringY[k]) * 16u + u32(i32(lx) + ringX[k])];
            if (cur == 1u && last == 0u) { crossings += 1u; }
            last = cur;
        }
    }
    let isJunction = crossings >= 3u;

    let edgeIdHash = hash12(vec2<f32>(f32(myEdgeId % 16u), f32(myEdgeId / 16u)));

    // Idea 3 (per-chain strobe): every chain flickers on its own rhythm
    // (rate and phase from hash(id)); mids deepen the flicker from a 10%
    // shimmer at idle to a hard strobe on a loud mix.
    let strobeRate = (1.5 + edgeIdHash * 4.0) * (1.0 + mid * 2.0);
    let strobeDepth = 0.10 + mid * 0.55;
    let strobe = 1.0 - strobeDepth * (0.5 + 0.5 * sin(time * strobeRate + edgeIdHash * TAU));

    // Edge presence for the overlays: full for strong edges, reduced for hysteresis-recovered
    // continuations (so they read as recovered), half for bridge pixels.
    let edgeMix = select(select(0.0, 0.5, isBridge), select(1.0, 0.65, isWeak), isEdge == 1u);
    let chainGain = confGain * strobe;

    // ── Idea 7: contrast polarity. An edge has a bright side and a dark side; compare this pixel with
    // its four neighbours (taps the Sobel already holds) and paint the chain colour lifted on the
    // bright side, deepened on the dark side, so each chain also shows which way its contrast runs.
    let lumW = vec3<f32>(0.299, 0.587, 0.114);
    let side = smoothstep(-0.03, 0.03, dot(c - 0.25 * (cxp + cxm + cyp + cym), lumW));
    let polarLift = select(0.0, 0.24 * side, isEdge == 1u);
    let polarGain = select(1.0, mix(0.62, 1.08, side), isEdge == 1u);
    // Edge Glow drives the glow band in mode 2; in modes 0/1 it scales the chain colour
    // (1.0 at the 0.5 default).
    let inkGain = polarGain * (0.6 + 0.8 * clamp(u.zoom_params.w, 0.0, 1.0));

    // Branchless color mode selection using select()
    let isMode0 = colorMode < 0.33;
    let isMode1 = colorMode >= 0.33 && colorMode < 0.66;

    // Mode 0: Edge-ID rainbow
    let hue0 = f32(myEdgeId) / 256.0 + time * 0.05;
    let edgeColor = vec3<f32>(
        0.5 + 0.5 * cos(TAU * (hue0 + 0.0)),
        0.5 + 0.5 * cos(TAU * (hue0 + 0.33)),
        0.5 + 0.5 * cos(TAU * (hue0 + 0.67))
    );
    let outColor0 = mix(c, mix(edgeColor, vec3<f32>(1.0), polarLift) * chainGain * inkGain, edgeMix);

    // Mode 1: Gradient direction coloring
    let angle1 = atan2(gy.g, gx.g) / TAU + 0.5;
    let dirColor = vec3<f32>(
        0.5 + 0.5 * cos(TAU * angle1),
        0.5 + 0.5 * cos(TAU * (angle1 + 0.33)),
        0.5 + 0.5 * cos(TAU * (angle1 + 0.67))
    );
    let dirTone = mix(dirColor, vec3<f32>(1.0), polarLift) * mix(1.0, chainGain * inkGain, edgeMix);
    // A recovered continuation sits below the gradient ramp, so give it its own presence.
    let dirMix = max(smoothstep(0.0, edgeThreshold * 2.0, gradMag), select(0.0, edgeMix, isWeak && isEdge == 1u));
    let outColor1 = mix(c, dirTone, dirMix);

    // Mode 2: Glow edges on original
    // FIX: HEAD's exp(-gradMag^2 * 4) peaked on flat areas; the glow now peaks
    // where the gradient sits on the threshold (band width ~0.1 in gradMag).
    let gradOff = gradMag - edgeThreshold;
    let edgeGlow = exp(-gradOff * gradOff * 50.0) * glowAmount;
    let glowColor = vec3<f32>(1.0, 0.9, 0.6) * edgeGlow * mix(1.0, chainGain, edgeMix);
    let recovered = select(0.0, 0.35, isWeak && isEdge == 1u)
                  + select(0.0, 0.45 * side, isEdge == 1u);   // Idea 7 in glow mode: lit side
    let outColor2 = c + glowColor * smoothstep(0.0, edgeThreshold * 2.0, gradMag)
                      + vec3<f32>(1.0, 0.9, 0.6) * recovered * chainGain * glowAmount;

    let outColor = select(
        select(outColor2, outColor1, isMode1),
        outColor0,
        isMode0
    );

    // Mouse interaction — branchless via select()
    let mouseActive = isMouseDown && (isEdge == 1u) && (mouseInfluence > 0.01);
    let mouseBoost = select(vec3<f32>(0.0), vec3<f32>(0.3, 0.6, 1.0) * mouseInfluence, mouseActive);
    // ACES only where the neon runs hot; the untouched passthrough photo
    // (outColor == c on flat areas) keeps its HEAD tonality.
    // Idea 5: the picked chain glows cyan along its full length.
    let pickBoost = select(vec3<f32>(0.0), vec3<f32>(0.25, 0.7, 1.0) * (0.6 + bass * 0.4), picked);
    // Idea 4: terminal nodes in the chain colour, pulsing with treble.
    let nodeCol = mix(vec3<f32>(1.0), edgeColor, 0.5) * (0.8 + treble * 0.8) * confGain;
    let termBoost = select(vec3<f32>(0.0), nodeCol, isTerminal);
    // Idea 9: junctions in the complementary chain hue, same treble pulse as the terminals.
    let juncCol = mix(vec3<f32>(1.0), vec3<f32>(1.0) - edgeColor, 0.6) * (0.8 + treble * 0.8) * confGain;
    let juncBoost = select(vec3<f32>(0.0), juncCol, isJunction);

    // ── Idea 8: event-camera contour events (the C read). C is last frame's diagnostic field (this
    // file's A packing): x = gradMag, z = kept edge. Like a dynamic-vision sensor, only CHANGES fire:
    // ON = a kept edge that was not an edge last frame and whose gradient rose (warm flash), OFF = an
    // edge that vanished and whose gradient fell (cool ghost where the contour just was). A still
    // photo fires nothing and stays exactly as before. The field in A is unchanged, so there is no
    // feedback loop; a zero or foreign C fires events for one frame at most.
    let cPix = clamp(vec2<i32>(gid.xy), vec2<i32>(0), vec2<i32>(res) - vec2<i32>(1));
    let prevField = textureLoad(dataTextureC, cPix, 0);
    // A foreign picture in C (slot switch) is not this field: z is exactly 0 or 1 and y * 256 is a
    // whole chain id < 256 only in our own packing, so anything else fires no events.
    let idF = prevField.y * 256.0;
    let fieldOk = (prevField.z == 0.0 || prevField.z == 1.0) && idF >= 0.0 && idF < 256.0
                  && abs(idF - round(idF)) < 1e-3;
    let wasEdge = prevField.z > 0.5;
    let dGrad = gradMag - prevField.x;
    let evGate = 0.25 * edgeThreshold;
    let onEvent = fieldOk && kept && !wasEdge && dGrad > evGate;
    var offEvent = fieldOk && inBounds && !kept && wasEdge && dGrad < -evGate;
    if (offEvent) {
        // A contour is thin: if last frame's field is "edge" 3 px away in all four directions this is
        // a filled region (a foreign picture), not a contour that moved away.
        let hi = vec2<i32>(res) - vec2<i32>(1);
        let filled = textureLoad(dataTextureC, clamp(cPix + vec2<i32>(3, 0), vec2<i32>(0), hi), 0).z > 0.5
                  && textureLoad(dataTextureC, clamp(cPix - vec2<i32>(3, 0), vec2<i32>(0), hi), 0).z > 0.5
                  && textureLoad(dataTextureC, clamp(cPix + vec2<i32>(0, 3), vec2<i32>(0), hi), 0).z > 0.5
                  && textureLoad(dataTextureC, clamp(cPix - vec2<i32>(0, 3), vec2<i32>(0), hi), 0).z > 0.5;
        offEvent = !filled;
    }
    let evStrength = clamp(abs(dGrad) / max(edgeThreshold, 1e-3), 0.0, 1.0) * (0.5 + 0.5 * clamp(u.zoom_params.w, 0.0, 1.0));
    let eventBoost = select(vec3<f32>(0.0), vec3<f32>(1.0, 0.55, 0.2), onEvent) * evStrength
                   + select(vec3<f32>(0.0), vec3<f32>(0.2, 0.5, 1.0), offEvent) * evStrength * 0.8;

    let linRGB = clamp(outColor + mouseBoost + pickBoost + termBoost + juncBoost + eventBoost, vec3<f32>(0.0), vec3<f32>(16.0));
    let hot = smoothstep(0.7, 1.5, max(linRGB.r, max(linRGB.g, linRGB.b)));
    let finalRGB = mix(linRGB, acesToneMap(linRGB), hot);

    // Proper alpha computation — source alpha blended with edge presence,
    // scaled by chain confidence so fragments are also less opaque.
    let alpha = saturate(src.a * (0.3 + edgeMix * 0.7 * confGain + gradMag * 0.5
                         + select(0.0, 0.3, isTerminal) + select(0.0, 0.3, picked)
                         + select(0.0, 0.3, isJunction) + select(0.0, 0.3, onEvent || offEvent)));

    if (!inBounds) { return; }
    textureStore(writeTexture, gid.xy, vec4<f32>(finalRGB, alpha));
    textureStore(dataTextureA, gid.xy, vec4<f32>(gradMag, f32(myEdgeId) / 256.0, f32(isEdge), alpha));
    let depth_in = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    textureStore(writeDepthTexture, gid.xy, vec4<f32>(depth_in, 0.0, 0.0, 0.0));
}
