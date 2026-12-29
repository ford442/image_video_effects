import { crossfadeMix, easeInOutSine, lerpParamMap, ParamMap, ParamMapSchema, snapToStep } from '../utils/transitionMath';
import {
  beatsToMs,
  DEFAULT_GRID_SETTINGS,
  nextQuantizedBoundary,
  type GridClockSample,
  type GridFallback,
  type GridFallbackReason,
  type GridQuantizeSettings,
} from './gridQuantize';

type OrchestratorState = 'IDLE' | 'WAITING' | 'TRANSITIONING';

export interface TransitionSchemaSlot {
  params: ParamMapSchema;
}

export interface TransitionOrchestratorConfig {
  /**
   * 'timer': every `intervalMs`. 'beat': on any detected onset. 'grid': on a downbeat of the
   * beat grid (see `grid`), degrading to `gridFallback` while no usable grid is available.
   */
  source: 'timer' | 'beat' | 'grid';
  intervalMs?: number;
  /** In 'grid' mode this is only the fallback duration: `grid.durationBeats` wins while the grid drives. */
  durationMs: number;
  easing?: (x: number) => number;
  /** 'grid' source: which downbeats start a transition and how long it lasts in beats. */
  grid?: GridQuantizeSettings;
  /** 'grid' source without a usable grid: onset ('beat') or interval ('timer', default). */
  gridFallback?: GridFallback;
  /** Start up to this early (ms), widened to the frame time (max 50), so the fade starts on the frame before the boundary, not after it. Default 16. */
  gridLookaheadMs?: number;
}

/** Reads the shared beat clock at `nowMs` (the timebase of `update(now)`). null: no clock. */
export type GridClock = (nowMs: number) => GridClockSample | null;

export interface GridStatus {
  /** 'off': the source is not 'grid'. 'grid': quantising. 'fallback-*': degraded, see `reason`. */
  mode: 'off' | 'grid' | 'fallback-beat' | 'fallback-timer';
  reason: GridFallbackReason | null;
  /** The grid is driving but the media is paused: no start until it plays again. */
  paused: boolean;
  /** Bar index of the last start fired on the grid (null until one fires / after a seek). */
  lastBar: number | null;
}

export interface TransitionTarget {
  params: ParamMap[];
  schema?: TransitionSchemaSlot[];
  shaderSignature?: string;
}

/** A cue that changes shader identity needs the outgoing picture frozen for this long. */
export interface TransitionHoldRequest {
  durationMs: number;
}

export interface TransitionTickResult {
  params: ParamMap[];
  settled: boolean;
  progress: number;
  /**
   * Weight of the frozen outgoing picture (1 = hold, 0 = live): `progress` through the
   * easing, run backwards (crossfadeMix). 0 unless this transition changes shader identity.
   */
  mix: number;
  /** Set on exactly one tick: the first of a transition that changes shader identity. */
  hold: TransitionHoldRequest | null;
}

const cloneMaps = (maps: ParamMap[]): ParamMap[] => maps.map((m) => ({ ...m }));
const DEFAULT_TIMER_INTERVAL_MS = 4000;
const MIN_TRANSITION_DURATION_MS = 1;
const DEFAULT_GRID_LOOKAHEAD_MS = 16;
/** The lookahead widens to the frame time (a 30 Hz display) but never past this. */
const MAX_GRID_LOOKAHEAD_MS = 50;
/** Media-time discontinuity (s) beyond what wall time explains = seek / loop wrap, not drift. */
const SEEK_TOLERANCE_SEC = 0.25;

/** A downbeat that is due: the transition it starts is `startOffsetMs` into its fade. */
interface GridFire {
  bar: number;
  startOffsetMs: number;
}

interface GridPoll {
  effective: 'timer' | 'beat' | 'grid';
  fire: GridFire | null;
}

const snapMapsToSchema = (maps: ParamMap[], schema: TransitionSchemaSlot[]): ParamMap[] =>
  maps.map((map, index) => {
    const rules = schema[index]?.params || {};
    const out: ParamMap = {};
    for (const [key, value] of Object.entries(map)) {
      const rule = rules[key];
      if (!rule) {
        out[key] = value;
        continue;
      }
      out[key] = snapToStep(value, rule.min, rule.max, rule.step);
    }
    return out;
  });

export class TransitionOrchestrator {
  private config: TransitionOrchestratorConfig;
  private state: OrchestratorState = 'IDLE';
  private waitingElapsed = 0;
  private transitionElapsed = 0;
  private previousNow: number | null = null;
  private currentParams: ParamMap[] = [];
  private startParams: ParamMap[] = [];
  private targetParams: ParamMap[] = [];
  private schema: TransitionSchemaSlot[] = [];
  private shaderSignature = '';
  /** The running transition changes shader identity: its picture dissolves, its params jump. */
  private dissolving = false;
  private holdPending = false;
  private beats: number[] = [];
  private readonly maxBeats = 64;
  private targetFactory: (() => TransitionTarget | null | Promise<TransitionTarget | null>) | null = null;
  private pendingFactoryCall = false;

