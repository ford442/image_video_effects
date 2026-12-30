/**
 * stageController.ts — control-window side of stage outputs.
 *
 * Opens stage popups (placed on a chosen display through the Window Management
 * API when it is available), receives each stage's transferred canvas and
 * attaches it to the current WebGPU backend as an output, forwards resizes and
 * calibration changes, and re-attaches every open stage after a backend switch
 * (device-loss recovery spawns a new worker; the old canvases died with it).
 *
 * One instance per control window (getStageController()). Never imported by the
 * main bundle eagerly: the stage panel loads it on first open.
 */

import type { AttachOutputResult, OutputCanvas, OutputCaptureOptions, OutputCaptureResult, OutputStatus } from '../renderer/webgpu/outputs';
import { applyCalibrationKey } from './calibrationKeys';
import { CalibrationStore } from './calibrationStore';
import { controlSurfaceUv } from './meshWarp';
import { sanitizeOutputConfig, type OutputConfig } from './outputConfig';
import {
  defaultOutputEntry,
  entryToConfig,
  matchDisplay,
  withConfig,
  type OutputDisplayHint,
  type OutputLayoutEntry,
} from './outputLayout';
import { getFramePacer, type PacingStatus } from './framePacer';
import { getOutputLayoutStore, OutputLayoutStore, resetOutputLayoutStoreForTests } from './outputLayoutStore';
import { setOpenStageCount } from './stageOpenStore';
import {
  isValidOutputId,
  parseStageToControl,
  STAGE_TAG,
  stageUrl,
  type ControlToStage,
  type StageToControl,
} from './stageProtocol';

/** The slice of the WebGPU backend (page or worker proxy) outputs need. */
export interface StageOutputBackend {
  attachOutput(id: string, canvas: OutputCanvas, width: number, height: number, config: unknown): Promise<AttachOutputResult>;
  detachOutput(id: string): void;
  setOutputConfig(id: string, config: unknown): void;
  setOutputSize(id: string, width: number, height: number): void;
  getOutputStatus(): OutputStatus[];
  /**
   * Pacing master (framePacer.ts). The render-worker backend implements these (the frame loop
   * lives in the worker); a backend without them runs the frame loop in this window's thread,
   * where the controller talks to the thread's own pacer.
   */
  setPacingMaster?(id: string | null): void;
  paceTick?(id: string): void;
  getPacingStatus?(): PacingStatus | null;
  /** Read one output's warped picture back (on demand; both backends implement it). */
  captureOutputFrame?(id: string, options?: OutputCaptureOptions): Promise<OutputCaptureResult>;
}

export type StageState = 'opening' | 'attaching' | 'live' | 'failed' | 'closed';

export interface StageInfo {
  id: string;
  state: StageState;
  error?: string;
  width: number;
  height: number;
  config: OutputConfig;
  /** Corner the keyboard moves (0 TL, 1 TR, 2 BR, 3 BL). */
  selected: number;
  /** Keys and the panel's handles act on mesh points instead of corners. */
  meshEdit: boolean;
  /** The mesh point they move (row by row from the top left). */
  meshSelected: number;
  /** Where the window was placed ('' when the Window Management API was not used). */
  screenLabel: string;
  /** Operator-facing name (project file `outputs[].name`). */
  name: string;
  /** The show brings this output up on "reopen". */
  enabled: boolean;
  /** Opt-in: this stage's requestAnimationFrame paces the renderer (at most one output). */
  pacingMaster: boolean;
}

/** Minimal Window Management API surface (Chromium; permission-gated). */
export interface ScreenPlacement {
  label: string;
  left: number;
  top: number;
  width: number;
  height: number;
  isPrimary: boolean;
}

interface ScreenDetailedLike {
  label?: string;
  availLeft?: number;
  availTop?: number;
  left?: number;
  top?: number;
  availWidth?: number;
  availHeight?: number;
  width?: number;
  height?: number;
  isPrimary?: boolean;
}

/** Displays the stage can be placed on, or null when the API is missing or permission was refused. */
export async function listScreens(win: Window): Promise<ScreenPlacement[] | null> {
  const getScreenDetails = (win as unknown as { getScreenDetails?: () => Promise<{ screens: ScreenDetailedLike[] }> }).getScreenDetails;
  if (typeof getScreenDetails !== 'function') return null;
  try {
    const details = await getScreenDetails.call(win);
    return details.screens.map((s, i) => ({
      label: s.label || `Display ${i + 1}`,
      left: s.availLeft ?? s.left ?? 0,
      top: s.availTop ?? s.top ?? 0,
      width: s.availWidth ?? s.width ?? 1280,
      height: s.availHeight ?? s.height ?? 720,
      isPrimary: !!s.isPrimary,
    }));
  } catch {
    return null;
  }
}

