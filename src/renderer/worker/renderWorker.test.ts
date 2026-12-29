/**
 * Render-worker protocol (#1314 WP-1): the contract between protocol lists,
 * the worker host's handler tables and the main-thread proxy, exercised over
 * an in-memory port pair with a fake renderer.
 */

import type { Mock } from 'vitest';
import { createPortPair, flushPorts, FakePort } from '../testing/fakePorts';
import { defaultSlotLayer } from '../layerState';
import { setRendererErrorHandler } from '../ErrorHandling';
import { createWaveTankGraph } from '../multipassGraph';
import { hasGraph } from '../multipassRegistry';
import { clearRuntimeGraphs, getRuntimeGraph, getRuntimeSimRingRequest } from '../runtimeGraphs';
import type { RendererError } from '../ErrorHandling';
import {
  PROTOCOL_LISTS_ARE_EXHAUSTIVE,
  RENDER_COMMAND_TYPES,
  RENDER_RPC_TYPES,
  RenderEvent,
  RenderToWorker,
  transferablesOf,
} from './protocol';
import { getFramePacer, resetFramePacerForTests } from '../../output/framePacer';
import { createRenderWorkerHost, HostedRenderer, RenderWorkerHostDeps, STALE_GENERATION_ERROR } from './renderWorkerHost';
import { createInputRingBuffer, InputRingWriter } from './inputRing';
import { getModulationRuntime, resetModulationRuntime } from '../../modulation/runtime';
import { modulationStore } from '../../modulation/store';
import { connectRenderWorker } from './renderWorkerClient';
import {
  claimDeviceGeneration,
  getDeviceGeneration,
  getRendererDeviceEntry,
  isRendererDeviceLive,
  resetRendererDeviceRegistryForTests,
} from '../deviceRegistry';
import { getShaderCompileService } from '../../utils/shaderCompileService';
import { isCanvasTransferred, WorkerWebGPUBackend } from './WorkerWebGPUBackend';
import type { WebGpuProbeResult } from '../webgpuBootProbe';
import type { DeviceLossInfo } from '../Renderer';

const CONFIG = { width: 256, height: 256, agentCount: 0 };

afterEach(() => clearRuntimeGraphs());

function fakeRenderer() {
  const calls: Array<[string, unknown[]]> = [];
  const record = (name: string) => (...args: unknown[]) => {
    calls.push([name, args]);
    return undefined;
  };
  let fatal: ((message: string, info?: DeviceLossInfo) => void) | null = null;
  const outputs = new Map<string, { width: number; height: number }>();
  const r = {
    initialized: false,
    init: vi.fn(async () => {
      r.initialized = true;
      return true;
    }),
    destroy: vi.fn(async () => undefined),
    updateMouse: record('updateMouse'),
    setParam: record('setParam'),
    updateAudioData: record('updateAudioData'),
    updateAudioFrequencyBins: record('updateAudioFrequencyBins'),
    setSlotParams: record('setSlotParams'),
    addRipple: record('addRipple'),
    clearRipples: record('clearRipples'),
    setActiveShader: record('setActiveShader'),
    setSlotShader: record('setSlotShader'),
    setSlotEnabled: record('setSlotEnabled'),
    setSlotMode: record('setSlotMode'),
    setSlotLayer: record('setSlotLayer'),
    getSlotState: () => ({ shaderId: null, enabled: false, mode: 'chained' as const }),
    getCompositorStats: () => ({ layers: 0, bytes: 0, compositesLastFrame: 0 }),
    restoreRipples: record('restoreRipples'),
    restoreNodeScales: record('restoreNodeScales'),
    setInputSource: record('setInputSource'),
    setGenerator: record('setGenerator'),
    setGeneratorParams: record('setGeneratorParams'),
    updateDepthMap: record('updateDepthMap'),
    setTransferredVideo: record('setTransferredVideo'),
    setResolutionScale: record('setResolutionScale'),
    setColorFormat: record('setColorFormat'),
    setMaxPassesPerFrame: record('setMaxPassesPerFrame'),
    setFramePassBudget: record('setFramePassBudget'),
    setNodeScale: (...args: unknown[]) => {
      calls.push(['setNodeScale', args]);
      return 0.5;
    },
    setAdaptiveQuality: record('setAdaptiveQuality'),
    setSourceAutoExposure: record('setSourceAutoExposure'),
    setHdrToneMap: record('setHdrToneMap'),
    setPresentQuality: record('setPresentQuality'),
    setShaderF16Enabled: record('setShaderF16Enabled'),
    setDirectPresentEnabled: record('setDirectPresentEnabled'),
    getDirectPresentStatus: () => ({ available: false, enabled: true, active: false, reason: 'storage-unavailable' as const }),
    getShaderPrecisionInfo: () => ({ supported: false, enabled: false, precisions: {} }),
    applyTestRenderState: record('applyTestRenderState'),
    setCanvasCopySrc: (...args: unknown[]) => {
      calls.push(['setCanvasCopySrc', args]);
      return true;
    },
    startAudioOut: vi.fn(async () => undefined),
    closeAudioOut: vi.fn(),
    getAudioOutStatus: () => null,
    startCrossfade: (...args: unknown[]) => {
      calls.push(['startCrossfade', args]);
      return true;
    },
    warmShaders: record('warmShaders'),
    loadShader: vi.fn(async (id: string) => id !== 'broken'),
    loadImageBitmap: vi.fn(async () => undefined),
    captureChoresThumbnailPng: vi.fn(async () => 'cG5n'),
    getFPS: () => 59,
    getGPUTimings: () => ({ parallelTime: 0, chainedTime: 1, totalTime: 2, available: true, timingSource: 'gpu-timestamp' as const }),
    getPassTimings: () => [{ key: '0:a', label: 'a', kind: 'compute' as const, slot: 0, scale: 1, gpuMs: 1, iterations: 1 }],
    getTimingInfo: () => ({ source: 'gpu-timestamp' as const, periodNs: 1, profiledPasses: 2, overflow: 0 }),
    getFrameStats: () => ({ submitsLastFrame: 1, bindGroupsLastFrame: 0, framesRendered: 10 }),
    getVideoIngestStats: () => ({ ingestPath: 'none' as const, framesIngested: 0, droppedFrames: 0, missedFrames: 0, queueDepth: 0 }),
    getNodeScales: () => ({}),
    getScalableNodes: () => [{ slot: 0, nodeId: 'tensor', minScale: 0.5, scale: 1 }],
    getLastGraphReport: () => null,
    getGpuChoresBreadcrumbs: () => ({}) as never,
    getPipelineCacheStats: () => ({ cachedCount: 1, cachedIds: ['warm-one'] }),
    getColorFormat: () => 'rgba16float' as const,
    getHistoryLayers: () => 4,
    getWorkingSizeCap: () => 1024,
    getResolutionScale: () => ({ scale: 1, full: { w: 256, h: 256 }, scaled: { w: 256, h: 256 }, pixelReduction: '0%' }),
    getFormatCapabilities: () => ({}) as never,
    getSupportsDeepWorkgroup: () => true,
    supportsCanvasCopySrc: () => true,
    getAdapterSummary: () => 'fake adapter',
    getAdapterAttemptLabel: () => 'HighPerformance',
    getSupportsSubgroups: () => true,
    setBeforeFrame: vi.fn(),
    getCanvasColorState: () => ({ requestedDisplayP3: true, colorSpace: 'display-p3' as const, toneMapping: 'standard' as const, copySrc: false }),
    setDisplayP3: vi.fn(async (enabled: boolean, isHdr: boolean) => ({
      requested: { displayP3: enabled, extendedToneMapping: enabled && isHdr },
      applied: { displayP3: enabled, extendedToneMapping: false },
      colorSpace: enabled ? 'display-p3' as const : 'srgb' as const,
      toneMapping: 'standard' as const,
    })),
    getInputEcho: () => ({ mouse: [0.5, 0.5] as [number, number], mouseDown: false, audio: [0, 0, 0] as [number, number, number], slot0: [0.5, 0.5, 0.5, 0.5] }),
    grabPresentedFrame: vi.fn(async () => null),
    compileCheck: vi.fn(async (_id: string, code: string) =>
      code.includes('oops') ? [{ type: 'error' as const, lineNum: 1, linePos: 2, message: 'bad' }] : []),
    setFatalErrorHandler: vi.fn((handler: typeof fatal) => {
      fatal = handler;
    }),
    simulateDeviceLoss: vi.fn(() => {
      lose('simulated');
      return true;
    }),
    attachOutput: vi.fn(async (id: string, _canvas: unknown, width: number, height: number) => {
      outputs.set(id, { width, height });
      return { ok: true, format: 'bgra8unorm' as GPUTextureFormat };
    }),
    detachOutput: vi.fn((id: string) => {
      outputs.delete(id);
    }),
    captureOutputFrame: vi.fn(async (id: string, options: { width?: number; height?: number }) =>
      outputs.has(id)
        ? { ok: true as const, id, width: options.width ?? 2, height: options.height ?? 2, format: 'rgba8unorm' as const, rgba: new Uint8Array((options.width ?? 2) * (options.height ?? 2) * 4).fill(9) }
        : { ok: false as const, error: `output "${id}" is not attached` }),
    setOutputConfig: record('setOutputConfig'),
    setOutputSize: record('setOutputSize'),
    getOutputStatus: () => [...outputs].map(([id, o]) => ({
      id, width: o.width, height: o.height, format: 'bgra8unorm' as GPUTextureFormat, framesPresented: 3, singular: false,
    })),
    offlineActive: false,
    beginOfflineRender: vi.fn(async (options: { width: number; height: number; fps: number }) => {
      r.offlineActive = true;
      return { width: options.width, height: options.height, scaledW: options.width, scaledH: options.height, fps: options.fps, maxTextureDimension2D: 8192 };
    }),
    renderFrameAt: vi.fn(async (timeSec: number) => ({ timestamp: Math.round(timeSec * 1e6) }) as unknown as VideoFrame),
    renderAudioAt: vi.fn(async (_t: number, _i: unknown, { frames }: { frames: number }) => new Float32Array(frames * 2).fill(0.5)),
    endOfflineRender: vi.fn(async () => {
      r.offlineActive = false;
    }),
    isOfflineRenderActive: () => r.offlineActive,
    getMaxTextureDimension2D: () => 8192,
  };
  /** What WebGPURenderer does when its device.lost resolves while rendering. */
  const lose = (reason = 'unknown') => {
    r.initialized = false;
    fatal?.(`GPU device lost (${reason})`, { kind: 'device-lost', reason, message: 'driver reset', at: 1 });
  };
  return { r: r as unknown as HostedRenderer & { initialized: boolean }, calls, raw: r, lose };
}

