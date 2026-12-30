import { useCallback, useEffect, useRef, useState } from 'react';
import { modulationStore } from '../../modulation/store';
import { getOutputLayoutStore } from '../../output/outputLayoutStore';
import { parseProjectFile } from '../../services/project';
import { openIndexedDbSnapshots } from '../../services/session/indexedDbSnapshots';
import { SessionAutosave } from '../../services/session/sessionAutosave';
import { sessionBridge } from '../../services/session/sessionBridge';
import { SESSION_ID } from '../../services/session/sessionId';
import { chooseRestore, newestFirst, type SessionSnapshot, type SnapshotStorage } from '../../services/session/snapshots';
import { reportShowModeStatus, restoreAction } from '../../showMode/showModeStore';

/** A restore that has run this long without taking the page down is good. */
export const RESTORE_PROVEN_MS = 15_000;
/** Without a click or key press, changes count as the operator's (MIDI, OSC, remote) from here on. */
const SETTLE_UNATTENDED_MS = 15_000;

const LOCK_PREFIX = 'pixelocity-session-';

/** Sessions still open in other tabs. Each holds a Web Lock for as long as its page lives. */
async function findAliveSessions(): Promise<Set<string>> {
  const locks = (navigator as { locks?: LockManager }).locks;
  if (!locks) return new Set();
  void locks.request(LOCK_PREFIX + SESSION_ID, () => new Promise<never>(() => undefined)).catch(() => undefined);
  const { held = [] } = await locks.query();
  return new Set(held.flatMap(({ name }) => (name?.startsWith(LOCK_PREFIX) ? [name.slice(LOCK_PREFIX.length)] : [])));
}

export interface RestoreOffer {
  /** Null: nothing to offer, only the notice. */
  snapshot: SessionSnapshot | null;
  /** Restoring the newest snapshot did not finish last time. */
  skippedCrash: boolean;
}

export interface UseSessionAutosaveReturn {
  offer: RestoreOffer | null;
  restore: (snapshot: SessionSnapshot) => void;
  dismiss: () => void;
  /** Outcome of the last restore. */
  result: { ok: boolean; messages: string[] } | null;
  clearResult: () => void;
  /** Write now (a GPU loss may be the start of something worse). */
  saveNow: () => void;
}

