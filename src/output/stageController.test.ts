import type { OutputConfig } from './outputConfig';
import { createMesh } from './meshWarp';
import { CalibrationStore } from './calibrationStore';
import { defaultOutputEntry } from './outputLayout';
import { OutputLayoutStore } from './outputLayoutStore';
import { FramePacer, resetFramePacerForTests, STALL_MS } from './framePacer';
import { defaultOutputConfig, nudgeCorner } from './outputConfig';
import { StageController, windowFeatures, type StageOutputBackend } from './stageController';
import {
  devicePixelSize,
  isValidOutputId,
  parseControlToStage,
  parseStageToControl,
  STAGE_TAG,
  stageUrl,
} from './stageProtocol';

const ORIGIN = 'http://app.test';

function memoryStore() {
  const data = new Map<string, string>();
  return new CalibrationStore({ getItem: (k) => data.get(k) ?? null, setItem: (k, v) => { data.set(k, v); } });
}

function setup(opts: { blockPopup?: boolean; backend?: StageOutputBackend | null; store?: CalibrationStore; layout?: OutputLayoutStore } = {}) {
  const listeners = new Set<(e: MessageEvent) => void>();
  const stages: Array<{ closed: boolean; postMessage: ReturnType<typeof vi.fn>; focus: () => void; close: () => void }> = [];
  const control = {
    location: { href: `${ORIGIN}/app/?foo=1#x`, origin: ORIGIN },
    open: vi.fn(() => {
      if (opts.blockPopup) return null;
      const w = { closed: false, postMessage: vi.fn(), focus: vi.fn(), close() { this.closed = true; } };
      stages.push(w);
      return w;
    }),
    addEventListener: (_t: string, l: (e: MessageEvent) => void) => listeners.add(l),
    removeEventListener: (_t: string, l: (e: MessageEvent) => void) => listeners.delete(l),
  };
  const attached = new Map<string, unknown>();
  const backend: StageOutputBackend = opts.backend === undefined ? {
    attachOutput: vi.fn(async (id: string, _c, _w, _h, config) => {
      attached.set(id, config);
      return { ok: true, format: 'bgra8unorm' as GPUTextureFormat };
    }),
    detachOutput: vi.fn((id: string) => { attached.delete(id); }),
    setOutputConfig: vi.fn(),
    setOutputSize: vi.fn(),
    getOutputStatus: vi.fn(() => []),
  } : (opts.backend as StageOutputBackend);
  const controller = new StageController({
    win: control as unknown as Window,
    getBackend: () => (opts.backend === null ? null : backend),
    store: opts.store ?? memoryStore(),
    ...(opts.layout ? { layout: opts.layout } : {}),
    pollMs: 60_000,
  });
  const fromStage = async (i: number, data: Record<string, unknown>, origin = ORIGIN) => {
    for (const l of listeners) l({ origin, source: stages[i], data: { px: STAGE_TAG, ...data } } as unknown as MessageEvent);
    await new Promise((r) => setTimeout(r, 0));
  };
  return { controller, control, stages, backend, attached, fromStage };
}

const canvas = () => ({}) as OffscreenCanvas;
const openCalls = (control: { open: unknown }) => (control.open as { mock: { calls: unknown[][] } }).mock.calls;

