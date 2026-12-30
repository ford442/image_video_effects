/**
 * sessionBridge.ts — how show mode (a lazy chunk) reaches the session, whose state lives in the
 * sidebar's hooks (ControlsContainer). Main bundle; keep it tiny.
 */
import { createExternalStore } from '../../utils/externalStore';

export interface SessionAccess {
  /** The session as a serialized project file. Throws when it is not valid. */
  exportSession: () => string;
  importSession: (contents: string) => Promise<{ ok: boolean; errors: string[]; warnings: string[] }>;
}

export interface SessionActivity {
  /** A VJ set is being recorded. */
  setRecording: boolean;
  /** An offline render is running. */
  exporting: boolean;
}

const access = createExternalStore<SessionAccess | null>(null);
const activity = createExternalStore<SessionActivity>({ setRecording: false, exporting: false });
type Event = 'changed' | 'exported';
let bootContents: string | null = null;
const listeners = new Set<(event: Event) => void>();

export const sessionBridge = {
  getAccess: access.get,
  /** Null while the sidebar is not mounted (Live Studio tab). */
  setAccess: access.set,
  activity,
  /** Notes what the session looks like when boot is over, before autosave (a lazy chunk) is there. */
  markBooted(): void {
    try {
      bootContents = access.get()?.exportSession() ?? null;
    } catch {
      bootContents = null; // autosave reports export errors
    }
  },
  getBootContents: () => bootContents,
  emit(event: Event): void {
    for (const l of [...listeners]) l(event);
  },
  /** `changed`: something a project file saves moved. `exported`: the operator saved a project file. */
  subscribe(listener: (event: Event) => void): () => void {
    listeners.add(listener);
    return () => { listeners.delete(listener); };
  },
};
