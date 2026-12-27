/**
 * audiorenderCore.mjs: the WebGPU half of scripts/verify-shader-audio.mjs.
 *
 * renderShaderAudio runs a sound shader offline: `main` at 60 fps with the A → C feedback copy, and
 * `audio_main` for every block, in the order the app would (src/renderer/webgpu/audioOutPass.ts).
 * Layouts come from the contracts (bind_group0.json, bind_group2.json). Self-contained on purpose:
 * Playwright serialises it into a SwiftShader page.
 *
 * `steps` is [{ seconds, params, mouse: [x, y, down], bands: [bass, mid, treble] }], played one after
 * the other without a break. Not modelled: voice fades, the mix, slot opacity, the limiter, more
 * than one slot, @group(1) sims and multipass graphs.
 */
export async function renderShaderAudio({ src, group0, group2, format, sampleRate, steps, size, fps, startTime }) {
  const adapter = await navigator.gpu.requestAdapter();
  if (!adapter) return { error: 'no WebGPU adapter' };
  const filterable = format === 'rgba16float' || adapter.features.has('float32-filterable');
  const device = await adapter.requestDevice({
    requiredFeatures: format === 'rgba32float' && filterable ? ['float32-filterable'] : [],
  });
  try {
    const module = device.createShaderModule({ code: src });
    const errors = (await module.getCompilationInfo()).messages.filter((m) => m.type === 'error');
    if (errors.length > 0) return { error: errors.map((m) => `${m.lineNum}: ${m.message}`).join('\n') };

    device.pushErrorScope('validation');
    const COMPUTE = GPUShaderStage.COMPUTE;
    const color = filterable ? 'float' : 'unfilterable-float';
    const layout0 = device.createBindGroupLayout({
      entries: group0.bindings.map(({ binding, kind }) => {
        const spec = group0.kinds[kind];
        const entry = { binding, visibility: COMPUTE };
        if (spec.sampler) entry.sampler = { type: spec.sampler };
        if (spec.buffer) entry.buffer = { type: spec.buffer };
        if (spec.texture) {
          entry.texture = { ...spec.texture, sampleType: spec.texture.sampleType === 'color-format' ? color : spec.texture.sampleType };
        }
        if (spec.storageTexture) {
          entry.storageTexture = { ...spec.storageTexture, format: spec.storageTexture.format === 'color-format' ? format : spec.storageTexture.format };
        }
        return entry;
      }),
    });
    const layout1 = device.createBindGroupLayout({ entries: [] });
    const layout2 = device.createBindGroupLayout({
      entries: group2.bindings.map((b) => ({ binding: b.binding, visibility: COMPUTE, buffer: { type: b.bufferType } })),
    });
    const pipeline = (entryPoint, bindGroupLayouts) => device.createComputePipeline({
      layout: device.createPipelineLayout({ bindGroupLayouts }), compute: { module, entryPoint },
    });
    const picture = pipeline('main', [layout0]);
    const sound = pipeline(group2.entryPoint, [layout0, layout1, layout2]);

    const T = GPUTextureUsage;
    const B = GPUBufferUsage;
    const texture = (fmt, usage) => device.createTexture({ size: [size, size], format: fmt, usage });
    const buffer = (bytes, usage) => device.createBuffer({ size: bytes, usage });
    const input = texture(format, T.TEXTURE_BINDING | T.COPY_DST | T.RENDER_ATTACHMENT);
    const dataA = texture(format, T.STORAGE_BINDING | T.COPY_SRC);
    const dataC = texture(format, T.TEXTURE_BINDING | T.COPY_DST);
    const uniforms = buffer(848, B.UNIFORM | B.COPY_DST);
    const extra = buffer(256 * 4, B.STORAGE | B.COPY_DST);
    const plasma = buffer(16 * 4, B.STORAGE | B.COPY_DST);
    const history = device.createTexture({ size: [size, size, 1], format, usage: T.TEXTURE_BINDING });
    const resources = {
      filteringSampler: device.createSampler({ magFilter: 'linear', minFilter: 'linear' }),
      nonFilteringSampler: device.createSampler(),
      comparisonSampler: device.createSampler({ compare: 'less' }),
      input: input.createView(),
      output: texture(format, T.STORAGE_BINDING).createView(),
      depthRead: texture('r32float', T.TEXTURE_BINDING).createView(),
      depthWrite: texture('r32float', T.STORAGE_BINDING).createView(),
      dataA: dataA.createView(),
      dataB: texture(format, T.STORAGE_BINDING).createView(),
      dataC: dataC.createView(),
      history: history.createView({ dimension: '2d-array' }),
      uniforms: { buffer: uniforms },
      extra: { buffer: extra },
      plasma: { buffer: plasma },
    };
    const bind0 = device.createBindGroup({
      layout: layout0, entries: group0.bindings.map((b) => ({ binding: b.binding, resource: resources[b.resource] })),
    });

    // A picture with bright, dark and textured areas, written through a render pass so that it does
    // not depend on the format.
    const paint = device.createShaderModule({ code: `
      @vertex fn vs(@builtin(vertex_index) i: u32) -> @builtin(position) vec4f {
        return vec4f(f32(i & 1u) * 4.0 - 1.0, f32(i >> 1u) * 4.0 - 1.0, 0.0, 1.0);
      }
      @fragment fn fs(@builtin(position) p: vec4f) -> @location(0) vec4f {
        let uv = p.xy / ${size}.0;
        var l = 0.45 + 0.35 * sin(uv.x * 9.0) * sin(uv.y * 7.0) + 0.15 * sin(uv.x * 40.0) * sin(uv.y * 33.0);
        l = select(l, 0.95, distance(uv, vec2f(0.7, 0.3)) < 0.18);
        l = select(l, 0.03, distance(uv, vec2f(0.25, 0.7)) < 0.15);
        return vec4f(l * vec3f(0.6 + 0.4 * uv.x, 0.9 - 0.3 * uv.y, 0.7), 1.0);
      }` });
    const painter = device.createRenderPipeline({
      layout: 'auto', vertex: { module: paint }, fragment: { module: paint, targets: [{ format }] },
    });
    {
      const encoder = device.createCommandEncoder();
      const pass = encoder.beginRenderPass({ colorAttachments: [{ view: input.createView(), loadOp: 'clear', storeOp: 'store' }] });
      pass.setPipeline(painter);
      pass.draw(3);
      pass.end();
      device.queue.submit([encoder.finish()]);
    }

    const blockFrames = group2.block.defaultFrames;
    const stateBytes = group2.state.elements * 16;
    const out = buffer(group2.block.maxFrames * 8, B.STORAGE | B.COPY_SRC);
    const state = buffer(stateBytes, B.STORAGE | B.COPY_SRC);
    const statePrev = buffer(stateBytes, B.STORAGE | B.COPY_DST);
    const audioParams = buffer(16, B.UNIFORM | B.COPY_DST);
    const named = { audioOut: out, audioState: state, audioStatePrev: statePrev, audioParams };
    const bind1 = device.createBindGroup({ layout: layout1, entries: [] });
    const bind2 = device.createBindGroup({
      layout: layout2, entries: group2.bindings.map((b) => ({ binding: b.binding, resource: { buffer: named[b.name] } })),
    });

    const total = steps.reduce((sum, s) => sum + s.seconds, 0);
    const blocks = Math.ceil((total * sampleRate) / blockFrames);
    const pcm = buffer(blocks * blockFrames * 8, B.MAP_READ | B.COPY_DST);
    const workgroupX = Number(new RegExp(`@workgroup_size\\(\\s*(\\d+)[^)]*\\)\\s*(?:@compute\\s*)?fn\\s+${group2.entryPoint}\\b`).exec(src)?.[1] ?? 64);

    const stepAt = (seconds) => {
      let end = 0;
      for (const s of steps) { end += s.seconds; if (seconds < end) return s; }
      return steps[steps.length - 1];
    };
    let frame = 0;
    for (let block = 0; block < blocks; block++) {
      const seconds = (block * blockFrames) / sampleRate;
      for (; frame / fps <= seconds; frame++) {
        const now = frame / fps;
        const t = startTime + now;
        const { params, mouse = [0.5, 0.5, 0], bands = [0, 0, 0] } = stepAt(now);
        const u = new Float32Array(212);
        u.set([t, 0, size, size, t, ...mouse, ...params]);
        device.queue.writeBuffer(uniforms, 0, u);
        const e = new Float32Array(256);
        e.set(bands);
        // The spectrum that would give these bands: bins 0-11, 12-63, 64-127.
        for (let i = 0; i < 128; i++) e[5 + i] = bands[i < 12 ? 0 : i < 64 ? 1 : 2];
        device.queue.writeBuffer(extra, 0, e);
        device.queue.writeBuffer(plasma, 0, new Float32Array([...bands, 0]));
        const encoder = device.createCommandEncoder();
        const pass = encoder.beginComputePass();
        pass.setPipeline(picture);
        pass.setBindGroup(0, bind0);
        pass.dispatchWorkgroups(Math.ceil(size / 16), Math.ceil(size / 16), 1);
        pass.end();
        encoder.copyTextureToTexture({ texture: dataA }, { texture: dataC }, [size, size]);
        device.queue.submit([encoder.finish()]);
      }
      device.queue.writeBuffer(audioParams, 0, new Uint32Array([sampleRate, blockFrames, block * blockFrames, block === 0 ? 1 : 0]));
      const encoder = device.createCommandEncoder();
      encoder.copyBufferToBuffer(state, 0, statePrev, 0, stateBytes);
      const pass = encoder.beginComputePass();
      pass.setPipeline(sound);
      pass.setBindGroup(0, bind0);
      pass.setBindGroup(1, bind1);
      pass.setBindGroup(2, bind2);
      pass.dispatchWorkgroups(workgroupX === 1 ? 1 : Math.ceil(blockFrames / workgroupX));
      pass.end();
      encoder.copyBufferToBuffer(out, 0, pcm, block * blockFrames * 8, blockFrames * 8);
      device.queue.submit([encoder.finish()]);
      if (block % 32 === 31) await device.queue.onSubmittedWorkDone();
    }

    await pcm.mapAsync(GPUMapMode.READ);
    const failure = await device.popErrorScope();
    if (failure) return { error: failure.message };
    // Base64 of the raw bits: JSON would turn NaN into null.
    const bytes = new Uint8Array(pcm.getMappedRange());
    let text = '';
    for (let i = 0; i < bytes.length; i += 0x8000) text += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
    return { pcm: btoa(text), blockFrames };
  } catch (e) {
    return { error: e instanceof Error ? e.message : String(e) };
  } finally {
    device.destroy();
  }
}