describe('StageController', () => {
  afterEach(() => vi.restoreAllMocks());

  it('opens a stage, asks it for a canvas and attaches it with the stored layout', async () => {
    const store = memoryStore();
    const saved = nudgeCorner(defaultOutputConfig(), 0, 0.1, 0);
    store.saveLayout('stage-1', saved);
    const { controller, control, stages, backend, fromStage } = setup({ store });
    const id = controller.open();
    expect(id).toBe('stage-1');
    expect(control.open).toHaveBeenCalledWith(`${ORIGIN}/app/?mode=stage&output=stage-1`, 'pixelocity-stage-stage-1', 'popup,width=960,height=540');
    expect(controller.get('stage-1')?.state).toBe('opening');

    await fromStage(0, { type: 'hello', outputId: 'stage-1' });
    expect(stages[0]?.postMessage).toHaveBeenCalledWith({ px: STAGE_TAG, type: 'request-canvas', outputId: 'stage-1' }, ORIGIN);
    expect(controller.get('stage-1')?.state).toBe('attaching');

    const c = canvas();
    await fromStage(0, { type: 'canvas', outputId: 'stage-1', canvas: c, width: 1920, height: 1080, serial: 1 });
    expect(backend.attachOutput).toHaveBeenCalledWith('stage-1', c, 1920, 1080, saved);
    expect(controller.get('stage-1')).toMatchObject({ state: 'live', width: 1920, height: 1080 });
  });

  it('forwards resizes and config edits to the backend and persists the layout', async () => {
    const store = memoryStore();
    const { controller, backend, fromStage } = setup({ store });
    controller.open();
    await fromStage(0, { type: 'canvas', outputId: 'stage-1', canvas: canvas(), width: 800, height: 600, serial: 1 });
    await fromStage(0, { type: 'resize', outputId: 'stage-1', width: 1024, height: 768 });
    expect(backend.setOutputSize).toHaveBeenCalledWith('stage-1', 1024, 768);
    const next = { ...defaultOutputConfig(), testPattern: 'grid' as const };
    controller.setConfig('stage-1', next);
    expect(backend.setOutputConfig).toHaveBeenCalledWith('stage-1', next);
    // Corners and colour persist; a calibration pattern is session-only (never restored on a projector).
    const cached = store.loadLayout('stage-1');
    expect(cached?.corners).toEqual(next.corners);
    expect(cached?.testPattern).toBe('none');
  });

  it('applies calibration keys forwarded from the stage window', async () => {
    const { controller, fromStage } = setup();
    controller.open();
    await fromStage(0, { type: 'canvas', outputId: 'stage-1', canvas: canvas(), width: 1000, height: 1000, serial: 1 });
    await fromStage(0, { type: 'key', outputId: 'stage-1', key: '2', shift: false, alt: false });
    await fromStage(0, { type: 'key', outputId: 'stage-1', key: 'ArrowLeft', shift: true, alt: false });
    const s = controller.get('stage-1');
    expect(s?.selected).toBe(1);
    expect(s?.config.corners[1]?.[0]).toBeCloseTo(0.99);
  });

  it('detaches when the stage says bye or its window closes', async () => {
    const { controller, stages, backend, fromStage } = setup();
    controller.open();
    await fromStage(0, { type: 'canvas', outputId: 'stage-1', canvas: canvas(), width: 10, height: 10, serial: 1 });
    await fromStage(0, { type: 'bye', outputId: 'stage-1' });
    expect(backend.detachOutput).toHaveBeenCalledWith('stage-1');
    expect(controller.get('stage-1')?.state).toBe('closed');
    // Reopening reuses the id and the window name.
    expect(controller.open({ id: 'stage-1' })).toBe('stage-1');
    expect(stages).toHaveLength(2);
  });

  it('re-requests a canvas from every open stage after a backend switch', async () => {
    const { controller, stages, fromStage } = setup();
    controller.open();
    controller.open();
    await fromStage(0, { type: 'canvas', outputId: 'stage-1', canvas: canvas(), width: 10, height: 10, serial: 1 });
    stages[1]?.close();
    stages[0]?.postMessage.mockClear();
    controller.reattachAll();
    expect(stages[0]?.postMessage).toHaveBeenCalledWith({ px: STAGE_TAG, type: 'request-canvas', outputId: 'stage-1' }, ORIGIN);
    expect(stages[1]?.postMessage).not.toHaveBeenCalledWith(expect.objectContaining({ type: 'request-canvas' }), ORIGIN);
    expect(controller.get('stage-1')?.state).toBe('attaching');
  });

  it('reports a blocked popup, a missing backend and a failed attach', async () => {
    expect(setup({ blockPopup: true }).controller.open()).toBeNull();
    const blocked = setup({ blockPopup: true });
    blocked.controller.open({ id: 'wall' });
    expect(blocked.controller.get('wall')).toMatchObject({ state: 'failed' });

    const none = setup({ backend: null });
    none.controller.open();
    await none.fromStage(0, { type: 'canvas', outputId: 'stage-1', canvas: canvas(), width: 10, height: 10, serial: 1 });
    expect(none.controller.get('stage-1')?.state).toBe('failed');

    const failing: StageOutputBackend = {
      attachOutput: vi.fn(async () => ({ ok: false, error: 'nope' })),
      detachOutput: vi.fn(), setOutputConfig: vi.fn(), setOutputSize: vi.fn(), getOutputStatus: () => [],
    };
    const bad = setup({ backend: failing });
    bad.controller.open();
    await bad.fromStage(0, { type: 'canvas', outputId: 'stage-1', canvas: canvas(), width: 10, height: 10, serial: 1 });
    expect(bad.controller.get('stage-1')).toMatchObject({ state: 'failed', error: 'nope' });
  });

  it('ignores messages from another origin or another window', async () => {
    const { controller, backend, fromStage } = setup();
    controller.open();
    await fromStage(0, { type: 'canvas', outputId: 'stage-1', canvas: canvas(), width: 10, height: 10, serial: 1 }, 'http://evil.test');
    expect(backend.attachOutput).not.toHaveBeenCalled();
  });

  it('places the window on a chosen display', () => {
    expect(windowFeatures({ label: 'Projector', left: 1920, top: 0, width: 1280, height: 800, isPrimary: false }))
      .toBe('popup,left=1920,top=0,width=1280,height=800');
  });
});

