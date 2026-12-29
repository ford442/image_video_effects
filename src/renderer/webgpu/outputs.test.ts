import { createFakeGpu, type FakeGpu } from '../testing/fakeGpu';
import { defaultOutputConfig } from '../../output/outputConfig';
import { createMesh } from '../../output/meshWarp';
import { directPresentBlocker } from './directPresent';
import { MAX_CAPTURE_DIM, MAX_OUTPUTS, OutputPresenter, type OutputCanvas } from './outputs';

function fakeCanvas(label: string, gpu: FakeGpu) {
  const configured: GPUCanvasConfiguration[] = [];
  let unconfigured = 0;
  const ctx = {
    configure: vi.fn((c: GPUCanvasConfiguration) => { configured.push(c); }),
    unconfigure: vi.fn(() => { unconfigured++; }),
    getCurrentTexture: vi.fn(() => gpu.texture(`swap:${label}`)),
  };
  const canvas: OutputCanvas & { ctx: typeof ctx } = {
    width: 300,
    height: 150,
    ctx,
    getContext: () => ctx as unknown as GPUCanvasContext,
  };
  return { canvas, configured, unconfigured: () => unconfigured };
}

describe('OutputPresenter', () => {
  let gpu: FakeGpu;
  beforeEach(() => {
    gpu = createFakeGpu();
  });

  it('configures each output canvas on the shared device and sizes it', () => {
    const p = new OutputPresenter();
    const a = fakeCanvas('a', gpu);
    const result = p.attach(gpu.device, 'stage-1', a.canvas, { width: 1920, height: 1080 }, {}, 'bgra8unorm');
    expect(result).toEqual({ ok: true, format: 'bgra8unorm' });
    expect(a.configured[0]).toMatchObject({ device: gpu.device, format: 'bgra8unorm', alphaMode: 'opaque' });
    expect([a.canvas.width, a.canvas.height]).toEqual([1920, 1080]);
    expect(p.count).toBe(1);
  });

  it('encodes one present pass per output into the frame encoder, reading the program texture', () => {
    const p = new OutputPresenter();
    p.attach(gpu.device, 'a', fakeCanvas('a', gpu).canvas, { width: 64, height: 64 }, {}, 'bgra8unorm');
    p.attach(gpu.device, 'b', fakeCanvas('b', gpu).canvas, { width: 64, height: 64 }, {}, 'rgba8unorm');
    const program = gpu.texture('blitReadTex');
    const encoder = gpu.device.createCommandEncoder({ label: 'frame' });
    p.encode(encoder, program, false);
    const passes = gpu.ops.filter((o) => o.op === 'beginRenderPass');
    expect(passes.map((o) => o.op === 'beginRenderPass' && o.target)).toEqual(['swap:a', 'swap:b']);
    expect(gpu.ops.filter((o) => o.op === 'draw')).toHaveLength(2);
    // One pipeline per swapchain format.
    expect(gpu.counters.createRenderPipeline).toBe(2);
    expect(p.status().map((s) => s.framesPresented)).toEqual([1, 1]);
  });

  it('caches the bind group until the program texture changes, and writes the uniform only when dirty', () => {
    const p = new OutputPresenter();
    p.attach(gpu.device, 'a', fakeCanvas('a', gpu).canvas, { width: 64, height: 64 }, {}, 'bgra8unorm');
    const program = gpu.texture('program');
    const enc = () => gpu.device.createCommandEncoder({ label: 'frame' });
    p.encode(enc(), program, false);
    const bg = gpu.counters.createBindGroup;
    const wb = gpu.counters.writeBuffer;
    p.encode(enc(), program, false);
    expect(gpu.counters.createBindGroup).toBe(bg);
    expect(gpu.counters.writeBuffer).toBe(wb);
    p.setConfig('a', { ...defaultOutputConfig(), testPattern: 'grid' });
    p.encode(enc(), program, false);
    expect(gpu.counters.writeBuffer).toBe(wb + 1);
    // Generative input flips the program: a new uniform, same bind group.
    p.encode(enc(), program, true);
    expect(gpu.counters.writeBuffer).toBe(wb + 2);
    p.encode(enc(), gpu.texture('program-resized'), true);
    expect(gpu.counters.createBindGroup).toBe(bg + 1);
  });

  it('follows the render-quality dither and upscale filter, on every output', () => {
    const p = new OutputPresenter();
    const writeBuffer = vi.spyOn(gpu.device.queue, 'writeBuffer');
    const createPipeline = vi.spyOn(gpu.device, 'createRenderPipeline');
    /** What one frame wrote and built: the dither of each output uniform, the sharpness of each pipeline. */
    const frame = () => {
      writeBuffer.mockClear();
      createPipeline.mockClear();
      p.encode(gpu.device.createCommandEncoder({ label: 'frame' }), program, false);
      return {
        dither: writeBuffer.mock.calls.map(([, , data]) => (data as Float32Array)[31]),
        sharpness: createPipeline.mock.calls.map(([d]) => d.fragment?.constants?.px_sharpness),
      };
    };
    const attach = (id: string) =>
      p.attach(gpu.device, id, fakeCanvas(id, gpu).canvas, { width: 64, height: 64 }, {}, 'bgra8unorm');
    const program = gpu.texture('program');
    attach('a');
    attach('b');
    expect(frame()).toEqual({ dither: [1, 1], sharpness: [0] });
    p.setPresentQuality({ dither: false, upscale: 'sharp' });
    expect(frame()).toEqual({ dither: [0, 0], sharpness: [0.5] });
    expect(frame()).toEqual({ dither: [], sharpness: [] });
    // The dither alone needs no new pipeline.
    p.setPresentQuality({ dither: true, upscale: 'sharp' });
    expect(frame()).toEqual({ dither: [1, 1], sharpness: [] });
    // An output attached later starts with the current setting.
    attach('c');
    expect(frame()).toEqual({ dither: [1], sharpness: [] });
  });

  it('resizes, detaches (unconfigure) and releases', () => {
    const p = new OutputPresenter();
    const a = fakeCanvas('a', gpu);
    p.attach(gpu.device, 'a', a.canvas, { width: 64, height: 64 }, {}, 'bgra8unorm');
    p.setSize('a', 1280.4, 719.6);
    expect([a.canvas.width, a.canvas.height]).toEqual([1280, 720]);
    p.detach('a');
    expect(a.unconfigured()).toBe(1);
    expect(p.count).toBe(0);
    p.attach(gpu.device, 'b', fakeCanvas('b', gpu).canvas, { width: 1, height: 1 }, {}, 'bgra8unorm');
    p.releaseAll();
    expect(p.count).toBe(0);
  });

  it('replaces an output re-attached under the same id', () => {
    const p = new OutputPresenter();
    const first = fakeCanvas('first', gpu);
    p.attach(gpu.device, 'a', first.canvas, { width: 64, height: 64 }, {}, 'bgra8unorm');
    p.attach(gpu.device, 'a', fakeCanvas('second', gpu).canvas, { width: 64, height: 64 }, {}, 'bgra8unorm');
    expect(first.unconfigured()).toBe(1);
    expect(p.count).toBe(1);
  });

  it('refuses a canvas without a webgpu context and caps the number of outputs', () => {
    const p = new OutputPresenter();
    const bad: OutputCanvas = { width: 1, height: 1, getContext: () => null };
    expect(p.attach(gpu.device, 'x', bad, { width: 1, height: 1 }, {}, 'bgra8unorm').ok).toBe(false);
    for (let i = 0; i < MAX_OUTPUTS; i++) {
      expect(p.attach(gpu.device, `o${i}`, fakeCanvas(`o${i}`, gpu).canvas, { width: 1, height: 1 }, {}, 'bgra8unorm').ok).toBe(true);
    }
    expect(p.attach(gpu.device, 'one-too-many', fakeCanvas('z', gpu).canvas, { width: 1, height: 1 }, {}, 'bgra8unorm').ok).toBe(false);
  });

  it('skips an output whose swapchain cannot be acquired and reports why', () => {
    const p = new OutputPresenter();
    const a = fakeCanvas('a', gpu);
    a.canvas.ctx.getCurrentTexture.mockImplementation(() => { throw new Error('canvas gone'); });
    p.attach(gpu.device, 'a', a.canvas, { width: 64, height: 64 }, {}, 'bgra8unorm');
    p.encode(gpu.device.createCommandEncoder({ label: 'f' }), gpu.texture('p'), false);
    expect(gpu.ops.some((o) => o.op === 'beginRenderPass')).toBe(false);
    expect(p.status()[0]).toMatchObject({ framesPresented: 0, lastError: 'canvas gone' });
  });

  it('flags a degenerate corner pin as singular', () => {
    const p = new OutputPresenter();
    p.attach(gpu.device, 'a', fakeCanvas('a', gpu).canvas, { width: 64, height: 64 },
      { corners: [[0.5, 0.5], [0.5, 0.5], [0.5, 0.5], [0.5, 0.5]] }, 'bgra8unorm');
    p.encode(gpu.device.createCommandEncoder({ label: 'f' }), gpu.texture('p'), false);
    expect(p.status()[0]?.singular).toBe(true);
  });
});

