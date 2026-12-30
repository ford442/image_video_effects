/**
 * sessionAutosave.ts — writes the running session to a snapshot, debounced.
 *
 * `markDirty()` on every change; a write follows once changes pause, and at the latest after
 * MAX_WAIT_MS while they keep coming (a MIDI fader never pauses). A write updates this session's
 * snapshot in place. Every CHECKPOINT_MS it starts a new one, so an effect that takes the page down
 * does not leave only itself in all three.
 *
 * `begin()` sets the baseline: the session with only the startup effect in it. A session that never
 * leaves it writes nothing, so it is never offered for restore. Until `isSettled()`, changes nobody
 * made (a shared link being applied) only move the baseline.
 */
import { rotateSnapshots, type SessionSnapshot, type SnapshotStorage } from './snapshots';

export const QUIET_MS = 2_000;
export const MAX_WAIT_MS = 8_000;
export const CHECKPOINT_MS = 5 * 60_000;
/** Serializing a long recorded set takes a while: keep it under 1/20 of the time. */
const COST_FACTOR = 20;

/** The contents without the timestamps every export stamps anew. */
export function contentKey(contents: string): string {
  return contents
    .replace(/"createdAt": "[^"]*"/, '')
    .replace(/"savedAt": \d+/, '');
}

/** contentKey, blind to which still image is showing: boot and auto-switch pick those at random. */
export function workKey(contents: string): string {
  return contentKey(contents).replace(/"source": \{\s*"kind": "(?:image|none)"[^}]*\}/, '');
}

export interface AutosaveStatus {
  lastSavedAt: number | null;
  error: string | null;
}

export interface SessionAutosaveDeps {
  storage: SnapshotStorage;
  sessionId: string;
  /** The session as a serialized project file; null while it cannot be read. May throw. */
  exportContents: () => string | null;
  /** From here on a change is the operator's. */
  isSettled: () => boolean;
  onStatus?: (status: AutosaveStatus) => void;
  now?: () => number;
}

export class SessionAutosave {
  private timer: ReturnType<typeof setTimeout> | null = null;
  private dirtySince: number | null = null;
  private lastCostMs = 0;
  private paused = false;
  private startNew = false;
  private disposed = false;
  private snapshot: SessionSnapshot | null = null;
  private count = 0;
  private baseline: string | null = null;
  private writtenKey: string | null = null;
  private exportedKey: string | null = null;
  private status: AutosaveStatus = { lastSavedAt: null, error: null };
  private readonly now: () => number;

  constructor(private readonly deps: SessionAutosaveDeps) {
    this.now = deps.now ?? Date.now;
  }

  /** `bootContents`: the session before anyone touched it. */
  begin(bootContents: string | null): void {
    const contents = bootContents ?? this.read();
    if (contents !== null) this.baseline = workKey(contents);
    this.markDirty();
  }

  markDirty(): void {
    if (this.disposed) return;
    const now = this.now();
    this.dirtySince ??= now;
    if (this.paused) return;
    const quiet = Math.max(QUIET_MS, this.lastCostMs * COST_FACTOR);
    const latest = this.dirtySince + Math.max(MAX_WAIT_MS, quiet);
    if (this.timer) clearTimeout(this.timer);
    this.timer = setTimeout(() => void this.flush(), Math.max(0, Math.min(quiet, latest - now)));
  }

  /** Write now if anything changed. The write is issued before the first await. */
  async flush(): Promise<void> {
    if (this.disposed || this.paused) return;
    if (this.refresh()) await this.write();
  }

  /** The page is going away. Synchronous up to the IndexedDB request. */
  close(): void {
    if (this.disposed || this.paused) return;
    this.refresh();
    if (!this.snapshot) return;
    this.snapshot = { ...this.snapshot, closedAt: this.now() };
    void this.write();
  }

  /** The operator exported a project file: this state is safe elsewhere. */
  async markExported(): Promise<void> {
    if (this.disposed) return;
    const contents = this.read();
    if (contents === null) return;
    this.exportedKey = contentKey(contents);
    this.refresh();
    if (!this.snapshot) return;
    this.snapshot = { ...this.snapshot, clean: this.writtenKey === this.exportedKey };
    await this.write();
  }

  /** While a restore proves itself: a snapshot that crashes the page must not be saved again. */
  pause(): void {
    this.paused = true;
    this.clearTimer();
  }

  /** Carries on in a new snapshot: the restored one may be this session's own. */
  resume(): void {
    if (!this.paused) return;
    this.paused = false;
    this.startNew = true;
    void this.flush();
  }

  dispose(): void {
    this.disposed = true;
    this.clearTimer();
  }

  private clearTimer(): void {
    if (this.timer) clearTimeout(this.timer);
    this.timer = null;
  }

  private read(): string | null {
    const start = performance.now();
    try {
      return this.deps.exportContents();
    } catch (e) {
      this.report({ error: e instanceof Error ? e.message : String(e) });
      return null;
    } finally {
      this.lastCostMs = performance.now() - start;
    }
  }

  /** Bring `this.snapshot` up to date with the session; true when it needs a write. */
  private refresh(): boolean {
    this.clearTimer();
    this.dirtySince = null;
    const contents = this.read();
    if (contents === null) return false;
    const key = contentKey(contents);
    if (key === this.writtenKey) return false;
    if (!this.snapshot) {
      const work = workKey(contents);
      if (!this.deps.isSettled()) this.baseline = work;
      if (work === this.baseline) return false;
    }
    const now = this.now();
    const { id, startedAt } = !this.snapshot || this.startNew || now - this.snapshot.startedAt >= CHECKPOINT_MS
      ? { id: `${this.deps.sessionId}:${this.count++}`, startedAt: now }
      : this.snapshot;
    this.snapshot = {
      id, sessionId: this.deps.sessionId, startedAt, savedAt: now, contents, clean: key === this.exportedKey,
    };
    this.startNew = false;
    this.writtenKey = key;
    return true;
  }

  private async write(): Promise<void> {
    const snapshot = this.snapshot;
    if (!snapshot) return;
    try {
      await this.deps.storage.put(snapshot);
      this.report({ lastSavedAt: snapshot.savedAt, error: null });
      await rotateSnapshots(this.deps.storage);
    } catch (e) {
      this.writtenKey = null; // try again on the next change
      this.report({ error: e instanceof Error ? e.message : String(e) });
    }
  }

  private report(patch: Partial<AutosaveStatus>): void {
    this.status = { ...this.status, ...patch };
    this.deps.onStatus?.(this.status);
  }
}
