/**
 * snapshots.ts — the session snapshots autosave keeps, and which one to offer after a restart.
 *
 * A snapshot is a serialized project file (services/project) plus a few flags. At most
 * MAX_SNAPSHOTS are kept. Pure logic; the IndexedDB side is indexedDbSnapshots.ts.
 */

export const MAX_SNAPSHOTS = 3;

export interface SessionSnapshot {
  id: string;
  /** The page load that wrote it. */
  sessionId: string;
  startedAt: number;
  savedAt: number;
  /** A serialized project file. */
  contents: string;
  /** The operator exported exactly this state to a project file: nothing to lose. */
  clean: boolean;
  /** The page went away normally (reload, closed tab). Absent after a crash. */
  closedAt?: number;
  /** Restored or turned down: listed, never offered again. */
  handled?: boolean;
  /** The session that began restoring this one and has not proved it yet. It may have crashed on it. */
  restoringBy?: string;
}

export interface SnapshotStorage {
  list(): Promise<SessionSnapshot[]>;
  put(snapshot: SessionSnapshot): Promise<void>;
  remove(id: string): Promise<void>;
}

export const newestFirst = (snapshots: readonly SessionSnapshot[]): SessionSnapshot[] =>
  [...snapshots].sort((a, b) => b.savedAt - a.savedAt);

/** Drop everything past the newest MAX_SNAPSHOTS. */
export async function rotateSnapshots(storage: SnapshotStorage): Promise<void> {
  const extra = newestFirst(await storage.list()).slice(MAX_SNAPSHOTS);
  await Promise.all(extra.map((s) => storage.remove(s.id)));
}

export interface RestoreChoice {
  /** The snapshot to offer, or null when the last session left nothing to restore. */
  offer: SessionSnapshot | null;
  /** The newest snapshot was passed over because restoring it did not finish last time. */
  skippedCrash: boolean;
  /** Snapshots the project validator rejects (to be deleted). */
  corrupt: SessionSnapshot[];
}

/**
 * What to offer on boot. Only the last session counts: when it left nothing behind (its state was
 * exported, restored or turned down), older snapshots are not dug up. Within that, a snapshot that
 * crashed the page while it was being restored, or that the validator rejects, gives way to the
 * next older one.
 */
export function chooseRestore(
  snapshots: readonly SessionSnapshot[],
  options: {
    sessionId: string;
    /** Sessions still running in another tab. */
    aliveSessions: ReadonlySet<string>;
    isValid: (contents: string) => boolean;
  },
): RestoreChoice {
  const choice: RestoreChoice = { offer: null, skippedCrash: false, corrupt: [] };
  const past = newestFirst(snapshots)
    .filter((s) => s.sessionId !== options.sessionId && !options.aliveSessions.has(s.sessionId))
    // Being restored in another tab right now: that tab has it.
    .filter((s) => s.restoringBy === undefined || !options.aliveSessions.has(s.restoringBy));
  const last = past[0];
  if (!last || last.clean || last.handled) return choice;
  for (const snapshot of past) {
    if (snapshot.restoringBy !== undefined) {
      choice.skippedCrash = true;
    } else if (!options.isValid(snapshot.contents)) {
      choice.corrupt.push(snapshot);
    } else if (!snapshot.clean && !snapshot.handled) {
      choice.offer = snapshot;
      break;
    }
  }
  return choice;
}
