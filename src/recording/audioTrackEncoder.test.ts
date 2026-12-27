import { AudioTrackEncoder, pickAudioEncoderConfig, type PickedAudioEncoder } from './audioTrackEncoder';

/** Cuts its input into packets, like a real encoder: whole ones, the last padded at flush. */
class FakeEncoder {
  state = 'unconfigured';
  encodeQueueSize = 0;
  given = 0;
  sent = 0;
  constructor(private readonly init: AudioEncoderInit, private readonly packet: number, private readonly rate: number) {}
  configure() { this.state = 'configured'; }
  encode(data: { numberOfFrames: number }) {
    this.given += data.numberOfFrames;
    while ((this.sent + 1) * this.packet <= this.given) this.emit();
  }
  async flush() { while (this.sent * this.packet < this.given) this.emit(); }
  close() { this.state = 'closed'; }
  private emit() {
    const timestamp = Math.round((this.sent * this.packet * 1e6) / this.rate);
    this.init.output({ timestamp } as EncodedAudioChunk, this.sent++ === 0 ? { decoderConfig: { codec: 'x', numberOfChannels: 2, sampleRate: this.rate } } : {});
  }
}

const supports = (...codecs: string[]) => async (c: AudioEncoderConfig) => ({ supported: codecs.includes(c.codec), config: c });

async function encode(picked: PickedAudioEncoder, packet: number, total: number, delay = 0) {
  const chunks: Array<{ t: number; meta: boolean }> = [];
  let encoder!: FakeEncoder;
  const track = await AudioTrackEncoder.start(picked, total, (_c, meta, t) => chunks.push({ t, meta: !!meta?.decoderConfig }), {
    createEncoder: (init) => (encoder = new FakeEncoder(init, packet, picked.config.sampleRate)) as unknown as AudioEncoder,
    measureDelay: async () => delay,
  });
  for (let at = 0; at < total; at += 1601) await track.add(new Float32Array(Math.min(1601, total - at) * 2));
  await track.finish();
  return { chunks, encoder };
}

describe('audio track encoder (#1952)', () => {
  beforeEach(() => {
    vi.stubGlobal('AudioData', class {
      numberOfFrames: number;
      constructor(init: AudioDataInit) { this.numberOfFrames = init.numberOfFrames; }
      close() {}
    });
  });
  afterEach(() => vi.unstubAllGlobals());

  it('picks what the container can hold and the browser can encode', async () => {
    expect((await pickAudioEncoderConfig('webm', 44_100, supports('opus', 'mp4a.40.2')))?.candidate.muxCodec).toBe('A_OPUS');
    expect((await pickAudioEncoderConfig('mp4', 48_000, supports('opus', 'mp4a.40.2')))?.candidate.muxCodec).toBe('aac');
    expect((await pickAudioEncoderConfig('mp4', 48_000, supports('opus')))?.candidate.muxCodec).toBe('opus');
    expect(await pickAudioEncoderConfig('webm', 48_000, supports('mp4a.40.2'))).toBeNull();
    expect(await pickAudioEncoderConfig('webm', 48_000)).toBeNull(); // no AudioEncoder here
  });

  it('ends within one packet of the last sample', async () => {
    const picked = (await pickAudioEncoderConfig('webm', 48_000, supports('opus')))!;
    for (const total of [48_000, 48_001, 96_096]) {
      const { chunks, encoder } = await encode(picked, 960, total);
      expect(chunks[0]).toEqual({ t: 0, meta: true });
      const end = chunks.length * 960;
      expect(end).toBeGreaterThanOrEqual(total);
      expect(end - total).toBeLessThan(960);
      expect(encoder.state).toBe('closed');
    }
  });

  it('takes a delay the file cannot state out of the track, in whole packets', async () => {
    const picked = (await pickAudioEncoderConfig('mp4', 48_000, supports('mp4a.40.2')))!;
    for (const delay of [1024, 2112]) {
      const { chunks, encoder } = await encode(picked, 1024, 48_000, delay);
      // Padding + delay is a whole number of packets, and those are not in the file.
      const skipped = Math.ceil(delay / 1024);
      expect(encoder.given).toBe(48_000 + skipped * 1024);
      expect(chunks[0]).toEqual({ t: 0, meta: true });
      expect(Math.abs(chunks[1]!.t - (1024 * 1e6) / 48_000)).toBeLessThanOrEqual(1); // µs
      expect(chunks).toHaveLength(Math.ceil(48_000 / 1024));
      expect(chunks.filter((c) => c.meta)).toHaveLength(1);
    }
  });
});