  // ── grid source ──
  private gridClock: GridClock | null = null;
  private gridMode: GridStatus['mode'] = 'off';
  private gridReason: GridFallbackReason | null = null;
  private gridPaused = false;
  private lastGridSample: GridClockSample | null = null;
  /** Media time of the previous tick (seek / loop-wrap detection). */
  private lastMedia: number | null = null;
  /** Boundaries are searched from here; advanced each waiting tick, set to the fade's end after one. */
  private scanFrom: number | null = null;
  /** Bar of the last start: that boundary is never fired twice. Cleared on any media discontinuity. */
  private lastFiredBar: number | null = null;
  /** A seek happened during the running fade (its end is then no scan anchor). */
  private gridJumped = false;
  /** Fade length fixed at start from beats; null: `config.durationMs` (read live). */
  private activeDurationMs: number | null = null;
  /** begin at a boundary: the tick that started the fade has already accounted for its dt. */
  private skipNextDt = false;

  constructor(config: TransitionOrchestratorConfig) {
    this.config = config;
  }

  /** Where the 'grid' source reads the beat clock (AutoDJ passes the modulation store's). */
  public setGridClock(clock: GridClock | null) {
    this.gridClock = clock;
  }

  public getGridStatus(): GridStatus {
    return {
      mode: this.config.source === 'grid' ? this.gridMode : 'off',
      reason: this.config.source === 'grid' ? this.gridReason : null,
      paused: this.gridPaused,
      lastBar: this.lastFiredBar,
    };
  }

  public setTargetFactory(factory: () => TransitionTarget | null | Promise<TransitionTarget | null>) {
    this.targetFactory = factory;
  }

  public start(initial: { params: ParamMap[]; schema: TransitionSchemaSlot[]; shaderSignature: string; now?: number }) {
    this.currentParams = cloneMaps(initial.params);
    this.startParams = cloneMaps(initial.params);
    this.targetParams = cloneMaps(initial.params);
    this.schema = initial.schema;
    this.shaderSignature = initial.shaderSignature;
    this.state = 'WAITING';
    this.waitingElapsed = 0;
    this.transitionElapsed = 0;
    this.previousNow = initial.now ?? null;
    this.beats = [];
    this.pendingFactoryCall = false;
    this.resetGridTracking();
    this.gridMode = 'off';
    this.gridReason = null;
    this.gridPaused = false;
  }

  public stop() {
    this.state = 'IDLE';
    this.dissolving = false;
    this.holdPending = false;
    this.waitingElapsed = 0;
    this.transitionElapsed = 0;
    this.previousNow = null;
    this.beats = [];
    this.pendingFactoryCall = false;
    this.resetGridTracking();
    this.gridMode = 'off';
    this.gridReason = null;
    this.gridPaused = false;
    this.activeDurationMs = null;
  }

  public setBaseline(next: { params: ParamMap[]; schema: TransitionSchemaSlot[]; shaderSignature: string }) {
    this.currentParams = cloneMaps(next.params);
    this.startParams = cloneMaps(next.params);
    this.targetParams = cloneMaps(next.params);
    this.schema = next.schema;
    this.shaderSignature = next.shaderSignature;
    this.dissolving = false;
    this.holdPending = false;
    this.transitionElapsed = 0;
    this.waitingElapsed = 0;
    if (this.state !== 'IDLE') {
      this.state = 'WAITING';
    }
  }

  public enqueueBeat(timestamp: number) {
    this.beats.push(timestamp);
    if (this.beats.length > this.maxBeats) {
      this.beats.shift();
    }
  }

  public getCurrentParams(): ParamMap[] {
    return cloneMaps(this.currentParams);
  }

  public getShaderSignature(): string {
    return this.shaderSignature;
  }

  public getState(): OrchestratorState {
    return this.state;
  }

  public updateConfig(config: TransitionOrchestratorConfig) {
    this.config = config;
  }

  /**
   * What a cue to `shaderSignature` needs from the picture. Sliders ease on their own, so a
   * param-only cue (same signature) needs nothing; a new shader identity needs the outgoing
   * picture held for the transition duration. A duration of 0 is a hard cut: no hold.
   */
  public requestHold(shaderSignature: string | undefined): TransitionHoldRequest | null {
    if (!shaderSignature || shaderSignature === this.shaderSignature) return null;
    const durationMs = this.activeDurationMs ?? this.resolveDurationMs();
    return durationMs > 0 ? { durationMs } : null;
  }