export function windowFeatures(screen: ScreenPlacement | null): string {
  if (!screen) return 'popup,width=960,height=540';
  const r = (v: number) => Math.round(v);
  return `popup,left=${r(screen.left)},top=${r(screen.top)},width=${r(screen.width)},height=${r(screen.height)}`;
}

interface StageEntry {
  info: StageInfo;
  win: Window | null;
  /** Whether the stage window was last told to post ticks. */
  pacingSent: boolean;
  /** Serial of the canvas that is attached (late canvases from an older request are ignored). */
  attachedSerial: number;
}

export interface StageControllerDeps {
  win: Window;
  getBackend(): StageOutputBackend | null;
  /** Named calibrations (and, unless `layout` is given, the layout cache). */
  store?: CalibrationStore;
  /**
   * The session layout (project `outputs[]`). Default: the shared store the project
   * export / import uses; with an explicit `store` and no `layout`, one cached in that store.
   */
  layout?: OutputLayoutStore;
  /** How often to check for stage windows closed without a `bye` (ms). */
  pollMs?: number;
}

type Listener = (stages: StageInfo[]) => void;

export class StageController {
  private readonly stages = new Map<string, StageEntry>();
  private readonly listeners = new Set<Listener>();
  private readonly store: CalibrationStore;
  private readonly layout: OutputLayoutStore;
  private readonly unsubscribeLayout: () => void;
  private readonly poll: ReturnType<typeof setInterval>;
  private nextIndex = 1;

  constructor(private readonly deps: StageControllerDeps) {
    this.store = deps.store ?? new CalibrationStore();
    this.layout = deps.layout ?? (deps.store ? new OutputLayoutStore(deps.store) : getOutputLayoutStore());
    this.unsubscribeLayout = this.layout.subscribe((entries, source) => {
      if (source === 'project') this.adoptProjectLayout(entries);
    });
    deps.win.addEventListener('message', this.onMessage);
    this.poll = setInterval(() => this.reapClosed(), deps.pollMs ?? 1000);
  }

  /** Saved outputs that have no open window (from the project file or the cache). */
  savedOutputs(): OutputLayoutEntry[] {
    return this.layout.snapshot().filter((e) => {
      const s = this.stages.get(e.id);
      return !s || s.info.state === 'closed';
    });
  }

  /**
   * Bring the saved outputs back: every one that is `enabled` (or all when `all`), each placed
   * on its saved display when the Window Management list has it. A display that is not found
   * degrades that one output to the default window and says so; it never stops the others.
   * Needs a user gesture (popups). Returns what opened and what to tell the operator.
   */
  reopenSaved(options: { screens?: readonly ScreenPlacement[] | null; all?: boolean } = {}): { opened: string[]; warnings: string[] } {
    const opened: string[] = [];
    const warnings: string[] = [];
    for (const entry of this.savedOutputs()) {
      if (!options.all && !entry.enabled) continue;
      let screen: ScreenPlacement | null = null;
      if (entry.display) {
        screen = matchDisplay(entry.display, options.screens ?? null);
        if (!screen) {
          warnings.push(
            options.screens
              ? `Display "${entry.display.label || `${entry.display.width}×${entry.display.height}`}" for "${entry.name}" was not found; opened on the default window.`
              : `"${entry.name}" was saved on a specific display but display placement is unavailable here; drag it to the right screen.`,
          );
        }
      }
      const id = this.open({ id: entry.id, screen });
      if (id) opened.push(id);
      else warnings.push(`The browser blocked the window for "${entry.name}" — allow popups for this site.`);
    }
    return { opened, warnings };
  }

  /** The rig as tuned right now: every output with an open window, ready to save as a preset. */
  rig(): OutputLayoutEntry[] {
    return [...this.stages.values()].filter((s) => s.info.state !== 'closed').map((s) => this.entryOf(s));
  }