describe('stageProtocol', () => {
  it('validates output ids', () => {
    expect(isValidOutputId('stage-1')).toBe(true);
    expect(isValidOutputId('Stage 1')).toBe(false);
    expect(isValidOutputId('-x')).toBe(false);
    expect(isValidOutputId('a'.repeat(40))).toBe(false);
  });

  it('parses stage → control messages and rejects junk', () => {
    expect(parseStageToControl({ px: STAGE_TAG, type: 'hello', outputId: 'stage-1' })).toEqual({ px: STAGE_TAG, type: 'hello', outputId: 'stage-1' });
    expect(parseStageToControl({ px: 'other', type: 'hello', outputId: 'stage-1' })).toBeNull();
    expect(parseStageToControl({ px: STAGE_TAG, type: 'resize', outputId: 'stage-1', width: 0, height: 5 })).toBeNull();
    expect(parseStageToControl({ px: STAGE_TAG, type: 'canvas', outputId: 'stage-1', canvas: null, width: 5, height: 5 })).toBeNull();
    expect(parseStageToControl({ px: STAGE_TAG, type: 'launch', outputId: 'stage-1' })).toBeNull();
  });

  it('parses control → stage messages for this output only', () => {
    expect(parseControlToStage({ px: STAGE_TAG, type: 'request-canvas', outputId: 'a' }, 'a')).toMatchObject({ type: 'request-canvas' });
    expect(parseControlToStage({ px: STAGE_TAG, type: 'request-canvas', outputId: 'b' }, 'a')).toBeNull();
    expect(parseControlToStage({ px: STAGE_TAG, type: 'identify', outputId: 'a', label: 7 }, 'a')).toMatchObject({ label: 'a' });
  });

  it('builds the stage URL from the app root and sizes in device pixels', () => {
    expect(stageUrl('wall', 'https://x.test/app/index.html?mode=remote#h')).toBe('https://x.test/app/index.html?mode=stage&output=wall');
    expect(devicePixelSize(960, 540, 2)).toEqual({ width: 1920, height: 1080 });
    expect(devicePixelSize(0, 0, NaN)).toEqual({ width: 1, height: 1 });
  });
});

