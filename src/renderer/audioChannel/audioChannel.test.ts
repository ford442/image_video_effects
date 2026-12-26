/**
 * The shader-audio sample channel (#1948): the same stream behaviour over both transports, then
 * what is particular to each. The port half runs on Node's real MessageChannel, so transferred
 * buffers really are detached.
 */
import { MessageChannel as NodeMessageChannel } from 'node:worker_threads';
import {
  AUDIO_RING_FRAMES,
  AUDIO_RING_HEADER_BYTES,
  createAudioChannel,
  type AudioChannelEnd,
  type AudioChannelReader,
  type AudioChannelWriter,
} from './channel';
import { AudioRingReader, AudioRingWriter } from './ring';
import { createAudioChannelReader, createAudioChannelWriter } from './transports';

const BLOCK = 512;
const QUANTUM = 128;

/** Interleaved stereo ramp: left = frame index, right = its negative. */
function ramp(start: number, frames = BLOCK): Float32Array {
  return Float32Array.from({ length: frames * 2 }, (_, i) => (i % 2 ? -1 : 1) * (start + (i >> 1)));
}

/** Let port messages arrive. */
const settle = () => new Promise((r) => setTimeout(r, 5));

const open: Array<AudioChannelWriter | AudioChannelReader> = [];
function connect(shared: boolean, onProgress?: () => void) {
  const ends = createAudioChannel(shared);
  const writer = createAudioChannelWriter(ends.producer, onProgress);
  const reader = createAudioChannelReader(ends.player);
  open.push(writer, reader);
  return { ends, writer, reader };
}

function read(reader: AudioChannelReader, frames = QUANTUM) {
  const left = new Float32Array(frames).fill(9);
  const right = new Float32Array(frames).fill(9);
  const count = reader.read(left, right);
  return { count, left: Array.from(left), right: Array.from(right) };
}

beforeEach(() => {
  vi.stubGlobal('MessageChannel', NodeMessageChannel);
});
afterEach(() => {
  open.splice(0).forEach((end) => end.close());
  vi.unstubAllGlobals();
});

describe.each([['sab', true], ['port', false]] as const)('audio channel over %s', (kind, shared) => {
  it('delivers a ramp complete and in order, many times around the buffer', async () => {
    const { writer, reader, ends } = connect(shared);
    expect([ends.producer.kind, ends.player.kind, writer.kind, reader.kind]).toEqual([kind, kind, kind, kind]);
    const got: number[] = [];
    let start = 0;
    // An odd block size, so that wrap-around falls inside a block.
    const total = Math.ceil((AUDIO_RING_FRAMES * 2.5) / 500);
    for (let sent = 0; sent < total;) {
      for (let i = 0; i < 20 && sent < total; i++, sent++) {
        expect(writer.write(ramp(start, 500))).toBe(true);
        start += 500;
      }
      await settle();
      while (reader.available() > 0) {
        const q = read(reader);
        for (let i = 0; i < q.count; i++) {
          got.push(q.left[i]!);
          if (q.right[i] !== -q.left[i]!) throw new Error(`channels differ at ${got.length}`);
        }
      }
      await settle();
    }
    expect(got.length).toBe(start);
    expect(got.findIndex((v, i) => v !== i)).toBe(-1);
    expect(writer.playedFrames()).toBe(start);
    expect(writer.bufferedFrames()).toBe(0);
  });

  it('empty: pads with silence, and the position stands still', async () => {
    const { writer, reader } = connect(shared);
    expect(read(reader)).toEqual({ count: 0, left: Array(QUANTUM).fill(0), right: Array(QUANTUM).fill(0) });
    writer.write(ramp(1, 100));
    await settle();
    const q = read(reader);
    expect(q.count).toBe(100);
    expect(q.left.slice(98)).toEqual([99, 100, ...Array(28).fill(0)]);
    read(reader);
    await settle();
    expect(writer.playedFrames()).toBe(100);
  });

  it('full: refuses a block whole, and takes it once there is room', async () => {
    const { writer, reader } = connect(shared);
    let start = 0;
    while (writer.write(ramp(start))) start += BLOCK;
    expect(start).toBe(AUDIO_RING_FRAMES);
    expect(writer.bufferedFrames()).toBe(AUDIO_RING_FRAMES);
    await settle();
    read(reader, BLOCK - 1);
    await settle();
    expect(writer.write(ramp(start))).toBe(false);
    read(reader, 1);
    await settle();
    expect(writer.write(ramp(start))).toBe(true);
    await settle();
    const rest = read(reader, AUDIO_RING_FRAMES);
    expect(rest.count).toBe(AUDIO_RING_FRAMES);
    expect(rest.left.findIndex((v, i) => v !== BLOCK + i)).toBe(-1);
  });

  it('counts one underrun per gap in the stream, none before it starts or after it ended', async () => {
    const { writer, reader } = connect(shared);
    read(reader);
    await settle();
    expect(writer.underruns()).toBe(0);
    writer.write(ramp(0, 200));
    await settle();
    for (let i = 0; i < 5; i++) read(reader); // 128, 72 (dry), then nothing
    await settle();
    expect([writer.underruns(), reader.underruns()]).toEqual([1, 1]);
    writer.write(ramp(200, 200));
    writer.end();
    await settle();
    for (let i = 0; i < 5; i++) read(reader);
    await settle();
    expect(writer.underruns()).toBe(1);
    // The next block starts the stream again.
    writer.write(ramp(400, 200));
    await settle();
    for (let i = 0; i < 5; i++) read(reader);
    await settle();
    expect(writer.underruns()).toBe(2);
  });
});