describe('direct present with stage outputs', () => {
  it('is blocked while an output is attached (outputs read the working texture)', () => {
    const plan = {
      enabledCount: 1,
      parallel: [],
      chained: [{ slot: { layer: undefined }, program: { kind: 'chain', shaderIds: ['x'] } }],
      anyUsesHistory: false,
    } as never;
    const base = {
      storageReady: true, enabled: true, plan, scaledW: 8, scaledH: 8, canvasW: 8, canvasH: 8,
      inputSource: 'image', captureHold: false,
    };
    expect(directPresentBlocker(base)).toBeNull();
    expect(directPresentBlocker({ ...base, outputsAttached: true })).toBe('outputs');
  });

});

describe('OutputPresenter capture (on-demand readback, #1676)', () => {
  let gpu: FakeGpu;
  beforeEach(() => {
    gpu = createFakeGpu();
  });

  {
    /** The device, with MAP_READ buffers that hold a recognisable padded image. */
    function patternedDevice(rowBytes: (width: number) => number, fail = false) {
      const created: Array<{ label?: string; destroyed: boolean }> = [];
      const real = gpu.device.createBuffer.bind(gpu.device);
      const device = Object.create(gpu.device) as GPUDevice;
      device.createBuffer = ((desc: GPUBufferDescriptor) => {
        if (!(desc.usage & GPUBufferUsage.MAP_READ)) return real(desc);
        const rec = { label: desc.label, destroyed: false };
        created.push(rec);
        const padded = new Uint8Array(desc.size).fill(0xff);
        const width = rowBytes(0); // bytes of real pixels per row
        const stride = Math.ceil(width / 256) * 256;
        for (let y = 0; y < desc.size / stride; y++) for (let x = 0; x < width; x++) padded[y * stride + x] = (y * 7 + x) % 251;
        return {
          label: desc.label,
          size: desc.size,
          mapAsync: () => (fail ? Promise.reject(new Error('device lost')) : Promise.resolve()),
          getMappedRange: () => padded.buffer,
          unmap: () => {},
          destroy: () => { rec.destroyed = true; },
        } as unknown as GPUBuffer;
      }) as GPUDevice['createBuffer'];
      return { device, created };
    }

    it('draws the output pass once into an off-screen rgba8 target and returns tightly packed rows', async () => {
      const { device, created } = patternedDevice(() => 100 * 4);
      const p = new OutputPresenter();
      const a = fakeCanvas('a', gpu);
      p.attach(device, 'a', a.canvas, { width: 1920, height: 1080 }, defaultOutputConfig(), 'bgra8unorm');
      gpu.reset();
      const r = await p.capture('a', gpu.texture('program'), false, { width: 100, height: 5 });
      expect(r.ok).toBe(true);
      if (!r.ok) return;
      expect([r.width, r.height, r.format, r.rgba.length]).toEqual([100, 5, 'rgba8unorm', 100 * 5 * 4]);
      // Row padding (256-byte alignment) is stripped: pixel (x, y) is byte (y*7 + x) % 251.
      expect(r.rgba[0]).toBe(0);
      expect(r.rgba[399]).toBe(399 % 251);
      expect(r.rgba[400]).toBe(7);
      expect(r.rgba[400 * 4 + 5]).toBe((4 * 7 + 5) % 251);
      expect(Array.from(r.rgba).includes(0xff)).toBe(false);
      // Exactly one pass into the capture target, one copy out, one submit; the swapchain is never touched.
      expect(gpu.ops.filter((o) => o.op === 'beginRenderPass').map((o) => o.op === 'beginRenderPass' && o.target)).toEqual(['outputCapture:a']);
      expect(gpu.ops.filter((o) => o.op === 'copyTextureToBuffer')).toHaveLength(1);
      expect(gpu.counters.submits).toBe(1);
      expect(a.canvas.ctx.getCurrentTexture).not.toHaveBeenCalled();
      expect(p.status()[0]?.framesPresented).toBe(0);
      // The readback buffer is released.
      expect(created.map((c) => c.destroyed)).toEqual([true]);
    });

    it('defaults to the output size, clamps absurd sizes, and refuses an unknown output', async () => {
      const { device } = patternedDevice(() => 64 * 4);
      const p = new OutputPresenter();
      p.attach(device, 'a', fakeCanvas('a', gpu).canvas, { width: 64, height: 2 }, {}, 'bgra8unorm');
      const dflt = await p.capture('a', gpu.texture('program'), false);
      expect(dflt.ok && [dflt.width, dflt.height]).toEqual([64, 2]);
      const huge = await p.capture('a', gpu.texture('program'), false, { width: 1e9, height: -5 });
      expect(huge.ok && [huge.width, huge.height]).toEqual([MAX_CAPTURE_DIM, 1]);
      expect(await p.capture('nope', gpu.texture('program'), false)).toEqual({ ok: false, error: 'output "nope" is not attached' });
    });

    it('reports a failed readback instead of throwing, and still frees what it made', async () => {
      const { device, created } = patternedDevice(() => 16 * 4, true);
      const p = new OutputPresenter();
      p.attach(device, 'a', fakeCanvas('a', gpu).canvas, { width: 16, height: 4 }, {}, 'bgra8unorm');
      const r = await p.capture('a', gpu.texture('program'), false);
      expect(r).toEqual({ ok: false, error: 'device lost' });
      expect(created.every((c) => c.destroyed)).toBe(true);
    });

    it('uses the output\'s current config and the capture size in its uniform (the pin is what is captured)', async () => {
      const writes: Float32Array[] = [];
      const { device } = patternedDevice(() => 32 * 4);
      (device.queue as unknown as { writeBuffer: (b: unknown, o: number, d: Float32Array) => void }).writeBuffer = (_b, _o, d) => { writes.push(new Float32Array(d)); };
      const p = new OutputPresenter();
      p.attach(device, 'a', fakeCanvas('a', gpu).canvas, { width: 1920, height: 1080 }, { ...defaultOutputConfig(), testPattern: 'bars' }, 'bgra8unorm');
      await p.capture('a', gpu.texture('program'), true, { width: 32, height: 18 });
      const u = writes.at(-1);
      expect(Array.from(u?.slice(12, 16) ?? [])).toEqual([1, 1, 0, 1]); // gain, gamma, black, flipY (generative)
      expect(Array.from(u?.slice(16, 20) ?? [])).toEqual([3, 0, 32, 18]); // bars, no outline, capture size
    });
  }
});

