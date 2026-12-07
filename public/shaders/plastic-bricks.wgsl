// ═══════════════════════════════════════════════════════════════════
//  Plastic Bricks
//  Category: image
//  Features: mouse-driven, audio-reactive, depth-aware, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-09-08, 2026-11-01, 2026-12-07
//  Ideas: hollow underside tubes; injection knit-line; stud pip; parting line; re-assembly lag; stud cast shadow
//  A packing: state — r = held deconstruct (bricks knocked loose by the pointer), g = clock (time mod 8 s), b = 0,
//             a = -215.5 (band (-216,-215] tag). C (previous A) is read at the same texel.
//             writeTexture = ACES display RGBA (alpha = plastic gloss x depth).
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn hash12(p: vec2<f32>) -> f32 {
  return fract(sin(dot(p, vec2<f32>(173.3, 251.9))) * 43758.5453);
}

fn hash22(p: vec2<f32>) -> vec2<f32> {
  return fract(sin(vec2<f32>(dot(p, vec2<f32>(127.1, 311.7)), dot(p, vec2<f32>(269.5, 183.3)))) * 43758.5453);
}

fn acesTonemap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn plasticBRDF(lightDir: vec2<f32>, viewDir: vec2<f32>, normal: vec2<f32>, roughness: f32) -> f32 {
  let h = normalize(lightDir + viewDir);
  let ndotl = max(dot(normal, lightDir), 0.0);
  let ndoth = max(dot(normal, h), 0.0);
  let spec = pow(ndoth, mix(4.0, 128.0, 1.0 - roughness));
  return ndotl * 0.6 + spec * 0.4;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = u.config.zw;
  if (gid.x >= u32(dims.x) || gid.y >= u32(dims.y)) { return; }

  let uv = vec2<f32>(gid.xy) / dims;
  let mouse = u.zoom_config.yz;
  let time = u.config.x;
  let aspect = dims.x / dims.y;
  let audio = plasmaBuffer[0].xyz;
  let bass = audio.x;
  let mids = audio.y;
  let treble = audio.z;

  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  let density = mix(4.0, 28.0, u.zoom_params.x) * (0.5 + depth * 0.5);
  let studSize = mix(0.08, 0.36, u.zoom_params.y);
  let relief = mix(0.04, 0.38, u.zoom_params.z);
  let bevel = mix(0.01, 0.16, u.zoom_params.w);

  var brickUV = uv * density;
  let rowPhase = floor(brickUV.y);
  if (fract(rowPhase * 0.5) >= 0.5) {
    brickUV.x = brickUV.x + 0.5;
  }
  let brickId = floor(brickUV);
  let cell = fract(brickUV) - 0.5;

  let assemblyWave = sin(time * 2.0 + bass * 4.0 + brickId.x * 0.3 + brickId.y * 0.2) * 0.5 + 0.5;
  let assemblyMask = smoothstep(0.0, 0.3, assemblyWave);

  let mouseDist = length((uv - mouse) * vec2<f32>(aspect, 1.0));
  let mousePush = 1.0 - smoothstep(0.0, 0.35, mouseDist);
  // ── Idea 5: re-assembly lag — the hand knocks bricks loose; once it moves on they click back into place over ~0.3 s
  // instead of instantly, leaving a fading trail of loosened bricks behind the pointer. Held state only, never colour:
  // bricks still re-seating (held - now) stand slightly proud, so a seam gap opens around them and closes as they click in.
  let deconstructNow = mousePush * 0.4;
  let prevS = textureLoad(dataTextureC, vec2<i32>(gid.xy), 0);
  let clock = fract(time / 8.0) * 8.0;
  let dtS = fract((clock - prevS.g) / 8.0) * 8.0;
  let validS = prevS.a <= -215.0 && prevS.a > -216.0 && dtS > 0.0 && dtS <= 0.5;
  let deconstruct = max(deconstructNow, select(0.0, clamp(prevS.r, 0.0, 0.4) * exp(-dtS / 0.3), validS));

  let reseatGap = (deconstruct - deconstructNow) * 0.3;

  let mortar = smoothstep(0.44 - reseatGap, 0.50 - reseatGap, max(abs(cell.x), abs(cell.y)));
  let studDist = length(cell);
  let studMask = 1.0 - smoothstep(studSize, studSize + bevel, studDist);
  let bodyMask = 1.0 - mortar;

  let studCavityAO = 1.0 - smoothstep(0.0, studSize * 1.5, studDist) * 0.35;
  let cornerAO = smoothstep(0.5, 0.35, max(abs(cell.x), abs(cell.y))) * 0.25;
  let tubeInner = studSize * 0.52;
  let tubeOuter = studSize * 0.86;
  let tubeRing = smoothstep(tubeInner - bevel, tubeInner, studDist)
    * (1.0 - smoothstep(tubeOuter, tubeOuter + bevel, studDist));
  let tubes = tubeRing * bodyMask * (1.0 - studMask);
  let knit = (1.0 - smoothstep(0.0, 0.016 + bevel * 0.12, abs(cell.y - 0.045 * sin(cell.x * 18.0))))
    * bodyMask * (1.0 - studMask);
  // ── Idea 1: stud pip — injection gate recess on the stud crown ──
  let pipR = studSize * 0.16;
  let pip = (1.0 - smoothstep(pipR, pipR + max(bevel * 0.35, 0.004), studDist)) * studMask;
  // ── Idea 2: parting line — vertical mold flash on the shell ──
  let parting = (1.0 - smoothstep(0.0, 0.012 + bevel * 0.05, abs(cell.x))) * bodyMask * (1.0 - studMask);

  let centerUV = clamp((brickId + 0.5) / density, vec2<f32>(0.0), vec2<f32>(1.0));
  let baseColor = textureSampleLevel(readTexture, u_sampler, centerUV, 0.0).rgb;

  let huePulse = hash12(brickId + vec2<f32>(floor(time), 0.0));
  let toyTint = mix(vec3<f32>(1.0, 0.22, 0.15), vec3<f32>(0.05, 0.72, 1.0), huePulse + treble * 0.25);
  let translucent = hash12(brickId + vec2<f32>(0.0, 1.0)) > 0.7;

  let lightDir = normalize(vec2<f32>(0.3, 0.7));
  let viewDir = vec2<f32>(0.0, 1.0);
  let brickNormal = normalize(cell + vec2<f32>(0.0, 0.15));
  let studNormal = normalize(cell * vec2<f32>(1.0, 0.6) + vec2<f32>(0.0, 0.25));

  let bodyBRDF = plasticBRDF(lightDir, viewDir, brickNormal, 0.35) * bodyMask;
  let studBRDF = plasticBRDF(lightDir, viewDir, studNormal, 0.15) * studMask;
  let plasticGloss = bodyBRDF + studBRDF * 1.5;

  let fingerprint = hash22(cell * 50.0).x * 0.08 * bodyMask;
  let smudge = vec3<f32>(0.92, 0.92, 0.90) * fingerprint;

  var finalColor = mix(baseColor, toyTint, 0.25 * bodyMask + 0.2 * studMask);
  finalColor = finalColor + vec3<f32>(1.0, 0.95, 0.85) * plasticGloss * (0.25 + mids * 0.2);
  finalColor = finalColor + smudge;

  let sss = select(vec3<f32>(0.0), toyTint * 0.35 * bodyBRDF, translucent);
  finalColor = finalColor + sss;

  let reliefMask = clamp(bodyMask * relief + studMask * (relief + 0.3), 0.0, 1.0);
  // ── Idea 6: stud cast shadow — each stud throws a short soft shadow on the brick top, away from the key light
  let shadowDist = length(cell + lightDir * studSize * 0.55);
  let studShadow = (1.0 - smoothstep(studSize * 0.9, studSize * 0.9 + bevel + 0.03, shadowDist))
    * bodyMask * (1.0 - studMask);
  let ao = studCavityAO * (1.0 - cornerAO) * (1.0 - tubes * 0.45) * (1.0 - pip * 0.25) * (1.0 - studShadow * 0.12);
  finalColor = finalColor * ao;
  finalColor = mix(finalColor, finalColor * vec3<f32>(0.55, 0.58, 0.62), tubes * 0.7);
  finalColor = mix(finalColor, finalColor * vec3<f32>(0.72, 0.74, 0.78), knit * 0.55);
  finalColor += vec3<f32>(0.18, 0.2, 0.22) * knit * plasticGloss * 0.25;
  finalColor = mix(finalColor, finalColor * vec3<f32>(0.58, 0.6, 0.64), pip * 0.8);
  finalColor = mix(finalColor, finalColor * vec3<f32>(0.68, 0.72, 0.78), parting * 0.62);
  finalColor = finalColor + vec3<f32>(0.85, 0.92, 1.0) * parting * plasticGloss * 0.14;

  let depthOut = clamp(mix(depth, 0.18 + reliefMask * 0.78 + deconstruct * 0.05, 0.4), 0.0, 1.0);

  finalColor = mix(finalColor, finalColor * (1.0 - deconstruct), deconstruct);
  finalColor = acesTonemap(finalColor * 1.1);

  let plasticAlpha = clamp(0.65 + reliefMask * 0.2 + plasticGloss * 0.15, 0.42, 0.96);
  let finalAlpha = plasticAlpha * plasticGloss * depth;

  let display = vec4<f32>(finalColor, finalAlpha);
  textureStore(writeTexture, vec2<i32>(gid.xy), display);
  textureStore(writeDepthTexture, vec2<i32>(gid.xy), vec4<f32>(depthOut, 0.0, 0.0, 0.0));
  textureStore(dataTextureA, vec2<i32>(gid.xy), vec4<f32>(deconstruct, clock, 0.0, -215.5));
}