export function useSessionAutosave(): UseSessionAutosaveReturn {
  const [offer, setOffer] = useState<RestoreOffer | null>(null);
  const [result, setResult] = useState<UseSessionAutosaveReturn['result']>(null);
  const storageRef = useRef<SnapshotStorage | null>(null);
  const autosaveRef = useRef<SessionAutosave | null>(null);
  /** Snapshots of ended sessions, as found on start. */
  const pastRef = useRef<SessionSnapshot[]>([]);
  /** A restore on probation. */
  const provingRef = useRef<{ snapshot: SessionSnapshot; timer: ReturnType<typeof setTimeout> } | null>(null);

  const refreshList = useCallback(async () => {
    const list = await storageRef.current?.list().catch(() => null);
    if (list) reportShowModeStatus({ snapshots: newestFirst(list) });
  }, []);

  useEffect(() => {
    let disposed = false;
    const cleanup: Array<() => void> = [];
    const startedAt = performance.now();

    const start = async () => {
      const alive = await findAliveSessions().catch(() => new Set<string>());
      const storage = await openIndexedDbSnapshots();
      const snapshots = await storage.list();
      if (disposed) return;
      storageRef.current = storage;

      const choice = chooseRestore(snapshots, {
        sessionId: SESSION_ID, aliveSessions: alive, isValid: (c) => parseProjectFile(c).ok,
      });
      pastRef.current = snapshots.filter((s) => !alive.has(s.sessionId) && !choice.corrupt.includes(s) && !s.handled);
      if (choice.offer || choice.skippedCrash) setOffer({ snapshot: choice.offer, skippedCrash: choice.skippedCrash });
      await Promise.all(choice.corrupt.map((s) => storage.remove(s.id)));
      if (disposed) return;

      const autosave = new SessionAutosave({
        storage,
        sessionId: SESSION_ID,
        exportContents: () => sessionBridge.getAccess()?.exportSession() ?? null,
        isSettled: () => !!navigator.userActivation?.hasBeenActive || performance.now() - startedAt > SETTLE_UNATTENDED_MS,
        onStatus: ({ lastSavedAt, error }) => {
          reportShowModeStatus({ lastSavedAt, saveError: error });
          if (!error) void refreshList();
        },
      });
      autosaveRef.current = autosave;
      const dirty = () => autosave.markDirty();
      cleanup.push(
        () => autosave.dispose(),
        sessionBridge.subscribe((e) => (e === 'exported' ? void autosave.markExported() : dirty())),
        modulationStore.subscribe(dirty),
        modulationStore.subscribeBeat(dirty),
        getOutputLayoutStore().subscribe(dirty),
      );
      const onHide = () => {
        const proving = provingRef.current;
        if (proving) {
          // Left while still on probation, but not by a crash: it can be offered again.
          clearTimeout(proving.timer);
          void storage.put({ ...proving.snapshot, restoringBy: undefined });
        }
        autosave.close();
      };
      const onVisibility = () => { if (document.visibilityState === 'hidden') void autosave.flush(); };
      window.addEventListener('pagehide', onHide);
      document.addEventListener('visibilitychange', onVisibility);
      cleanup.push(
        () => window.removeEventListener('pagehide', onHide),
        () => document.removeEventListener('visibilitychange', onVisibility),
      );
      autosave.begin(sessionBridge.getBootContents());
      void refreshList();
    };

    start().catch((e: unknown) => {
      reportShowModeStatus({ saveError: `Autosave is unavailable: ${e instanceof Error ? e.message : String(e)}` });
    });
    return () => {
      disposed = true;
      for (const fn of cleanup) fn();
      autosaveRef.current = null;
    };
  }, [refreshList]);

  const restore = useCallback((snapshot: SessionSnapshot) => {
    const storage = storageRef.current;
    const access = sessionBridge.getAccess();
    if (!storage || !access || provingRef.current) return;
    setOffer(null);
    void (async () => {
      autosaveRef.current?.pause();
      const marked = { ...snapshot, restoringBy: SESSION_ID };
      const settle = async (patch: Partial<SessionSnapshot>) => {
        provingRef.current = null;
        autosaveRef.current?.resume(); // the restored state is this session's now
        await storage.put({ ...snapshot, restoringBy: undefined, ...patch }).catch(() => undefined);
        await refreshList();
      };
      try {
        await storage.put(marked); // on disk before anything is applied
        provingRef.current = {
          snapshot: marked,
          timer: setTimeout(() => void settle({ handled: true }), RESTORE_PROVEN_MS),
        };
        const outcome = await access.importSession(snapshot.contents);
        setResult({ ok: outcome.ok, messages: outcome.ok ? outcome.warnings : outcome.errors });
      } catch (e) {
        if (provingRef.current) clearTimeout(provingRef.current.timer);
        setResult({ ok: false, messages: [e instanceof Error ? e.message : String(e)] });
        await settle({});
      }
    })();
  }, [refreshList]);

  useEffect(() => {
    restoreAction.set(restore);
    return () => restoreAction.set(null);
  }, [restore]);

  const dismiss = useCallback(() => {
    setOffer(null);
    const storage = storageRef.current;
    if (!storage) return;
    // Every ended session: turning down the newest is not a request for the one before. Issued at
    // once, so that a reload right after the click cannot get in between.
    void Promise.all(pastRef.current.map((s) => storage.put({ ...s, handled: true })))
      .then(refreshList, () => undefined);
  }, [refreshList]);

  return {
    offer,
    restore,
    dismiss,
    result,
    clearResult: useCallback(() => setResult(null), []),
    saveNow: useCallback(() => void autosaveRef.current?.flush(), []),
  };
}
