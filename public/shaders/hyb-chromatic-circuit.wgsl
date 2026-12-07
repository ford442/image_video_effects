// ═══════════════════════════════════════════════════════════════════
//  hyb-chromatic-circuit
//  Category: hybrid
//  Features: hex-grid, trace-edges, chromatic-aberration, pulse-glow,
//            alpha-passthrough, depth-passthrough, audio-reactive, upgraded-rgba
//  Upgraded: 2026-09-10, 2026-11-20, 2026-11-29, 2026-12-07
//  Ideas: neighbor-gated traces; traveling packet along segment h; via pads with annular ring and drill (PCB via, pad grows with node degree); copper-ridge bevel under solder mask (SDF cross-section normal, §12.2E); directed nets (driver/receiver and phase from both end-node hashes, packet crosses the whole trace, receiver pad flashes on arrival); ground pour under solder mask whose clearance follows every trace and pad; series AC-coupling chip capacitors across some net midpoints; RC discharge tail behind each packet (trace charge bleeding off, C read); thermal-relief spokes tying ground vias into the pour
//  A packing: A.rgb = ACES display RGB (= writeTexture rgb); A.a = −(line charge) − 1e-4 (C.a < 0 marks own history;
//             writeTexture alpha unchanged)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn hash12(p: vec2<f32>) -> f32 {
    var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
    p3 = p3 + dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

fn nearestHexCenter(uv: vec2<f32>, scale: f32) -> vec2<f32> {
    let r = vec2<f32>(1.0, 1.7320508);
    let h = r * 0.5;
    let uvScaled = uv * scale;
    let uvA = uvScaled / r;
    let idA = floor(uvA + 0.5);
    let uvB = (uvScaled - h) / r;
    let idB = floor(uvB + 0.5);
    let centerA = idA * r;
    let centerB = idB * r + h;
    let distA = distance(uvScaled, centerA);
    let distB = distance(uvScaled, centerB);
    return select(centerB, centerA, distA < distB);
}

fn sdSegment2(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>) -> vec2<f32> {
    let pa = p - a;
    let ba = b - a;
    let h = clamp(dot(pa, ba) / (dot(ba, ba) + 1e-6), 0.0, 1.0);
    return vec2<f32>(length(pa - ba * h), h);
}

fn glow(dist: f32, radius: f32, intensity: f32) -> f32 {
    return exp(-dist * dist / max(radius * radius, 1e-6)) * intensity;
}

fn hsv2rgb(h: f32, s: f32, v: f32) -> vec3<f32> {
    let k = vec3<f32>(1.0, 2.0 / 3.0, 1.0 / 3.0);
    let p = abs(fract(vec3<f32>(h) + k) * 6.0 - vec3<f32>(3.0));
    return v * mix(vec3<f32>(1.0), clamp(p - vec3<f32>(1.0), vec3<f32>(0.0), vec3<f32>(1.0)), s);
}

// Lattice cell of a hex centre. Centres divide to whole or half numbers, and the
// .866025 offset literal lands just under sqrt3/2, so a bare floor() read the row
// below for upward neighbours and drew one half of a trace without the other.
fn cellKey(c: vec2<f32>, r: vec2<f32>) -> vec2<f32> {
    return floor(c / r + vec2<f32>(0.25));
}