  public async trigger(target?: TransitionTarget): Promise<boolean> {
    if (this.state === 'IDLE') return false;
    const resolved = target ?? (this.targetFactory ? await this.targetFactory() : null);
    if (!resolved) return false;
    this.beginTransition(resolved);
    return true;
  }

  public async update(now: number): Promise<TransitionTickResult | null> {
    if (this.state === 'IDLE') return null;
    if (this.previousNow === null) {
      this.previousNow = now;
      return null;
    }
    const dt = Math.max(0, now - this.previousNow);
    this.previousNow = now;

    const poll = this.config.source === 'grid' ? this.pollGrid(now, dt) : null;

    if (this.state === 'WAITING') {
      this.waitingElapsed += dt;
      const source = poll ? poll.effective : this.config.source;
      const shouldTriggerByTimer =
        source === 'timer' && this.waitingElapsed >= Math.max(MIN_TRANSITION_DURATION_MS, this.config.intervalMs ?? DEFAULT_TIMER_INTERVAL_MS);
      const shouldTriggerByBeat = source === 'beat' && this.consumeBeatInWindow(now - dt, now);
      const gridFire = source === 'grid' ? poll?.fire ?? null : null;

      if ((shouldTriggerByTimer || shouldTriggerByBeat || gridFire) && this.targetFactory && !this.pendingFactoryCall) {
        // The boundary is spent the moment it is acted on, even if the factory yields nothing.
        if (gridFire) this.lastFiredBar = gridFire.bar;
        this.pendingFactoryCall = true;
        const target = await this.targetFactory();
        this.pendingFactoryCall = false;
        if (target && this.state === 'WAITING') {
          this.beginTransition(target, gridFire?.startOffsetMs);
        } else {
          this.waitingElapsed = 0;
        }
      }
    }

    if (this.state !== 'TRANSITIONING') {
      return null;
    }

    if (this.skipNextDt) this.skipNextDt = false;
    else this.transitionElapsed += dt;
    const configuredMs = this.activeDurationMs ?? this.config.durationMs;
    const durationMs = Math.max(MIN_TRANSITION_DURATION_MS, configuredMs);
    const linearProgress = Math.max(0, Math.min(1, this.transitionElapsed / durationMs));
    const easing = this.config.easing || easeInOutSine;
    const easedProgress = easing(linearProgress);

    const next = this.startParams.map((startMap, index) =>
      lerpParamMap(startMap, this.targetParams[index] || {}, easedProgress, this.schema[index]?.params || {})
    );
    this.currentParams = next;

    // One hold per transition, on its first tick; the picture then dissolves with the same curve.
    const hold = this.holdPending ? { durationMs: configuredMs } : null;
    this.holdPending = false;

    if (linearProgress >= 1) {
      this.anchorScanAtFadeEnd(this.transitionElapsed - durationMs);
      this.activeDurationMs = null;
      const snapped = snapMapsToSchema(this.targetParams, this.schema);
      this.currentParams = snapped;
      this.startParams = cloneMaps(snapped);
      this.targetParams = cloneMaps(snapped);
      this.state = 'WAITING';
      this.dissolving = false;
      this.waitingElapsed = 0;
      this.transitionElapsed = 0;
      return { params: cloneMaps(snapped), settled: true, progress: 1, mix: 0, hold };
    }

    const mix = this.dissolving ? crossfadeMix(linearProgress, easing) : 0;
    return { params: cloneMaps(next), settled: false, progress: linearProgress, mix, hold };
  }

  /**
   * `startOffsetMs`: for a grid start, how far past its downbeat this tick is (negative: the
   * lookahead fired up to a frame early). The fade is then timed from the downbeat itself, not
   * from the frame that noticed it, so it begins ON the boundary.
   */
  private beginTransition(target: TransitionTarget, startOffsetMs?: number) {
    // Duration in beats is fixed at the start, so a tempo nudge mid-fade cannot wobble it.
    this.activeDurationMs = this.config.source === 'grid' && this.gridMode === 'grid' ? this.resolveDurationMs() : null;
    this.gridJumped = false;
    // Decided against the signature the transition leaves, before it is replaced below.
    const hold = this.requestHold(target.shaderSignature);
    if (target.schema) this.schema = target.schema;
    if (target.shaderSignature) this.shaderSignature = target.shaderSignature;

    const snappedTarget = snapMapsToSchema(target.params, this.schema);
    this.dissolving = hold !== null;
    this.holdPending = hold !== null;
    // Param maps of two different stacks cannot be lerped; the dissolve carries that cue.
    this.startParams = cloneMaps(this.dissolving ? snappedTarget : this.currentParams);
    this.targetParams = cloneMaps(snappedTarget);
    this.transitionElapsed = startOffsetMs ?? 0;
    this.skipNextDt = startOffsetMs !== undefined;
    this.waitingElapsed = 0;
    this.state = 'TRANSITIONING';
  }