  /**
   * Put a saved rig back (calibrationPresets.ts), matched by output id. An open window takes the
   * calibration at once and keeps its test pattern, outline, name and pacing; an output without a
   * window gets it in the saved layout, so "Reopen outputs" brings it up calibrated, on the
   * preset's display. Outputs the preset does not name are left alone.
   */
  applyRig(entries: readonly OutputLayoutEntry[]): { live: string[]; parked: string[]; skipped: string[] } {
    const live: string[] = [];
    const parked: string[] = [];
    const skipped: string[] = [];
    for (const entry of entries) {
      const stage = this.stages.get(entry.id);
      const open = !!stage && stage.info.state !== 'closed';
      if (!open) {
        const base = this.layout.get(entry.id) ?? { ...entry, pacingMaster: false };
        const display = entry.display ?? base.display;
        const saved = this.layout.upsert({
          ...withConfig(base, entryToConfig(entry)), enabled: true, ...(display ? { display } : {}),
        });
        if (!saved) {
          skipped.push(entry.id);
          continue;
        }
      }
      if (stage) {
        const { testPattern, outline } = stage.info.config;
        this.setConfig(entry.id, { ...entryToConfig(entry), testPattern, outline });
      }
      (open ? live : parked).push(entry.id);
    }
    this.emit();
    return { live, parked, skipped };
  }

  rename(id: string, name: string): void {
    const clean = name.trim().slice(0, 64);
    const entry = this.stages.get(id);
    if (!entry || !clean) return;
    entry.info.name = clean;
    this.layout.update(id, (e) => ({ ...e, name: clean }));
    this.emit();
  }

  /** A project was loaded: its layout won. Live windows take the file's calibration. */
  private adoptProjectLayout(entries: OutputLayoutEntry[]): void {
    const byId = new Map(entries.map((e) => [e.id, e]));
    const orphans: OutputLayoutEntry[] = [];
    for (const stage of this.stages.values()) {
      if (stage.info.state === 'closed') continue;
      const saved = byId.get(stage.info.id);
      if (!saved) {
        // A window that is open is part of the show whether or not the file knew it.
        orphans.push({ ...this.entryOf(stage), pacingMaster: stage.info.pacingMaster && !entries.some((e) => e.pacingMaster) });
        continue;
      }
      stage.info.name = saved.name;
      stage.info.enabled = saved.enabled;
      stage.info.pacingMaster = saved.pacingMaster;
      stage.info.config = this.withAids(stage.info, entryToConfig(saved));
      if (stage.info.state === 'live') this.deps.getBackend()?.setOutputConfig(stage.info.id, stage.info.config);
    }
    for (const orphan of orphans) this.layout.upsert(orphan);
    this.syncPacingFlags();
    this.applyPacing();
    this.emit();
  }

  /**
   * Make `id` the pacing master — or stop it being one. Opt-in: the main canvas loop stays the
   * default, and it takes the loop back by itself if this stage closes or stops ticking for
   * more than 500 ms (framePacer.ts). One master at a time: choosing one clears the others.
   */
  setPacingMaster(id: string, on: boolean): void {
    if (!this.stages.has(id)) return;
    if (!this.layout.update(id, (e) => ({ ...e, pacingMaster: on }))) return;
    this.syncPacingFlags();
    this.applyPacing();
    this.emit();
  }

  /**
   * One output's warped picture as RGBA pixels, read back on demand from the renderer that
   * draws it (screenshots, warp checks). Never on the frame path.
   */
  async captureOutput(id: string, options: OutputCaptureOptions = {}): Promise<OutputCaptureResult> {
    const entry = this.stages.get(id);
    if (!entry || entry.info.state !== 'live') return { ok: false, error: `output "${id}" is not live` };
    const backend = this.deps.getBackend();
    if (!backend?.captureOutputFrame) return { ok: false, error: 'this renderer cannot capture an output' };
    return backend.captureOutputFrame(id, options);
  }

  /** Who paces the frame loop right now, as the thread that runs it reports it. */
  pacingStatus(): PacingStatus | null {
    const backend = this.deps.getBackend();
    if (!backend) return null;
    return backend.setPacingMaster ? (backend.getPacingStatus?.() ?? null) : getFramePacer().status();
  }

  private syncPacingFlags(): void {
    for (const stage of this.stages.values()) stage.info.pacingMaster = this.layout.get(stage.info.id)?.pacingMaster ?? false;
  }

