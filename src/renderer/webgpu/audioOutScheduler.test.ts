/**
 * Block scheduling for shader audio (#1947): steady, jittery, stalled and paused consumers.
 */
import { AUDIO_LEAD_MS, AUDIO_MAX_BLOCKS_PER_TICK, AudioBlockScheduler, fadeValue } from './audioOutScheduler';

const RATE = 48_000;
const BLOCK = 512;
const LEAD = (RATE * AUDIO_LEAD_MS) / 1000;

function stream(startFrame = 0) {
  const scheduler = new AudioBlockScheduler(RATE, startFrame, {
    blockFrames: BLOCK, leadMs: AUDIO_LEAD_MS, maxBlocksPerTick: AUDIO_MAX_BLOCKS_PER_TICK,
  });
  const starts: number[] = [];
  let skipped = 0;
  return {
    scheduler,
    starts,
    get skipped() { return skipped; },
    /** One tick; returns how many blocks it generated. */
    tick(played: number, nowMs: number): number {
      const plan = scheduler.plan(played, nowMs);
      skipped += plan.skipped;
      for (let i = 0; i < plan.blocks; i++) {
        starts.push(scheduler.nextFrame);
        scheduler.advance();
      }
      return plan.blocks;
    },
  };
}

const playedAt = (ms: number) => Math.floor((ms / 1000) * RATE);

function expectContiguous(starts: number[], from = 0): void {
  expect(starts).toEqual(starts.map((_, i) => from + i * BLOCK));
}

describe('AudioBlockScheduler', () => {
  it('fills the lead within the per-tick cap, then keeps it (steady ticks)', () => {
    const s = stream();
    expect(s.tick(0, 0)).toBe(AUDIO_MAX_BLOCKS_PER_TICK);
    s.tick(0, 10);
    for (let ms = 20; ms <= 5000; ms += 10) {
      s.tick(playedAt(ms), ms);
      const lead = s.scheduler.nextFrame - playedAt(ms);
      expect(lead).toBeGreaterThanOrEqual(LEAD);
      expect(lead).toBeLessThan(LEAD + BLOCK);
    }
    expect(s.skipped).toBe(0);
    expectContiguous(s.starts);
  });

  it('never runs dry or leaves a gap when ticks jitter up to 60 ms', () => {
    const s = stream();
    s.tick(0, 0);
    s.tick(0, 1);
    const gaps = [3, 60, 8, 45, 10, 1, 33, 60, 12];
    let ms = 1;
    for (let i = 0; i < 900; i++) {
      ms += gaps[i % gaps.length] ?? 10;
      expect(s.scheduler.nextFrame).toBeGreaterThan(playedAt(ms));
      s.tick(playedAt(ms), ms);
    }
    expect(s.skipped).toBe(0);
    expectContiguous(s.starts);
  });

  it('skips forward after a stall instead of generating the backlog', () => {
    const s = stream();
    s.tick(0, 0);
    s.tick(0, 10);
    const before = s.scheduler.nextFrame;
    // Two seconds without a tick: about 180 blocks behind.
    expect(s.tick(playedAt(2000), 2000)).toBeLessThanOrEqual(AUDIO_MAX_BLOCKS_PER_TICK);
    const resumed = s.starts.find((f) => f >= before) ?? 0;
    expect(resumed).toBeGreaterThan(playedAt(2000));
    expect(resumed).toBeLessThanOrEqual(playedAt(2000) + LEAD);
    expect(s.skipped).toBe(resumed - before);
    expect(s.skipped % BLOCK).toBe(0);
    // Forward only, and contiguous again from there.
    for (let ms = 2010; ms < 2500; ms += 10) s.tick(playedAt(ms), ms);
    expectContiguous(s.starts.filter((f) => f >= resumed), resumed);
    expect([...s.starts].sort((a, b) => a - b)).toEqual(s.starts);
  });

  it('stops generating while the consumer is paused and carries on without a gap', () => {
    const s = stream();
    for (let ms = 0; ms <= 100; ms += 10) s.tick(0, ms);
    const full = s.starts.length;
    expect(full * BLOCK).toBeGreaterThanOrEqual(LEAD);
    for (let ms = 110; ms < 60_000; ms += 10) expect(s.tick(0, ms)).toBe(0);
    for (let ms = 60_000; ms < 60_500; ms += 10) s.tick(playedAt(ms - 60_000), ms);
    expect(s.starts.length).toBeGreaterThan(full);
    expect(s.skipped).toBe(0);
    expectContiguous(s.starts);
  });

  it('goes quiet when ticks are throttled to 1 Hz, and resumes when they are not', () => {
    const s = stream();
    s.tick(0, 0);
    s.tick(playedAt(1000), 1000); // one late tick is a stall like any other
    for (let ms = 2000; ms <= 10_000; ms += 1000) expect(s.tick(playedAt(ms), ms)).toBe(0);
    expect(s.scheduler.starved).toBe(true);
    expect(s.tick(playedAt(10_010), 10_010)).toBeGreaterThan(0);
    expect(s.scheduler.starved).toBe(false);
  });

  it('starts at the consumer position, and ignores a position that is not a number', () => {
    const s = stream(12_345);
    expect(s.tick(Number.NaN, 0)).toBe(0);
    s.tick(12_345, 10);
    expectContiguous(s.starts, 12_345);
  });
});

describe('fadeValue', () => {
  it('moves monotonically from one end to the other and stays there', () => {
    const fade = { from: 0, to: 0.8, startFrame: 1000, frames: 400 };
    const values = Array.from({ length: 60 }, (_, i) => fadeValue(fade, 900 + i * 10));
    expect(values[0]).toBe(0);
    expect(values.at(-1)).toBe(0.8);
    expect(fadeValue(fade, 1200)).toBeCloseTo(0.4);
    values.slice(1).forEach((v, i) => expect(v).toBeGreaterThanOrEqual(values[i] ?? 0));
  });
});
