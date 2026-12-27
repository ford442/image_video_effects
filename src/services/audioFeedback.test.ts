/**
 * A shader that makes sound and reads it back through the audio bus (#1950) is a feedback loop.
 * Simulated here in real time, which the software GPU of the browser test cannot keep up:
 * a tone whose level follows its own bass input, analysed as the bus's 'spectrum' tap does,
 * 60 frames per second, heard about 100 ms after the shader was told to make it.
 */
import { OfflineAudioAnalyser } from './offlineAudio';

const RATE = 48_000;
const FPS = 60;
const SPF = RATE / FPS;
const DELAY = 6; // frames
const SECONDS = 20;

/** Bass input per frame. `level` is what the shader does with it. */
function run(level: (bass: number) => number, gain = 1, hz = 750): number[] {
  const samples = new Float32Array(RATE * SECONDS);
  const analyser = new OfflineAudioAnalyser({ samples, sampleRate: RATE }, FPS);
  const heard: number[] = [];
  for (let f = 0; f < FPS * SECONDS; f++) {
    const amplitude = Math.min(1, Math.max(-1, level(heard[f - DELAY] ?? 0))) * gain;
    for (let i = f * SPF; i < (f + 1) * SPF; i++) samples[i] = amplitude * Math.sin((2 * Math.PI * hz * i) / RATE);
    // The frame's values come from the sound up to its start.
    heard.push(analyser.at(f).bass);
  }
  return heard;
}

const lastSeconds = (values: number[], s: number) => values.slice(-s * FPS);
const spread = (values: number[]) => Math.max(...values) - Math.min(...values);

describe('a shader that hears itself', () => {
  test.each([1, 4])('more bass, more level: settles below full scale (input gain %d)', (gain) => {
    const heard = run((bass) => 0.02 + bass, gain);
    expect(Math.max(...heard)).toBeLessThanOrEqual(1);
    expect(Math.max(...heard)).toBeGreaterThan(heard[DELAY]!);
    expect(spread(lastSeconds(heard, 5))).toBeLessThan(0.02);
  });

  test('more bass, less level: settles too', () => {
    const heard = run((bass) => 1 - 2 * bass);
    expect(spread(lastSeconds(heard, 5))).toBeLessThan(0.05);
  });

  test('a loop with a threshold pulses, and stays within 0..1', () => {
    const heard = run((bass) => (bass > 0.1 ? 0 : 1));
    expect(Math.min(...heard)).toBeGreaterThanOrEqual(0);
    expect(Math.max(...heard)).toBeLessThanOrEqual(1);
    expect(spread(lastSeconds(heard, 5))).toBeGreaterThan(0.1);
  });

  test('no sound in, no sound out: the loop cannot start by itself', () => {
    expect(Math.max(...run((bass) => bass))).toBe(0);
  });
});
