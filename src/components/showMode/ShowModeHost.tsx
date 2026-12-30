/**
 * ShowModeHost — always mounted, tiny: loads the show-mode runtime (session autosave and restore,
 * wake lock, unload guard, status pill; a lazy chunk) once the app is up. docs/SHOW_MODE.md.
 */
import { useEffect, useState, type ComponentType } from 'react';
import { sessionBridge } from '../../services/session/sessionBridge';
import type { ShowModeRuntimeProps } from './ShowModeRuntime';

export interface ShowModeHostProps extends ShowModeRuntimeProps {
  /** The startup effect is in: a session can be read and restored. */
  ready: boolean;
}

export function ShowModeHost({ ready, ...props }: ShowModeHostProps) {
  const [Runtime, setRuntime] = useState<ComponentType<ShowModeRuntimeProps> | null>(null);
  useEffect(() => {
    if (ready) sessionBridge.markBooted();
  }, [ready]);
  useEffect(() => {
    if (!ready || Runtime) return;
    let cancelled = false;
    // Not React.lazy: without the chunk the show goes on, it does not hit an error boundary.
    import(/* webpackChunkName: "show-mode" */ './ShowModeRuntime').then(
      (m) => { if (!cancelled) setRuntime(() => m.default); },
      (e) => console.warn('[show mode] could not be loaded; no autosave, no wake lock:', e),
    );
    return () => { cancelled = true; };
  }, [ready, Runtime]);
  return Runtime ? <Runtime {...props} /> : null;
}

export default ShowModeHost;