  /**
   * Tell the frame loop's thread who the master is (the live stage that opted in, or nobody) and
   * tell each stage window whether to post ticks. Re-sent after every attach: a recovered worker
   * is a new thread with a fresh pacer.
   */
  private applyPacing(): void {
    const master = [...this.stages.values()].find((s) => s.info.pacingMaster && s.info.state === 'live') ?? null;
    const backend = this.deps.getBackend();
    if (backend) {
      if (backend.setPacingMaster) backend.setPacingMaster(master?.info.id ?? null);
      else getFramePacer().setMaster(master?.info.id ?? null);
    }
    for (const stage of this.stages.values()) {
      const want = stage === master;
      if (stage.pacingSent === want || !stage.win || stage.win.closed) continue;
      stage.pacingSent = want;
      this.send(stage, { px: STAGE_TAG, type: 'pacing', outputId: stage.info.id, enabled: want });
    }
  }

  private relayTick(entry: StageEntry): void {
    if (!entry.info.pacingMaster || entry.info.state !== 'live') return;
    const backend = this.deps.getBackend();
    if (!backend) return;
    if (backend.paceTick) backend.paceTick(entry.info.id);
    else getFramePacer().tick(entry.info.id);
  }

  private entryOf(stage: StageEntry): OutputLayoutEntry {
    const saved = this.layout.get(stage.info.id) ?? defaultOutputEntry(stage.info.id);
    return { ...withConfig(saved, stage.info.config), name: stage.info.name, enabled: stage.info.enabled };
  }

  get calibrations(): CalibrationStore {
    return this.store;
  }

  subscribe(listener: Listener): () => void {
    this.listeners.add(listener);
    listener(this.list());
    return () => this.listeners.delete(listener);
  }

  list(): StageInfo[] {
    return [...this.stages.values()].map((e) => ({ ...e.info }));
  }

  get(id: string): StageInfo | null {
    const e = this.stages.get(id);
    return e ? { ...e.info } : null;
  }

  /** Renderer-side status of an output (frames presented, errors), if attached. */
  status(id: string): OutputStatus | null {
    return this.deps.getBackend()?.getOutputStatus().find((s) => s.id === id) ?? null;
  }

  /**
   * Open a stage window. Must run in a user gesture (popup blockers). Returns the
   * output id, or null when the popup was blocked.
   */
  open(options: { id?: string; screen?: ScreenPlacement | null } = {}): string | null {
    const id = options.id && isValidOutputId(options.id) ? options.id : this.freeId();
    const existing = this.stages.get(id);
    if (existing?.win && !existing.win.closed) {
      existing.win.focus();
      return id;
    }
    const screen = options.screen ?? null;
    const url = stageUrl(id, this.deps.win.location.href);
    const win = this.deps.win.open(url, `pixelocity-stage-${id}`, windowFeatures(screen));
    // The saved layout (project file, else the localStorage cache) is the starting point; a
    // calibration pattern or outline never comes back by itself.
    const saved = this.layout.get(id) ?? defaultOutputEntry(id);
    const config = entryToConfig(saved);
    const display: OutputDisplayHint | undefined = screen
      ? { label: screen.label, left: screen.left, top: screen.top, width: screen.width, height: screen.height }
      : saved.display;
    this.layout.upsert({ ...saved, enabled: true, ...(display ? { display } : {}) });
    const entry: StageEntry = {
      win,
      pacingSent: false,
      attachedSerial: 0,
      info: {
        id,
        state: win ? 'opening' : 'failed',
        width: screen?.width ?? 960,
        height: screen?.height ?? 540,
        config,
        selected: 0,
        meshEdit: false,
        meshSelected: 0,
        screenLabel: screen?.label ?? '',
        name: saved.name,
        enabled: true,
        pacingMaster: saved.pacingMaster,
        ...(win ? {} : { error: 'The browser blocked the stage popup — allow popups for this site.' }),
      },
    };
    this.stages.set(id, entry);
    this.emit();
    return win ? id : null;
  }

  /** The operator closes a stage: it is parked in the layout (not brought back by "reopen"). */
  close(id: string): void {
    this.layout.update(id, (e) => ({ ...e, enabled: false }));
    const entry = this.stages.get(id);
    if (entry) entry.info.enabled = false;
    this.closeWindow(id);
  }

  private closeWindow(id: string): void {
    const entry = this.stages.get(id);
    if (!entry) return;
    this.send(entry, { px: STAGE_TAG, type: 'close', outputId: id });
    try {
      entry.win?.close();
    } catch {
      /* ignore */
    }
    this.markClosed(entry);
  }

  /** Forget a closed stage (its layout stays saved). */
  remove(id: string): void {
    const entry = this.stages.get(id);
    if (!entry) return;
    if (entry.info.state !== 'closed') this.close(id);
    this.stages.delete(id);
    this.emit();
  }