function probe(ok: boolean): WebGpuProbeResult {
  const device = { addEventListener: vi.fn() } as unknown as GPUDevice;
  return {
    ok,
    finishedAt: 'now',
    userAgent: 'test',
    userAgentBrands: [],
    attempts: [],
    ...(ok ? { handoff: { device } as never } : { lastError: 'no adapter', failedStage: 'requestAdapter' }),
  } as WebGpuProbeResult;
}

function setup(options: { probeOk?: boolean; post?: (e: RenderEvent) => void } = {}) {
  const [mainPort, workerPort] = createPortPair();
  const fake = fakeRenderer();
  const posted: RenderEvent[] = [];
  const transfers: Array<Transferable[] | undefined> = [];
  let errorSink: ((e: RendererError) => void) | null = null;
  const deps: RenderWorkerHostDeps = {
    post: (event, transfer) => {
      posted.push(event);
      transfers.push(transfer);
      workerPort.postMessage(event);
    },
    createRenderer: vi.fn(() => fake.r),
    runProbe: vi.fn(async () => probe(options.probeOk ?? true)),
    toBreadcrumb: (p) => {
      const { handoff: _h, ...rest } = p;
      return rest;
    },
    setErrorSink: (sink) => {
      errorSink = sink;
    },
    setFetchBase: vi.fn(),
    snapshotIntervalMs: 1_000_000,
  };
  const host = createRenderWorkerHost(deps);
  workerPort.addEventListener('message', (event) => host.handle(event.data as RenderToWorker));
  workerPort.postMessage({
    type: 'hello',
    caps: { gpu: true, offscreenWebgpu: true, raf: true, videoFrame: true, crossOriginIsolated: false, sharedArrayBuffer: false },
  });
  return { mainPort, workerPort, host, fake, deps, posted, transfers, emitError: (e: RendererError) => errorSink?.(e) };
}

function fakeCanvas(): HTMLCanvasElement {
  const canvas = document.createElement('canvas');
  (canvas as unknown as { transferControlToOffscreen: () => OffscreenCanvas }).transferControlToOffscreen = () =>
    ({ width: 256, height: 256 }) as unknown as OffscreenCanvas;
  return canvas;
}

describe('render worker protocol contract', () => {
  it('the host handles exactly the listed commands and RPCs', () => {
    const { host } = setup();
    expect([...host.commandTypes].sort()).toEqual([...RENDER_COMMAND_TYPES].sort());
    expect([...host.rpcTypes].sort()).toEqual([...RENDER_RPC_TYPES].sort());
    expect(PROTOCOL_LISTS_ARE_EXHAUSTIVE).toEqual([true, true, true, true]);
  });

  it('moves canvases, frames, bitmaps and big arrays instead of copying them', () => {
    const canvas = {} as OffscreenCanvas;
    const bins = new Float32Array(128);
    expect(transferablesOf({ type: 'init', requestId: 1, canvas, config: CONFIG, colorOptIns: {}, appBaseUrl: '/' })).toEqual([canvas]);
    expect(transferablesOf({ type: 'frameInput', input: { bins } })).toEqual([bins.buffer]);
    expect(transferablesOf({ type: 'setSlotShader', index: 0, id: 'a' })).toEqual([]);
  });
});

