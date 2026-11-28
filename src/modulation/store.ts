/**
 * store.ts — page-side modulation state (#1513 Part A). Pure TS, no DOM.
 *
 * Holds the routes the UI edits (with each target's resolved min/max), the tempo, live
 * external controller values and which target the mod-matrix panel was opened for.
 * Every change is mirrored into this realm's ModulationRuntime (the ?renderer=main path)
 * and announced to subscribers — WorkerWebGPUBackend forwards it to the render worker.
 */

import { resolveBeatClock, type BeatClockAnchor, type BeatClockSource, type BeatGrid } from './beatGrid';
import { getModulationRuntime } from './runtime';
import type { ModTarget, ResolvedRoute, Route } from './types';
import { isRoute, toRoute } from './validate';

export interface ParamRange {
  min: number;
  max: number;
}

export interface ModulationSnapshot {
  routes: readonly ResolvedRoute[];
  bpm: number;
}

/** Beat-clock state: the analysed file grid, the clock-source selector and what it resolves to. */
export interface BeatSnapshot {
  mode: BeatClockSource;
  /** The loaded audio file's grid (null: none analysed / unloaded). */
  fileGrid: BeatGrid | null;
  /** The loaded file is the media element the beat clock is synced to. */
  fileIsSource: boolean;
  /** What the bus gets (resolveBeatClock). */
  grid: BeatGrid | null;
  live: boolean;
  active: 'file' | 'manual';
}

type Listener = (s: ModulationSnapshot) => void;
type BeatListener = (s: BeatSnapshot) => void;
type BeatClockListener = (anchor: BeatClockAnchor | null) => void;
type ExternalListener = (values: Record<string, number>) => void;
type PanelListener = (target: ModTarget | null, open: boolean) => void;

const DEFAULT_RANGE: ParamRange = { min: 0, max: 1 };

let routes: ResolvedRoute[] = [];
let bpm = 120;
const listeners = new Set<Listener>();
const externalListeners = new Set<ExternalListener>();
const panelListeners = new Set<PanelListener>();
let panelOpen = false;
let panelTarget: ModTarget | null = null;
/** Range lookup for targets (slot, param) → shader-definition min/max. */
let rangeOf: (target: ModTarget) => ParamRange = () => DEFAULT_RANGE;
/** Ranges reported by the param sliders (shader-definition min/max), by `${slot}:${param}`. */
const knownRanges = new Map<string, ParamRange>();
const rangeKey = (t: ModTarget) => `${t.slot}:${t.param}`;

let clockSource: BeatClockSource = 'auto';
let fileGrid: BeatGrid | null = null;
let fileIsSource = false;
let beatAnchor: BeatClockAnchor | null = null;
/** A grid from an imported project, reused when its file is loaded again (beatGridLoader). */
let rememberedGrid: BeatGrid | null = null;
const beatListeners = new Set<BeatListener>();
const beatClockListeners = new Set<BeatClockListener>();

const snapshot = (): ModulationSnapshot => ({ routes, bpm });

const computeBeatSnapshot = (): BeatSnapshot => {
  const r = resolveBeatClock({ mode: clockSource, fileGrid, fileIsSource });
  return { mode: clockSource, fileGrid, fileIsSource, ...r };
};
/** Cached: stable identity between changes (useSyncExternalStore). */
let beatSnap = computeBeatSnapshot();
const beatSnapshot = (): BeatSnapshot => beatSnap;

function publishBeat(): void {
  beatSnap = computeBeatSnapshot();
  const s = beatSnap;
  getModulationRuntime().setBeatGrid(s.grid, s.live);
  for (const l of beatListeners) l(s);
}

function publish(): void {
  const rt = getModulationRuntime();
  rt.setRoutes(routes);
  rt.setBpm(bpm);
  const s = snapshot();
  for (const l of listeners) l(s);
}

function resolve(r: Route): ResolvedRoute {
  const range = r.target.param === 'opacity' ? DEFAULT_RANGE : knownRanges.get(rangeKey(r.target)) ?? rangeOf(r.target);
  return { ...toRoute(r), min: range.min, max: range.max };
}

