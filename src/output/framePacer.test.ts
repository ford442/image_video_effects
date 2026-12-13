import {
  FramePacer,
  MIN_TICK_GAP_MS,
  RESUME_TICKS,
  STALL_MS,
  type PacerClock,
} from './framePacer';

/** A hand-cranked clock: time moves only when the test says so; timers and rAF are queues. */
function fakeClock() {
  let t = 1000;
  let nextId = 1;
  const timers = new Map<number, { at: number; fn: () => void }>();
  const frames = new Map<number, () => void>();
  const clock: PacerClock = {
    now: () => t,
    setTimeout: (fn, ms) => { const id = nextId++; timers.set(id, { at: t + ms, fn }); return id; },
    clearTimeout: (h) => { timers.delete(h as number); },
    requestFrame: (cb) => { const id = nextId++; frames.set(id, cb); return id; },
    cancelFrame: (h) => { frames.delete(h as number); },
  };
  /** Advance time, firing due timers in order. */
  const advance = (ms: number) => {
    const end = t + ms;
    for (;;) {
      const due = [...timers.entries()].filter(([, v]) => v.at <= end).sort((a, b) => a[1].at - b[1].at)[0];
      if (!due) break;
      timers.delete(due[0]);
      t = Math.max(t, due[1].at);
      due[1].fn();
    }
    t = end;
  };
  /** The display refreshes: run every frame request queued so far. */
  const rafTick = () => {
    const due = [...frames.entries()];
    frames.clear();
    for (const [, cb] of due) cb();
  };
  return { clock, advance, rafTick, timers, frames, now: () => t };
}

/** A frame loop like WebGPUFrameRenderer.startRenderLoop: render, then schedule the next. */
function loop(pacer: FramePacer) {
  const state = { frames: 0, handle: 0, running: true };
  const frame = () => {
    if (!state.running) return;
    state.frames++;
    state.handle = pacer.schedule(frame);
  };
  frame();
  return state;
}