describe('render worker host ↔ client', () => {
  it('handshakes, initializes through the worker probe, and answers RPCs', async () => {
    const { mainPort, fake, deps } = setup();
    const client = await connectRenderWorker(mainPort);
    expect(client.caps.offscreenWebgpu).toBe(true);
    const info = await client.rpc({ type: 'init', canvas: {} as OffscreenCanvas, config: CONFIG, colorOptIns: { displayP3: true }, appBaseUrl: 'http://app/' });
    expect(info).toMatchObject({ ok: true, adapterSummary: 'fake adapter', supportsDeepWorkgroup: true, canvasCopySrc: true });
    expect(deps.runProbe).toHaveBeenCalledWith(expect.anything(), 256, 256, { colorOptIns: { displayP3: true } });
    expect(deps.setFetchBase).toHaveBeenCalledWith('http://app/');
    expect(fake.raw.init).toHaveBeenCalled();
    expect(await client.rpc({ type: 'loadShader', id: 'ok', url: 'http://app/shaders/ok.wgsl' })).toBe(true);
    expect(await client.rpc({ type: 'loadShader', id: 'broken', url: 'x' })).toBe(false);
    expect(await client.rpc({ type: 'captureThumbnail', size: 64 })).toBe('cG5n');
    expect(await client.rpc({ type: 'dispose' })).toBe(true);
    expect(fake.raw.destroy).toHaveBeenCalled();
  });

  it('applies setRuntimeGraph to the worker-realm overlay, with or without a renderer', async () => {
    const { mainPort } = setup();
    const client = await connectRenderWorker(mainPort);
    const graph = createWaveTankGraph();
    client.send({ type: 'setRuntimeGraph', id: 'graphlab-draft', graph, simRing: { stateCount: 4096 } });
    await flushPorts();
    expect(getRuntimeGraph('graphlab-draft')).toEqual(graph);
    expect(hasGraph('graphlab-draft')).toBe(true);
    expect(getRuntimeSimRingRequest('graphlab-draft')).toBe(4096);
    client.send({ type: 'setRuntimeGraph', id: 'graphlab-draft', graph: null });
    await flushPorts();
    expect(getRuntimeGraph('graphlab-draft')).toBeNull();
    expect(hasGraph('graphlab-draft')).toBe(false);
    expect(getRuntimeSimRingRequest('graphlab-draft')).toBeUndefined();
  });

  it('applies setModulation / setModulationExternal to the worker-realm bus', async () => {
    resetModulationRuntime();
    const { mainPort } = setup();
    const client = await connectRenderWorker(mainPort);
    client.send({
      type: 'setModulation',
      bpm: 140,
      routes: [{
        id: 'm', source: { kind: 'external', key: 'midi-cc:7' }, target: { slot: 0, param: 'p2' },
        depth: 0.5, offset: 0, curve: 'linear', min: 0, max: 1,
      }],
    });
    client.send({ type: 'setModulationExternal', values: { 'midi-cc:7': 1 } });
    await flushPorts();
    const bus = getModulationRuntime();
    expect(bus.routeCount).toBe(1);
    expect(bus.getBpm()).toBe(140);
    const slots = [{ params: [0.1, 0.2, 0.3, 0.4] }];
    const restore = bus.applyOverlay(slots, 0, { bass: 0, mid: 0, treble: 0 });
    expect(slots[0]!.params[1]).toBeCloseTo(0.7);
    restore();
    expect(slots[0]!.params[1]).toBe(0.2);
    resetModulationRuntime();
  });

  it('applies startCrossfade on the worker renderer: the page sends the duration, nothing is read back', async () => {
    const { mainPort, fake } = setup();
    const client = await connectRenderWorker(mainPort);
    await client.rpc({ type: 'init', canvas: {} as OffscreenCanvas, config: CONFIG, colorOptIns: {}, appBaseUrl: 'http://app/' });
    fake.calls.length = 0;
    client.send({ type: 'startCrossfade', durationMs: 1500 });
    await flushPorts();
    expect(fake.calls).toEqual([['startCrossfade', [1500]]]);
  });

  it('ignores startCrossfade before init and after the worker lost its device', async () => {
    const { mainPort, fake, lose } = (() => {
      const ctx = setup();
      return { ...ctx, lose: ctx.fake.lose };
    })();
    const client = await connectRenderWorker(mainPort);
    client.send({ type: 'startCrossfade', durationMs: 1000 });
    await flushPorts();
    expect(fake.calls.filter(([n]) => n === 'startCrossfade')).toEqual([]);

    await client.rpc({ type: 'init', canvas: {} as OffscreenCanvas, config: CONFIG, colorOptIns: {}, appBaseUrl: 'http://app/' });
    lose('driver reset');
    await flushPorts();
    client.send({ type: 'startCrossfade', durationMs: 1000 });
    await flushPorts();
    expect(fake.calls.filter(([n]) => n === 'startCrossfade')).toEqual([]);
  });

  it('re-negotiates the canvas color space through the setDisplayP3 RPC', async () => {
    const { mainPort, fake, deps } = setup();
    const client = await connectRenderWorker(mainPort);
    await client.rpc({ type: 'init', canvas: {} as OffscreenCanvas, config: CONFIG, colorOptIns: {}, appBaseUrl: 'http://app/' });
    expect(RENDER_RPC_TYPES).toContain('setDisplayP3');
    const result = await client.rpc({ type: 'setDisplayP3', enabled: true, isHdr: true });
    expect(fake.raw.setDisplayP3).toHaveBeenCalledWith(true, true);
    // Reconfigure only: no second probe (which owns requestDevice) and no second renderer.
    expect(deps.runProbe).toHaveBeenCalledTimes(1);
    expect(deps.createRenderer).toHaveBeenCalledTimes(1);
    expect(result).toMatchObject({ colorSpace: 'display-p3', toneMapping: 'standard' });
  });

  it('attaches stage outputs over the attachOutput RPC and reports them in the snapshot', async () => {
    const { mainPort, fake } = setup();
    const client = await connectRenderWorker(mainPort);
    await client.rpc({ type: 'init', canvas: {} as OffscreenCanvas, config: CONFIG, colorOptIns: {}, appBaseUrl: 'http://app/' });
    const stageCanvas = {} as OffscreenCanvas;
    expect(transferablesOf({ type: 'attachOutput', requestId: 1, id: 'stage-1', canvas: stageCanvas, width: 1, height: 1, config: {} }))
      .toEqual([stageCanvas]);
    const result = await client.rpc({ type: 'attachOutput', id: 'stage-1', canvas: stageCanvas, width: 1920, height: 1080, config: { testPattern: 'grid' } });
    expect(result).toEqual({ ok: true, format: 'bgra8unorm' });
    expect(fake.raw.attachOutput).toHaveBeenCalledWith('stage-1', stageCanvas, 1920, 1080, { testPattern: 'grid' });
    client.send({ type: 'setOutputConfig', id: 'stage-1', config: { outline: true } });
    client.send({ type: 'setOutputSize', id: 'stage-1', width: 1280, height: 720 });
    client.send({ type: 'detachOutput', id: 'stage-1' });
    await flushPorts();
    expect(fake.calls).toContainEqual(['setOutputConfig', ['stage-1', { outline: true }]]);
    expect(fake.calls).toContainEqual(['setOutputSize', ['stage-1', 1280, 720]]);
    expect(fake.raw.detachOutput).toHaveBeenCalledWith('stage-1');
  });

  it('reads one output\'s warped picture back over captureOutputFrame, transferring the pixels (#1676)', async () => {
    const { mainPort, fake, transfers, posted } = setup();
    const client = await connectRenderWorker(mainPort);
    await client.rpc({ type: 'init', canvas: {} as OffscreenCanvas, config: CONFIG, colorOptIns: {}, appBaseUrl: 'http://app/' });
    await client.rpc({ type: 'attachOutput', id: 'stage-1', canvas: {} as OffscreenCanvas, width: 1920, height: 1080, config: {} });
    const r = await client.rpc({ type: 'captureOutputFrame', id: 'stage-1', width: 8, height: 4 });
    expect(fake.raw.captureOutputFrame).toHaveBeenCalledWith('stage-1', { width: 8, height: 4 });
    expect(r).toMatchObject({ ok: true, id: 'stage-1', width: 8, height: 4, format: 'rgba8unorm' });
    expect(r.ok && r.rgba.length).toBe(8 * 4 * 4);
    // The worker handed the pixel buffer over instead of copying it.
    const i = posted.findIndex((e) => e.type === 'rpcResult' && e.ok && (e.value as { rgba?: unknown })?.rgba instanceof Uint8Array);
    expect(i).toBeGreaterThanOrEqual(0);
    expect(transfers[i]).toHaveLength(1);
    expect(transfers[i]?.[0]).toBeInstanceOf(ArrayBuffer);
    // An unknown output is a result, not a crash.
    expect(await client.rpc({ type: 'captureOutputFrame', id: 'ghost' })).toEqual({ ok: false, error: 'output "ghost" is not attached' });
  });

  it('routes the pacing master commands to the worker\'s frame pacer and releases it on detach', async () => {
    resetFramePacerForTests();
    const { mainPort } = setup();
    const client = await connectRenderWorker(mainPort);
    await client.rpc({ type: 'init', canvas: {} as OffscreenCanvas, config: CONFIG, colorOptIns: {}, appBaseUrl: 'http://app/' });
    client.send({ type: 'setPacingMaster', id: 'stage-1' });
    await flushPorts();
    expect(getFramePacer().status()).toMatchObject({ mode: 'stage', master: 'stage-1' });
    // Ticks reach the pacer (a frame waiting on the stage runs), other outputs' ticks do not.
    let frames = 0;
    getFramePacer().schedule(() => { frames++; });
    client.send({ type: 'pacingTick', id: 'stage-2' });
    await flushPorts();
    expect(frames).toBe(0);
    client.send({ type: 'pacingTick', id: 'stage-1' });
    await flushPorts();
    expect(frames).toBe(1);
    // Detaching the master output hands the loop straight back to the main canvas.
    client.send({ type: 'detachOutput', id: 'stage-1' });
    await flushPorts();
    expect(getFramePacer().status()).toMatchObject({ mode: 'main', master: null, fallback: 'stage-closed' });
    resetFramePacerForTests();
  });

  it('reports a failed probe without creating a renderer', async () => {
    const { mainPort, fake } = setup({ probeOk: false });
    const client = await connectRenderWorker(mainPort);
    const info = await client.rpc({ type: 'init', canvas: {} as OffscreenCanvas, config: CONFIG, colorOptIns: {}, appBaseUrl: '/' });
    expect(info).toMatchObject({ ok: false, lastInitError: 'no adapter', probe: { ok: false, failedStage: 'requestAdapter' } });
    expect(fake.raw.init).not.toHaveBeenCalled();
  });

  it('applies coalesced frame input in order (clear ripples before new ones)', async () => {
    const { mainPort, fake } = setup();
    const client = await connectRenderWorker(mainPort);
    await client.rpc({ type: 'init', canvas: {} as OffscreenCanvas, config: CONFIG, colorOptIns: {}, appBaseUrl: '/' });
    fake.calls.length = 0;
    client.send({
      type: 'frameInput',
      input: {
        mouse: [0.25, 0.75],
        mouseDown: true,
        slotParams: [[2, 0.1, 0.2, 0.3, 0.4]],
        clearRipples: true,
        ripples: [[0.5, 0.5]],
      },
    });
    await flushPorts();
    expect(fake.calls.map(([name]) => name)).toEqual(['updateMouse', 'setParam', 'setSlotParams', 'clearRipples', 'addRipple']);
    expect(fake.calls[2]![1]).toEqual([2, 0.1, 0.2, 0.3, 0.4]);
  });

  it('offline render (#1401): begin → renderFrameAt → end over RPCs, live input dropped in between', async () => {
    const { mainPort, fake, posted, transfers } = setup();
    const client = await connectRenderWorker(mainPort);
    const init = await client.rpc({ type: 'init', canvas: {} as OffscreenCanvas, config: CONFIG, colorOptIns: {}, appBaseUrl: '/' });
    expect(init.maxTextureDimension2D).toBe(8192);
    const info = await client.rpc({ type: 'beginOfflineRender', options: { width: 3840, height: 2160, fps: 60 } });
    expect(info).toMatchObject({ width: 3840, height: 2160, fps: 60 });
    expect(fake.raw.beginOfflineRender).toHaveBeenCalledWith({ width: 3840, height: 2160, fps: 60 });
    const lastSnapshot = () => [...posted].reverse().find((e) => e.type === 'snapshot');
    expect(lastSnapshot()).toMatchObject({ snapshot: { offlineRender: true } });

    fake.calls.length = 0;
    client.send({ type: 'frameInput', input: { mouse: [0.1, 0.1], slotParams: [[0, 0, 0, 0, 0]] } });
    const live = { close: vi.fn() } as unknown as VideoFrame;
    client.send({ type: 'setVideoActive', active: true });
    client.send({ type: 'videoFrame', frame: live });
    await flushPorts();
    expect(fake.calls.filter(([n]) => n === 'updateMouse' || n === 'setSlotParams')).toEqual([]);
    expect((live as unknown as { close: Mock }).close).toHaveBeenCalled();

    const bins = new Float32Array(128);
    const frame = await client.rpc({ type: 'renderFrameAt', timeSec: 0.5, input: { mouse: [0.2, 0.8], bins } });
    expect(frame).toEqual({ timestamp: 500_000 });
    expect(fake.raw.renderFrameAt).toHaveBeenCalledWith(0.5, expect.objectContaining({ mouse: [0.2, 0.8] }));

    const request = { sampleRate: 48_000, startFrame: 1601, frames: 1602 };
    const samples = await client.rpc({ type: 'renderAudioAt', timeSec: 0.5, input: { bins }, request });
    expect(samples).toHaveLength(3204);
    expect(fake.raw.renderAudioAt).toHaveBeenCalledWith(0.5, expect.objectContaining({ bins }), request);
    expect(transfers.at(-1)).toHaveLength(1); // moved, not copied

    expect(await client.rpc({ type: 'endOfflineRender' })).toBe(true);
    expect(fake.raw.endOfflineRender).toHaveBeenCalled();
    expect(lastSnapshot()).toMatchObject({ snapshot: { offlineRender: false } });
    client.send({ type: 'frameInput', input: { mouse: [0.3, 0.3] } });
    await flushPorts();
    expect(fake.calls.filter(([n]) => n === 'updateMouse')).toEqual([['updateMouse', [0.3, 0.3]]]);
  });

  it('offline RPCs fail cleanly without a renderer, and transfer the frame both ways', async () => {
    const { mainPort } = setup();
    const client = await connectRenderWorker(mainPort);
    await expect(client.rpc({ type: 'beginOfflineRender', options: { width: 64, height: 64, fps: 30 } }))
      .rejects.toThrow('render worker has no renderer');
    const videoFrame = { close: vi.fn() } as unknown as VideoFrame;
    expect(transferablesOf({ type: 'renderFrameAt', requestId: 1, timeSec: 0, input: { videoFrame } })).toEqual([videoFrame]);
    expect(transferablesOf({ type: 'renderFrameAt', requestId: 1, timeSec: 0, input: {} })).toEqual([]);
    await expect(client.rpc({ type: 'renderFrameAt', timeSec: 0, input: { videoFrame } })).rejects.toThrow('no renderer');
    expect((videoFrame as unknown as { close: Mock }).close).toHaveBeenCalled();
  });

  it('drains the SAB input ring before every frame when the page shares memory', async () => {
    const { mainPort, fake } = setup();
    const client = await connectRenderWorker(mainPort);
    const ring = createInputRingBuffer();
    await client.rpc({ type: 'init', canvas: {} as OffscreenCanvas, config: CONFIG, colorOptIns: {}, appBaseUrl: '/', inputRing: ring });
    const hook = (fake.raw.setBeforeFrame as Mock).mock.calls.at(-1)?.[0] as () => void;
    expect(typeof hook).toBe('function');
    const writer = new InputRingWriter(ring);
    writer.setMouse(0.1, 0.9);
    writer.setSlotParams(3, [0.2, 0.3, 0.4, 0.5]);
    writer.pushRipple(0.5, 0.5);
    fake.calls.length = 0;
    hook(); // what the renderer's frame loop does at frame start
    const names = fake.calls.map(([n]) => n);
    expect(names).toEqual(expect.arrayContaining(['updateMouse', 'setSlotParams', 'addRipple']));
    expect(fake.calls.find(([n]) => n === 'updateMouse')?.[1].map((v) => Number((v as number).toFixed(2)))).toEqual([0.1, 0.9]);
  });

  it('forwards worker-side reportError calls as events', async () => {
    const { mainPort, emitError } = setup();
    const client = await connectRenderWorker(mainPort);
    const events: RenderEvent[] = [];
    client.onEvent((e) => events.push(e));
    emitError({ type: 'gpu-validation', message: 'boom', recoverable: true });
    await flushPorts();
    expect(events).toContainEqual({ type: 'error', error: { type: 'gpu-validation', message: 'boom', recoverable: true } });
  });

  const initRpc = { type: 'init', canvas: {} as OffscreenCanvas, config: CONFIG, colorOptIns: {}, appBaseUrl: '/' } as const;

  it('on a device loss posts a final snapshot then deviceLost, and stops driving the renderer', async () => {
    const { mainPort, fake, posted } = setup();
    const client = await connectRenderWorker(mainPort);
    await client.rpc(initRpc);
    expect(fake.raw.setFatalErrorHandler).toHaveBeenCalledWith(expect.any(Function));
    posted.length = 0;

    fake.lose('unknown');
    expect(posted.map((e) => e.type)).toEqual(['snapshot', 'deviceLost']);
    expect(posted[0]).toMatchObject({ type: 'snapshot', snapshot: { initialized: false } });
    expect(posted[1]).toEqual({ type: 'deviceLost', reason: 'unknown', message: 'driver reset' });

    // Commands and renderer RPCs no longer reach the dead renderer.
    fake.calls.length = 0;
    client.send({ type: 'setSlotShader', index: 0, id: 'plasma' });
    client.send({ type: 'frameInput', input: { mouse: [0.1, 0.2] } });
    await flushPorts();
    expect(fake.calls).toEqual([]);
    expect(await client.rpc({ type: 'loadShader', id: 'ok', url: 'x' })).toBe(false);
    expect(await client.rpc({ type: 'captureThumbnail', size: 64 })).toBeNull();
    await expect(client.rpc({ type: 'compileCheck', id: 'a', code: 'x' })).rejects.toThrow('render device lost');
    expect(fake.raw.loadShader).not.toHaveBeenCalled();

    // A second loss report for the same renderer is ignored.
    fake.lose('unknown');
    expect(posted.filter((e) => e.type === 'deviceLost')).toHaveLength(1);

    // dispose still releases the lost renderer.
    expect(await client.rpc({ type: 'dispose' })).toBe(true);
    expect(fake.raw.destroy).toHaveBeenCalled();
    expect(fake.raw.setFatalErrorHandler).toHaveBeenLastCalledWith(null);
  });

  it('stops the snapshot timer on a device loss', async () => {
    vi.useFakeTimers();
    try {
      const [mainPort, workerPort] = createPortPair();
      const fake = fakeRenderer();
      const posted: RenderEvent[] = [];
      const host = createRenderWorkerHost({
        post: (event) => posted.push(event),
        createRenderer: () => fake.r,
        runProbe: async () => probe(true),
        toBreadcrumb: (p) => p,
        setErrorSink: () => undefined,
        setFetchBase: () => undefined,
        snapshotIntervalMs: 100,
      });
      void mainPort;
      void workerPort;
      const settle = async () => {
        for (let i = 0; i < 10; i++) await Promise.resolve();
      };
      host.handle({ ...initRpc, requestId: 1 });
      await settle();
      vi.advanceTimersByTime(250);
      expect(posted.filter((e) => e.type === 'snapshot').length).toBeGreaterThanOrEqual(3);
      fake.lose();
      const after = posted.length;
      vi.advanceTimersByTime(1000);
      expect(posted.length).toBe(after);
    } finally {
      vi.useRealTimers();
    }
  });

  it('refuses a second init in the same worker (recovery uses a new worker)', async () => {
    const { mainPort, fake } = setup();
    const client = await connectRenderWorker(mainPort);
    await client.rpc(initRpc);
    await expect(client.rpc(initRpc)).rejects.toThrow('already initialized');
    fake.lose();
    await expect(client.rpc(initRpc)).rejects.toThrow('already initialized');
    expect(fake.raw.init).toHaveBeenCalledTimes(1);
  });

  describe('device generations', () => {
    const generationRpc = { ...initRpc, generation: 7 };

    it('applies only messages of the generation init bound the worker to', async () => {
      const { mainPort, fake, posted } = setup();
      const client = await connectRenderWorker(mainPort);
      client.setGeneration(7);
      await client.rpc(generationRpc);
      client.send({ type: 'setSlotShader', index: 3, id: 'current' });
      // A superseded proxy (or an unstamped sender) talking to this worker.
      mainPort.postMessage({ type: 'setSlotShader', index: 4, id: 'old-generation', gen: 6 });
      mainPort.postMessage({ type: 'setSlotShader', index: 5, id: 'unstamped' });
      mainPort.postMessage({ type: 'setRuntimeGraph', id: 'graphlab-draft', graph: createWaveTankGraph(), gen: 6 });
      mainPort.postMessage({ type: 'loadShader', requestId: 900, id: 'x', url: 'y', gen: 6 });
      mainPort.postMessage({ type: 'dispose', requestId: 901, gen: 6 });
      await flushPorts();
      const slotCalls = fake.calls.filter(([name]) => name === 'setSlotShader');
      expect(slotCalls).toEqual([['setSlotShader', [3, 'current']]]);
      expect(getRuntimeGraph('graphlab-draft')).toBeNull();
      expect(fake.raw.loadShader).not.toHaveBeenCalled();
      expect(fake.raw.destroy).not.toHaveBeenCalled();
      // A stale RPC settles with an error instead of timing out.
      expect(posted).toEqual(expect.arrayContaining([
        { type: 'rpcResult', requestId: 900, ok: false, error: STALE_GENERATION_ERROR },
        { type: 'rpcResult', requestId: 901, ok: false, error: STALE_GENERATION_ERROR },
      ]));
      // The current generation still gets its RPCs answered.
      expect(await client.rpc({ type: 'loadShader', id: 'ok', url: 'u' })).toBe(true);
    });

    it('does not filter a worker whose init carried no generation', async () => {
      const { mainPort, fake } = setup();
      const client = await connectRenderWorker(mainPort);
      await client.rpc(initRpc);
      mainPort.postMessage({ type: 'setSlotShader', index: 1, id: 'anything', gen: 99 });
      await flushPorts();
      expect(fake.calls).toContainEqual(['setSlotShader', [1, 'anything']]);
    });

    it('closes the VideoFrame of a stale videoFrame command', async () => {
      const { mainPort } = setup();
      const client = await connectRenderWorker(mainPort);
      client.setGeneration(7);
      await client.rpc(generationRpc);
      const frame = { close: vi.fn() } as unknown as VideoFrame;
      mainPort.postMessage({ type: 'videoFrame', frame, gen: 3 });
      await flushPorts();
      expect(frame.close).toHaveBeenCalledTimes(1);
    });
  });

  it('simulateDeviceLoss goes through the same loss path', async () => {
    const { mainPort, fake, posted } = setup();
    const client = await connectRenderWorker(mainPort);
    await client.rpc(initRpc);
    client.send({ type: 'simulateDeviceLoss' });
    await flushPorts();
    expect(fake.raw.simulateDeviceLoss).toHaveBeenCalledTimes(1);
    expect(posted).toContainEqual({ type: 'deviceLost', reason: 'simulated', message: 'driver reset' });
  });

  it('an error after hello marks the client dead and notifies onDied once', async () => {
    const { mainPort } = setup();
    const client = await connectRenderWorker(mainPort);
    const died = vi.fn();
    client.onDied(died);
    const pending = client.rpc({ type: 'captureFrame' });
    mainPort.dispatch('error', { message: 'boom' } as unknown as MessageEvent);
    mainPort.dispatch('error', { message: 'again' } as unknown as MessageEvent);
    await expect(pending).rejects.toThrow('boom');
    expect(died).toHaveBeenCalledTimes(1);
    expect(died).toHaveBeenCalledWith('boom');
    await expect(client.rpc({ type: 'captureFrame' })).rejects.toThrow('boom');
  });

  it('closes a VideoFrame that arrives after its RPC timed out (#1395)', async () => {
    const [mainPort, workerPort] = createPortPair();
    workerPort.postMessage({
      type: 'hello',
      caps: { gpu: true, offscreenWebgpu: true, raf: true, videoFrame: true, crossOriginIsolated: false, sharedArrayBuffer: false },
    });
    const client = await connectRenderWorker(mainPort);
    const g = globalThis as { VideoFrame?: unknown };
    const hadVideoFrame = 'VideoFrame' in g;
    class FakeVideoFrame {
      close = vi.fn();
    }
    g.VideoFrame = FakeVideoFrame;
    try {
      let requestId = -1;
      workerPort.addEventListener('message', (event) => {
        requestId = (event.data as { requestId: number }).requestId;
      });
      const grab = client.rpc({ type: 'grabVideoFrame', timestampUs: 0 }, 10);
      await expect(grab).rejects.toThrow('timed out');
      const frame = new FakeVideoFrame();
      workerPort.postMessage({ type: 'rpcResult', requestId, ok: true, value: frame });
      await flushPorts();
      expect(frame.close).toHaveBeenCalledTimes(1);
    } finally {
      if (!hadVideoFrame) delete g.VideoFrame;
    }
  });

  it('rejects the handshake when the worker never says hello', async () => {
    const [mainPort] = createPortPair();
    vi.useFakeTimers();
    const pending = connectRenderWorker(mainPort, 50);
    vi.advanceTimersByTime(60);
    vi.useRealTimers();
    await expect(pending).rejects.toThrow('did not say hello');
  });
});

