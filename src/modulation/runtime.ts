/**
 * runtime.ts — the modulation bus of one realm (#1513 Part A).
 *
 * One instance per JS realm: the render worker's (fed by the `setModulation` /
 * `setModulationExternal` commands) or the page's (fed by modulationStore when the
 * renderer runs on the main thread, ?renderer=main). frame.ts calls applyOverlay()
 * once per frame, so both render threads share this evaluator.
 *
 * The overlay swaps each modulated slot's `params` / `layer` for modulated copies for
 * the duration of the frame and restores the originals afterwards: base values (what the
 * UI set) are never written.
 */

import { crossRealmNowMs, getBeatPosition, mediaTimeAt, type BeatClockAnchor, type BeatGrid, type BeatPosition } from './beatGrid';
import { ModRouter } from './router';
import type { ModClock, ResolvedRoute } from './types';
import { isResolvedRoute } from './validate';

export interface OverlaySlot<L extends { opacity: number } = { opacity: number }> {
  params?: number[];
  layer?: L;
}

export interface OverlayAudio {
  bass: number;
  mid: number;
  treble: number;
}

export class ModulationRuntime {
  private readonly router = new ModRouter();
  private bpmValue = 120;
  private readonly external = new Map<string, number>();
  private injectedClock: ModClock | null = null;
  private frameTime = 0;
  /** Audio-file beat grid (null: beats follow the hand-set BPM on the frame clock). */
  private beatGrid: BeatGrid | null = null;
  /** Whether the live media clock may drive the grid (clock-source arbitration, beatGrid.ts). */
  private beatGridLive = false;
  private beatAnchor: BeatClockAnchor | null = null;
  /** Offline renders (#1401): media time is the frame's simulation time. */
  private offlineBeats = false;
  /** This frame's beat (grid + offset), or null. Computed once per frame in applyOverlay. */
  private frameBeat: number | null = null;
  private readonly frameClock: ModClock = {
    now: () => this.frameTime,
    bpm: () => this.bpmValue,
    beats: () => this.frameBeat,
  };

  constructor(private readonly wallMs: () => number = crossRealmNowMs) {}

  setRoutes(routes: readonly ResolvedRoute[]): void {
    this.router.setRoutes(routes.filter(isResolvedRoute));
  }

  get routeCount(): number {
    return this.router.routeCount;
  }

  setBpm(bpm: number): void {
    if (Number.isFinite(bpm) && bpm > 0) this.bpmValue = bpm;
  }

  getBpm(): number {
    return this.bpmValue;
  }

  setExternal(values: Record<string, number>): void {
    for (const [k, v] of Object.entries(values)) if (Number.isFinite(v)) this.external.set(k, v);
  }

  /**
   * Forget per-route evaluator state (envelopes, sample & hold, random walks) so an offline
   * render (#1401) starts every source as a fresh session would. Routes are kept.
   */
  resetState(): void {
    this.router.reset();
  }

  /** The audio-file grid and whether the live media clock drives it (null clears it). */
  setBeatGrid(grid: BeatGrid | null, live: boolean): void {
    this.beatGrid = grid;
    this.beatGridLive = !!grid && live;
  }

  getBeatGrid(): BeatGrid | null {
    return this.beatGrid;
  }

  /** Re-anchor the media clock (play / pause / seek / rate / loop wrap / heartbeat). null forgets it. */
  syncBeatClock(anchor: BeatClockAnchor | null): void {
    this.beatAnchor = anchor;
  }

  /** Offline renders: beats follow each frame's simulation time instead of the live media clock. */
  setOfflineBeatClock(offline: boolean): void {
    this.offlineBeats = offline;
  }

  /** Media time the grid is read at for a frame at `frameTimeSeconds`, or null when no grid applies. */
  beatMediaTime(frameTimeSeconds: number): number | null {
    if (!this.beatGrid) return null;
    if (this.offlineBeats) return frameTimeSeconds;
    if (!this.beatGridLive || !this.beatAnchor) return null;
    return mediaTimeAt(this.beatAnchor, this.wallMs());
  }

  /** The grid position for a frame at `frameTimeSeconds` (offset not applied), or null. */
  beatPosition(frameTimeSeconds: number): BeatPosition | null {
    const t = this.beatMediaTime(frameTimeSeconds);
    return t === null || !this.beatGrid ? null : getBeatPosition(t, this.beatGrid);
  }

  /** The beat the bus uses for a frame at `frameTimeSeconds`: continuousBeat + phaseOffsetBeats, or null. */
  beatAt(frameTimeSeconds: number): number | null {
    const p = this.beatPosition(frameTimeSeconds);
    return p === null || !this.beatGrid ? null : p.continuousBeat + (this.beatGrid.phaseOffsetBeats || 0);
  }

  /** Seam for #1401: a RenderClock replaces the frame-time clock. null restores it. */
  setClock(clock: ModClock | null): void {
    this.injectedClock = clock;
  }

  /**
   * Evaluate the bus for this frame and overlay it onto `slots` (indexed by physical slot).
   * Returns the function that restores the base values; call it after the frame is encoded.
   */
  applyOverlay<L extends { opacity: number }>(
    slots: Array<OverlaySlot<L>>,
    frameTimeSeconds: number,
    audio: OverlayAudio,
  ): () => void {
    if (this.router.routeCount === 0) return noop;
    this.frameTime = frameTimeSeconds;
    this.frameBeat = this.beatAt(frameTimeSeconds);
    this.router.step(this.injectedClock ?? this.frameClock, {
      bass: audio.bass,
      mid: audio.mid,
      high: audio.treble,
      external: this.external,
    });
    const undo: Array<() => void> = [];
    for (const index of this.router.modulatedSlots()) {
      const slot = slots[index];
      if (!slot) continue;
      const params = slot.params;
      const layer = slot.layer;
      const base = [params?.[0] ?? 0.5, params?.[1] ?? 0.5, params?.[2] ?? 0.5, params?.[3] ?? 0.5, layer?.opacity ?? 1];
      const o = this.router.overlay(index, base);
      if (!o) continue;
      if (o.mask & 0b1111 && params) {
        const next = params.slice();
        for (let i = 0; i < 4; i++) if (o.mask & (1 << i)) next[i] = o.values[i] ?? next[i] ?? 0;
        slot.params = next;
        undo.push(() => { slot.params = params; });
      }
      if (o.mask & 0b10000 && layer) {
        slot.layer = { ...layer, opacity: o.values[4] ?? layer.opacity };
        undo.push(() => { slot.layer = layer; });
      }
    }
    return () => { for (const u of undo) u(); };
  }
}

const noop = () => {};

let realmRuntime: ModulationRuntime | null = null;

/** This realm's bus (created on first use). */
export function getModulationRuntime(): ModulationRuntime {
  realmRuntime ??= new ModulationRuntime();
  return realmRuntime;
}

/** Test hook. */
export function resetModulationRuntime(): void {
  realmRuntime = null;
}
