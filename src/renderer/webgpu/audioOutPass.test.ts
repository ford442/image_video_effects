/**
 * The block-scheduled audio pass (#1947) on a recording fake GPU: what is allocated and when,
 * per-slot params and state, gains, swaps, crossfades, release, and the second pipeline.
 */
import fs from 'node:fs';
import path from 'node:path';
import { createFakeGpu, summarizeOps, type FakeGpu } from '../testing/fakeGpu';
import { expandShaderSource } from '../../test-utils/shaderSource';
import { consoleErrorHandler, setRendererErrorHandler } from '../ErrorHandling';
import { defaultSlotLayer, type SlotLayer } from '../layerState';
import { AUDIO_BLOCK_FRAMES } from './audioOut';
import { AudioOut, type AudioOutHost } from './audioOutPass';
import type { AudioPipeline } from './audioOutPipelines';
import { WebGPUPipelineModule } from './pipeline';
import type { ShaderSlot } from './webgpuConstants';

const RATE = 48_000;
const G0 = { label: 'g0' } as GPUBindGroupLayout;

function slot(shaderId: string | null, params = [0.5, 0.5, 0.5, 0.5], layer?: Partial<SlotLayer>): ShaderSlot {
  return { shaderId, enabled: !!shaderId, mode: 'chained', params, layer: { ...defaultSlotLayer(), ...layer } };
}

function setup() {
  const fake: FakeGpu = createFakeGpu();
  const buffers: Array<{ label: string; destroyed: boolean }> = [];
  const writes: Array<{ label: string; data: number[] }> = [];
  const make = fake.device.createBuffer.bind(fake.device);
  fake.device.createBuffer = ((d: GPUBufferDescriptor) => {
    const record = { label: d.label ?? '?', destroyed: false };
    buffers.push(record);
    return Object.assign(make(d), { destroy: () => { record.destroyed = true; } });
  }) as GPUDevice['createBuffer'];
  fake.device.queue.writeBuffer = ((b: GPUBuffer, _o: number, data: ArrayLike<number>) => {
    writes.push({ label: b.label, data: Array.from(data) });
  }) as unknown as GPUQueue['writeBuffer'];

  const pipelines: Record<string, AudioPipeline> = Object.fromEntries(['a', 'b', 'c'].map((id) => [id, {
    pipeline: { label: `audio:${id}` } as GPUComputePipeline,
    group0Layout: G0,
    group2Layout: { label: 'g2' } as GPUBindGroupLayout,
    usesSimRing: false,
    workgroupSizeX: id === 'c' ? 1 : 64,
  }]));
  const world = {
    device: fake.device as GPUDevice | null,
    slots: [] as ShaderSlot[],
    layout: G0,
    key: 'textures-1',
    played: 0,
    room: true,
  };
  const createGroup0 = vi.fn(() => ({ label: 'audioG0' }) as unknown as GPUBindGroup);
  const host: AudioOutHost = {
    device: () => world.device,
    slots: () => world.slots,
    pipelineFor: (id) => pipelines[id] ?? null,
    group0: () => ({ layout: world.layout, key: world.key }),
    createGroup0,
    simRing: () => null,
    uniforms: () => Float32Array.from({ length: 212 }, (_, i) => i),
  };
  const audio = new AudioOut(host);
  const blocks: number[] = [];
  const consumer = {
    sampleRate: RATE,
    playedFrames: () => world.played,
    ready: () => world.room,
    encodeBlock: (_e: GPUCommandEncoder, _m: GPUBuffer, b: { startFrame: number }) => { blocks.push(b.startFrame); },
  };
  /** Play `ms` of audio, one 10 ms tick at a time. */
  const run = (ms: number) => {
    for (let t = 0; t < ms; t += 10) {
      world.played += RATE / 100;
      vi.advanceTimersByTime(10);
    }
  };
  const written = (label: string) => writes.filter((w) => w.label === label).map((w) => w.data);
  const live = () => buffers.filter((b) => !b.destroyed).map((b) => b.label);
  return { fake, audio, world, consumer, blocks, run, written, writes, buffers, live, createGroup0, pipelines };
}