describe('WorkerWebGPUBackend (main-thread proxy)', () => {
  async function backendWithWorker(probeOk = true) {
    const ctx = setup({ probeOk });
    const backend = new WorkerWebGPUBackend(CONFIG, () => connectRenderWorker(ctx.mainPort as FakePort));
    const canvas = fakeCanvas();
    const ok = await backend.init(canvas);
    return { ...ctx, backend, canvas, ok };
  }

  it('proxies captureOutputFrame to the worker and answers an error once the worker is gone', async () => {
    class FakeOffscreen {}
    vi.stubGlobal('OffscreenCanvas', FakeOffscreen);
    const { backend } = await backendWithWorker();
    await backend.attachOutput('stage-1', new FakeOffscreen() as unknown as OffscreenCanvas, 64, 64, {});
    const r = await backend.captureOutputFrame('stage-1', { width: 4, height: 2 });
    expect(r).toMatchObject({ ok: true, width: 4, height: 2 });
    await backend.destroy();
    expect(await backend.captureOutputFrame('stage-1')).toMatchObject({ ok: false });
    vi.unstubAllGlobals();
  });

  it('relays the stage pacing master and its ticks to the worker, and shows what paces it', async () => {
    resetFramePacerForTests();
    const { backend } = await backendWithWorker();
    await flushPorts();
    expect(backend.getPacingStatus()).toMatchObject({ mode: 'main', master: null }); // the init snapshot carries it
    backend.setPacingMaster('stage-1');
    await flushPorts();
    expect(getFramePacer().status()).toMatchObject({ mode: 'stage', master: 'stage-1' });
    let frames = 0;
    getFramePacer().schedule(() => { frames++; });
    backend.paceTick('stage-1');
    await flushPorts();
    expect(frames).toBe(1);
    backend.setPacingMaster(null);
    await flushPorts();
    expect(getFramePacer().status()).toMatchObject({ mode: 'main', master: null });
    await backend.destroy();
    resetFramePacerForTests();
  });

  it('transfers the canvas, publishes the worker probe and reports itself as worker-backed', async () => {
    const { backend, canvas, ok } = await backendWithWorker();
    expect(ok).toBe(true);
    expect(backend.backendKind).toBe('webgpu');
    expect(backend.renderThread).toBe('worker');
    expect(isCanvasTransferred(canvas)).toBe(true);
    expect(window.webgpuProbe).toMatchObject({ ok: true, renderThread: 'worker' });
    expect(backend.getAdapterSummary()).toBe('fake adapter');
    await backend.destroy();
  });

  it('publishes the failure for the overlay when the worker probe fails', async () => {
    const { ok } = await backendWithWorker(false);
    expect(ok).toBe(false);
    expect(window.webgpuProbe).toMatchObject({ ok: false, lastError: 'no adapter', renderThread: 'worker' });
  });

  it('coalesces many input calls into one frameInput with the latest values', async () => {
    const { backend, fake } = await backendWithWorker();
    await flushPorts();
    fake.calls.length = 0;
    for (let i = 0; i < 20; i++) backend.updateMouse(i / 20, 0.5);
    backend.updateSlotParams({ zoomParam1: 0.9 }, 1);
    backend.updateSlotParams({ zoomParam2: 0.8 }, 1);
    backend.setParam('mouseDown', 1);
    backend.flush();
    await flushPorts();
    const mouseCalls = fake.calls.filter(([n]) => n === 'updateMouse');
    expect(mouseCalls).toEqual([['updateMouse', [19 / 20, 0.5]]]);
    expect(fake.calls.find(([n]) => n === 'setSlotParams')?.[1]).toEqual([1, 0.9, 0.8, 0.5, 0.5]);
    await backend.destroy();
  });

  it('serves synchronous getters from the optimistic shadow and the worker snapshot', async () => {
    const { backend } = await backendWithWorker();
    backend.setSlotShader(2, 'plasma');
    backend.setSlotMode(2, 'parallel');
    expect(backend.getSlotState(2)).toEqual({ shaderId: 'plasma', enabled: true, mode: 'parallel', layer: defaultSlotLayer() });
    backend.setSlotLayer(2, { ...defaultSlotLayer(), output: 'blend', blend: 'screen', opacity: 0.5 });
    expect(backend.getSlotLayer(2)).toMatchObject({ output: 'blend', blend: 'screen', opacity: 0.5 });
    // Deliver a snapshot directly (the host's interval is effectively off here).
    (backend as unknown as { onEvent: (e: RenderEvent) => void }).onEvent({
      type: 'snapshot',
      snapshot: {
        initialized: true, fps: 42, gpuTimings: { parallelTime: 0, chainedTime: 0, totalTime: 3, available: true, timingSource: 'gpu-timestamp' },
        passTimings: [], timing: { source: 'gpu-timestamp', periodNs: 1, profiledPasses: 0, overflow: 0 },
        frameStats: { submitsLastFrame: 1, bindGroupsLastFrame: 0, framesRendered: 5 },
        video: { ingestPath: 'none', framesIngested: 0, droppedFrames: 0, missedFrames: 0, queueDepth: 0 },
        nodeScales: {}, scalableNodes: [{ slot: 0, nodeId: 'tensor', minScale: 0.5, scale: 1 }],
        slots: [], graphReport: null, chores: {} as never, cachedShaderIds: ['warm-one'],
        colorFormat: 'rgba16float', historyLayers: 4, workingSizeCap: 1024,
        resolution: { scale: 1, full: { w: 1, h: 1 }, scaled: { w: 1, h: 1 }, pixelReduction: '0%' },
        gpuErrors: ['oops'],
        liveGpuDevices: 1,
        inputChannel: 'postMessage',
        input: { mouse: [0.5, 0.5], mouseDown: false, audio: [0, 0, 0], slot0: [0.5, 0.5, 0.5, 0.5] },
      },
    });
    expect(backend.getFPS()).toBe(42);
    expect(backend.getGPUTimings().totalTime).toBe(3);
    expect(backend.getFrameStats().submitsLastFrame).toBe(1);
    expect(backend.isShaderCached('warm-one')).toBe(true);
    expect(backend.getColorFormat()).toBe('rgba16float');
    expect(backend.getGpuErrors()).toEqual(['oops']);
    expect(backend.setNodeScale(0, 'tensor', 0.3)).toBe(0.5);
    expect(backend.setNodeScale(0, 'not-scalable', 0.5)).toBe(1);
    await backend.destroy();
  });

  it('gives every proxy a fresh device generation and stamps it on everything it sends', async () => {
    const first = await backendWithWorker();
    const second = await backendWithWorker();
    expect(second.backend.deviceGeneration).toBeGreaterThan(first.backend.deviceGeneration);
    expect(claimDeviceGeneration()).toBeGreaterThan(second.backend.deviceGeneration);

    second.backend.setSlotShader(3, 'plasma');
    second.backend.setRuntimeGraph('graphlab-draft', createWaveTankGraph());
    await flushPorts();
    const sent = (second.mainPort as FakePort).sent as Array<{ type: string; gen?: number; generation?: number }>;
    expect(sent.find((m) => m.type === 'init')).toMatchObject({ generation: second.backend.deviceGeneration });
    for (const m of sent) expect(m.gen).toBe(second.backend.deviceGeneration);
    expect(sent.map((m) => m.type)).toEqual(expect.arrayContaining(['init', 'setSlotShader', 'setRuntimeGraph']));

    // The previous generation's proxy cannot drive the new worker.
    (second.mainPort as FakePort).postMessage({ type: 'setSlotShader', index: 0, id: 'stale', gen: first.backend.deviceGeneration });
    await flushPorts();
    expect(second.fake.calls.filter(([n]) => n === 'setSlotShader')).toEqual([['setSlotShader', [3, 'plasma']]]);
    await first.backend.destroy();
    await second.backend.destroy();
  });

  it('sends startCrossfade to the worker and reports whether it was sent', async () => {
    const { backend, fake } = await backendWithWorker();
    await flushPorts();
    fake.calls.length = 0;
    expect(backend.startCrossfade(2000)).toBe(true);
    expect(backend.startCrossfade(0)).toBe(true); // a hard cut still ends a fade in flight
    expect(backend.startCrossfade(-1)).toBe(false);
    expect(backend.startCrossfade(Number.NaN)).toBe(false);
    await flushPorts();
    expect(fake.calls).toEqual([['startCrossfade', [2000]], ['startCrossfade', [0]]]);
    await backend.destroy();
  });

  it('a lost proxy sends no crossfade', async () => {
    const { backend, fake } = await backendWithWorker();
    await flushPorts();
    fake.lose('driver reset');
    await flushPorts();
    fake.calls.length = 0;
    expect(backend.startCrossfade(2000)).toBe(false);
    await flushPorts();
    expect(fake.calls).toEqual([]);
  });

  it('forwards the generative source and its sliders to the worker renderer', async () => {
    const { backend, fake } = await backendWithWorker();
    fake.calls.length = 0;
    backend.setGenerator('gen-orb');
    backend.setGeneratorParams(0.1, 0.2, 0.3, 0.4);
    expect(backend.getGenerator()).toBe('gen-orb');
    await flushPorts();
    expect(fake.calls).toContainEqual(['setGenerator', ['gen-orb']]);
    expect(fake.calls).toContainEqual(['setGeneratorParams', [0.1, 0.2, 0.3, 0.4]]);
    backend.setGenerator(null);
    await flushPorts();
    expect(fake.calls).toContainEqual(['setGenerator', [null]]);
    expect(backend.getGenerator()).toBeNull();
    await backend.destroy();
  });

  it('forwards runtime graphs to the worker as a setRuntimeGraph command', async () => {
    const { backend } = await backendWithWorker();
    const graph = createWaveTankGraph();
    backend.setRuntimeGraph('graphlab-draft', graph, { stateCount: 16384 });
    await flushPorts();
    expect(getRuntimeGraph('graphlab-draft')).toEqual(graph);
    expect(getRuntimeSimRingRequest('dla-walkers')).toBeUndefined();
    expect(getRuntimeSimRingRequest('wave-step')).toBe(16384);
    backend.setRuntimeGraph('graphlab-draft', null);
    await flushPorts();
    expect(getRuntimeGraph('graphlab-draft')).toBeNull();
    await backend.destroy();
  });

  it('applies setBeatGrid / syncBeatClock to the worker-realm bus', async () => {
    resetModulationRuntime();
    const { mainPort } = setup();
    const client = await connectRenderWorker(mainPort);
    const grid = { version: 1 as const, bpm: 120, firstBeatSec: 0, barStride: 4, phaseOffsetBeats: 0, confidence: 1, source: 'manual' as const };
    client.send({ type: 'setBeatGrid', grid, live: true });
    client.send({ type: 'syncBeatClock', anchor: { mediaTimeSec: 2, wallMs: 0, playbackRate: 1, playing: false } });
    await flushPorts();
    const bus = getModulationRuntime();
    expect(bus.getBeatGrid()).toEqual(grid);
    expect(bus.beatAt(0)).toBeCloseTo(4, 12);
    client.send({ type: 'setBeatGrid', grid: null, live: false });
    await flushPorts();
    expect(bus.beatAt(0)).toBeNull();
    resetModulationRuntime();
  });

  it('forwards the beat grid and media-clock anchors after init and on change', async () => {
    modulationStore.reset();
    const { backend, mainPort } = await backendWithWorker();
    const sent = (mainPort as FakePort).sent as Array<{ type: string; grid?: unknown; live?: boolean; anchor?: unknown }>;
    const beatMsgs = () => sent.filter((m) => m.type === 'setBeatGrid').map(({ grid, live }) => ({ grid, live }));
    const clockMsgs = () => sent.filter((m) => m.type === 'syncBeatClock').map(({ anchor }) => anchor);
    expect(beatMsgs()).toEqual([{ grid: null, live: false }]);
    expect(clockMsgs()).toEqual([null]);
    const grid = { version: 1 as const, bpm: 100, firstBeatSec: 0.2, barStride: 4, phaseOffsetBeats: 0, confidence: 1, source: 'auto' as const };
    modulationStore.setFileGrid(grid);
    modulationStore.setFileIsSource(true);
    const anchor = { mediaTimeSec: 1, wallMs: 5, playbackRate: 1, playing: true };
    modulationStore.syncBeatClock(anchor);
    expect(beatMsgs().slice(1)).toEqual([{ grid, live: false }, { grid, live: true }]);
    expect(clockMsgs().pop()).toEqual(anchor);
    await backend.destroy();
    const before = sent.length;
    modulationStore.setFileGrid(null);
    expect(sent.length).toBe(before);
    modulationStore.reset();
    resetModulationRuntime();
  });

  it('sends the modulation routes after init and on every change, and stops on dispose', async () => {
    modulationStore.reset();
    const { backend, mainPort } = await backendWithWorker();
    const sent = (mainPort as FakePort).sent as Array<{ type: string; routes?: unknown[]; values?: unknown }>;
    expect(sent.filter((m) => m.type === 'setModulation')).toHaveLength(1);
    modulationStore.upsertRoute({
      id: 'x', source: { kind: 'audio', band: 'bass' }, target: { slot: 1, param: 'opacity' }, depth: 1, offset: 0, curve: 'smooth',
    });
    modulationStore.setExternal({ 'key:a': 1 });
    const mods = sent.filter((m) => m.type === 'setModulation');
    expect(mods).toHaveLength(2);
    expect(mods[1]!.routes).toEqual([expect.objectContaining({ id: 'x', min: 0, max: 1 })]);
    expect(sent.find((m) => m.type === 'setModulationExternal')).toMatchObject({ values: { 'key:a': 1 } });
    await backend.destroy();
    const before = sent.length;
    modulationStore.clear();
    expect(sent.length).toBe(before);
    modulationStore.reset();
    resetModulationRuntime();
  });

  it('routes worker errors into the page error handler', async () => {
    const seen: RendererError[] = [];
    setRendererErrorHandler((e) => seen.push(e));
    const { emitError, backend } = await backendWithWorker();
    emitError({ type: 'shader-compile', message: 'bad wgsl', recoverable: true });
    await flushPorts();
    expect(seen).toContainEqual({ type: 'shader-compile', message: 'bad wgsl', recoverable: true });
    await backend.destroy();
  });

  it('rejects a failed image load with an Error that names the URL, not the bare decode() exception', async () => {
    const seen: RendererError[] = [];
    setRendererErrorHandler((e) => seen.push(e));
    const { backend } = await backendWithWorker();
    // What Chromium rejects with for a 403 / non-image body: a DOMException without a stack.
    const decodeError = new DOMException('The source image cannot be decoded.', 'EncodingError');
    vi.stubGlobal('Image', class {
      crossOrigin = '';
      src = '';
      decode = () => Promise.reject(decodeError);
    });
    try {
      const error = await backend.loadImage('https://media.example/a.jpg').then(() => null, (e: unknown) => e);
      expect(error).toBeInstanceOf(Error);
      expect(error).not.toBe(decodeError);
      expect((error as Error).message).toMatch(/https:\/\/media\.example\/a\.jpg.*cannot be decoded/);
      expect((error as Error).stack).toBeTruthy();
      expect((error as Error).cause).toBe(decodeError);
      expect(seen).toContainEqual({ type: 'media-load', message: (error as Error).message, recoverable: true });
    } finally {
      vi.unstubAllGlobals();
      await backend.destroy();
    }
  });

  it('a deviceLost event stops the proxy: initialized=false, one fatal call, no more input sent', async () => {
    const { backend, fake } = await backendWithWorker();
    const fatal = vi.fn();
    backend.setFatalErrorHandler(fatal);
    await flushPorts();
    deliverSnapshot(backend, true);
    expect(backend.initialized).toBe(true);

    fake.lose('unknown');
    await flushPorts();
    expect(backend.initialized).toBe(false);
    expect(fatal).toHaveBeenCalledTimes(1);
    expect(fatal.mock.calls[0]![1]).toMatchObject({ kind: 'device-lost', reason: 'unknown', message: 'driver reset' });
    expect(backend.getLastDeviceLoss()).toMatchObject({ reason: 'unknown' });

    // Stale: a snapshot that claims the old worker still renders cannot revive the proxy.
    deliverSnapshot(backend, true);
    expect(backend.initialized).toBe(false);

    // Input stays on the page; a duplicate deviceLost does not re-notify.
    fake.calls.length = 0;
    backend.updateMouse(0.3, 0.3);
    backend.flush();
    (backend as unknown as { onEvent: (e: RenderEvent) => void }).onEvent({ type: 'deviceLost', reason: 'unknown', message: '' });
    await flushPorts();
    expect(fake.calls).toEqual([]);
    expect(fatal).toHaveBeenCalledTimes(1);
    expect(backend.simulateDeviceLoss()).toBe(false);
    await backend.destroy();
  });

  it('publishes a worker-thread owner in the device registry and clears it on dispose', async () => {
    resetRendererDeviceRegistryForTests();
    const { backend } = await backendWithWorker();
    expect(getRendererDeviceEntry()).toMatchObject({ thread: 'worker', device: null });
    expect(isRendererDeviceLive()).toBe(true);
    await backend.destroy();
    expect(isRendererDeviceLive()).toBe(false);
  });

  it('a worker crash stops the proxy like a loss: registry cleared, one worker-died fatal, compiler gone', async () => {
    resetRendererDeviceRegistryForTests();
    const { backend, mainPort } = await backendWithWorker();
    const fatal = vi.fn();
    backend.setFatalErrorHandler(fatal);
    deliverSnapshot(backend, true);
    expect(getShaderCompileService()).not.toBeNull();
    const generation = getDeviceGeneration();

    const crash = { message: 'Uncaught Error: boom' } as unknown as MessageEvent;
    mainPort.dispatch('error', crash);
    mainPort.dispatch('error', crash);
    expect(backend.initialized).toBe(false);
    expect(fatal).toHaveBeenCalledTimes(1);
    expect(fatal.mock.calls[0]![1]).toMatchObject({ kind: 'worker-died', reason: 'render worker crashed', message: 'Uncaught Error: boom' });
    expect(isRendererDeviceLive()).toBe(false);
    expect(getDeviceGeneration()).toBe(generation + 1);
    expect(getShaderCompileService()).toBeNull();
    expect(backend.getLiveGpuDevices()).toBe(0);
    // Pending and later RPCs fail fast instead of waiting for a dead worker.
    await expect(backend.loadShader('x', 'y')).rejects.toThrow('boom');
    await backend.destroy();
  });

  it('simulateWorkerCrash asks the worker to crash; the snapshot carries its live device count', async () => {
    const { backend, deps } = await backendWithWorker();
    deliverSnapshot(backend, true);
    expect(backend.getLiveGpuDevices()).toBe(1);
    deps.crash = vi.fn();
    expect(backend.simulateWorkerCrash()).toBe(true);
    await flushPorts();
    expect(deps.crash).toHaveBeenCalledWith('simulated render worker crash (test hook)');
    await backend.destroy();
  });

  it('ignores events from a worker after the proxy shut it down', async () => {
    const { backend } = await backendWithWorker();
    const fatal = vi.fn();
    backend.setFatalErrorHandler(fatal);
    const seen: RendererError[] = [];
    setRendererErrorHandler((e) => seen.push(e));
    await backend.destroy();
    const onEvent = (backend as unknown as { onEvent: (e: RenderEvent) => void }).onEvent.bind(backend);
    deliverSnapshot(backend, true);
    onEvent({ type: 'error', error: { type: 'gpu-validation', message: 'late', recoverable: true } });
    onEvent({ type: 'deviceLost', reason: 'unknown', message: 'late' });
    expect(backend.initialized).toBe(false);
    expect(seen).toEqual([]);
    expect(fatal).not.toHaveBeenCalled();
  });

  it('drops shader ids the worker LRU evicted from isShaderCached (regression)', async () => {
    const { backend } = await backendWithWorker();
    expect(await backend.loadShader('ok', 'x')).toBe(true);
    expect(backend.isShaderCached('ok')).toBe(true);
    deliverSnapshot(backend, true, ['ok', 'warm']);
    expect(backend.isShaderCached('warm')).toBe(true);
    // The worker's pipeline cache evicted 'ok' — the next snapshot no longer lists it.
    deliverSnapshot(backend, true, ['warm']);
    expect(backend.isShaderCached('ok')).toBe(false);
    expect(backend.isShaderCached('warm')).toBe(true);
    await backend.destroy();
  });

  it('a late rpcResult from the old worker cannot resolve a request on a new backend', async () => {
    const first = await backendWithWorker();
    await first.backend.destroy();
    const second = await backendWithWorker();
    // The old worker replies late, reusing request ids the new client also uses.
    for (let requestId = 1; requestId <= 4; requestId++) {
      first.workerPort.postMessage({ type: 'rpcResult', requestId, ok: true, value: 'stale' });
    }
    await flushPorts();
    expect(await second.backend.loadShader('ok', 'x')).toBe(true);
    await second.backend.destroy();
  });
});

