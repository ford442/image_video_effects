/**
 * GPU readback of shader-audio blocks (#1948) with maps resolved by hand: delivery order, staging
 * exhaustion, failed maps, release while in flight, and what is allowed out of the worker.
 */
import { createAudioChannel } from '../audioChannel/channel';
import { createAudioChannelReader, createAudioChannelWriter } from '../audioChannel/transports';
import type { AudioChannelWriter } from '../audioChannel/channel';
import { createFakeGpu } from '../testing/fakeGpu';
import { AUDIO_STAGING_DEPTH, AudioReadback, sanitizeSamples } from './audioReadback';

const FRAMES = 512;
const MIX = { label: 'audioMix' } as GPUBuffer;

interface Staging { destroyed: boolean; mapped: boolean; resolve(value: number): void; reject(): void }

function setup() {
  const fake = createFakeGpu();
  const staging: Staging[] = [];
  /** Pending maps in submit order. */
  const maps: Staging[] = [];
  fake.device.createBuffer = ((d: GPUBufferDescriptor) => {
    const memory = new ArrayBuffer(d.size);
    const record: Staging = { destroyed: false, mapped: false, resolve: () => undefined, reject: () => undefined };
    staging.push(record);
    return {
      label: d.label,
      mapAsync: () => new Promise<void>((resolve, reject) => {
        if (record.mapped || record.destroyed) throw new Error('mapped twice, or after destroy');
        maps.push({
          ...record,
          resolve: (value) => { new Float32Array(memory).fill(value); record.mapped = true; resolve(); },
          reject: () => reject(new DOMException('device lost', 'AbortError')),
        });
      }),
      getMappedRange: (offset: number, size: number) => memory.slice(offset, offset + size),
      unmap: () => { record.mapped = false; },
      destroy: () => { record.destroyed = true; },
    } as unknown as GPUBuffer;
  }) as GPUDevice['createBuffer'];

  const ends = createAudioChannel(true);
  const writer = createAudioChannelWriter(ends.producer);
  const reader = createAudioChannelReader(ends.player);
  const readback = new AudioReadback(48_000, writer, () => fake.device);
  let next = 0;
  const submit = () => {
    const done = readback.encodeBlock(fake.device.createCommandEncoder(), MIX, { startFrame: next, frames: FRAMES });
    next += FRAMES;
    done();
  };
  /** First sample of every delivered block. */
  const delivered = () => {
    const left = new Float32Array(reader.available());
    reader.read(left, new Float32Array(left.length));
    return Array.from({ length: left.length / FRAMES }, (_, i) => +left[i * FRAMES]!.toFixed(3));
  };
  return { fake, staging, maps, writer, reader, readback, submit, delivered };
}

const flush = () => new Promise((r) => setTimeout(r, 0));

