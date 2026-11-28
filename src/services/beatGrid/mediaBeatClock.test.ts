import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { attachMediaBeatClock, BEAT_CLOCK_HEARTBEAT_MS, sampleMediaAnchor } from './mediaBeatClock';
import { modulationStore } from '../../modulation/store';
import type { BeatClockAnchor } from '../../modulation/beatGrid';

class FakeMedia extends EventTarget {
  paused = true;
  ended = false;
  readyState = 4;
  currentTime = 0;
  duration = 30;
  playbackRate = 1;
  loop = false;
}
const el = () => new FakeMedia() as unknown as HTMLMediaElement & FakeMedia;
const grid = { version: 1 as const, bpm: 120, firstBeatSec: 0, barStride: 4, phaseOffsetBeats: 0, confidence: 1, source: 'auto' as const,
  fileIdentity: { name: 'a.mp3', size: 5, durationSec: 30.1 } };

beforeEach(() => { modulationStore.reset(); vi.useFakeTimers(); });
afterEach(() => { vi.useRealTimers(); modulationStore.reset(); });

describe('sampleMediaAnchor', () => {
  it('reads the transport state', () => {
    const m = el();
    m.paused = false; m.currentTime = 4.5; m.playbackRate = 1.5; m.loop = true;
    expect(sampleMediaAnchor(m, () => 1000)).toEqual({ mediaTimeSec: 4.5, wallMs: 1000, playbackRate: 1.5, playing: true, durationSec: 30, loop: true });
    m.duration = NaN;
    expect(sampleMediaAnchor(m, () => 1000)).not.toHaveProperty('durationSec');
  });

  it('prefers a fresh video-frame anchor while playing', () => {
    const m = el();
    m.paused = false; m.currentTime = 4.4;
    expect(sampleMediaAnchor(m, () => 1100, { mediaTime: 4.5, wallMs: 1000 }).mediaTimeSec).toBeCloseTo(4.6, 12);
    expect(sampleMediaAnchor(m, () => 9000, { mediaTime: 4.5, wallMs: 1000 }).mediaTimeSec).toBe(4.4); // stale frame
  });
});

describe('attachMediaBeatClock', () => {
  it('anchors on attach and on transport events, heartbeats, and clears on detach', () => {
    const got: Array<BeatClockAnchor | null> = [];
    modulationStore.subscribeBeatClock((a) => got.push(a));
    const m = el();
    let wall = 0;
    const detach = attachMediaBeatClock(m, { now: () => wall });
    expect(got).toHaveLength(1);
    expect(got[0]).toMatchObject({ playing: false, mediaTimeSec: 0 });
    m.paused = false;
    m.dispatchEvent(new Event('play'));
    expect(got.at(-1)).toMatchObject({ playing: true });
    wall = 500; m.currentTime = 12;
    m.dispatchEvent(new Event('seeked'));
    expect(got.at(-1)).toMatchObject({ mediaTimeSec: 12, wallMs: 500 });
    const n = got.length;
    vi.advanceTimersByTime(BEAT_CLOCK_HEARTBEAT_MS * 2);
    expect(got.length).toBe(n + 2);
    detach();
    expect(got.at(-1)).toBeNull();
    m.dispatchEvent(new Event('pause'));
    vi.advanceTimersByTime(BEAT_CLOCK_HEARTBEAT_MS * 2);
    expect(got.at(-1)).toBeNull();
  });

  it('reports the loaded file as the source by duration (or exact identity)', () => {
    const m = el();
    const detach = attachMediaBeatClock(m);
    expect(modulationStore.getBeatSnapshot().fileIsSource).toBe(false);
    modulationStore.setFileGrid(grid);
    expect(modulationStore.getBeatSnapshot()).toMatchObject({ fileIsSource: true, active: 'file', live: true });
    m.duration = 95;
    m.dispatchEvent(new Event('loadedmetadata'));
    expect(modulationStore.getBeatSnapshot()).toMatchObject({ fileIsSource: false, active: 'manual' });
    detach();
    const exact = attachMediaBeatClock(m, { identity: () => ({ name: 'a.mp3', size: 5, durationSec: 30 }) });
    expect(modulationStore.getBeatSnapshot().fileIsSource).toBe(true);
    exact();
    expect(modulationStore.getBeatSnapshot().fileIsSource).toBe(false);
  });
});