function deliverSnapshot(backend: WorkerWebGPUBackend, initialized: boolean, cachedShaderIds: string[] = []): void {
  (backend as unknown as { onEvent: (e: RenderEvent) => void }).onEvent({
    type: 'snapshot',
    snapshot: {
      initialized, fps: 30, gpuTimings: { parallelTime: 0, chainedTime: 0, totalTime: 0, available: false, timingSource: 'wall-clock' },
      passTimings: [], timing: { source: 'wall-clock', periodNs: 1, profiledPasses: 0, overflow: 0 },
      frameStats: { submitsLastFrame: 1, bindGroupsLastFrame: 0, framesRendered: 1 },
      video: { ingestPath: 'none', framesIngested: 0, droppedFrames: 0, missedFrames: 0, queueDepth: 0 },
      nodeScales: {}, scalableNodes: [], slots: [], graphReport: null, chores: {} as never, cachedShaderIds,
      colorFormat: 'rgba16float', historyLayers: 4, workingSizeCap: 1024,
      resolution: { scale: 1, full: { w: 1, h: 1 }, scaled: { w: 1, h: 1 }, pixelReduction: '0%' },
      gpuErrors: [], liveGpuDevices: 1, inputChannel: 'postMessage',
      input: { mouse: [0.5, 0.5], mouseDown: false, audio: [0, 0, 0], slot0: [0.5, 0.5, 0.5, 0.5] },
    },
  });
}

