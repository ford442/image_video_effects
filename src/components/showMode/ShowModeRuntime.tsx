/**
 * ShowModeRuntime — what show mode does while the app runs (docs/SHOW_MODE.md): session autosave
 * and the restore offer (always), the wake lock and the unload guard (as the settings and the
 * session ask for them), and the status pill (show mode only).
 */
import { useEffect, useMemo, useRef, useState, useSyncExternalStore, type RefObject } from 'react';
import { stageOpenStore } from '../../output/stageOpenStore';
import type { RendererManager } from '../../renderer/RendererManager';
import { sessionBridge } from '../../services/session/sessionBridge';
import {
  reportShowModeStatus,
  showModeSettings,
  showModeStatus,
  wantsUnloadGuard,
  wantsWakeLock,
} from '../../showMode/showModeStore';
import { setUnloadGuard } from '../../showMode/unloadGuard';
import { WakeLockController } from '../../showMode/wakeLock';
import type { ExternalStore } from '../../utils/externalStore';
import { describeContents, formatSavedAt } from './describeSnapshot';
import { useSessionAutosave, type UseSessionAutosaveReturn } from './useSessionAutosave';
import './showMode.css';

export interface ShowModeRuntimeProps {
  rendererRef: RefObject<RendererManager | null>;
  /** The canvas is mounted and drawing. */
  rendering: boolean;
  /** The controls are hidden and the canvas fills the window. */
  canvasFull: boolean;
  /** A clip is being recorded. */
  isRecording: boolean;
}

const useStore = <T,>(store: Pick<ExternalStore<T>, 'get' | 'subscribe'>): T =>
  useSyncExternalStore(store.subscribe, store.get);

/** Fullscreen by the API, or by F11 (which only the media query sees). */
function useFullScreen(): boolean {
  const [full, setFull] = useState(false);
  useEffect(() => {
    const query = window.matchMedia?.('(display-mode: fullscreen)');
    const update = () => setFull(!!document.fullscreenElement || !!query?.matches);
    update();
    document.addEventListener('fullscreenchange', update);
    query?.addEventListener('change', update);
    return () => {
      document.removeEventListener('fullscreenchange', update);
      query?.removeEventListener('change', update);
    };
  }, []);
  return full;
}

/** Frame rate and GPU losses, once a second. Losses add up over renderer restarts. */
function useRendererHealth(rendererRef: RefObject<RendererManager | null>, onLoss: () => void) {
  const [health, setHealth] = useState({ fps: 0, losses: 0 });
  useEffect(() => {
    let seen = 0;
    let total = 0;
    const id = setInterval(() => {
      const manager = rendererRef.current;
      const losses = manager?.getDeviceRecoveryStatus().losses ?? 0;
      if (losses > seen) {
        total += losses - seen;
        onLoss();
      }
      seen = losses;
      const fps = Math.round(manager?.getCurrentFPS() ?? 0);
      setHealth((prev) => (prev.fps === fps && prev.losses === total ? prev : { fps, losses: total }));
    }, 1000);
    return () => clearInterval(id);
  }, [rendererRef, onLoss]);
  return health;
}

function RestoreBanner({ session }: { session: UseSessionAutosaveReturn }) {
  const { offer, result, restore, dismiss, clearResult } = session;
  const snapshot = offer?.snapshot;
  const summary = useMemo(() => (snapshot ? describeContents(snapshot.contents) : ''), [snapshot]);
  if (offer) {
    return (
      <div className="show-mode-banner" role="alertdialog" aria-label="Restore last session" data-testid="restore-session">
        {offer.skippedCrash && (
          <p>Restoring the latest snapshot did not finish last time{snapshot ? '; this is the one before it' : ''}. It is still listed under Show Mode in the sidebar.</p>
        )}
        {snapshot && (
          <p>
            <strong>{snapshot.closedAt ? 'Your last session was closed without saving a project.' : 'Your last session ended unexpectedly.'}</strong>
            {' '}Saved {formatSavedAt(snapshot.savedAt)}: {summary}.
          </p>
        )}
        <div className="show-mode-actions">
          {snapshot && <button type="button" className="gold-outline-btn" onClick={() => restore(snapshot)}>Restore last session</button>}
          <button type="button" className="gold-outline-btn" onClick={dismiss}>{snapshot ? 'Not now' : 'OK'}</button>
        </div>
      </div>
    );
  }
  if (!result) return null;
  return (
    <div className="show-mode-banner" role="status" data-testid="restore-result">
      <p><strong>{result.ok ? 'Session restored.' : 'The session could not be restored.'}</strong></p>
      {result.messages.length > 0 && <ul>{result.messages.map((m, i) => <li key={i}>{m}</li>)}</ul>}
      <div className="show-mode-actions">
        <button type="button" className="gold-outline-btn" onClick={clearResult}>OK</button>
      </div>
    </div>
  );
}

const WAKE_LOCK_LABEL = {
  held: 'Display awake',
  waiting: 'Display may sleep',
  unsupported: 'No wake lock',
  off: 'Display may sleep',
} as const;

function StatusPill({ fps, losses }: { fps: number; losses: number }) {
  const { wakeLock, lastSavedAt, saveError } = useStore(showModeStatus);
  const items: Array<{ text: string; warn: boolean; title?: string }> = [
    { text: WAKE_LOCK_LABEL[wakeLock], warn: wakeLock !== 'held' },
    { text: fps > 0 ? `${(1000 / fps).toFixed(1)} ms` : 'no frames', warn: fps === 0, title: 'Frame time' },
    { text: `GPU lost ${losses}×`, warn: losses > 0, title: 'Times the GPU device was lost since the page loaded' },
    saveError
      ? { text: 'Autosave failed', warn: true, title: saveError }
      : { text: lastSavedAt ? `Saved ${formatSavedAt(lastSavedAt)}` : 'Nothing to save yet', warn: false, title: 'Session autosave' },
  ];
  return (
    <div className="show-mode-pill" data-testid="show-mode-pill">
      <strong>SHOW</strong>
      {items.map(({ text, warn, title }) => (
        <span key={title ?? 'wake'} className={warn ? 'warn' : undefined} title={title}>{text}</span>
      ))}
    </div>
  );
}

export function ShowModeRuntime({ rendererRef, rendering, canvasFull, isRecording }: ShowModeRuntimeProps) {
  const settings = useStore(showModeSettings);
  const stagesOpen = useStore(stageOpenStore);
  const { setRecording, exporting } = useStore(sessionBridge.activity);
  const fullScreen = useFullScreen() || canvasFull;
  const session = useSessionAutosave();
  const { fps, losses } = useRendererHealth(rendererRef, session.saveNow);

  const wakeLockRef = useRef<WakeLockController | null>(null);
  const awake = wantsWakeLock(settings, { rendering, stagesOpen, fullScreen });
  useEffect(() => {
    const controller = new WakeLockController(window, (wakeLock) => reportShowModeStatus({ wakeLock }));
    reportShowModeStatus({ wakeLock: controller.state });
    wakeLockRef.current = controller;
    return () => controller.dispose();
  }, []);
  useEffect(() => wakeLockRef.current?.want(awake), [awake]);

  const guard = wantsUnloadGuard(settings, { recording: isRecording || setRecording, exporting, stagesOpen });
  useEffect(() => {
    setUnloadGuard(guard);
    return () => setUnloadGuard(false);
  }, [guard]);

  return (
    <>
      <RestoreBanner session={session} />
      {settings.showMode && <StatusPill fps={fps} losses={losses} />}
    </>
  );
}

export default ShowModeRuntime;