  /** Fade length now: grid beats at the grid tempo while the grid drives, else the configured ms. */
  private resolveDurationMs(): number {
    const sample = this.lastGridSample;
    if (this.config.source === 'grid' && this.gridMode === 'grid' && sample?.grid) {
      const beats = (this.config.grid ?? DEFAULT_GRID_SETTINGS).durationBeats;
      return beatsToMs(beats, sample.grid, sample.playbackRate);
    }
    return this.config.durationMs;
  }

  private resetGridTracking() {
    this.lastMedia = null;
    this.scanFrom = null;
    this.lastFiredBar = null;
    this.gridJumped = false;
    this.lastGridSample = null;
  }

  /**
   * Read the shared beat clock once per tick: pick grid or fallback, keep the media-time
   * bookkeeping (seek / loop detection) current and, while waiting, say whether a downbeat
   * that satisfies the quantisation is due now or within the lookahead.
   */
  private pollGrid(now: number, dt: number): GridPoll {
    const cfg = this.config;
    const settings = cfg.grid ?? DEFAULT_GRID_SETTINGS;
    const fallback: GridFallback = cfg.gridFallback ?? 'timer';
    const sample = this.gridClock?.(now) ?? null;
    this.lastGridSample = sample;
    const grid = sample?.grid ?? null;
    const usable = !!sample && !!grid && sample.availability.usable;
    const mode: GridStatus['mode'] = usable ? 'grid' : fallback === 'beat' ? 'fallback-beat' : 'fallback-timer';
    this.gridReason = usable ? null : sample?.availability.reason ?? 'no-grid';
    if (mode !== this.gridMode) {
      // Switching regime: the other regime's bookkeeping says nothing about this one.
      this.gridMode = mode;
      this.waitingElapsed = 0;
      this.lastMedia = null;
      this.scanFrom = null;
      this.lastFiredBar = null;
    }
    if (!usable || !sample || !grid) {
      this.gridPaused = false;
      return { effective: fallback, fire: null };
    }

    const rate = sample.playbackRate > 0 ? sample.playbackRate : 1;
    const media = sample.mediaSec;
    this.gridPaused = !sample.playing;
    if (this.lastMedia === null || this.scanFrom === null) {
      this.scanFrom = media;
    } else {
      const expected = this.lastMedia + (sample.playing ? (dt / 1000) * rate : 0);
      if (Math.abs(media - expected) > SEEK_TOLERANCE_SEC) {
        // Seek or loop wrap: the old boundaries mean nothing. Never fire for the jump itself.
        this.scanFrom = media;
        this.lastFiredBar = null;
        if (this.state === 'TRANSITIONING') this.gridJumped = true;
      }
    }
    this.lastMedia = media;

    let fire: GridFire | null = null;
    if (this.state === 'WAITING') {
      if (sample.playing) {
        const lookaheadMs = cfg.gridLookaheadMs ?? DEFAULT_GRID_LOOKAHEAD_MS;
        const boundary = nextQuantizedBoundary(this.scanFrom ?? media, grid, {
          everyBars: settings.everyBars,
          phrase: settings.phrase,
          afterBar: this.lastFiredBar,
        });
        const lookahead = Math.min(MAX_GRID_LOOKAHEAD_MS, Math.max(lookaheadMs, dt));
        const windowEnd = media + (lookahead / 1000) * rate;
        if (boundary.mediaSec <= windowEnd + 1e-9) {
          fire = { bar: boundary.bar, startOffsetMs: ((media - boundary.mediaSec) * 1000) / rate };
        }
      }
      // A due boundary stays in the window until it is consumed.
      if (!fire) this.scanFrom = media;
    }
    return { effective: 'grid', fire };
  }

  /** After a fade: the next boundary search starts where the fade ended (it may be a downbeat). */
  private anchorScanAtFadeEnd(overshootMs: number) {
    const sample = this.lastGridSample;
    if (this.config.source !== 'grid' || this.gridMode !== 'grid' || !sample) return;
    const rate = sample.playbackRate > 0 ? sample.playbackRate : 1;
    this.scanFrom = this.gridJumped ? sample.mediaSec : sample.mediaSec - (Math.max(0, overshootMs) / 1000) * rate;
  }

  private consumeBeatInWindow(windowStart: number, windowEnd: number): boolean {
    let consumed = false;
    while (this.beats.length > 0) {
      const beatTs = this.beats[0];
      if (beatTs === undefined) break;
      if (beatTs < windowStart) {
        this.beats.shift();
        continue;
      }
      if (beatTs <= windowEnd) {
        this.beats.shift();
        consumed = true;
      }
      break;
    }
    return consumed;
  }
}