describe('AudioReadback', () => {
  it('delivers in startFrame order when maps resolve out of order', async () => {
    const t = setup();
    for (let i = 0; i < 4; i++) t.submit();
    t.maps[2]!.resolve(0.3);
    t.maps[1]!.resolve(0.2);
    await flush();
    expect(t.delivered()).toEqual([]);
    t.maps[0]!.resolve(0.1);
    await flush();
    expect(t.delivered()).toEqual([0.1, 0.2, 0.3]);
    t.maps[3]!.resolve(0.4);
    await flush();
    expect(t.delivered()).toEqual([0.4]);
    expect(t.staging.every((s) => !s.mapped)).toBe(true);
  });

  it('has no room while every staging buffer is in flight, and reuses them afterwards', async () => {
    const t = setup();
    for (let i = 0; i < AUDIO_STAGING_DEPTH; i++) {
      expect(t.readback.ready()).toBe(true);
      t.submit();
    }
    expect(t.readback.ready()).toBe(false);
    expect(() => t.submit()).toThrow('no free audio staging buffer');
    t.maps[0]!.resolve(0.5);
    await flush();
    expect(t.readback.ready()).toBe(true);
    t.submit();
    expect(t.staging).toHaveLength(AUDIO_STAGING_DEPTH);
  });

  it('does not lose a buffer to a submit that never happened', () => {
    const t = setup();
    for (let i = 0; i < 50; i++) {
      t.readback.encodeBlock(t.fake.device.createCommandEncoder(), MIX, { startFrame: 0, frames: FRAMES });
    }
    expect(t.staging).toHaveLength(1);
  });

  it('plays silence for a block that could not be read, and counts it', async () => {
    const t = setup();
    for (let i = 0; i < 3; i++) t.submit();
    t.maps[0]!.resolve(0.1);
    t.maps[1]!.reject();
    t.maps[2]!.resolve(0.3);
    await flush();
    expect(t.delivered()).toEqual([0.1, 0, 0.3]);
    expect(t.readback.getStatus()).toMatchObject({ channel: 'sab', sampleRate: 48_000, droppedBlocks: 1 });
  });

  it('keeps blocks while the channel is full and delivers them on a later tick', async () => {
    const t = setup();
    let room = false;
    const write = vi.spyOn(t.writer as AudioChannelWriter, 'write');
    const real = Object.getPrototypeOf(t.writer).write as AudioChannelWriter['write'];
    write.mockImplementation((s) => room && real.call(t.writer, s));
    t.submit();
    t.maps[0]!.resolve(0.1);
    await flush();
    expect(t.delivered()).toEqual([]);
    room = true;
    expect(t.readback.ready()).toBe(true);
    expect(t.delivered()).toEqual([0.1]);
  });

  it('release: idle buffers go now, blocks in flight are delivered first, then the stream ends', async () => {
    const t = setup();
    const end = vi.spyOn(t.writer, 'end');
    t.submit();
    t.submit();
    t.maps[0]!.resolve(0.1);
    await flush();
    t.readback.release();
    expect(t.staging.map((s) => s.destroyed)).toEqual([true, false]);
    expect(end).not.toHaveBeenCalled();
    t.maps[1]!.resolve(0.2);
    await flush();
    expect(t.staging.every((s) => s.destroyed)).toBe(true);
    expect(t.delivered()).toEqual([0.1, 0.2]);
    t.readback.release();
    expect(end).toHaveBeenCalledTimes(1);
    // A sound shader comes back.
    expect(t.readback.ready()).toBe(true);
    t.submit();
    t.maps[2]!.resolve(0.3);
    await flush();
    expect(t.delivered()).toEqual([0.3]);
  });

  it.each(['lost device', 'closed stream'])('%s: every buffer is freed and nothing rejects', async (why) => {
    const t = setup();
    const unhandled = vi.fn();
    process.on('unhandledRejection', unhandled);
    for (let i = 0; i < 5; i++) t.submit();
    t.readback.release();
    if (why === 'closed stream') t.readback.close();
    for (const m of t.maps) m.reject();
    await flush();
    await flush();
    process.off('unhandledRejection', unhandled);
    expect(unhandled).not.toHaveBeenCalled();
    expect(t.staging.every((s) => s.destroyed)).toBe(true);
    if (why === 'closed stream') {
      expect(t.delivered()).toEqual([]);
      expect(t.readback.ready()).toBe(false);
      expect(t.readback.getStatus().droppedBlocks).toBe(0);
    }
  });

  it('lets no NaN, infinity or out-of-range sample through', async () => {
    const out = new Float32Array(9);
    const bad = Float32Array.of(0, 1, -1, 0.5, NaN, Infinity, -Infinity, -1.5, 3e30);
    expect(sanitizeSamples(bad, out)).toBe(5);
    // An over-loud mix is clamped; garbage becomes silence rather than full scale.
    expect(Array.from(out)).toEqual([0, 1, -1, 0.5, 0, 0, 0, -1, 0]);

    const t = setup();
    t.submit();
    t.maps[0]!.resolve(NaN);
    await flush();
    expect(t.delivered()).toEqual([0]);
    expect(t.readback.getStatus().replacedSamples).toBe(FRAMES * 2);
  });
});