// The neighbouring node's own hash: >= 0.35 means it is populated.
fn neighborHash(center: vec2<f32>, offset: vec2<f32>, r: vec2<f32>) -> f32 {
    let nid = cellKey(center + offset, r);
    return hash12(nid + vec2<f32>(37.0, 17.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let dims = u.config.zw;
    let coord = vec2<i32>(gid.xy);
    if (gid.x >= u32(dims.x) || gid.y >= u32(dims.y)) {
        return;
    }

    let uv = (vec2<f32>(coord) + 0.5) / dims;
    let src = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;

    let time = u.config.x;
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;
    let zp = clamp(u.zoom_params, vec4<f32>(0.0), vec4<f32>(1.0));
    let gridScale = mix(4.0, 32.0, zp.x);
    let traceWidth = mix(0.02, 0.12, zp.y);
    let chromaSpread = mix(0.0, 0.05, zp.z);
    let effectMix = mix(0.0, 1.0, zp.w);

    let hexUV = uv * gridScale;
    let center = nearestHexCenter(uv, gridScale);
    let local = hexUV - center;

    let r = vec2<f32>(1.0, 1.7320508);
    let q = abs(local);
    let hexDist = max(q.x * 0.5 + q.y * 0.866025, q.x);
    let edgeDist = 0.5 - hexDist;
    let hexEdge = 1.0 - smoothstep(0.0, 0.08, edgeDist);

    let cellId = cellKey(center, r);
    let rnd = hash12(cellId + vec2<f32>(37.0, 17.0));
    let selfGate = step(0.35, rnd);

    let n0 = vec2<f32>(1.0, 0.0);
    let n1 = vec2<f32>(0.5, 0.866025);
    let n2 = vec2<f32>(-0.5, 0.866025);
    let n3 = vec2<f32>(-1.0, 0.0);
    let n4 = vec2<f32>(-0.5, -0.866025);
    let n5 = vec2<f32>(0.5, -0.866025);

    let s0 = sdSegment2(hexUV, center, center + n0);
    let s1 = sdSegment2(hexUV, center, center + n1);
    let s2 = sdSegment2(hexUV, center, center + n2);
    let s3 = sdSegment2(hexUV, center, center + n3);
    let s4 = sdSegment2(hexUV, center, center + n4);
    let s5 = sdSegment2(hexUV, center, center + n5);

    let h0 = neighborHash(center, n0, r);
    let h1 = neighborHash(center, n1, r);
    let h2 = neighborHash(center, n2, r);
    let h3 = neighborHash(center, n3, r);
    let h4 = neighborHash(center, n4, r);
    let h5 = neighborHash(center, n5, r);
    let ng0 = step(0.35, h0);
    let ng1 = step(0.35, h1);
    let ng2 = step(0.35, h2);
    let ng3 = step(0.35, h3);
    let ng4 = step(0.35, h4);
    let ng5 = step(0.35, h5);
    let g0 = selfGate * ng0;
    let g1 = selfGate * ng1;
    let g2 = selfGate * ng2;
    let g3 = selfGate * ng3;
    let g4 = selfGate * ng4;
    let g5 = selfGate * ng5;

    var traceMask = 0.0;
    var pulseGlow = 0.0;
    var packet = 0.0;
    var bevel = 0.0;
    let pulsePhase = time * 1.5 + cellId.x * 0.7 + cellId.y * 0.5;
    let pulse = 0.5 + 0.5 * sin(pulsePhase);
    // Packet clock from time alone (absolute time × live treble teleported the packets);
    // treble now stretches the packet instead.
    let packetFall = 14.0 - 7.0 * clamp(treble, 0.0, 1.0);
    let aa = gridScale * 1.5 / max(dims.y, 1.0);
    var launch = 0.0;
    var arrive = 0.0;

    // Node values for the nets (ideas 3, 5). The two offset lattices share cell ids, so a
    // lattice tag keeps their twin edges apart. n0 / n3 stay on this lattice, the other
    // four cross to the second one.
    let tagSame = 0.5 * fract(center.x); // 0 or 0.25
    let tagCross = 0.25 - tagSame;
    let selfVal = rnd + tagSame;
    let v0 = h0 + tagSame;
    let v1 = h1 + tagCross;
    let v2 = h2 + tagCross;
    let v3 = h3 + tagSame;
    let v4 = h4 + tagCross;
    let v5 = h5 + tagCross;
    // x = distance, y = h along the segment, z = gate, w = the far node's value
    let segs = array<vec4<f32>, 6>(
        vec4<f32>(s0.x, s0.y, g0, v0),
        vec4<f32>(s1.x, s1.y, g1, v1),
        vec4<f32>(s2.x, s2.y, g2, v2),
        vec4<f32>(s3.x, s3.y, g3, v3),
        vec4<f32>(s4.x, s4.y, g4, v4),
        vec4<f32>(s5.x, s5.y, g5, v5)
    );
    let dirs = array<vec2<f32>, 6>(n0, n1, n2, n3, n4, n5);
    // Fixed key light for the solder-mask relief (uv has y down, so this is upper-left).
    let lightDir = vec2<f32>(-0.7071068, -0.7071068);
    for (var i = 0; i < 6; i = i + 1) {
        let dist = segs[i].x;
        let h = segs[i].y;
        let gate = segs[i].z;
        let m = (1.0 - smoothstep(0.0, traceWidth, dist)) * gate;
        // ── Idea 2: copper-ridge bevel. The pixel's offset from this segment's centreline
        // (local - n*h) is the cross-section direction of the trace; the ridge height is the
        // trace profile itself, whose slope 4t(1-t) peaks at half-width. Lit side > 0.
        let off = (local - dirs[i] * h) / max(dist, 1e-4);
        let tw = clamp(dist / max(traceWidth, 1e-4), 0.0, 1.0);
        let ridge = dot(off, lightDir) * 4.0 * tw * (1.0 - tw);
        bevel = select(bevel, ridge, m > traceMask);
        traceMask = max(traceMask, m);
        pulseGlow = max(pulseGlow, glow(dist, traceWidth * 2.5, 1.2) * pulse * gate);
        // ── Idea 3: directed nets. Both ends know both node values, so their sum (the same
        // from either pad) gives one phase, and their order one direction: the packet leaves
        // the driver (along = 0), crosses the midpoint and enters the receiver (along = 1).
        let farVal = segs[i].w;
        let netSum = selfVal + farVal;
        let netPhase = fract(netSum * 7.13);
        // The hash is coarse enough to tie now and then; the two ends see opposite i.
        let leads = selfVal > farVal || (selfVal == farVal && i < 3);
        let selfDrives = leads != (fract(netSum * 5.17) < 0.5);
        let along = select(1.0 - h, h, selfDrives);
        let head = fract(time * (0.55 / 1.3) + netPhase) * 1.3; // 1..1.3 = off the end, in the pad
        packet = max(packet, exp(-abs(along - head) * packetFall) * (1.0 - smoothstep(0.0, traceWidth * 1.4, dist)) * gate);
        // Pad events: the driver flares as the packet leaves, the receiver as it lands.
        let since = select(head - 1.0, head, selfDrives);
        let flare = exp(-since * select(9.0, 7.0, selfDrives)) * step(0.0, since) * gate;
        launch = max(launch, select(0.0, flare, selfDrives));
        arrive = max(arrive, select(flare, 0.0, selfDrives));
    }

    // Projections on the three lattice axes (n3..n5 are n0..n2 reversed).
    let proj = vec3<f32>(dot(local, n0), dot(local, n1), dot(local, n2));
    let axisReach = abs(proj);

    // ── Idea 5: series chip capacitor (AC coupling) across about one net in eight, centred
    // on the shared midpoint so both pads' halves line up: tan ceramic body, two tinned end
    // caps a shade wider (the solder fillet), a lit shoulder and a contact shadow. It is laid
    // out in pixels, so it stays square to its trace although the lattice stretches with the
    // frame. A chip pixel always belongs to the net whose direction it lies nearest.
    let on0 = axisReach.x >= max(axisReach.y, axisReach.z);
    let on1 = !on0 && axisReach.y >= axisReach.z;
    let along3 = select(select(proj.z, proj.y, on1), proj.x, on0);
    let backward = along3 < 0.0;
    let axisFwd = select(select(n2, n1, on1), n0, on0);
    let netAxis = select(axisFwd, -axisFwd, backward);
    let farVal = select(select(select(v2, v1, on1), v0, on0), select(select(v5, v4, on1), v3, on0), backward);
    let netGate = select(select(select(g2, g1, on1), g0, on0), select(select(g5, g4, on1), g3, on0), backward);
    // Squared before the hash: a linear one lines chips up along the twin-node diagonals.
    let chipSum = selfVal + farVal;
    let hasChip = step(fract(chipSum * chipSum * 29.7), 0.12) * netGate;
    let pxUnit = dims / gridScale; // pixels per lattice unit, x and y
    let unit = min(pxUnit.x, pxUnit.y);
    let chipDir = normalize(netAxis * pxUnit);
    let chipRel = (local - netAxis * 0.5) * pxUnit;
    var chipSide = vec2<f32>(-chipDir.y, chipDir.x);
    chipSide = select(-chipSide, chipSide, dot(chipSide, lightDir) >= 0.0); // toward the light
    let halfL = 0.21 * unit;
    let capFrom = 0.11 * unit;
    let halfW = (traceWidth * 0.6 + 0.075) * unit;
    let cAlong = abs(dot(chipRel, chipDir));
    let cSide = dot(chipRel, chipSide);
    let chipCap = smoothstep(capFrom - 0.7, capFrom + 0.7, cAlong);
    let chipBox = max(cAlong - halfL, abs(cSide) - halfW - chipCap * 0.025 * unit);
    let chipCover = (1.0 - smoothstep(-0.7, 0.7, chipBox)) * hasChip;
    let castBox = max(cAlong - halfL, abs(cSide + 0.07 * unit) - halfW); // pushed away from the light
    let chipShadow = (1.0 - smoothstep(-1.0, 1.6, castBox)) * hasChip * (1.0 - chipCover);

    let texel = 1.0 / dims;
    // u_sampler repeats: offset taps stop half a texel inside so they never wrap round.
    let uvMin = texel * 0.5;
    let uvMax = vec2<f32>(1.0) - texel * 0.5;
    let cR = textureSampleLevel(readTexture, u_sampler, clamp(uv + vec2<f32>(texel.x, 0.0), uvMin, uvMax), 0.0).rgb;
    let cU = textureSampleLevel(readTexture, u_sampler, clamp(uv + vec2<f32>(0.0, texel.y), uvMin, uvMax), 0.0).rgb;
    let luma = dot(src.rgb, vec3<f32>(0.333));
    let lumaR = dot(cR, vec3<f32>(0.333));
    let lumaU = dot(cU, vec3<f32>(0.333));
    let dLx = luma - lumaR;
    let dLy = luma - lumaU;
    let imgEdge = sqrt(dLx * dLx + dLy * dLy); // rescue: pow(negative, 2.0) is undefined, squares are not
    let edgeBoost = smoothstep(0.05, 0.25, imgEdge);

    let grad = normalize(hexUV - center + vec2<f32>(1e-4));
    let rUV = clamp(uv + grad * chromaSpread, uvMin, uvMax);
    let bUV = clamp(uv - grad * chromaSpread, uvMin, uvMax);
    let chroma = vec3<f32>(
        textureSampleLevel(readTexture, u_sampler, rUV, 0.0).r,
        src.g,
        textureSampleLevel(readTexture, u_sampler, bUV, 0.0).b
    );

    let hue = fract(rnd * 0.2 + time * 0.08 + pulse * 0.15);
    let circuitCol = hsv2rgb(hue, 0.85, 1.0);
    // ── Idea 2 (apply): the lit shoulder of the ridge brightens, the shaded one dims,
    // and a short specular (bevel^4, squares only) rides the lit edge like mask sheen.
    let ridgeLit = 1.0 + 0.6 * bevel;
    let spec2 = max(bevel, 0.0) * max(bevel, 0.0);
    let sheen = vec3<f32>(1.0, 0.96, 0.88) * spec2 * spec2 * traceMask * 0.5;
    let traceCol = circuitCol * (traceMask * ridgeLit + pulseGlow * 0.6 + packet * (1.1 + bass * 0.4)) * (1.0 + edgeBoost * 1.5) + sheen;
    let hexFill = circuitCol * hexEdge * 0.12 * edgeBoost;

    // ── Idea 1: via pad with annular ring and drill at every live node. A node is live when
    // at least one gated trace leaves it (selfGate*neighborGate already counted in g0..g5);
    // the pad grows with how many traces land on it, the drill punches through the layer.
    let degree = g0 + g1 + g2 + g3 + g4 + g5;
    let nodeLive = step(0.5, degree);
    let nodeR = length(local);
    let padR = traceWidth * (1.9 + 0.1 * degree);
    let drillR = padR * 0.42;
    let padDisc = 1.0 - smoothstep(padR - aa, padR + aa, nodeR);
    let drillDisc = 1.0 - smoothstep(drillR - aa, drillR + aa, nodeR);
    let annulus = max(padDisc - drillDisc, 0.0) * nodeLive;
    let hole = drillDisc * nodeLive;
    let padRim = smoothstep(padR - 3.0 * aa, padR - aa, nodeR) * annulus;
    // Idea 3 (apply): the driver pad flares as its packet leaves (HEAD flare), the
    // receiver pad flashes pale as one lands.
    let padCol = circuitCol * annulus * (0.85 + 0.5 * pulse + launch * (1.0 + bass * 0.4))
               + vec3<f32>(1.0, 0.96, 0.88) * (padRim * 0.18 + annulus * arrive * 0.9);

    // ── Idea 4: ground pour under solder mask. Copper floods everything that keeps its
    // clearance from the nets. The distance is to the real copper: the traces from this node,
    // the six ring traces between its neighbours (lines at the apothem, normals at 30° + 60°k)
    // and every populated pad. Any other copper is farther off than a neighbour pad, so the
    // field agrees across cell borders and no cell outline shows.
    let own3 = min(vec3<f32>(s0.x, s1.x, s2.x) + (vec3<f32>(1.0) - vec3<f32>(g0, g1, g2)) * 4.0,
                   vec3<f32>(s3.x, s4.x, s5.x) + (vec3<f32>(1.0) - vec3<f32>(g3, g4, g5)) * 4.0);
    let traceDist = min(own3.x, min(own3.y, own3.z)); // nearest trace leaving this node
    let ringProj = vec3<f32>(dot(local, vec2<f32>(0.866025, 0.5)), local.y, dot(local, vec2<f32>(-0.866025, 0.5)));
    let ring3 = min(vec3<f32>(0.866025) - ringProj + (vec3<f32>(1.0) - vec3<f32>(ng0 * ng1, ng1 * ng2, ng2 * ng3)) * 4.0,
                    vec3<f32>(0.866025) + ringProj + (vec3<f32>(1.0) - vec3<f32>(ng3 * ng4, ng4 * ng5, ng5 * ng0)) * 4.0);
    let r2n = dot(local, local); // squared distance to this node
    let pad3 = min(vec3<f32>(r2n + 1.0) - 2.0 * proj + (vec3<f32>(1.0) - vec3<f32>(ng0, ng1, ng2)) * 16.0,
                   vec3<f32>(r2n + 1.0) + 2.0 * proj + (vec3<f32>(1.0) - vec3<f32>(ng3, ng4, ng5)) * 16.0);
    let pad2 = min(min(pad3.x, pad3.y), min(pad3.z, r2n + (1.0 - selfGate) * 16.0));
    let padDist = sqrt(max(pad2, 0.0)) - traceWidth * 1.2; // pads are wider than traces
    let copperDist = min(min(traceDist, padDist), min(ring3.x, min(ring3.y, ring3.z)));
    let pourEdge = max(aa, 0.012);
    let pour = smoothstep(0.31 - pourEdge, 0.31 + pourEdge, copperDist);
    let pourLip = pour * (1.0 - smoothstep(0.31, 0.37 + pourEdge, copperDist));

    var layerRGB = clamp(chroma + traceCol + hexFill + padCol, vec3<f32>(0.0), vec3<f32>(4.0));
    // Idea 4 (apply): a flat, quiet mask-green cast, a touch brighter along the copper edge.
    let pourCopper = vec3<f32>(0.12, 0.62, 0.42);
    layerRGB = mix(layerRGB, layerRGB * vec3<f32>(0.82, 0.93, 0.87) + pourCopper * (0.030 + 0.13 * pourLip), pour);
    // ── Idea 9 (2026-12-07): thermal-relief spokes. About one live via in three is on the ground net;
    // four short copper spokes at 45° tie its pad across the clearance gap into the pour (so the pad can
    // be soldered without the pour sinking the heat). A spoke stops short of any trace it would touch.
    let isGround = step(fract(rnd * 13.7 + tagSame), 0.35) * nodeLive;
    let spokeIn = padR;
    let spokeOut = 0.31 + traceWidth * 1.2 + 0.06;
    let spokeW = max(traceWidth * 0.45, aa);
    let dg = vec2<f32>(0.7071068, 0.7071068);
    let dh = vec2<f32>(-0.7071068, 0.7071068);
    let sp = min(min(sdSegment2(local, dg * spokeIn, dg * spokeOut).x, sdSegment2(local, -dg * spokeIn, -dg * spokeOut).x),
                 min(sdSegment2(local, dh * spokeIn, dh * spokeOut).x, sdSegment2(local, -dh * spokeIn, -dh * spokeOut).x));
    let spoke = (1.0 - smoothstep(spokeW - aa, spokeW + aa, sp)) * isGround
              * smoothstep(traceWidth * 1.2, traceWidth * 1.8, traceDist) * (1.0 - annulus) * (1.0 - hole);
    layerRGB = mix(layerRGB, layerRGB * vec3<f32>(0.78, 0.92, 0.85) + pourCopper * 0.55, spoke);
    // Idea 5 (apply): shadow first, then the part on top of the trace; the packet glows through.
    layerRGB = layerRGB * (1.0 - 0.45 * chipShadow);
    let chipBody = vec3<f32>(0.44, 0.29, 0.15) + circuitCol * packet * 0.18;
    let chipTin = vec3<f32>(0.90, 0.94, 1.0) + vec3<f32>(0.25) * packet;
    let chipLit = 1.0 + 0.28 * clamp(cSide / max(halfW, 1.0), -1.0, 1.0);
    layerRGB = mix(layerRGB, mix(chipBody, chipTin, chipCap) * chipLit, chipCover);
    layerRGB = mix(layerRGB, src.rgb * 0.25, hole); // drill: the photo shows through, darkened
    // ── Idea 8 (2026-12-07): RC discharge tail (THE C READ). A trace is a transmission line with
    // capacitance: after a packet passes, the line's charge bleeds off through the termination, so the
    // copper behind the packet keeps a fading glow. The charge is a scalar field kept in A.a (stored as
    // −charge − 1e-4; C.a < 0 is the "this is my history" test, so zero C or another effect's picture
    // reads as no charge). charge = max(packet now, 0.975 × last frame's charge) on copper only, so it
    // decays geometrically (bounded) and never leaves the traces; a still photo has no packets off copper
    // and is untouched. The tail is the charge the packet no longer explains, drawn in the net's colour
    // before ACES like the packet itself.
    let prevC = textureLoad(dataTextureC, clamp(coord, vec2<i32>(0), vec2<i32>(dims) - vec2<i32>(1)), 0);
    let prevCharge = select(0.0, clamp(-prevC.a - 1e-4, 0.0, 1.0), prevC.a < 0.0);
    let onCopper = smoothstep(0.05, 0.4, traceMask);
    let charge = max(clamp(packet, 0.0, 1.0), prevCharge * 0.975) * onCopper;
    let tail = max(charge - packet, 0.0);
    layerRGB = layerRGB + circuitCol * tail * traceMask * (1.0 - hole) * (0.9 + bass * 0.3);
    let outRGB = mix(src.rgb, layerRGB, effectMix);
    let alpha = clamp(src.a + traceMask * 0.25 + packet * 0.2 + annulus * 0.25 + pour * 0.05 + chipCover * 0.25, 0.0, 1.0);
    let outColor = vec4<f32>(acesToneMap(outRGB), alpha);

    textureStore(writeTexture, coord, outColor);
    // A.a carries the line charge (Idea 8): −charge − 1e-4, so C.a < 0 marks this shader's own history.
    textureStore(dataTextureA, coord, vec4<f32>(outColor.rgb, -charge - 1e-4));
    // Depth: HEAD packet bump kept; raised copper (trace + pad) and the drilled hole are truthful relief.
    let relief = traceMask * 0.01 + annulus * 0.02 - hole * 0.02 + pour * 0.006 + chipCover * 0.025;
    textureStore(writeDepthTexture, coord, vec4<f32>(clamp(depth + packet * 0.03 + relief, 0.0, 1.0), 0.0, 0.0, 0.0));
}
