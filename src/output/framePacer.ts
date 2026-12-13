/**
 * framePacer.ts — who ticks the renderer's frame loop.
 *
 * Default ("main"): the loop is paced by `requestAnimationFrame` of the thread that owns
 * the main canvas (the render worker's rAF follows the control window's display), exactly
 * as before this module existed.
 *
 * Opt-in per output ("stage"): one stage window is the *pacing master*. Its own
 * `requestAnimationFrame` (paced to the projector it is on) posts a tick over the stage
 * protocol; each tick runs at most one pending frame. This keeps a show running at the
 * stage's refresh rate when the control window is hidden or on a slower display.
 *
 * Fallback to the main loop, always safe:
 *  - the master stage closes / detaches / the opt-in is cleared → immediately;
 *  - no tick for STALL_MS (500 ms: minimised stage, hung window, a stage that never
 *    started ticking) → the pending frame is handed to rAF and the loop never waits again
 *    for a dead window. If the master's ticks come back (RESUME_TICKS healthy ones in a
 *    row) it takes the loop over again.
 *
 * Pure logic with an injected clock (now / timers / rAF), so every transition is tested
 * with a fake clock. One instance per thread that runs a frame loop (`getFramePacer()`).
 * No GPU, no DOM.
 */

/** No tick for this long and the main loop takes over. */
export const STALL_MS = 500;
/** Ticks closer together than this are a burst of queued messages: one frame, not several. */
export const MIN_TICK_GAP_MS = 4;
/** After a fallback the master must tick this many times, each within RESUME_GAP_MS, to be trusted again. */
export const RESUME_TICKS = 5;
export const RESUME_GAP_MS = 100;

export type PacingMode = 'main' | 'stage';
export type PacingFallbackReason = 'stalled' | 'stage-closed';

export interface PacingStatus {
  /** Who ticks the loop right now. */
  mode: PacingMode;
  /** The opted-in master output id, or null. In 'main' mode with a master set, it is waiting to be trusted (see `fallback`). */
  master: string | null;
  /** Why the main loop has the loop although a master was requested / last had it. */
  fallback: PacingFallbackReason | null;
  /** Frames driven by the master's ticks. */
  ticks: number;
  /** Times the stage lost the loop to the main loop because it stalled or closed. */
  fallbacks: number;
  /** ms since the master's last tick, or null. */
  lastTickAgeMs: number | null;
}

export interface PacerClock {
  now(): number;
  setTimeout(fn: () => void, ms: number): unknown;
  clearTimeout(handle: unknown): void;
  requestFrame(cb: () => void): unknown;
  cancelFrame(handle: unknown): void;
}

/** The real clock: rAF where the thread has it (dedicated workers do in Chromium), else a 60 Hz timer. */
export const realPacerClock: PacerClock = {
  now: () => (typeof performance !== 'undefined' ? performance.now() : Date.now()),
  setTimeout: (fn, ms) => setTimeout(fn, ms),
  clearTimeout: (h) => clearTimeout(h as ReturnType<typeof setTimeout>),
  requestFrame: (cb) => (typeof requestAnimationFrame === 'function'
    ? { raf: requestAnimationFrame(cb) }
    : { timer: setTimeout(cb, 1000 / 60) }),
  cancelFrame: (h) => {
    const handle = h as { raf?: number; timer?: ReturnType<typeof setTimeout> };
    if (handle.raf !== undefined && typeof cancelAnimationFrame === 'function') cancelAnimationFrame(handle.raf);
    if (handle.timer !== undefined) clearTimeout(handle.timer);
  },
};

export class FramePacer {
  private master: string | null = null;
  private mode: PacingMode = 'main';
  private fallback: PacingFallbackReason | null = null;
  private ticks = 0;
  private fallbacks = 0;
  private lastTickAt: number | null = null;
  private lastRunAt = Number.NEGATIVE_INFINITY;
  /** Consecutive healthy ticks seen while waiting to be trusted again. */
  private healthyTicks = 0;
  private watchdog: unknown = null;
  private nextHandle = 1;
  /** Callbacks waiting for the master's next tick. */
  private readonly pending = new Map<number, () => void>();
  /** Callbacks handed to the clock's frame request, by our handle. */
  private readonly inFlight = new Map<number, unknown>();

  constructor(private readonly clock: PacerClock = realPacerClock) {}

  /**
   * Opt `id` in as the pacing master (null: back to the main loop). The stage ticks;
   * until it does — or if it never does — the main loop keeps running (STALL_MS).
   */
  setMaster(id: string | null): void {
    if (id === this.master) return;
    this.master = id;
    this.fallback = null;
    this.healthyTicks = 0;
    this.lastTickAt = null;
    if (id === null) {
      this.enterMain();
      return;
    }
    // Hand the loop to the stage: the next scheduled frame waits for its tick.
    this.mode = 'stage';
    this.lastTickAt = this.clock.now();
    this.armWatchdog();
  }