  identify(id: string): void {
    const entry = this.stages.get(id);
    if (entry) this.send(entry, { px: STAGE_TAG, type: 'identify', outputId: id, label: id });
  }

  setConfig(id: string, config: OutputConfig): void {
    const entry = this.stages.get(id);
    if (!entry) return;
    entry.info.config = this.withAids(entry.info, config);
    // Layout = geometry + colour (the project file); pattern, outline and marker stay in the session.
    this.layout.update(id, (e) => withConfig(e, entry.info.config));
    if (entry.info.state === 'live') this.deps.getBackend()?.setOutputConfig(id, entry.info.config);
    this.emit();
  }

  updateConfig(id: string, fn: (config: OutputConfig) => OutputConfig): void {
    const entry = this.stages.get(id);
    if (entry) this.setConfig(id, fn(entry.info.config));
  }

  /** A config as the renderer gets it: sanitised, with the dot on the mesh point being moved. */
  private withAids(info: StageInfo, config: OutputConfig): OutputConfig {
    const { marker: _stale, ...clean } = sanitizeOutputConfig(config);
    const mesh = clean.mesh;
    if (!mesh) info.meshEdit = false;
    if (!mesh || !info.meshEdit) return clean;
    info.meshSelected = Math.min(mesh.cols * mesh.rows - 1, Math.max(0, info.meshSelected));
    return { ...clean, marker: controlSurfaceUv(mesh, info.meshSelected) };
  }

  selectCorner(id: string, corner: number): void {
    const entry = this.stages.get(id);
    if (!entry) return;
    entry.info.selected = ((Math.round(corner) % 4) + 4) % 4;
    if (entry.info.meshEdit) {
      entry.info.meshEdit = false;
      this.setConfig(id, entry.info.config);
    } else {
      this.emit();
    }
  }

  /** Switch the handles between corners and mesh points (needs a mesh). */
  setMeshEdit(id: string, on: boolean): void {
    const entry = this.stages.get(id);
    if (!entry) return;
    entry.info.meshEdit = on && !!entry.info.config.mesh;
    this.setConfig(id, entry.info.config);
  }

  selectMeshPoint(id: string, index: number): void {
    const entry = this.stages.get(id);
    if (!entry?.info.config.mesh) return;
    entry.info.meshEdit = true;
    entry.info.meshSelected = Math.round(index);
    this.setConfig(id, entry.info.config);
  }

  /** Keyboard calibration (panel or stage window). True when the key was used. */
  handleKey(id: string, key: string, mods: { shift?: boolean; alt?: boolean }): boolean {
    const entry = this.stages.get(id);
    if (!entry) return false;
    const { info } = entry;
    const next = applyCalibrationKey(
      { config: info.config, selected: info.selected, meshEdit: info.meshEdit, meshSelected: info.meshSelected },
      key,
      mods,
      { width: entry.info.width, height: entry.info.height },
    );
    if (!next) return false;
    const meshEdit = next.meshEdit ?? false;
    const meshSelected = next.meshSelected ?? 0;
    const dotMoves = meshEdit !== info.meshEdit || (meshEdit && meshSelected !== info.meshSelected);
    entry.info.selected = next.selected;
    entry.info.meshEdit = meshEdit;
    entry.info.meshSelected = meshSelected;
    if (dotMoves || next.config !== entry.info.config) this.setConfig(id, next.config);
    else this.emit();
    return true;
  }

  /**
   * The backend changed (switch, device-loss recovery): every open stage makes a fresh
   * canvas for the new owner. RendererManager.onBackendReady calls this.
   */
  reattachAll(): void {
    for (const entry of this.stages.values()) {
      if (entry.info.state === 'closed' || !entry.win || entry.win.closed) continue;
      entry.info.state = 'attaching';
      delete entry.info.error;
      this.send(entry, { px: STAGE_TAG, type: 'request-canvas', outputId: entry.info.id });
    }
    // Nothing is live until the new backend has its canvas: the loop is the main canvas's meanwhile.
    this.applyPacing();
    this.emit();
  }

  dispose(): void {
    clearInterval(this.poll);
    this.unsubscribeLayout();
    this.deps.win.removeEventListener('message', this.onMessage);
    const backend = this.deps.getBackend();
    if (backend?.setPacingMaster) backend.setPacingMaster(null);
    else if (backend) getFramePacer().setMaster(null);
    // Disposing is not the operator parking the outputs: their `enabled` flags stay as they were.
    for (const id of [...this.stages.keys()]) this.closeWindow(id);
    this.listeners.clear();
  }