beforeEach(() => {
  vi.useFakeTimers();
  vi.spyOn(console, 'log').mockImplementation(() => undefined);
});
afterEach(() => {
  vi.useRealTimers();
  vi.restoreAllMocks();
});

describe('AudioOut', () => {
  it('does nothing without a consumer, or without a sound shader in a slot', () => {
    const t = setup();
    t.world.slots = [slot('a')];
    t.audio.onFrame(t.world.slots);
    vi.advanceTimersByTime(500);
    t.world.slots = [slot('silent')];
    t.audio.setConsumer(t.consumer);
    t.audio.onFrame(t.world.slots);
    vi.advanceTimersByTime(500);
    expect(t.buffers).toEqual([]);
    expect(t.fake.counters).toMatchObject({ submits: 0, createBindGroup: 0, encoders: 0 });
    expect(vi.getTimerCount()).toBe(0);
  });

  it('submits each block by itself: state snapshot, audio_main, mix, then the consumer copy', () => {
    const t = setup();
    t.world.slots = [slot('a'), slot('c')];
    t.audio.setConsumer(t.consumer);
    t.audio.onFrame(t.world.slots);
    t.run(200);
    expect(t.blocks).toEqual(t.blocks.map((_, i) => i * AUDIO_BLOCK_FRAMES));
    expect(t.fake.counters.submits).toBe(t.blocks.length);
    const ops = t.fake.submitted[0]!.ops;
    expect(summarizeOps(ops).map((o) => o.replace(/ ts.*/, ''))).toEqual([
      'clear:audioMix',
      'bufcopy:audioState>audioStatePrev', 'compute:audio-a',
      'bufcopy:audioState>audioStatePrev', 'compute:audio-c',
      'resolve:0+4',
      expect.stringMatching(/^bufcopy:timestamp-resolve/),
    ]);
    // Parallel: one invocation per sample. Serial: one workgroup. Each followed by its mix.
    expect(ops.filter((o) => o.op === 'dispatch').map((o) => (o as { x: number }).x)).toEqual([8, 8, 1, 8]);
    // Bind groups are per voice, not per block.
    expect(t.createGroup0).toHaveBeenCalledTimes(2);
  });

  it('gives each voice its own zoom_params, and reset only on its first block', () => {
    const t = setup();
    t.world.slots = [slot('a', [0.1, 0.2, 0.3, 0.4]), slot('b', [0.9, 0.8, 0.7, 0.6])];
    t.audio.setConsumer(t.consumer);
    // As modulated in the frame; the slots themselves hold the base values.
    t.audio.onFrame([slot('a', [0.15, 0.2, 0.3, 0.4]), t.world.slots[1]!]);
    t.run(50);
    const [first, second] = t.written('audioUniforms');
    expect(first!.slice(7, 13).map((v) => +v.toFixed(3))).toEqual([7, 0.15, 0.2, 0.3, 0.4, 12]);
    expect(second!.slice(8, 12).map((v) => +v.toFixed(3))).toEqual([0.9, 0.8, 0.7, 0.6]);
    const params = t.written('audioParams');
    expect(params.slice(0, 4)).toEqual([[RATE, 512, 0, 1], [RATE, 512, 0, 1], [RATE, 512, 512, 0], [RATE, 512, 512, 0]]);
  });

  it('ramps gain from block to block without a step, up to the slot opacity', () => {
    const t = setup();
    t.world.slots = [slot('a', undefined, { output: 'blend', opacity: 0.5 })];
    t.audio.setConsumer(t.consumer);
    t.audio.onFrame(t.world.slots);
    t.run(200);
    t.audio.onFrame([slot('a', undefined, { output: 'blend', opacity: 0.25 })]);
    t.run(100);
    // Opacity is ignored by a replace layer, for the picture and so for the sound.
    t.audio.onFrame([slot('a', undefined, { output: 'replace', opacity: 0.25 })]);
    t.run(100);
    const gains = t.written('audioMixParams');
    expect(gains[0]![0]).toBe(0);
    gains.slice(1).forEach((g, i) => expect(g[0]).toBe(gains[i]![1]));
    expect(gains.some((g) => g[1] === 0.5)).toBe(true);
    expect(gains.some((g) => g[1] === 0.25)).toBe(true);
    expect(gains.at(-1)![1]).toBe(1);
  });

  it('crossfades a shader swap: new buffers for the new voice, the old one freed once silent', () => {
    const t = setup();
    t.world.slots = [slot('a')];
    t.audio.setConsumer(t.consumer);
    t.audio.onFrame(t.world.slots);
    t.run(200);
    t.world.slots = [slot('b')];
    t.audio.onFrame(t.world.slots);
    t.run(10);
    expect(t.audio.getStatus().voices).toBe(2);
    expect(t.live().filter((l) => l === 'audioState')).toHaveLength(2);
    t.run(100);
    expect(t.audio.getStatus().voices).toBe(1);
    expect(t.live().filter((l) => l === 'audioState')).toHaveLength(1);
    expect(t.written('audioParams').filter((p) => p[3] === 1)).toHaveLength(2);
  });

  it('stretches the fade over a cue crossfade', () => {
    const t = setup();
    t.world.slots = [slot('a')];
    t.audio.setConsumer(t.consumer);
    t.audio.onFrame(t.world.slots);
    t.run(200);
    t.audio.startCrossfade(1000);
    t.world.slots = [slot('b')];
    t.audio.onFrame(t.world.slots);
    t.run(500);
    expect(t.audio.getStatus().voices).toBe(2);
    const [out, into] = t.written('audioMixParams').slice(-2);
    // Sine-eased, so near the half-way point both are near half.
    expect(out![1]).toBeGreaterThan(0.2);
    expect(out![1]).toBeLessThan(0.8);
    expect(out![1]! + into![1]!).toBeCloseTo(1);
    t.run(700);
    expect(t.audio.getStatus().voices).toBe(1);
  });

  it('releases everything and stops ticking when the last sound slot is cleared, even if paused', () => {
    for (const paused of [false, true]) {
      const t = setup();
      t.world.slots = [slot('a')];
      t.audio.setConsumer(t.consumer);
      t.audio.onFrame(t.world.slots);
      t.run(200);
      t.world.slots = [slot(null)];
      if (paused) vi.advanceTimersByTime(3000);
      else t.run(200);
      expect(t.audio.getStatus().voices).toBe(0);
      expect(t.live().filter((l) => l.startsWith('audio'))).toEqual([]);
      expect(vi.getTimerCount()).toBe(0);
    }
  });

  it('tells the consumer to let go when the last voice is gone and when the device is', () => {
    const t = setup();
    const release = vi.fn();
    t.world.slots = [slot('a')];
    t.audio.setConsumer({ ...t.consumer, release });
    t.audio.onFrame(t.world.slots);
    t.run(100);
    expect(release).not.toHaveBeenCalled();
    t.world.slots = [slot(null)];
    t.run(300);
    expect(release).toHaveBeenCalled();
    release.mockClear();
    t.world.slots = [slot('a')];
    t.audio.onFrame(t.world.slots);
    t.world.device = null;
    t.run(20);
    expect(release).toHaveBeenCalled();
  });

  it('rebuilds on a new device, and group 0 whenever its textures change', () => {
    const t = setup();
    t.world.slots = [slot('a')];
    t.audio.setConsumer(t.consumer);
    t.audio.onFrame(t.world.slots);
    t.run(100);
    t.world.key = 'textures-2';
    t.run(100);
    expect(t.createGroup0).toHaveBeenCalledTimes(2);

    t.audio.release();
    t.world.device = null;
    t.run(100);
    expect(t.live().filter((l) => l.startsWith('audio'))).toEqual([]);
    const next = createFakeGpu();
    t.world.device = next.device;
    t.audio.onFrame(t.world.slots);
    t.run(100);
    expect(next.counters.submits).toBeGreaterThan(0);
    // The stream carries on: forward only across the loss.
    expect([...t.blocks].sort((a, b) => a - b)).toEqual(t.blocks);
  });

  it('drops a voice whose group-0 layout was replaced instead of dispatching it', () => {
    const t = setup();
    t.world.slots = [slot('a')];
    t.audio.setConsumer(t.consumer);
    t.audio.onFrame(t.world.slots);
    t.run(100);
    const before = t.fake.counters.submits;
    t.world.layout = { label: 'g0-half' } as GPUBindGroupLayout;
    t.run(100);
    expect(t.fake.counters.submits).toBe(before);
    expect(t.audio.getStatus().voices).toBe(0);
  });

  it('generates any contiguous stretch on request: full blocks and the rest, silence included (#1952)', () => {
    const t = setup();
    t.audio.setConsumer({ ...t.consumer, ready: undefined });
    // Nothing makes sound yet: no work, but the position moves on.
    expect(t.audio.generate([slot('silent')], 0, 1601)).toBe(false);
    t.world.slots = [slot('a')];
    expect(t.audio.generate(t.world.slots, 1601, 1602)).toBe(true);
    expect(t.written('audioParams')).toEqual([[RATE, 512, 1601, 1], [RATE, 512, 2113, 0], [RATE, 512, 2625, 0], [RATE, 66, 3137, 0]]);
    expect(t.blocks).toEqual([1601, 2113, 2625, 3137]);
    expect(() => t.audio.generate(t.world.slots, 3204, 10)).toThrow(RangeError);
  });

  it('defers a block while the consumer has no room, without losing its place', () => {
    const t = setup();
    t.world.slots = [slot('a')];
    t.audio.setConsumer(t.consumer);
    t.audio.onFrame(t.world.slots);
    t.run(100);
    t.world.room = false;
    const n = t.blocks.length;
    t.run(30);
    expect(t.blocks).toHaveLength(n);
    t.world.room = true;
    t.run(100);
    expect(t.blocks).toEqual(t.blocks.map((_, i) => i * AUDIO_BLOCK_FRAMES));
    expect(t.audio.getStatus()).toMatchObject({ stalls: 0, skippedFrames: 0 });
    expect(t.audio.getStatus().deferred).toBeGreaterThan(0);
  });
});

