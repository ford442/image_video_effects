/** showModeStore.ts — show mode's settings (localStorage) and what the running parts report. */
import { createExternalStore } from '../utils/externalStore';
import type { SessionSnapshot } from '../services/session/snapshots';
import type { WakeLockState } from './wakeLock';

/** `auto`: while a stage window is open or the canvas fills the screen. */
export type WakeLockPreference = 'auto' | 'on' | 'off';

export interface ShowModeSettings {
  showMode: boolean;
  wakeLock: WakeLockPreference;
}

const STORAGE_KEY = 'pixelocity.showMode.v1';

export function parseShowModeSettings(raw: string | null): ShowModeSettings {
  try {
    const v = JSON.parse(raw ?? '{}') as Partial<ShowModeSettings> | null;
    return {
      showMode: v?.showMode === true,
      wakeLock: v?.wakeLock === 'on' || v?.wakeLock === 'off' ? v.wakeLock : 'auto',
    };
  } catch {
    return { showMode: false, wakeLock: 'auto' };
  }
}

function load(): ShowModeSettings {
  try {
    return parseShowModeSettings(localStorage.getItem(STORAGE_KEY));
  } catch {
    return parseShowModeSettings(null);
  }
}

export const showModeSettings = createExternalStore<ShowModeSettings>(load());

export function updateShowModeSettings(patch: Partial<ShowModeSettings>): void {
  const next = { ...showModeSettings.get(), ...patch };
  showModeSettings.set(next);
  try {
    localStorage.setItem(STORAGE_KEY, JSON.stringify(next));
  } catch {
    // private mode / quota: the setting lasts for this page
  }
}

export interface ShowModeStatus {
  wakeLock: WakeLockState;
  lastSavedAt: number | null;
  saveError: string | null;
  /** Newest first. */
  snapshots: SessionSnapshot[];
}

export const showModeStatus = createExternalStore<ShowModeStatus>({
  wakeLock: 'off', lastSavedAt: null, saveError: null, snapshots: [],
});

export function reportShowModeStatus(patch: Partial<ShowModeStatus>): void {
  showModeStatus.set({ ...showModeStatus.get(), ...patch });
}

/** Restores one of `snapshots`; set by the runtime while it is mounted. */
export const restoreAction = createExternalStore<((snapshot: SessionSnapshot) => void) | null>(null);

/** Should the control window hold the wake lock? */
export function wantsWakeLock(
  settings: ShowModeSettings,
  state: { rendering: boolean; stagesOpen: number; fullScreen: boolean },
): boolean {
  if (!state.rendering) return false;
  if (settings.showMode || settings.wakeLock === 'on') return true;
  return settings.wakeLock === 'auto' && (state.stagesOpen > 0 || state.fullScreen);
}

/** Should closing or reloading the control window ask first? */
export function wantsUnloadGuard(
  settings: ShowModeSettings,
  state: { recording: boolean; exporting: boolean; stagesOpen: number },
): boolean {
  return settings.showMode || state.recording || state.exporting || state.stagesOpen > 0;
}