export const modulationStore = {
  getSnapshot: snapshot,
  getRoutes(): Route[] {
    return routes.map(toRoute);
  },
  /** Replace every route (project import, panel edits). Invalid entries are dropped. */
  setRoutes(next: readonly Route[]): void {
    routes = next.filter(isRoute).map(resolve);
    publish();
  },
  upsertRoute(route: Route): void {
    if (!isRoute(route)) return;
    const resolved = resolve(route);
    const i = routes.findIndex((r) => r.id === route.id);
    routes = i < 0 ? [...routes, resolved] : routes.map((r, j) => (j === i ? resolved : r));
    publish();
  },
  removeRoute(id: string): void {
    routes = routes.filter((r) => r.id !== id);
    publish();
  },
  clear(): void {
    routes = [];
    publish();
  },
  /** Re-resolve ranges (call when a slot's shader changes). */
  setRangeResolver(fn: (target: ModTarget) => ParamRange): void {
    rangeOf = fn;
    routes = routes.map(resolve);
    publish();
  },
  /** Record a target's shader-definition range; re-resolves routes on that target when it changed. */
  setRange(target: ModTarget, range: ParamRange): void {
    if (!Number.isFinite(range.min) || !Number.isFinite(range.max)) return;
    const prev = knownRanges.get(rangeKey(target));
    if (prev && prev.min === range.min && prev.max === range.max) return;
    knownRanges.set(rangeKey(target), { min: range.min, max: range.max });
    if (routes.some((r) => r.target.slot === target.slot && r.target.param === target.param)) {
      routes = routes.map(resolve);
      publish();
    }
  },
  getRange: (target: ModTarget): ParamRange =>
    target.param === 'opacity' ? DEFAULT_RANGE : knownRanges.get(rangeKey(target)) ?? rangeOf(target),
  setBpm(next: number): void {
    if (!Number.isFinite(next) || next <= 0) return;
    bpm = next;
    publish();
  },
  getBpm: () => bpm,
  getBeatSnapshot: beatSnapshot,
  /** The analysed grid of the loaded audio file; null when it is unloaded or replaced. */
  setFileGrid(grid: BeatGrid | null): void {
    fileGrid = grid;
    if (!grid) fileIsSource = false;
    publishBeat();
  },
  /** Edit the file grid (×2 / ÷2 / nudge); a no-op without one. */
  updateFileGrid(fn: (grid: BeatGrid) => BeatGrid): void {
    if (!fileGrid) return;
    fileGrid = fn(fileGrid);
    publishBeat();
  },
  setClockSource(mode: BeatClockSource): void {
    if (mode === clockSource) return;
    clockSource = mode;
    publishBeat();
  },
  /** Called by the media-element sync: is the loaded file what is playing? */
  setFileIsSource(next: boolean): void {
    if (next === fileIsSource) return;
    fileIsSource = next;
    publishBeat();
  },
  /** Re-anchor the media clock (sent to the worker on transport events + a 1–2 Hz heartbeat). */
  syncBeatClock(anchor: BeatClockAnchor | null): void {
    beatAnchor = anchor;
    getModulationRuntime().syncBeatClock(anchor);
    for (const l of beatClockListeners) l(anchor);
  },
  getBeatAnchor: () => beatAnchor,
  /** Project import: keep this grid until its file is loaded (it is not applied before). */
  setRememberedGrid(grid: BeatGrid | null): void {
    rememberedGrid = grid;
  },
  getRememberedGrid: () => rememberedGrid,
  /** What a project export stores: the live file grid, else a remembered one. */
  getPersistableGrid: (): BeatGrid | null => fileGrid ?? rememberedGrid,
  subscribeBeat(listener: BeatListener): () => void {
    beatListeners.add(listener);
    return () => beatListeners.delete(listener);
  },
  subscribeBeatClock(listener: BeatClockListener): () => void {
    beatClockListeners.add(listener);
    return () => beatClockListeners.delete(listener);
  },
  /** External controller values (MIDI CC / OSC / keys), 0..1 by `${source}:${id}`. */
  setExternal(values: Record<string, number>): void {
    getModulationRuntime().setExternal(values);
    for (const l of externalListeners) l(values);
  },
  subscribe(listener: Listener): () => void {
    listeners.add(listener);
    return () => listeners.delete(listener);
  },
  subscribeExternal(listener: ExternalListener): () => void {
    externalListeners.add(listener);
    return () => externalListeners.delete(listener);
  },
  /** Open the mod-matrix panel, optionally pre-targeted at one slot param. */
  openPanel(target: ModTarget | null = null): void {
    panelOpen = true;
    panelTarget = target;
    for (const l of panelListeners) l(panelTarget, panelOpen);
  },
  closePanel(): void {
    panelOpen = false;
    for (const l of panelListeners) l(panelTarget, panelOpen);
  },
  getPanel: () => ({ open: panelOpen, target: panelTarget }),
  subscribePanel(listener: PanelListener): () => void {
    panelListeners.add(listener);
    return () => panelListeners.delete(listener);
  },
  /** Test hook. */
  reset(): void {
    routes = [];
    bpm = 120;
    clockSource = 'auto';
    fileGrid = null;
    fileIsSource = false;
    beatAnchor = null;
    rememberedGrid = null;
    beatListeners.clear();
    beatClockListeners.clear();
    beatSnap = computeBeatSnapshot();
    panelOpen = false;
    panelTarget = null;
    rangeOf = () => DEFAULT_RANGE;
    knownRanges.clear();
    listeners.clear();
    externalListeners.clear();
    panelListeners.clear();
  },
};
