import { OFFLINE_SOUND_RATE } from './offlineExportPlan';
import { OfflineSound, samplesBeforeFrame, softLimit, wavHeader, WavWriter } from './offlineSound';

const NTSC = 30_000 / 1001;

const sound = (patch = {}) => new OfflineSound({ fps: 30, totalFrames: 90, startSec: 0, soundtrack: null, mixSoundtrack: false, ...patch });
/** `frames` samples of a 3 kHz sine on both channels, from stream position `at`. */
const tone = (at: number, frames: number) =>
  Float32Array.from({ length: frames * 2 }, (_, i) => 0.8 * Math.sin((2 * Math.PI * 3000 * (at + (i >> 1))) / OFFLINE_SOUND_RATE));

describe('offline sound (#1952)', () => {
  it('splits 48 kHz over 29.97 fps without a gap, an overlap or any drift', () => {
    const s = sound({ fps: NTSC, totalFrames: 107_892 }); // an hour
    let next = 0;
    const sizes = new Set<number>();
    for (let n = 0; n < 107_892; n++) {
      const { startFrame, frames } = s.request(n);
      expect(startFrame).toBe(next);
      expect(Math.abs(startFrame - (n / NTSC) * 48_000)).toBeLessThanOrEqual(0.5);
      sizes.add(frames);
      next += frames;
    }
    expect([...sizes].sort()).toEqual([1601, 1602]);
    expect(next).toBe(s.totalSamples);
    expect(samplesBeforeFrame(30, 30)).toBe(48_000);
  });

  it('lets a frame\'s picture hear the sound that starts with it', () => {
    const s = sound();
    const silence = new Float32Array(3200);
    expect(s.add(silence)).toBe(silence);
    expect(Math.max(...s.features(0).bins)).toBe(0);
    s.add(tone(1600, 1600));
    const heard = s.features(1);
    expect(Math.max(...heard.bins)).toBeGreaterThan(0.1);
    // 3 kHz of 24 kHz over 128 bins.
    expect(Math.abs(heard.bins.indexOf(Math.max(...heard.bins)) - 16)).toBeLessThanOrEqual(1);
  });

  it('passes shader sound on untouched, and mixes the soundtrack from the start position only when asked', () => {
    const track = new Float32Array(OFFLINE_SOUND_RATE * 2).fill(0.1, OFFLINE_SOUND_RATE);
    const soundtrack = { left: track, right: track.map((x) => -x), sampleRate: OFFLINE_SOUND_RATE };
    const own = new Float32Array(3200).fill(0.5);
    expect(sound({ soundtrack }).add(own)).toBe(own);
    const mixed = sound({ soundtrack, startSec: 1, mixSoundtrack: true }).add(own);
    expect(mixed[0]).toBeCloseTo(0.6, 6);
    expect(mixed[1]).toBeCloseTo(0.4, 6);
    expect(sound({ soundtrack, mixSoundtrack: true }).add(own)[0]).toBeCloseTo(0.5, 6);
  });

  it('bends a loud sum below full scale instead of clipping it', () => {
    expect(softLimit(0.8)).toBe(0.8);
    expect(softLimit(-0.3)).toBe(-0.3);
    expect(softLimit(1.2)).toBeGreaterThan(0.9);
    expect(softLimit(2)).toBeLessThanOrEqual(1);
    expect(softLimit(-2)).toBe(-softLimit(2));
  });

  it('writes a stereo float WAV, in memory or piece by piece to a file', async () => {
    const view = new DataView(wavHeader(1000, 48_000));
    const text = (at: number, n: number) => Array.from({ length: n }, (_, i) => String.fromCharCode(view.getUint8(at + i))).join('');
    expect([text(0, 4), text(8, 8), text(36, 4), text(48, 4)]).toEqual(['RIFF', 'WAVEfmt ', 'fact', 'data']);
    expect([view.getUint32(4, true), view.getUint16(20, true), view.getUint16(22, true), view.getUint32(24, true), view.getUint16(34, true), view.getUint32(52, true)])
      .toEqual([8048, 3, 2, 48_000, 32, 8000]);

    const memory = new WavWriter(2, null);
    await memory.add(new Float32Array([1, 2]));
    await memory.add(new Float32Array([3, 4]));
    expect(memory.finish()?.size).toBe(56 + 16);

    const written: number[] = [];
    const stream = { write: async (b: ArrayBuffer) => { written.push(b.byteLength); } } as unknown as FileSystemWritableFileStream;
    const file = new WavWriter(1, stream);
    await file.add(new Float32Array([1, 2]));
    expect(written).toEqual([56, 8]);
    expect(file.finish()).toBeNull();
    expect(() => wavHeader(2 ** 29, 48_000)).toThrow(RangeError);
  });
});