describe('shared ring', () => {
  it('keeps going when the cursors pass 2^31 and 2^32', () => {
    for (const near of [0x7fffff00, -0x100]) {
      const { ends } = connect(true);
      const { buffer } = ends.producer as Extract<AudioChannelEnd, { kind: 'sab' }>;
      new Int32Array(buffer, 0, 2).fill(near);
      const writer = new AudioRingWriter(buffer);
      const reader = new AudioRingReader(buffer);
      for (let start = 0; start < 4096; start += BLOCK) {
        expect(writer.write(ramp(start))).toBe(true);
        expect(writer.bufferedFrames()).toBe(BLOCK);
        expect(read(reader, BLOCK).left).toEqual(Array.from({ length: BLOCK }, (_, i) => start + i));
        expect(writer.playedFrames()).toBe(start + BLOCK);
      }
    }
  });

  it('rejects a buffer that is not a power of two', () => {
    expect(() => new AudioRingWriter(new SharedArrayBuffer(AUDIO_RING_HEADER_BYTES + 3 * 8))).toThrow('power of two');
  });
});

describe('message port', () => {
  it('moves the samples, reuses returned buffers, and reports progress', async () => {
    const progress = vi.fn();
    const { writer, reader, ends } = connect(false, progress);
    const { port } = ends.producer as Extract<AudioChannelEnd, { kind: 'port' }>;
    const sent: ArrayBuffer[] = [];
    const post = port.postMessage.bind(port);
    port.postMessage = ((message: { buffer?: ArrayBuffer }, transfer: Transferable[]) => {
      post(message, transfer ?? []);
      if (!message.buffer) return;
      expect(message.buffer.byteLength).toBe(0); // detached: moved, not copied
      sent.push(message.buffer);
    }) as MessagePort['postMessage'];
    let created = 0;
    vi.stubGlobal('ArrayBuffer', class extends ArrayBuffer {
      constructor(bytes: number) {
        super(bytes);
        created++;
      }
    });
    for (let i = 0; i < 10; i++) {
      writer.write(ramp(i * BLOCK));
      await settle();
      read(reader, BLOCK);
      await settle();
    }
    expect(sent).toHaveLength(10);
    expect(created).toBe(1);
    expect(progress).toHaveBeenCalledTimes(10);
  });

  it('closing either end is quiet', async () => {
    const { writer, reader } = connect(false);
    writer.write(ramp(0));
    await settle();
    reader.close();
    await settle();
    expect(() => { writer.write(ramp(BLOCK)); writer.end(); writer.close(); }).not.toThrow();
    expect(read(reader).count).toBe(0);
  });
});