describe('StageController: project-file layout (#1676)', () => {
  afterEach(() => vi.restoreAllMocks());

  const dell = { label: 'DELL', left: 1920, top: 0, width: 1920, height: 1080, isPrimary: false };

  it('opening saves the output (enabled, with its display) and closing it parks it; a window that just goes away does not', async () => {
    const layout = new OutputLayoutStore(null);
    const { controller, fromStage } = setup({ layout });
    controller.open({ screen: dell });
    expect(layout.get('stage-1')).toMatchObject({ enabled: true, display: { label: 'DELL', left: 1920, width: 1920 } });
    await fromStage(0, { type: 'canvas', outputId: 'stage-1', canvas: canvas(), width: 10, height: 10, serial: 1 });
    await fromStage(0, { type: 'bye', outputId: 'stage-1' });
    expect(layout.get('stage-1')?.enabled).toBe(true); // reload / crash: the show still wants it
    controller.open({ id: 'stage-1' });
    controller.close('stage-1');
    expect(layout.get('stage-1')?.enabled).toBe(false); // the operator parked it
    expect(controller.get('stage-1')?.enabled).toBe(false);
  });

  it('reopens saved outputs per output: matched display, missing display, parked, blocked popup', () => {
    const layout = new OutputLayoutStore(null);
    layout.replaceAll([
      { ...defaultOutputEntry('stage-1', 'Left'), display: { label: 'DELL', left: 1920, top: 0, width: 1920, height: 1080 } },
      { ...defaultOutputEntry('stage-2', 'Wall'), display: { label: 'Unplugged LED', left: 5000, top: 0, width: 3840, height: 2160 } },
      { ...defaultOutputEntry('stage-3', 'Spare'), enabled: false },
      defaultOutputEntry('stage-4', 'Floor'),
    ], 'project');
    const { controller, control } = setup({ layout });
    expect(controller.savedOutputs().map((e) => e.id)).toEqual(['stage-1', 'stage-2', 'stage-3', 'stage-4']);

    const r = controller.reopenSaved({ screens: [{ label: 'Built-in', left: 0, top: 0, width: 1440, height: 900, isPrimary: true }, dell] });
    expect(r.opened).toEqual(['stage-1', 'stage-2', 'stage-4']);
    expect(control.open).toHaveBeenCalledTimes(3);
    expect(openCalls(control)[0]?.[2]).toBe('popup,left=1920,top=0,width=1920,height=1080');
    // The unplugged display degrades that one output to a plain window and says so; the others are unaffected.
    expect(openCalls(control)[1]?.[2]).toBe('popup,width=960,height=540');
    expect(r.warnings).toHaveLength(1);
    expect(r.warnings[0]).toMatch(/Unplugged LED.*Wall.*not found/);
    expect(controller.get('stage-2')?.state).toBe('opening');
    expect(controller.savedOutputs().map((e) => e.id)).toEqual(['stage-3']);

    expect(controller.reopenSaved({ screens: null, all: true }).opened).toEqual(['stage-3']);
  });

  it('without Window Management a saved display cannot be matched: it opens anyway, with a note', () => {
    const layout = new OutputLayoutStore(null);
    layout.replaceAll([{ ...defaultOutputEntry('stage-1'), display: { label: 'DELL', left: 1, top: 0, width: 1920, height: 1080 } }], 'project');
    const { controller } = setup({ layout });
    const r = controller.reopenSaved({ screens: null });
    expect(r.opened).toEqual(['stage-1']);
    expect(r.warnings[0]).toMatch(/placement is unavailable/);
  });

  it('reports a blocked popup per output and keeps going', () => {
    const layout = new OutputLayoutStore(null);
    layout.replaceAll([defaultOutputEntry('stage-1', 'A'), defaultOutputEntry('stage-2', 'B')], 'project');
    const { controller } = setup({ layout, blockPopup: true });
    const r = controller.reopenSaved();
    expect(r.opened).toEqual([]);
    expect(r.warnings).toHaveLength(2);
  });

  it('a loaded project wins: live windows take the file calibration, and a window the file does not know stays in the show', async () => {
    const layout = new OutputLayoutStore(null);
    const { controller, backend, fromStage } = setup({ layout });
    controller.open();
    controller.open();
    await fromStage(0, { type: 'canvas', outputId: 'stage-1', canvas: canvas(), width: 100, height: 100, serial: 1 });
    await fromStage(1, { type: 'canvas', outputId: 'stage-2', canvas: canvas(), width: 100, height: 100, serial: 1 });
    controller.setConfig('stage-1', { ...defaultOutputConfig(), testPattern: 'grid' });
    (backend.setOutputConfig as ReturnType<typeof vi.fn>).mockClear();

    const fromFile = { ...defaultOutputEntry('stage-1', 'Left (file)'), colour: { gain: 1.5, gamma: 1, blackLevel: 0 } };
    layout.replaceAll([fromFile], 'project');

    expect(controller.get('stage-1')).toMatchObject({ name: 'Left (file)', config: { testPattern: 'none', colour: { gain: 1.5 } } });
    expect(backend.setOutputConfig).toHaveBeenCalledTimes(1);
    expect((backend.setOutputConfig as ReturnType<typeof vi.fn>).mock.calls[0]?.[1]).toMatchObject({ colour: { gain: 1.5 } });
    expect(layout.snapshot().map((e) => e.id).sort()).toEqual(['stage-1', 'stage-2']);
  });

  it('a project load cannot open windows by itself (needs a gesture)', () => {
    const layout = new OutputLayoutStore(null);
    const { controller, control } = setup({ layout });
    layout.replaceAll([defaultOutputEntry('stage-1')], 'project');
    expect(control.open).not.toHaveBeenCalled();
    expect(controller.list()).toEqual([]);
    expect(controller.savedOutputs()).toHaveLength(1);
  });
});