describe('FramePacer (fake clock)', () => {
  it('default: the clock\'s own frame request paces the loop, nothing else', () => {
    const f = fakeClock();
    const pacer = new FramePacer(f.clock);
    const l = loop(pacer);
    expect(l.frames).toBe(1);
    f.rafTick();
    f.rafTick();
    expect(l.frames).toBe(3);
    expect(pacer.status()).toMatchObject({ mode: 'main', master: null, fallback: null, ticks: 0, fallbacks: 0, lastTickAgeMs: null });
    expect(f.timers.size).toBe(0); // no watchdog without a master
  });

  it('a master stage paces the loop: one frame per tick, none from the main loop', () => {
    const f = fakeClock();
    const pacer = new FramePacer(f.clock);
    const l = loop(pacer);
    pacer.setMaster('stage-1');
    f.rafTick(); // the frame that was already in flight finishes and schedules into the stage
    expect(l.frames).toBe(2);
    f.rafTick();
    f.rafTick();
    expect(l.frames).toBe(2); // main loop no longer ticks
    for (let i = 0; i < 10; i++) {
      f.advance(16);
      pacer.tick('stage-1');
    }
    expect(l.frames).toBe(12);
    expect(pacer.status()).toMatchObject({ mode: 'stage', master: 'stage-1', ticks: 10, fallbacks: 0 });
    expect(pacer.status().lastTickAgeMs).toBe(0);
  });

  it('ignores ticks from an output that is not the master', () => {
    const f = fakeClock();
    const pacer = new FramePacer(f.clock);
    const l = loop(pacer);
    pacer.setMaster('stage-1');
    f.rafTick();
    const before = l.frames;
    f.advance(16);
    pacer.tick('stage-2');
    expect(l.frames).toBe(before);
  });

  it('coalesces a burst of queued ticks into one frame', () => {
    const f = fakeClock();
    const pacer = new FramePacer(f.clock);
    const l = loop(pacer);
    pacer.setMaster('s');
    f.rafTick();
    const before = l.frames;
    f.advance(16);
    pacer.tick('s');
    pacer.tick('s'); // delivered together after a busy spell
    pacer.tick('s');
    expect(l.frames).toBe(before + 1);
    f.advance(MIN_TICK_GAP_MS);
    pacer.tick('s');
    expect(l.frames).toBe(before + 2);
  });

  it('falls back to the main loop when the stage misses ticks for more than 500 ms, and keeps the frame it held', () => {
    const f = fakeClock();
    const pacer = new FramePacer(f.clock);
    const l = loop(pacer);
    pacer.setMaster('s');
    f.rafTick();
    for (let i = 0; i < 5; i++) { f.advance(16); pacer.tick('s'); }
    const atStall = l.frames;
    // Exactly 500 ms of silence is still on time…
    f.advance(STALL_MS);
    expect(pacer.status().mode).toBe('stage');
    // …one more millisecond is not.
    f.advance(1);
    expect(pacer.status()).toMatchObject({ mode: 'main', master: 's', fallback: 'stalled', fallbacks: 1 });
    // The frame the stage was holding is now the main loop's: it runs on the next display refresh.
    expect(f.frames.size).toBe(1);
    f.rafTick();
    expect(l.frames).toBe(atStall + 1);
    f.rafTick();
    f.rafTick();
    expect(l.frames).toBe(atStall + 3);
  });

  it('a stage that never ticks (never started, popup stuck) falls back too, measured from when it was made master', () => {
    const f = fakeClock();
    const pacer = new FramePacer(f.clock);
    const l = loop(pacer);
    pacer.setMaster('s');
    f.rafTick();
    f.advance(STALL_MS);
    expect(pacer.status().mode).toBe('stage');
    f.advance(2);
    expect(pacer.status()).toMatchObject({ mode: 'main', fallback: 'stalled' });
    f.rafTick();
    expect(l.frames).toBe(3);
  });

  it('is trusted again only after RESUME_TICKS healthy ticks in a row', () => {
    const f = fakeClock();
    const pacer = new FramePacer(f.clock);
    const l = loop(pacer);
    pacer.setMaster('s');
    f.rafTick();
    f.advance(STALL_MS + 5);
    expect(pacer.status().mode).toBe('main');
    f.rafTick();

    // A lone tick (a minimised window flickering) does not take the loop back…
    f.advance(300);
    pacer.tick('s');
    for (let i = 0; i < RESUME_TICKS - 2; i++) { f.advance(16); pacer.tick('s'); }
    expect(pacer.status().mode).toBe('main');
    // …a gap resets the streak…
    f.advance(300);
    pacer.tick('s');
    for (let i = 0; i < RESUME_TICKS - 2; i++) { f.advance(16); pacer.tick('s'); }
    expect(pacer.status().mode).toBe('main');
    // …and a full streak resumes it.
    f.advance(16);
    pacer.tick('s');
    expect(pacer.status()).toMatchObject({ mode: 'stage', fallback: null });
    const before = l.frames;
    f.rafTick(); // the main loop's last frame schedules into the stage again
    f.rafTick();
    f.advance(16);
    pacer.tick('s');
    expect(l.frames).toBeGreaterThan(before);
    expect(pacer.status().fallbacks).toBe(1);
  });

  it('the master closing hands the loop back at once and clears the master', () => {
    const f = fakeClock();
    const pacer = new FramePacer(f.clock);
    const l = loop(pacer);
    pacer.setMaster('s');
    f.rafTick();
    f.advance(16); pacer.tick('s');
    const before = l.frames;
    pacer.release('s');
    expect(pacer.status()).toMatchObject({ mode: 'main', master: null, fallback: 'stage-closed', fallbacks: 1 });
    expect(f.timers.size).toBe(0); // watchdog disarmed
    f.rafTick();
    expect(l.frames).toBe(before + 1);
    // Releasing someone else, or twice, changes nothing.
    pacer.release('other');
    pacer.release('s');
    expect(pacer.status().fallbacks).toBe(1);
  });

  it('opting out (null) goes back to the main loop without counting a fallback', () => {
    const f = fakeClock();
    const pacer = new FramePacer(f.clock);
    const l = loop(pacer);
    pacer.setMaster('s');
    f.rafTick();
    pacer.setMaster(null);
    expect(pacer.status()).toMatchObject({ mode: 'main', master: null, fallback: null, fallbacks: 0 });
    f.rafTick();
    expect(l.frames).toBe(3);
  });

  it('switching master restarts the grace period', () => {
    const f = fakeClock();
    const pacer = new FramePacer(f.clock);
    loop(pacer);
    pacer.setMaster('a');
    f.advance(STALL_MS - 50);
    pacer.setMaster('b');
    f.advance(STALL_MS - 50);
    expect(pacer.status()).toMatchObject({ mode: 'stage', master: 'b' });
    f.advance(60);
    expect(pacer.status().mode).toBe('main');
  });

  it('cancel works for a frame waiting on a tick and for one in flight', () => {
    const f = fakeClock();
    const pacer = new FramePacer(f.clock);
    let ran = 0;
    const inFlight = pacer.schedule(() => { ran++; });
    pacer.cancel(inFlight);
    f.rafTick();
    expect(ran).toBe(0);

    pacer.setMaster('s');
    const waiting = pacer.schedule(() => { ran++; });
    pacer.cancel(waiting);
    f.advance(16);
    pacer.tick('s');
    expect(ran).toBe(0);
  });

  it('a long-running master keeps exactly one watchdog timer', () => {
    const f = fakeClock();
    const pacer = new FramePacer(f.clock);
    loop(pacer);
    pacer.setMaster('s');
    f.rafTick();
    for (let i = 0; i < 600; i++) { f.advance(16); pacer.tick('s'); }
    expect(f.timers.size).toBe(1);
    expect(pacer.status()).toMatchObject({ mode: 'stage', fallbacks: 0 });
  });
});
