vi.mock('../services/shaderSound/soundCapture.worklet.ts?worker&url', () => ({ default: 'capture.js' }));
import { SoundTimeline } from './liveSound';

const RATE = 48_000;
/** 1024 frames whose left samples are their own stream position. */
const chunk = (endFrame: number) => ({
  samples: Float32Array.from({ length: 2048 }, (_, i) => (i % 2 ? -1 : endFrame - 1024 + (i >> 1))),
  endFrame,
});

describe('SoundTimeline (#1952)', () => {
  it('finds the sound of a page time although messages arrive late', () => {
    const t = new SoundTimeline(RATE);
    // Frame 0 was at 1000 ms; each message is 3-20 ms late.
    [9, 3, 20, 5].forEach((late, i) => {
      const end = (i + 1) * 1024;
      t.add(chunk(end), 1000 + (end / RATE) * 1000 + late);
    });
    const out = t.slice(1003 + 10, 100); // the origin is off by the smallest lateness
    expect(out[0]).toBe(480);
    expect(out[198]).toBe(579);
    expect(out[1]).toBe(-1);
    expect(t.heardUntilMs).toBeCloseTo(1003 + (4096 / RATE) * 1000, 6);
  });

  it('follows an audio clock that slips against the page\'s, or stops', () => {
    const t = new SoundTimeline(RATE);
    // Slips by 40 ms at chunk 100, suspended for a second at chunk 200.
    const originOf = (i: number) => 1000 + (i > 100 ? 40 : 0) + (i > 200 ? 1000 : 0);
    for (let i = 1; i <= 300; i++) t.add(chunk(i * 1024), originOf(i) + (i * 1024) / 48);
    const out = t.slice(900, RATE * 9);
    const left = (ms: number) => out[Math.round(((ms - 900) / 1000) * RATE) * 2];
    const heardAt = (i: number) => originOf(i) + ((i - 1) * 1024) / 48;
    expect(left(950)).toBe(0);
    for (const i of [2, 60, 140, 160, 240, 299]) expect(left(heardAt(i) + 1)).toBeCloseTo((i - 1) * 1024 + 48, -1);
    expect(left(heardAt(200) + 800)).toBe(0);
    expect(left(heardAt(300) + 100)).toBe(0);
  });
});