describe('StageController: pacing master (opt-in)', () => {
  afterEach(() => { vi.restoreAllMocks(); resetFramePacerForTests(); });

  /** A worker-style backend: the frame loop is elsewhere, so the controller sends commands. */
  function workerBackend() {
    const calls: Array<[string, unknown]> = [];
    const backend: StageOutputBackend = {
      attachOutput: vi.fn(async () => ({ ok: true, format: 'bgra8unorm' as GPUTextureFormat })),
      detachOutput: vi.fn(),
      setOutputConfig: vi.fn(),
      setOutputSize: vi.fn(),
      getOutputStatus: vi.fn(() => []),
      setPacingMaster: vi.fn((id: string | null) => { calls.push(['master', id]); }),
      paceTick: vi.fn((id: string) => { calls.push(['tick', id]); }),
      getPacingStatus: vi.fn(() => null),
    };
    return { backend, calls };
  }
  const pacingMsgs = (stage: { postMessage: ReturnType<typeof vi.fn> } | undefined) =>
    (stage?.postMessage.mock.calls ?? []).map((c) => c[0] as { type: string; enabled?: boolean }).filter((m) => m.type === 'pacing').map((m) => m.enabled);

  it('is off by default: ticks are ignored and the main loop is not touched', async () => {
    const { backend, calls } = workerBackend();
    const { controller, stages, fromStage } = setup({ backend });
    controller.open();
    await fromStage(0, { type: 'canvas', outputId: 'stage-1', canvas: canvas(), width: 10, height: 10, serial: 1 });
    await fromStage(0, { type: 'tick', outputId: 'stage-1', seq: 1 });
    expect(controller.get('stage-1')?.pacingMaster).toBe(false);
    expect(calls.filter(([k]) => k === 'tick')).toEqual([]);
    expect(calls.at(-1)).toEqual(['master', null]);
    expect(pacingMsgs(stages[0])).toEqual([]);
  });

  it('opting in makes the live stage the master: renderer told, stage told to tick, ticks relayed', async () => {
    const { backend, calls } = workerBackend();
    const layout = new OutputLayoutStore(null);
    const { controller, stages, fromStage } = setup({ backend, layout });
    controller.open();
    await fromStage(0, { type: 'canvas', outputId: 'stage-1', canvas: canvas(), width: 10, height: 10, serial: 1 });
    controller.setPacingMaster('stage-1', true);
    expect(layout.get('stage-1')?.pacingMaster).toBe(true);
    expect(controller.get('stage-1')?.pacingMaster).toBe(true);
    expect(calls.at(-1)).toEqual(['master', 'stage-1']);
    expect(pacingMsgs(stages[0])).toEqual([true]);
    await fromStage(0, { type: 'tick', outputId: 'stage-1', seq: 1 });
    await fromStage(0, { type: 'tick', outputId: 'stage-1', seq: 2 });
    expect(calls.filter(([k]) => k === 'tick')).toEqual([['tick', 'stage-1'], ['tick', 'stage-1']]);
    // Idempotent: no message storm on repeated changes.
    controller.updateConfig('stage-1', (c) => c);
    expect(pacingMsgs(stages[0])).toEqual([true]);
    controller.setPacingMaster('stage-1', false);
    expect(pacingMsgs(stages[0])).toEqual([true, false]);
    expect(calls.at(-1)).toEqual(['master', null]);
  });

  it('only one master: choosing another output moves the opt-in', async () => {
    const { backend, calls } = workerBackend();
    const { controller, stages, fromStage } = setup({ backend, layout: new OutputLayoutStore(null) });
    controller.open();
    controller.open();
    await fromStage(0, { type: 'canvas', outputId: 'stage-1', canvas: canvas(), width: 10, height: 10, serial: 1 });
    await fromStage(1, { type: 'canvas', outputId: 'stage-2', canvas: canvas(), width: 10, height: 10, serial: 1 });
    controller.setPacingMaster('stage-1', true);
    controller.setPacingMaster('stage-2', true);
    expect(controller.get('stage-1')?.pacingMaster).toBe(false);
    expect(controller.get('stage-2')?.pacingMaster).toBe(true);
    expect(calls.at(-1)).toEqual(['master', 'stage-2']);
    expect(pacingMsgs(stages[0])).toEqual([true, false]);
    expect(pacingMsgs(stages[1])).toEqual([true]);
    // A tick from the stage that is no longer master goes nowhere.
    await fromStage(0, { type: 'tick', outputId: 'stage-1', seq: 9 });
    expect(calls.filter(([k, v]) => k === 'tick' && v === 'stage-1')).toEqual([]);
  });

  it('a master that is not live yet does not pace: it waits for its canvas, and the loop stays on the main canvas', async () => {
    const { backend, calls } = workerBackend();
    const layout = new OutputLayoutStore(null);
    layout.replaceAll([{ ...defaultOutputEntry('stage-1'), pacingMaster: true }], 'project');
    const { controller, fromStage } = setup({ backend, layout });
    controller.open({ id: 'stage-1' });
    await fromStage(0, { type: 'hello', outputId: 'stage-1' });
    await fromStage(0, { type: 'tick', outputId: 'stage-1', seq: 1 });
    expect(calls.filter(([k]) => k === 'tick')).toEqual([]);
    await fromStage(0, { type: 'canvas', outputId: 'stage-1', canvas: canvas(), width: 10, height: 10, serial: 1 });
    expect(calls.at(-1)).toEqual(['master', 'stage-1']);
  });

  it('closing the master stage returns the loop to the main canvas, and re-attach after a backend switch re-engages it', async () => {
    const { backend, calls } = workerBackend();
    const { controller, stages, fromStage } = setup({ backend, layout: new OutputLayoutStore(null) });
    controller.open();
    await fromStage(0, { type: 'canvas', outputId: 'stage-1', canvas: canvas(), width: 10, height: 10, serial: 1 });
    controller.setPacingMaster('stage-1', true);

    // New backend (device-loss recovery): nothing is live until the stage hands over a new canvas.
    controller.reattachAll();
    expect(calls.at(-1)).toEqual(['master', null]);
    expect(pacingMsgs(stages[0])).toEqual([true, false]);
    await fromStage(0, { type: 'canvas', outputId: 'stage-1', canvas: canvas(), width: 10, height: 10, serial: 2 });
    expect(calls.at(-1)).toEqual(['master', 'stage-1']);
    expect(pacingMsgs(stages[0])).toEqual([true, false, true]);

    await fromStage(0, { type: 'bye', outputId: 'stage-1' });
    expect(calls.at(-1)).toEqual(['master', null]);
    expect(backend.detachOutput).toHaveBeenCalledWith('stage-1');
    // The opt-in is saved: reopening the stage resumes pacing without another click.
    expect(controller.get('stage-1')?.pacingMaster).toBe(true);
  });

  it('with a page renderer (no worker) it drives the thread\'s own pacer, fake clock and all', async () => {
    let now = 0;
    const timers: Array<{ at: number; fn: () => void }> = [];
    const frames: Array<() => void> = [];
    const pacer = new FramePacer({
      now: () => now,
      setTimeout: (fn, ms) => { const t = { at: now + ms, fn }; timers.push(t); return t; },
      clearTimeout: (h) => { const i = timers.indexOf(h as { at: number; fn: () => void }); if (i >= 0) timers.splice(i, 1); },
      requestFrame: (cb) => { frames.push(cb); return cb; },
      cancelFrame: (h) => { const i = frames.indexOf(h as () => void); if (i >= 0) frames.splice(i, 1); },
    });
    resetFramePacerForTests(pacer);
    const { controller, fromStage } = setup(); // default backend has no pacing methods
    controller.open();
    await fromStage(0, { type: 'canvas', outputId: 'stage-1', canvas: canvas(), width: 10, height: 10, serial: 1 });
    controller.setPacingMaster('stage-1', true);
    expect(pacer.status()).toMatchObject({ mode: 'stage', master: 'stage-1' });
    expect(controller.pacingStatus()).toMatchObject({ mode: 'stage' });

    let ran = 0;
    pacer.schedule(() => { ran++; });
    now += 16;
    await fromStage(0, { type: 'tick', outputId: 'stage-1', seq: 1 });
    expect(ran).toBe(1);

    // The stage window stops ticking (minimised): after 500 ms the main loop takes over.
    pacer.schedule(() => { ran++; });
    now += STALL_MS + 1;
    for (const t of [...timers]) if (t.at <= now) { timers.splice(timers.indexOf(t), 1); t.fn(); }
    expect(pacer.status()).toMatchObject({ mode: 'main', fallback: 'stalled', fallbacks: 1 });
    frames.splice(0).forEach((cb) => cb());
    expect(ran).toBe(2);

    // Closing the stage releases it for good.
    await fromStage(0, { type: 'bye', outputId: 'stage-1' });
    expect(pacer.status()).toMatchObject({ mode: 'main', master: null });
  });

  it('a loaded project can name the master: it applies to a live window and a second master is not possible', async () => {
    const { backend, calls } = workerBackend();
    const layout = new OutputLayoutStore(null);
    const { controller, fromStage } = setup({ backend, layout });
    controller.open();
    controller.open();
    await fromStage(0, { type: 'canvas', outputId: 'stage-1', canvas: canvas(), width: 10, height: 10, serial: 1 });
    await fromStage(1, { type: 'canvas', outputId: 'stage-2', canvas: canvas(), width: 10, height: 10, serial: 1 });
    layout.replaceAll([{ ...defaultOutputEntry('stage-2'), pacingMaster: true }, defaultOutputEntry('stage-1')], 'project');
    expect(controller.get('stage-2')?.pacingMaster).toBe(true);
    expect(controller.get('stage-1')?.pacingMaster).toBe(false);
    expect(calls.at(-1)).toEqual(['master', 'stage-2']);
  });
});