describe('OutputPresenter warp mesh (#1676)', () => {
  let gpu: FakeGpu;
  beforeEach(() => {
    gpu = createFakeGpu();
  });

  const warped = (dx: number) => {
    const mesh = createMesh();
    mesh.offsets[4] = [dx, 0];
    return { ...defaultOutputConfig(), mesh };
  };

  /** The fake's passes, plus the indexed-draw calls a mesh output makes. */
  function meshFrame(p: OutputPresenter, generative = false) {
    const calls: string[] = [];
    const encoder = gpu.device.createCommandEncoder({ label: 'frame' });
    const begin = encoder.beginRenderPass.bind(encoder);
    encoder.beginRenderPass = (d) => Object.assign(begin(d), {
      setVertexBuffer: (_slot: number, b: GPUBuffer) => { calls.push(`vertices:${b.label}`); },
      setIndexBuffer: (b: GPUBuffer, f: string) => { calls.push(`indices:${b.label}:${f}`); },
      drawIndexed: (n: number) => { calls.push(`drawIndexed:${n > 0}`); },
      draw: (n: number) => { calls.push(`draw:${n}`); },
    });
    p.encode(encoder, gpu.texture('program'), generative);
    return calls;
  }

  it('draws a flat mesh with the plain full-screen pass', () => {
    const p = new OutputPresenter();
    p.attach(gpu.device, 'a', fakeCanvas('a', gpu).canvas, { width: 64, height: 64 }, { ...defaultOutputConfig(), mesh: createMesh(5, 5) }, 'bgra8unorm');
    expect(meshFrame(p)).toEqual(['draw:3']);
  });

  it('draws a warped mesh indexed, uploading geometry only when the config changes', () => {
    const p = new OutputPresenter();
    p.attach(gpu.device, 'a', fakeCanvas('a', gpu).canvas, { width: 64, height: 64 }, warped(0.1), 'bgra8unorm');
    const want = ['vertices:outputMeshVertices:a', 'indices:outputMeshIndices:a:uint16', 'drawIndexed:true'];
    expect(meshFrame(p)).toEqual(want);
    const writes = gpu.counters.writeBuffer;
    expect(meshFrame(p)).toEqual(want);
    expect(gpu.counters.writeBuffer).toBe(writes);
    // The Y flip is a uniform matter: no new geometry.
    meshFrame(p, true);
    expect(gpu.counters.writeBuffer).toBe(writes + 1);
    p.setConfig('a', warped(0.2));
    meshFrame(p, true);
    expect(gpu.counters.writeBuffer).toBe(writes + 4); // uniform, vertices, indices
    // Flattening goes back to the full-screen pipeline.
    p.setConfig('a', defaultOutputConfig());
    expect(meshFrame(p)).toEqual(['draw:3']);
    expect(gpu.counters.createRenderPipeline).toBe(2);
  });
});