describe('shader audio channel (#1948)', () => {
  const fakePort = () => ({ close: vi.fn(), postMessage: vi.fn() }) as unknown as MessagePort;

  beforeEach(() => {
    vi.stubGlobal('MessageChannel', class {
      port1 = fakePort();
      port2 = fakePort();
    });
  });
  afterEach(() => vi.unstubAllGlobals());

  async function boot() {
    const t = setup();
    const backend = new WorkerWebGPUBackend(CONFIG, () => connectRenderWorker(t.mainPort));
    expect(await backend.init(fakeCanvas())).toBe(true);
    return { ...t, backend };
  }

  it('hands the worker one end by transfer and the caller the other', async () => {
    const { backend, fake, mainPort } = await boot();
    const player = backend.openAudioOut(44_100);
    await flushPorts();
    expect(player?.kind).toBe('port');
    const [producer, rate] = (fake.raw.startAudioOut as Mock).mock.calls[0]!;
    expect(rate).toBe(44_100);
    expect(producer.kind).toBe('port');
    expect(producer.port).not.toBe((player as { port: MessagePort }).port);
    const message = mainPort.sent.find((m) => (m as { type?: string }).type === 'startAudioOut') as RenderToWorker & { gen?: number };
    expect(message.gen).toBe(backend.deviceGeneration);
    expect(transferablesOf(message)).toEqual([producer.port]);
    backend.closeAudioOut();
    await flushPorts();
    expect(fake.raw.closeAudioOut).toHaveBeenCalledTimes(1);
  });

  it('closes a port that arrives from a stale generation or after the device was lost', async () => {
    const { backend, fake, host } = await boot();
    const stale = fakePort();
    const channel = (port: MessagePort) => ({ type: 'startAudioOut' as const, channel: { kind: 'port' as const, port }, sampleRate: 48_000 });
    host.handle({ ...channel(stale), gen: backend.deviceGeneration - 1 });
    expect(stale.close).toHaveBeenCalled();
    fake.lose();
    const late = fakePort();
    host.handle({ ...channel(late), gen: backend.deviceGeneration });
    expect(late.close).toHaveBeenCalled();
    expect(fake.raw.startAudioOut).not.toHaveBeenCalled();
    await flushPorts();
    expect(backend.openAudioOut(48_000)).toBeNull();
    expect(backend.getAudioOutStatus()).toBeNull();
  });
});