describe('stage protocol: pacing messages', () => {
  it('parses ticks and pacing switches, and rejects malformed ones', () => {
    expect(parseStageToControl({ px: STAGE_TAG, type: 'tick', outputId: 'wall', seq: 7 })).toEqual({ px: STAGE_TAG, type: 'tick', outputId: 'wall', seq: 7 });
    expect(parseStageToControl({ px: STAGE_TAG, type: 'tick', outputId: 'wall' })).toMatchObject({ seq: 0 });
    expect(parseStageToControl({ px: STAGE_TAG, type: 'tick', outputId: 'Bad Id', seq: 1 })).toBeNull();
    expect(parseControlToStage({ px: STAGE_TAG, type: 'pacing', outputId: 'wall', enabled: true }, 'wall')).toEqual({ px: STAGE_TAG, type: 'pacing', outputId: 'wall', enabled: true });
    expect(parseControlToStage({ px: STAGE_TAG, type: 'pacing', outputId: 'wall', enabled: 'yes' }, 'wall')).toMatchObject({ enabled: false });
    expect(parseControlToStage({ px: STAGE_TAG, type: 'pacing', outputId: 'wall', enabled: true }, 'other')).toBeNull();
  });
});

describe('StageController: output capture (#1676)', () => {
  it('reads a live output back through the backend and refuses one that is not live or a renderer that cannot', async () => {
    const captured = { ok: true as const, id: 'stage-1', width: 4, height: 2, format: 'rgba8unorm' as const, rgba: new Uint8Array(32) };
    const captureOutputFrame = vi.fn(async () => captured);
    const backend: StageOutputBackend = {
      attachOutput: vi.fn(async () => ({ ok: true })),
      detachOutput: vi.fn(),
      setOutputConfig: vi.fn(),
      setOutputSize: vi.fn(),
      getOutputStatus: vi.fn(() => []),
      captureOutputFrame,
    };
    const { controller, fromStage } = setup({ backend });
    expect(await controller.captureOutput('stage-1')).toMatchObject({ ok: false, error: 'output "stage-1" is not live' });
    controller.open();
    expect(await controller.captureOutput('stage-1')).toMatchObject({ ok: false });
    await fromStage(0, { type: 'canvas', outputId: 'stage-1', canvas: canvas(), width: 10, height: 10, serial: 1 });
    expect(await controller.captureOutput('stage-1', { width: 4, height: 2 })).toBe(captured);
    expect(captureOutputFrame).toHaveBeenCalledWith('stage-1', { width: 4, height: 2 });

    const bare = setup(); // a backend without capture
    bare.controller.open();
    await bare.fromStage(0, { type: 'canvas', outputId: 'stage-1', canvas: canvas(), width: 10, height: 10, serial: 1 });
    expect(await bare.controller.captureOutput('stage-1')).toEqual({ ok: false, error: 'this renderer cannot capture an output' });
  });
});


