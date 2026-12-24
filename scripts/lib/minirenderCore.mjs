/**
 * minirenderCore.mjs: the WebGPU half of scripts/shader-minirender.mjs, shared with
 * scripts/pointer-orientation-probe.mjs.
 *
 * renderComputeFrames runs one catalog compute shader for N frames against the app's bind group
 * layout (src/renderer/webgpu/pipeline.ts) with the A -> C feedback copy, and returns writeTexture
 * as float32 RGBA. It is self-contained on purpose: Playwright serialises it into a SwiftShader
 * page with page.evaluate, and the probe can also call it directly in Node when
 * globalThis.__minirenderGpu holds a WebGPU implementation (the `webgpu` npm package, Dawn).
 * Options are the minirender CLI's (see its header), plus RIPS_ABS ([x, y, startTime] ripples that
 * exist from their start time on) and MOUSE_AFTER ([frame, x, y, down]: the pointer from that frame).
 */

export async function renderComputeFrames({ src, size, frames, tEnd, params, mouse, audio, T0, SRCIMG, SRCTEX, RIPS, RIPS_ABS, MOUSE_AFTER, A16, MPATH, SRCFLAT, SEEDC, CPROC, NOFB }) {
  const gpu = globalThis.__minirenderGpu || navigator.gpu;
  const adapter = await gpu.requestAdapter();
  const hasF32Filt = adapter.features.has('float32-filterable');
  const device = await adapter.requestDevice({ requiredFeatures: hasF32Filt ? ['float32-filterable'] : [] });
  const mod = device.createShaderModule({ code: src });
  const info = await mod.getCompilationInfo();
  const errs = info.messages.filter(m => m.type === 'error').map(m => `${m.lineNum}:${m.message}`);
  if (errs.length) return { errs };
  device.pushErrorScope('validation');
  const tc0 = performance.now();
  // Explicit layout mirroring src/renderer/webgpu/pipeline.ts (computeBGL): depth (4) is
  // unfilterable-float, so sampling it with the filtering u_sampler fails like in the app.
  const fST = hasF32Filt ? 'float' : 'unfilterable-float';
  const V = GPUShaderStage.COMPUTE;
  const layout = device.createBindGroupLayout({ entries: [
    { binding: 0, visibility: V, sampler: { type: 'filtering' } },
    { binding: 1, visibility: V, texture: { sampleType: fST } },
    { binding: 2, visibility: V, storageTexture: { access: 'write-only', format: 'rgba32float' } },
    { binding: 3, visibility: V, buffer: { type: 'uniform' } },
    { binding: 4, visibility: V, texture: { sampleType: 'unfilterable-float' } },
    { binding: 5, visibility: V, sampler: { type: 'non-filtering' } },
    { binding: 6, visibility: V, storageTexture: { access: 'write-only', format: 'r32float' } },
    { binding: 7, visibility: V, storageTexture: { access: 'write-only', format: A16 ? 'rgba16float' : 'rgba32float' } },
    { binding: 8, visibility: V, storageTexture: { access: 'write-only', format: A16 ? 'rgba16float' : 'rgba32float' } },
    { binding: 9, visibility: V, texture: { sampleType: A16 ? 'float' : fST } },
    { binding: 10, visibility: V, buffer: { type: 'storage' } },
    { binding: 11, visibility: V, sampler: { type: 'comparison' } },
    { binding: 12, visibility: V, buffer: { type: 'read-only-storage' } },
    { binding: 13, visibility: V, texture: { sampleType: fST, viewDimension: '2d-array' } },
  ] });
  let pipe;
  try { pipe = await device.createComputePipelineAsync({ layout: device.createPipelineLayout({ bindGroupLayouts: [layout] }), compute: { module: mod, entryPoint: 'main' } }); } catch (e) { return { errs: ['pipeline: ' + e.message] }; }
  { const pe = await device.popErrorScope(); if (pe) return { errs: ['pipeline: ' + pe.message] }; device.pushErrorScope('validation'); }
  const compileMs = performance.now() - tc0;
  const W = size, H = size;
  const tex = (fmt, usage) => device.createTexture({ size: [W, H], format: fmt, usage });
  const S = GPUTextureUsage;
  const writeT = tex('rgba32float', S.STORAGE_BINDING | S.COPY_SRC);
  const depthW = tex('r32float', S.STORAGE_BINDING);
  const A = tex(A16 ? 'rgba16float' : 'rgba32float', S.STORAGE_BINDING | S.COPY_SRC);
  const B = tex(A16 ? 'rgba16float' : 'rgba32float', S.STORAGE_BINDING);
  const C = tex(A16 ? 'rgba16float' : 'rgba32float', S.TEXTURE_BINDING | S.COPY_DST);
  const readT = tex('rgba32float', S.TEXTURE_BINDING | S.COPY_DST);
  const readD = tex('r32float', S.TEXTURE_BINDING | S.COPY_DST);
  if (SRCIMG) {
    const d = new Float32Array(W * H * 4);
    for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
      const u = x / W, v = y / H;
      let L = 0.5 + 0.35 * Math.sin(u * 9.0) * Math.sin(v * 7.0) + 0.15 * Math.sin(u * 40) * Math.sin(v * 33);
      const dd = Math.hypot(u - 0.7, v - 0.3); if (dd < 0.18) L = 0.95;
      if (Math.hypot(u - 0.25, v - 0.7) < 0.12) L = 0.04;
      if (SRCTEX) {
        const h = (a, b) => { const q = Math.sin(a * 127.1 + b * 311.7) * 43758.5453; return q - Math.floor(q); };
        // oriented gratings in four quadrants (0,45,90,135 deg), thin ridge + dark line, steps, noise speckle
        const qx = u < 0.5 ? 0 : 1, qy = v < 0.5 ? 0 : 1, ang = (qy * 2 + qx) * Math.PI / 4;
        const px = x, py = y, k = 2 * Math.PI / (W / 22);
        L = 0.5 + 0.28 * Math.sin(k * (px * Math.cos(ang) + py * Math.sin(ang)));
        if (u > 0.28 && u < 0.72 && v > 0.28 && v < 0.72) { L = 0.55 + 0.35 * Math.sign(Math.sin(u * 14) * Math.sin(v * 14)); }
        if (Math.abs(u - 0.5) < 1.2 / W) L = 0.97;
        if (Math.abs(v - 0.5) < 1.2 / H) L = 0.03;
        if (Math.hypot(u - 0.2, v - 0.8) < 0.09) L = 0.96;
        L += (h(x, y) - 0.5) * 0.14;
        if (h(x + 9, y + 3) > 0.995) L = 1.0; if (h(x + 4, y + 8) < 0.005) L = 0.0;
      }
      L = Math.max(0, Math.min(1, L));
      const i = (y * W + x) * 4; d[i] = L * (0.6 + 0.4 * u); d[i + 1] = L * (0.9 - 0.3 * u); d[i + 2] = L * (0.5 + 0.5 * v); d[i + 3] = 1;
      if (SRCFLAT !== null) { d[i] = SRCFLAT; d[i+1] = SRCFLAT; d[i+2] = SRCFLAT; }
    }
    device.queue.writeTexture({ texture: readT }, d, { bytesPerRow: W * 16 }, [W, H]);
    if (CPROC) {
      const dc = new Float32Array(W * H * 4);
      const R = 2;
      for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
        let s0 = 0, s1 = 0, s2 = 0, n = 0;
        for (let j = -R; j <= R; j++) for (let i2 = -R; i2 <= R; i2++) {
          const xx = Math.min(W - 1, Math.max(0, x + i2)), yy = Math.min(H - 1, Math.max(0, y + j));
          const q = (yy * W + xx) * 4; s0 += d[q]; s1 += d[q + 1]; s2 += d[q + 2]; n++;
        }
        const o = (y * W + x) * 4; const post = v => Math.round(v * 4) / 4;
        dc[o] = post(s1 / n); dc[o + 1] = post(s2 / n); dc[o + 2] = post(s0 / n); dc[o + 3] = 1;
      }
      device.queue.writeTexture({ texture: C }, dc, { bytesPerRow: W * 16 }, [W, H]);
    }
  }
  if (SEEDC) { const dc = new Float32Array(W*H*4); for (let i = 0; i < W*H; i++) { dc[i*4]=SEEDC[0]; dc[i*4+1]=SEEDC[1]; dc[i*4+2]=SEEDC[2]; dc[i*4+3]=SEEDC[3]; } device.queue.writeTexture({ texture: C }, dc, { bytesPerRow: W*16 }, [W,H]); }
  if (SRCIMG) { // synthetic depth: near disc (0.7,0.3), far disc (0.25,0.7), gentle ramp elsewhere
    const dd = new Float32Array(W * H);
    for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
      const u = x / W, v = y / H;
      let Z = 0.35 + 0.25 * v + 0.1 * Math.sin(u * 6.0);
      const a = Math.hypot(u - 0.7, v - 0.3); if (a < 0.22) Z = 0.9 - a * 0.8;
      const b = Math.hypot(u - 0.25, v - 0.7); if (b < 0.15) Z = 0.1 + b * 0.5;
      dd[y * W + x] = Math.max(0, Math.min(1, Z));
    }
    device.queue.writeTexture({ texture: readD }, dd, { bytesPerRow: W * 4 }, [W, H]);
  }
  const ubuf = device.createBuffer({ size: 16 * 3 + 16 * 50, usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST });
  const extra = device.createBuffer({ size: 256 * 4, usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST });
  const extraData = new Float32Array(256); extraData.set([audio[0], audio[1], audio[2]]);
  const plasma = device.createBuffer({ size: 16 * 4, usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST });
  device.queue.writeBuffer(plasma, 0, new Float32Array([audio[0], audio[1], audio[2], 0]));
  const samp = device.createSampler({ magFilter: 'linear', minFilter: 'linear' });
  const nf = device.createSampler();
  const cmp = device.createSampler({ compare: 'less' });
  const hist = device.createTexture({ size: [W, H, 1], format: 'rgba32float', usage: GPUTextureUsage.TEXTURE_BINDING });
  const all = {
    0: samp, 1: readT.createView(), 2: writeT.createView(), 3: { buffer: ubuf }, 4: readD.createView(), 5: nf,
    6: depthW.createView(), 7: A.createView(), 8: B.createView(), 9: C.createView(), 10: { buffer: extra }, 11: cmp, 12: { buffer: plasma },
    13: hist.createView({ dimension: '2d-array' }),
  };
  // 'auto' layout drops unused bindings; try each and keep the ones accepted.
  let entries = Object.entries(all).map(([b, r]) => ({ binding: +b, resource: r }));
  let bg = null;
  for (let tries = 0; tries < 14 && !bg; tries++) {
    device.pushErrorScope('validation');
    const cand = device.createBindGroup({ layout, entries });
    const e = await device.popErrorScope();
    if (!e) { bg = cand; break; }
    const m = /binding (?:index )?(\d+)/i.exec(e.message);
    if (!m) return { errs: ['bindgroup: ' + e.message] };
    entries = entries.filter(x => x.binding !== +m[1]);
  }
  if (!bg) return { errs: ['no bindgroup'] };
  const tf0 = performance.now();
  for (let f = 0; f < frames; f++) {
    const t = T0 + (frames > 1 ? tEnd * (f + 1) / frames : tEnd);
    const ub = new Float32Array(12 + 200);
    let mm = mouse; if (MOUSE_AFTER && f >= MOUSE_AFTER[0]) mm = MOUSE_AFTER.slice(1); else if (MPATH) { const a = frames > 1 ? f / (frames - 1) : 1; mm = [0,1,2].map(k => MPATH[0][k] + (MPATH[1][k] - MPATH[0][k]) * a); }
    // RIPS ages are relative to each frame (the ripple moves with t); RIPS_ABS = [x, y, startTime]
    // ripples exist from their start time on, as a click does in the app.
    const rips = RIPS.map(r => [r[0], r[1], t - r[2]]).concat((RIPS_ABS || []).filter(r => r[2] <= t));
    ub.set([t, rips.length, W, H, t, mm[0], mm[1], mm[2], ...params]); rips.forEach((r, i) => ub.set([r[0], r[1], r[2], 0], 12 + i * 4));
    device.queue.writeBuffer(ubuf, 0, ub);
    device.queue.writeBuffer(extra, 0, extraData); // the app rewrites all 256 floats every frame
    const enc = device.createCommandEncoder();
    const pass = enc.beginComputePass();
    pass.setPipeline(pipe); pass.setBindGroup(0, bg);
    pass.dispatchWorkgroups(Math.ceil(W / 16), Math.ceil(H / 16), 1);
    pass.end();
    if (!NOFB) enc.copyTextureToTexture({ texture: A }, { texture: C }, [W, H]);
    device.queue.submit([enc.finish()]);
  }
  const rb = device.createBuffer({ size: W * H * 16, usage: GPUBufferUsage.COPY_DST | GPUBufferUsage.MAP_READ });
  const enc = device.createCommandEncoder();
  enc.copyTextureToBuffer({ texture: writeT }, { buffer: rb, bytesPerRow: W * 16 }, [W, H]);
  device.queue.submit([enc.finish()]);
  await rb.mapAsync(GPUMapMode.READ);
  const data = Array.from(new Float32Array(rb.getMappedRange()));
  const vErr = await device.popErrorScope();
  return { compileMs, frameMs: (performance.now() - tf0) / frames, data, W, H, verr: vErr ? vErr.message : null };
}

/** Expand `#include "_x.wgsl"` lines (whole-line directives, nested) from the given directories. */
export function expandIncludes(src, dirs, readFile, seen = new Set()) {
  return src.replace(/^[ \t]*#include[ \t]+"([^"]+)"[ \t]*$/gm, (_, name) => {
    // The include contract (src/contracts/wgsl_include.json): a `_` library in one flat directory.
    if (!/^_[A-Za-z0-9_.-]*\.wgsl$/.test(name) || name.includes('..')) throw new Error(`#include "${name}": only a _*.wgsl library name may be included`);
    if (seen.has(name)) throw new Error(`#include "${name}" twice`);
    seen.add(name);
    for (const d of dirs) {
      const text = readFile(d, name);
      if (text != null) return expandIncludes(text, dirs, readFile, seen);
    }
    throw new Error(`#include "${name}": not found in ${dirs.join(', ')}`);
  });
}