  // ── internals ────────────────────────────────────────────────────────────

  private readonly onMessage = (event: MessageEvent): void => {
    if (event.origin !== this.deps.win.location.origin) return;
    const msg = parseStageToControl(event.data);
    if (!msg) return;
    const entry = this.stages.get(msg.outputId);
    // A canvas we did not ask for still has to be dropped, not leaked into a stale id.
    if (!entry || (event.source && entry.win && event.source !== entry.win)) return;
    void this.handleStageMessage(entry, msg);
  };

  private async handleStageMessage(entry: StageEntry, msg: StageToControl): Promise<void> {
    const id = entry.info.id;
    switch (msg.type) {
      case 'hello':
        entry.pacingSent = false; // a (re)loaded stage page has no ticker
        entry.info.state = 'attaching';
        this.emit();
        this.send(entry, { px: STAGE_TAG, type: 'request-canvas', outputId: id });
        return;
      case 'canvas': {
        entry.info.width = msg.width;
        entry.info.height = msg.height;
        const backend = this.deps.getBackend();
        if (!backend) {
          this.fail(entry, 'No WebGPU renderer is running (stage outputs need the WebGPU backend).');
          return;
        }
        let result: AttachOutputResult;
        try {
          result = await backend.attachOutput(id, msg.canvas, msg.width, msg.height, entry.info.config);
        } catch (e) {
          result = { ok: false, error: e instanceof Error ? e.message : String(e) };
        }
        if (entry.info.state === 'closed') {
          if (result.ok) backend.detachOutput(id);
          return;
        }
        if (!result.ok) {
          this.fail(entry, result.error ?? 'attach failed');
          return;
        }
        entry.attachedSerial = msg.serial;
        entry.info.state = 'live';
        delete entry.info.error;
        this.applyPacing();
        this.emit();
        return;
      }
      case 'resize':
        entry.info.width = msg.width;
        entry.info.height = msg.height;
        if (entry.info.state === 'live') this.deps.getBackend()?.setOutputSize(id, msg.width, msg.height);
        this.emit();
        return;
      case 'tick':
        this.relayTick(entry);
        return;
      case 'key':
        this.handleKey(id, msg.key, { shift: msg.shift, alt: msg.alt });
        return;
      case 'bye':
        this.markClosed(entry);
        return;
    }
  }

  private fail(entry: StageEntry, error: string): void {
    entry.info.state = 'failed';
    entry.info.error = error;
    this.emit();
  }

  private markClosed(entry: StageEntry): void {
    if (entry.info.state === 'closed') return;
    const wasAttached = entry.info.state === 'live' || entry.info.state === 'attaching';
    entry.info.state = 'closed';
    entry.win = null;
    if (wasAttached) {
      const backend = this.deps.getBackend();
      // The render worker releases a detached master itself; a page renderer shares this thread's pacer.
      if (backend && !backend.setPacingMaster) getFramePacer().release(entry.info.id);
      backend?.detachOutput(entry.info.id);
    }
    entry.pacingSent = false;
    this.applyPacing();
    this.emit();
  }

  private reapClosed(): void {
    for (const entry of this.stages.values()) {
      if (entry.info.state !== 'closed' && entry.win?.closed) this.markClosed(entry);
    }
  }

  private send(entry: StageEntry, msg: ControlToStage): void {
    const win = entry.win;
    if (!win || win.closed) return;
    try {
      win.postMessage(msg, this.deps.win.location.origin);
    } catch {
      /* the window is navigating away */
    }
  }

  private freeId(): string {
    for (;;) {
      const id = `stage-${this.nextIndex++}`;
      const e = this.stages.get(id);
      if (!e || e.info.state === 'closed') return id;
    }
  }

  private emit(): void {
    const snapshot = this.list();
    setOpenStageCount(snapshot.filter((s) => s.state !== 'closed' && s.state !== 'failed').length);
    for (const l of this.listeners) l(snapshot);
  }
}

let singleton: StageController | null = null;

/** The control window's controller (created on first use). */
export function getStageController(deps: () => StageControllerDeps): StageController {
  if (!singleton) singleton = new StageController(deps());
  return singleton;
}

/** Tests only. */
export function resetStageControllerForTests(): void {
  singleton?.dispose();
  singleton = null;
  resetOutputLayoutStoreForTests();
}
