/**
 * #1395: a throwing renderFrame must not end the frame loop silently.
 */

import { setRendererErrorHandler, type RendererError } from '../ErrorHandling';
import { WebGPUFrameRenderer } from './frame';
import type { WebGPUFrameState } from './frameState';
import { createRealtimeClock } from './renderClock';
import { FramePacer, getFramePacer, resetFramePacerForTests, STALL_MS } from '../../output/framePacer';

describe('WebGPUFrameRenderer.startRenderLoop', () => {
  let queued: Array<() => void>;
  const errors: RendererError[] = [];

  beforeEach(() => {
    queued = [];
    errors.length = 0;
    vi.spyOn(window, 'requestAnimationFrame').mockImplementation((cb) => {
      queued.push(() => cb(0));
      return queued.length;
    });
    setRendererErrorHandler((e) => errors.push(e));
  });

  afterEach(() => {
    vi.restoreAllMocks();
    setRendererErrorHandler(() => {});
  });

  const tick = () => {
    const next = queued.shift();
    if (!next) throw new Error('loop did not schedule another frame');
    next();
  };

  it('keeps scheduling frames after renderFrame throws, and reports the error once', () => {
    const state = { initialized: true, clock: createRealtimeClock(), currentTime: 0, animationId: null } as unknown as WebGPUFrameState;
    const renderer = new WebGPUFrameRenderer();
    let calls = 0;
    vi.spyOn(renderer, 'renderFrame').mockImplementation(() => {
      calls += 1;
      if (calls <= 2) throw new Error('boom');
    });

    renderer.startRenderLoop(state);
    tick();
    tick();

    expect(calls).toBe(3);
    expect(queued).toHaveLength(1);
    expect(errors).toEqual([{ type: 'render-frame', message: 'boom', recoverable: true }]);
  });

  it('stops scheduling once the state is no longer initialized', () => {
    const state = { initialized: true, clock: createRealtimeClock(), currentTime: 0, animationId: null } as unknown as WebGPUFrameState;
    const renderer = new WebGPUFrameRenderer();
    vi.spyOn(renderer, 'renderFrame').mockImplementation(() => {
      state.initialized = false;
      throw new Error('device gone');
    });

    renderer.startRenderLoop(state);
    expect(queued).toHaveLength(0);
  });

  it('is paced by an opted-in stage master (one frame per tick) and falls back to rAF when it stalls (#1676)', () => {
    let now = 0;
    const timers: Array<{ at: number; fn: () => void }> = [];
    resetFramePacerForTests(new FramePacer({
      now: () => now,
      setTimeout: (fn, ms) => { const t = { at: now + ms, fn }; timers.push(t); return t; },
      clearTimeout: (h) => { const i = timers.indexOf(h as { at: number; fn: () => void }); if (i >= 0) timers.splice(i, 1); },
      requestFrame: (cb) => { queued.push(cb); return queued.length; },
      cancelFrame: () => undefined,
    }));
    try {
      const pacer = getFramePacer();
      const state = { initialized: true, clock: createRealtimeClock(), currentTime: 0, animationId: null } as unknown as WebGPUFrameState;
      const renderer = new WebGPUFrameRenderer();
      let frames = 0;
      vi.spyOn(renderer, 'renderFrame').mockImplementation(() => { frames += 1; });

      renderer.startRenderLoop(state);
      expect(frames).toBe(1);
      pacer.setMaster('stage-1');
      tick(); // the frame already in flight
      expect(frames).toBe(2);
      expect(queued).toHaveLength(0); // the main loop is no longer ticking
      for (let i = 0; i < 3; i++) { now += 16; pacer.tick('stage-1'); }
      expect(frames).toBe(5);

      now += STALL_MS + 1;
      for (const t of [...timers]) if (t.at <= now) { timers.splice(timers.indexOf(t), 1); t.fn(); }
      expect(queued).toHaveLength(1); // handed back to the display's frame
      tick();
      expect(frames).toBe(6);
      expect(queued).toHaveLength(1);

      // stopRenderLoop cancels whichever is pending.
      renderer.stopRenderLoop(state);
      expect(state.animationId).toBeNull();
    } finally {
      resetFramePacerForTests();
    }
  });
});