describe('a block that fails before its submit', () => {
  it('is generated again from the same state', () => {
    const t = setup();
    const { encodeBlock } = t.consumer;
    let failing = true;
    t.consumer.encodeBlock = (...args) => {
      if (failing) throw new Error('no staging buffer');
      encodeBlock(...args);
    };
    setRendererErrorHandler(() => undefined);
    t.world.slots = [slot('a')];
    t.audio.setConsumer(t.consumer);
    t.audio.onFrame(t.world.slots);
    failing = false;
    vi.advanceTimersByTime(10); // playback stands still meanwhile
    setRendererErrorHandler(consoleErrorHandler);
    const params = t.written('audioParams');
    expect(params.slice(0, 3)).toEqual([[RATE, 512, 0, 1], [RATE, 512, 0, 1], [RATE, 512, 512, 0]]);
    const [failed, retried] = t.written('audioMixParams');
    expect(retried).toEqual(failed);
  });
});

describe('audio_main pipeline', () => {
  const load = (file: string) => expandShaderSource(fs.readFileSync(path.resolve(file), 'utf8'), path.basename(file));
  const errors: string[] = [];
  beforeEach(() => {
    vi.useRealTimers();
    vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    errors.length = 0;
    setRendererErrorHandler((e) => errors.push(e.message));
  });
  afterEach(() => setRendererErrorHandler(consoleErrorHandler));

  function compiler() {
    const fake = createFakeGpu();
    Object.assign(fake.device, {
      limits: { maxStorageBuffersPerShaderStage: 8, maxUniformBuffersPerShaderStage: 12, maxBindGroups: 4 },
    });
    const module = new WebGPUPipelineModule();
    module.setupComputeLayout(fake.device, false);
    const { shaderManager } = module;
    return { fake, module, shaderManager, compile: (id: string, wgsl: string) => shaderManager.compile(fake.device, module.pipelineLayout, id, wgsl) };
  }

  it('is built next to the visual one, reused, and evicted with it', async () => {
    const c = compiler();
    const tone = await load('scripts/fixtures/audio_out/tone.wgsl');
    expect(await c.compile('tone', tone)).toBe(true);
    expect(c.shaderManager.hasPipeline('tone')).toBe(true);
    expect(c.shaderManager.audio.get('tone')).toMatchObject({ workgroupSizeX: 64, usesSimRing: false });
    expect(c.fake.counters.createComputePipelineAsync).toBe(2);
    await c.compile('tone', tone);
    expect(c.fake.counters.createComputePipelineAsync).toBe(2);
    c.shaderManager.evict('tone');
    expect(c.shaderManager.audio.empty).toBe(true);
    expect(errors).toEqual([]);
  });

  it('keeps the latest of overlapping compiles, and none that was evicted meanwhile', async () => {
    const c = compiler();
    const tone = await load('scripts/fixtures/audio_out/tone.wgsl');
    const serial = tone.replace(/@workgroup_size\(64, 1, 1\)(?=\s*fn audio_main)/, '@workgroup_size(1, 1, 1)');
    c.module.setupComputeLayout(c.fake.device, false);
    const { audio } = c.shaderManager;
    const create = c.fake.device.createComputePipelineAsync.bind(c.fake.device);
    const finish: Array<() => void> = [];
    c.fake.device.createComputePipelineAsync = async (d) => {
      await new Promise<void>((resolve) => finish.push(resolve));
      return create(d);
    };
    const settle = async (n: number) => { while (finish.length < n) await new Promise((r) => setTimeout(r)); };

    const first = audio.compile('tone', serial, 'rgba32float');
    await settle(1);
    const second = audio.compile('tone', tone, 'rgba32float');
    await settle(2);
    finish[1]!();
    expect(await second).toBeNull();
    finish[0]!();
    expect(await first).toBeNull();
    expect(audio.get('tone')).toMatchObject({ workgroupSizeX: 64 });

    const late = audio.compile('tone', serial, 'rgba32float');
    await settle(3);
    audio.evict('tone');
    finish[2]!();
    await late;
    expect(audio.empty).toBe(true);
  });

  it('is not built for a shader without @group(2)', async () => {
    const c = compiler();
    expect(await c.compile('plasma', await load('public/shaders/plasma.wgsl'))).toBe(true);
    expect(c.shaderManager.audio.empty).toBe(true);
    expect(c.fake.counters.createComputePipelineAsync).toBe(1);
  });

  it('leaves the picture running and reports it when audio_main fails', async () => {
    const c = compiler();
    const tone = await load('scripts/fixtures/audio_out/tone.wgsl');
    const create = c.fake.device.createComputePipelineAsync.bind(c.fake.device);
    c.fake.device.createComputePipelineAsync = (d) =>
      (d.compute.entryPoint === 'audio_main' ? Promise.reject(new Error('no')) : create(d));
    expect(await c.compile('tone', tone)).toBe(true);
    expect(c.shaderManager.hasPipeline('tone')).toBe(true);
    expect(c.shaderManager.audio.get('tone')).toBeNull();
    expect(errors).toEqual([expect.stringMatching(/"tone" has no sound/)]);
  });
});