  /** The master output went away (window closed, detached, backend switched). */
  release(id: string, reason: PacingFallbackReason = 'stage-closed'): void {
    if (this.master !== id) return;
    const wasStage = this.mode === 'stage';
    this.master = null;
    if (wasStage) this.fallbacks++;
    this.enterMain();
    this.fallback = reason;
  }

  /** One rAF tick of output `id` (its stage window's display). Ticks of other outputs are ignored. */
  tick(id: string): void {
    if (id !== this.master) return;
    const now = this.clock.now();
    const gap = this.lastTickAt === null ? 0 : now - this.lastTickAt;
    this.lastTickAt = now;

    if (this.mode === 'main') {
      // Waiting to be trusted again after a stall.
      if (this.master === null || this.fallback !== 'stalled') return;
      this.healthyTicks = gap <= RESUME_GAP_MS ? this.healthyTicks + 1 : 1;
      if (this.healthyTicks >= RESUME_TICKS) {
        this.mode = 'stage';
        this.fallback = null;
        this.healthyTicks = 0;
        this.armWatchdog();
      }
      return;
    }

    // The watchdog re-checks itself against lastTickAt; a tick never re-arms it (60-240 Hz).
    if (now - this.lastRunAt < MIN_TICK_GAP_MS) return;
    this.runPending();
  }

  /** Schedule one frame: the master's next tick in stage mode, the clock's frame otherwise. Returns a handle for `cancel`. */
  schedule(cb: () => void): number {
    const handle = this.nextHandle++;
    if (this.mode === 'stage') this.pending.set(handle, cb);
    else this.request(handle, cb);
    return handle;
  }

  cancel(handle: number): void {
    this.pending.delete(handle);
    const inFlight = this.inFlight.get(handle);
    if (inFlight !== undefined) {
      this.inFlight.delete(handle);
      this.clock.cancelFrame(inFlight);
    }
  }

  status(): PacingStatus {
    return {
      mode: this.mode,
      master: this.master,
      fallback: this.fallback,
      ticks: this.ticks,
      fallbacks: this.fallbacks,
      lastTickAgeMs: this.lastTickAt === null ? null : Math.max(0, this.clock.now() - this.lastTickAt),
    };
  }

  /** Tests and teardown. */
  dispose(): void {
    this.disarmWatchdog();
    for (const handle of [...this.inFlight.keys()]) this.cancel(handle);
    this.pending.clear();
  }

  // ── internals ────────────────────────────────────────────────────────────

  private runPending(): void {
    if (this.pending.size === 0) return;
    const due = [...this.pending.values()];
    this.pending.clear();
    this.lastRunAt = this.clock.now();
    this.ticks++;
    for (const cb of due) cb();
  }

  private request(handle: number, cb: () => void): void {
    this.inFlight.set(handle, this.clock.requestFrame(() => {
      this.inFlight.delete(handle);
      cb();
    }));
  }

  /** Back to the clock's frame request: whatever waited for a tick is handed over now. */
  private enterMain(): void {
    this.mode = 'main';
    this.disarmWatchdog();
    const waiting = [...this.pending.entries()];
    this.pending.clear();
    for (const [handle, cb] of waiting) this.request(handle, cb);
  }

  private armWatchdog(): void {
    this.disarmWatchdog();
    const last = this.lastTickAt ?? this.clock.now();
    // Fires just past the stall limit: a tick at exactly STALL_MS still counts as on time.
    const wait = Math.max(1, last + STALL_MS + 1 - this.clock.now());
    this.watchdog = this.clock.setTimeout(() => {
      this.watchdog = null;
      if (this.mode !== 'stage') return;
      const age = this.clock.now() - (this.lastTickAt ?? 0);
      if (age <= STALL_MS) {
        this.armWatchdog();
        return;
      }
      // The stage stopped ticking: the main loop takes the frame it was holding.
      this.fallbacks++;
      this.enterMain();
      this.fallback = 'stalled';
      this.healthyTicks = 0;
    }, wait);
  }

  private disarmWatchdog(): void {
    if (this.watchdog !== null) {
      this.clock.clearTimeout(this.watchdog);
      this.watchdog = null;
    }
  }
}

let shared: FramePacer | null = null;

/** This thread's pacer (the frame loop and the stage controller / worker host talk to the same one). */
export function getFramePacer(): FramePacer {
  if (!shared) shared = new FramePacer();
  return shared;
}

/** Tests only. */
export function resetFramePacerForTests(next: FramePacer | null = null): void {
  shared?.dispose();
  shared = next;
}
