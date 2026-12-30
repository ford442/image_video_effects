/**
 * wakeLock.ts — keeps the display awake (Screen Wake Lock API) for as long as it is wanted.
 *
 * The browser drops the lock whenever the page is hidden, and may drop or refuse it at other times
 * (low battery). It is asked for again when the page is visible, then every RETRY_MS. Used by the
 * control window (show mode) and by each stage window.
 */

/** `waiting`: wanted but not held (page hidden, or the browser refused). */
export type WakeLockState = 'unsupported' | 'off' | 'held' | 'waiting';

export const RETRY_MS = 10_000;

export class WakeLockController {
  private wanted = false;
  private sentinel: WakeLockSentinel | null = null;
  private requesting = false;
  private retry: ReturnType<typeof setTimeout> | null = null;
  private readonly api: WakeLock | undefined;
  private readonly doc: Document;
  private lastState: WakeLockState;

  constructor(win: Window, private readonly onState?: (state: WakeLockState) => void) {
    this.api = (win.navigator as { wakeLock?: WakeLock }).wakeLock;
    this.doc = win.document;
    this.lastState = this.state;
    this.doc.addEventListener('visibilitychange', this.sync);
  }

  get state(): WakeLockState {
    if (!this.api) return 'unsupported';
    if (this.sentinel) return 'held';
    return this.wanted ? 'waiting' : 'off';
  }

  want(on: boolean): void {
    this.wanted = on;
    this.sync();
  }

  dispose(): void {
    this.doc.removeEventListener('visibilitychange', this.sync);
    this.want(false);
  }

  private readonly sync = (): void => {
    if (this.retry) clearTimeout(this.retry);
    this.retry = null;
    if (!this.wanted) {
      const held = this.sentinel;
      this.sentinel = null;
      void held?.release().catch(() => undefined);
    } else if (!this.sentinel && !this.requesting && this.doc.visibilityState === 'visible') {
      void this.request();
    }
    this.publish();
  };

  private async request(): Promise<void> {
    if (!this.api) return;
    this.requesting = true;
    let sentinel: WakeLockSentinel | null = null;
    try {
      sentinel = await this.api.request('screen');
    } catch {
      // refused (battery saver, policy, or the page was hidden meanwhile)
    }
    this.requesting = false;
    if (sentinel && !this.wanted) {
      void sentinel.release().catch(() => undefined); // turned off while the request was pending
      return;
    }
    if (sentinel && !sentinel.released) {
      this.sentinel = sentinel;
      sentinel.addEventListener('release', () => {
        if (this.sentinel !== sentinel) return;
        this.sentinel = null;
        this.scheduleRetry();
        this.publish();
      });
    } else {
      this.scheduleRetry();
    }
    this.publish();
  }

  private scheduleRetry(): void {
    if (this.wanted && this.retry === null) this.retry = setTimeout(this.sync, RETRY_MS);
  }

  private publish(): void {
    if (this.state === this.lastState) return;
    this.lastState = this.state;
    this.onState?.(this.state);
  }
}
