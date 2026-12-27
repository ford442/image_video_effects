/** Shader sound for an offline render (#1952): exactly the samples asked for, read back per frame. */
import { createFakeGpu } from '../testing/fakeGpu';
import { defaultSlotLayer } from '../layerState';
import type { AudioOutHost } from './audioOutPass';
import type { AudioPipeline } from './audioOutPipelines';
import { OfflineAudioOut } from './offlineAudioOut';
import type { ShaderSlot } from './webgpuConstants';

const slot = (shaderId: string) =>
  ({ shaderId, enabled: true, mode: 'chained', params: [0.5, 0.5, 0.5, 0.5], layer: defaultSlotLayer() }) as ShaderSlot;

function setup() {
  const fake = createFakeGpu();
  const staging: Array<{ size: number; destroyed: boolean; mapped: number }> = [];
  const make = fake.device.createBuffer.bind(fake.device);
  fake.device.createBuffer = ((d: GPUBufferDescriptor) => {
    if (d.label !== 'offlineAudioStaging') return Object.assign(make(d), { destroy: () => undefined });
    const record = { size: d.size, destroyed: false, mapped: 0 };
    staging.push(record);
    return Object.assign(make(d), {
      mapAsync: async () => { record.mapped++; },
      getMappedRange: () => new Float32Array(d.size / 4).fill(0.25).map((x, i) => (i === 3 ? NaN : x)).buffer,
      unmap: () => undefined,
      destroy: () => { record.destroyed = true; },
    });
  }) as GPUDevice['createBuffer'];
  const world = { slots: [] as ShaderSlot[], device: fake.device as GPUDevice | null };
  const layout = { label: 'g0' } as GPUBindGroupLayout;
  const host: AudioOutHost = {
    device: () => world.device,
    slots: () => world.slots,
    pipelineFor: (id) => (id === 'tone' ? {
      pipeline: { label: 'audio:tone' } as GPUComputePipeline,
      group0Layout: layout,
      group2Layout: { label: 'g2' } as GPUBindGroupLayout,
      usesSimRing: false,
      workgroupSizeX: 64,
    } as AudioPipeline : null),
    group0: () => ({ layout, key: 'k' }),
    createGroup0: () => ({}) as GPUBindGroup,
    simRing: () => null,
    uniforms: () => new Float32Array(212),
  };
  return { fake, staging, world, audio: new OfflineAudioOut(host, 48_000, () => 0) };
}

beforeEach(() => { vi.spyOn(console, 'log').mockImplementation(() => undefined); });
afterEach(() => { vi.restoreAllMocks(); });

describe('OfflineAudioOut (#1952)', () => {
  it('answers the exact number of samples, finite, and frees the staging buffer', async () => {
    const { audio, staging, world } = setup();
    world.slots = [slot('tone')];
    const samples = await audio.generate(world.slots, 0, 1601);
    expect(samples).toHaveLength(3202);
    expect(samples[0]).toBe(0.25);
    expect(samples[3]).toBe(0);
    expect(await audio.generate(world.slots, 1601, 1602)).toHaveLength(3204);
    expect(staging).toEqual([{ size: 12_808, destroyed: true, mapped: 1 }, { size: 12_816, destroyed: true, mapped: 1 }]);
    await expect(audio.generate(world.slots, 9999, 10)).rejects.toThrow(RangeError);
    expect(staging.at(-1)!.destroyed).toBe(true);
  });

  it('is silent without GPU work when no shader makes sound, and fails when the device is gone', async () => {
    const { audio, staging, world, fake } = setup();
    world.slots = [slot('picture-only')];
    expect(await audio.generate(world.slots, 0, 512)).toEqual(new Float32Array(1024));
    expect(staging.every((s) => s.mapped === 0 && s.destroyed)).toBe(true);
    expect(fake.counters.submits).toBe(0);
    world.device = null;
    await expect(audio.generate(world.slots, 512, 512)).rejects.toThrow('device');
  });
});