describe('StageController: warp mesh (#1676)', () => {
  const last = (backend: StageOutputBackend) => (backend.setOutputConfig as ReturnType<typeof vi.fn>).mock.calls.at(-1)?.[1] as OutputConfig;

  it('shows a dot on the mesh point being moved, only while editing, and never saves it', async () => {
    const store = memoryStore();
    const { controller, backend, fromStage } = setup({ store });
    controller.open();
    await fromStage(0, { type: 'canvas', outputId: 'stage-1', canvas: canvas(), width: 1000, height: 500, serial: 1 });
    await fromStage(0, { type: 'key', outputId: 'stage-1', key: 'm', shift: false, alt: false });
    expect(controller.get('stage-1')).toMatchObject({ meshEdit: true, meshSelected: 4 });
    expect(last(backend).marker).toEqual([0.5, 0.5]);
    await fromStage(0, { type: 'key', outputId: 'stage-1', key: 'Tab', shift: false, alt: false });
    expect(last(backend).marker).toEqual([1, 0.5]);
    await fromStage(0, { type: 'key', outputId: 'stage-1', key: 'ArrowDown', shift: true, alt: false });
    expect(last(backend).mesh?.offsets[5]).toEqual([0, 0.02]);
    expect(store.loadLayoutEntries()[0]?.mesh?.offsets[5]).toEqual([0, 0.02]);
    expect(store.loadLayoutEntries()[0]).not.toHaveProperty('marker');

    controller.selectCorner('stage-1', 0);
    expect(controller.get('stage-1')?.meshEdit).toBe(false);
    expect(last(backend)).not.toHaveProperty('marker');
  });

  it('removing the mesh removes it from the layout too', () => {
    const store = memoryStore();
    const { controller } = setup({ store });
    controller.open();
    controller.updateConfig('stage-1', (c) => ({ ...c, mesh: createMesh(4, 4) }));
    expect(store.loadLayoutEntries()[0]?.mesh).toMatchObject({ cols: 4, rows: 4 });
    controller.setMeshEdit('stage-1', true);
    controller.updateConfig('stage-1', ({ mesh: _gone, ...c }) => c);
    expect(store.loadLayoutEntries()[0]).not.toHaveProperty('mesh');
    expect(controller.get('stage-1')).toMatchObject({ meshEdit: false });
    expect(controller.get('stage-1')?.config).not.toHaveProperty('marker');
  });
});
