import { alignRecordedSound, CHROMIUM_RECORDER_LAG_MS } from './webmSoundSync';

const el = (id: number[], ...body: Array<number[] | number>): number[] => {
  const data = body.flat();
  return [...id, 0x40 | (data.length >> 8), data.length & 0xff, ...data];
};
/** Unknown size, as MediaRecorder writes a segment and its clusters. */
const live = (id: number[], ...body: number[][]) => [...id, 0x01, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, ...body.flat()];
const text = (s: string) => [...s].map((c) => c.charCodeAt(0));
const block = (track: number, time: number, grouped = false) => {
  const data = [0x80 | track, (time >> 8) & 0xff, time & 0xff, 0x80, 7, 7];
  return grouped ? el([0xa0], el([0xa1], data)) : el([0xa3], data);
};
const float = (v: number) => [...new Uint8Array(new Float64Array([v]).buffer)].reverse();
const VIDEO = 1;
const AUDIO = 2;

interface Take { app?: string; clusters: Array<{ t: number; blocks: number[][] }>; tracks?: number[] }
function webm({ app = 'Chrome', clusters, tracks = [1, 2] }: Take): ArrayBuffer {
  return new Uint8Array([
    ...el([0x1a, 0x45, 0xdf, 0xa3], el([0x42, 0x82], text('webm'))),
    ...live([0x18, 0x53, 0x80, 0x67],
      el([0x15, 0x49, 0xa9, 0x66], el([0x4d, 0x80], text(app)), el([0x44, 0x89], float(9999))),
      el([0x16, 0x54, 0xae, 0x6b], ...tracks.map((type, i) => el([0xae], el([0xd7], [i + 1]), el([0x83], [type])))),
      ...clusters.map(({ t, blocks }) => live([0x1f, 0x43, 0xb6, 0x75], el([0xe7], [t >> 8, t & 0xff]), ...blocks))),
  ]).buffer;
}

/** [track, absolute ms] of every block that is still one, in file order. */
function read(buffer: ArrayBuffer) {
  const b = new Uint8Array(buffer);
  const out: Array<[number, number]> = [];
  const relative: number[] = [];
  let cluster = 0;
  let duration = 0;
  for (let at = 0; at + 3 < b.length;) {
    const idLength = Math.clz32(b[at]!) - 23;
    const id = [...b.subarray(at, at + idLength)].reduce((v, x) => v * 256 + x, 0);
    const sizeAt = at + idLength;
    if (b[sizeAt] === 0x01) { at = sizeAt + 8; continue; }
    const size = ((b[sizeAt]! & 0x3f) << 8) | b[sizeAt + 1]!;
    const data = sizeAt + 2;
    if (id === 0x1549a966 || id === 0xa0) { at = data; continue; }
    if (id === 0xe7) cluster = b[data]! * 256 + b[data + 1]!;
    if (id === 0x4489) duration = new DataView(buffer).getFloat64(data);
    if (id === 0xa3 || id === 0xa1) {
      const rel = new DataView(buffer).getInt16(data + 1);
      relative.push(rel);
      out.push([b[data]! & 0x7f, cluster + rel]);
    }
    at = data + size;
  }
  return { blocks: out, relative, duration };
}

const every = (track: number, step: number, from: number, to: number, base: number, grouped = false) => {
  const out: number[][] = [];
  for (let t = from; t < to; t += step) out.push(block(track, t - base, grouped));
  return out;
};

describe('alignRecordedSound (#1952)', () => {
  const take = (app?: string) => webm({
    app,
    clusters: [
      { t: 0, blocks: [...every(VIDEO, 40, 0, 1000, 0), ...every(AUDIO, 20, 0, 1000, 0, true)] },
      { t: 1000, blocks: [...every(VIDEO, 40, 1000, 2000, 1000, true), ...every(AUDIO, 20, 1000, 2000, 1000)] },
    ],
  });

  it('moves the sound earlier and leaves the pictures where they are', () => {
    const file = take();
    const bytes = file.byteLength;
    expect(alignRecordedSound(file, 75)).toBe(true);
    const shift = 75 + CHROMIUM_RECORDER_LAG_MS;
    expect(shift).toBe(120);
    const { blocks, relative, duration } = read(file);
    expect(file.byteLength).toBe(bytes);
    const audio = blocks.filter(([t]) => t === AUDIO).map(([, ms]) => ms);
    expect(audio).toEqual(Array.from({ length: 94 }, (_, i) => i * 20));
    const video = blocks.filter(([t]) => t === VIDEO).map(([, ms]) => ms);
    expect(video).toEqual(Array.from({ length: 47 }, (_, i) => i * 40)); // up to where the sound ends
    expect(duration).toBe(1880);
    // Chromium's MSE parser rejects negative ones.
    expect(Math.min(...relative)).toBeGreaterThanOrEqual(0);
  });

  it('adds the recorder\'s own lag only for Chromium', () => {
    const file = take('Lavf60');
    expect(alignRecordedSound(file, 80)).toBe(true);
    const audio = read(file).blocks.filter(([t]) => t === AUDIO);
    expect(audio).toHaveLength(96);
  });

  it('leaves a file it does not understand, or without sound, as it was', () => {
    const silent = webm({ tracks: [1], clusters: [{ t: 0, blocks: every(VIDEO, 40, 0, 400, 0) }] });
    const far = webm({ clusters: [{ t: 0, blocks: [...every(AUDIO, 20, 0, 400, 0), block(VIDEO, 300)] }, { t: 500, blocks: [block(VIDEO, 32_760), block(AUDIO, 32_760)] }] });
    const cut = take().slice(0, -3);
    for (const file of [silent, far, cut, new ArrayBuffer(64)]) {
      const before = new Uint8Array(file.slice(0));
      expect(alignRecordedSound(file, 80)).toBe(false);
      expect(new Uint8Array(file)).toEqual(before);
    }
  });
});
