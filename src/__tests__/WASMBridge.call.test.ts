/**
 * @jest-environment jsdom
 *
import { vi } from "vitest";
 * Suspending-export ABI (src/wasm/bridge/call.ts) against both Emscripten builds.
 * No GPU: each mock module reproduces how its build's ccall behaves.
 *
 *  - asyncify: exports that reach WaitAny unwind; ccall returns Asyncify.whenDone()
 *    (a Promise) whether or not { async: true } is passed. Other exports are sync.
 *  - jspi:     JSPI_EXPORTS are WebAssembly.promising-wrapped and always return a
 *    Promise; ccall without { async: true } would hand that Promise back as the value.
 */
import compileFlags from '../contracts/wasm_compile_flags.json';
import { allowConsoleErrors } from '../test-utils/consoleErrors';

allowConsoleErrors(/^\[WASM\] (Failed to load script|jspi module instantiation failed)/, /HTMLCanvasElement\.prototype\.getContext/);

type Shape = 'asyncify' | 'jspi';
type Deferred = { resolve: (v: unknown) => void; ident: string; args: unknown[] };

const SUSPENDING = new Set(compileFlags.jspi.jspiExports);

function makeModule(shape: Shape) {
  const deferred: Deferred[] = [];
  const log: string[] = [];
  let autoResolve = true;
  const results: Record<string, unknown> = {
    initWasmRenderer: 1,
    loadShader: 1,
    reloadShader: 1,
    getColorFormat: 0,
  };

  const ccall = vi.fn(
    (ident: string, _ret: string | null, _types: string[], args: unknown[], opts?: { async?: boolean }) => {
      log.push(`call:${ident}`);
      if (!SUSPENDING.has(ident)) return results[ident];
      if (shape === 'jspi' && !opts?.async) {
        throw new Error(`test: JSPI export ${ident} ccalled without { async: true }`);
      }
      return new Promise((resolve) => {
        const done = (v: unknown) => {
          log.push(`done:${ident}`);
          resolve(v);
        };
        if (autoResolve) queueMicrotask(() => done(results[ident]));
        else deferred.push({ resolve: done, ident, args });
      });
    },
  );

  const module = {
    ccall,
    _malloc: vi.fn().mockReturnValue(4096),
    _free: vi.fn((ptr: number) => log.push(`free:${ptr}`)),
    getValue: vi.fn().mockReturnValue(0),
    lengthBytesUTF8: (s: string) => s.length,
    stringToUTF8: vi.fn(),
    HEAPU8: { set: vi.fn() },
    HEAPF32: { set: vi.fn() },
  };
  return {
    module,
    ccall,
    log,
    deferred,
    hold() {
      autoResolve = false;
    },
    release() {
      autoResolve = true;
      deferred.splice(0).forEach((d) => d.resolve(results[d.ident]));
    },
  };
}

async function flush() {
  for (let i = 0; i < 5; i++) await Promise.resolve();
}

describe('ASYNC_EXPORTS contract', () => {
  it('equals wasm_compile_flags.json jspi.jspiExports', async () => {
    const { ASYNC_EXPORTS } = await import('../wasm/bridge/_generated');
    expect([...ASYNC_EXPORTS].sort()).toEqual([...compileFlags.jspi.jspiExports].sort());
  });

  it('artifact file names match the contract graphs', async () => {
    const { WASM_ARTIFACT_JS } = await import('../wasm/bridge/init');
    expect(WASM_ARTIFACT_JS.asyncify).toBe(compileFlags.jsOutputName);
    expect(WASM_ARTIFACT_JS.jspi).toBe(compileFlags.jspi.jsOutputName);
  });
});

describe.each<Shape>(['asyncify', 'jspi'])('bridge over the %s build', (shape) => {
  let mock: ReturnType<typeof makeModule>;
  let bridge: typeof import('../wasm/wasm_bridge');

  beforeEach(() => {
    vi.resetModules();
    mock = makeModule(shape);
    (window as unknown as { PixelocityWASM?: unknown }).PixelocityWASM = vi
      .fn()
      .mockResolvedValue(mock.module);
  });

  async function initBridge() {
    bridge = await import('../wasm/wasm_bridge');
    const canvas = document.createElement('canvas');
    canvas.width = 64;
    canvas.height = 64;
    await expect(bridge.initWasmRenderer(canvas)).resolves.toBe(true);
  }

  afterEach(() => {
    bridge.shutdownWasmRenderer();
    delete (window as unknown as { PixelocityWASM?: unknown }).PixelocityWASM;
  });

  it('a COPY_SRC WebCodecs take starts and stops mid-suspend without waiting on the async export', async () => {
    const g = globalThis as Record<string, unknown>;
    g.VideoEncoder = class {};
    g.VideoFrame = class {};
    vi.spyOn(console, 'warn').mockImplementation(() => {});
    vi.spyOn(console, 'log').mockImplementation(() => {});
    const copySrcCalls: number[] = [];
    Object.assign(mock.module, {
      _getCanvasCopySrcSupported: () => 1,
      _setCanvasCopySrc: (enabled: number) => {
        copySrcCalls.push(enabled);
        mock.log.push(`direct:setCanvasCopySrc:${enabled}`);
        return 1;
      },
    });
    const baseImpl = mock.ccall.getMockImplementation()!;
    mock.ccall.mockImplementation((ident: string, ...rest: unknown[]) =>
      ident === 'isRendererInitialized' ? 1 : (baseImpl as (...a: unknown[]) => unknown)(ident, ...rest),
    );
    try {
      await initBridge();
      expect(bridge.supportsCanvasCopySrc()).toBe(true);

      // Shader compile / resize suspended in WaitAny while the user hits record.
      mock.hold();
      void bridge.loadShader('b', 'code');
      await flush();

      const blob = new Blob(['take'], { type: 'video/webm' });
      const stop = vi.fn().mockResolvedValue(blob);
      const take = bridge.startRecording(document.createElement('canvas'), {
        gpuEncode: vi.fn(async () => {
          // Same shape as startGpuEncodeSession's canvas source.
          expect(bridge.setCanvasCopySrc(true)).toBe(true);
          return { kind: 'canvas' as const, stop: () => stop().finally(() => bridge.setCanvasCopySrc(false)) };
        }),
      });
      await flush();
      // 'call' policy: ran now, not queued behind the suspended loadShader.
      expect(copySrcCalls).toEqual([1]);
      expect(mock.log).toContain('call:setRecording');
      expect(mock.log).not.toContain('done:loadShader');

      bridge.stopRecording();
      await expect(take).resolves.toBe(blob);
      expect(copySrcCalls).toEqual([1, 0]);
      expect(mock.log).not.toContain('done:loadShader');
      mock.release();
      await flush();
    } finally {
      delete g.VideoEncoder;
      delete g.VideoFrame;
    }
  });

  it('shutdown finalizes an active WebCodecs take, even mid-suspend, and setRecording stays sync', async () => {
    const g = globalThis as Record<string, unknown>;
    g.VideoEncoder = class {};
    g.VideoFrame = class {};
    vi.spyOn(console, 'warn').mockImplementation(() => {});
    try {
      await initBridge();
      const blob = new Blob(['partial'], { type: 'video/webm' });
      const stop = vi.fn().mockResolvedValue(blob);
      const take = bridge.startRecording(document.createElement('canvas'), {
        gpuEncode: vi.fn().mockResolvedValue({ stop }),
      });
      await flush();
      expect(mock.log).toContain('call:setRecording');

      // A suspending export is in flight (resize / shader compile) when the
      // renderer is torn down: the take must still settle, not hang.
      mock.hold();
      void bridge.loadShader('b', 'code');
      await flush();
      bridge.shutdownWasmRenderer();
      await expect(take).resolves.toBe(blob);
      expect(stop).toHaveBeenCalledTimes(1);
      mock.release();
      await flush();
    } finally {
      delete g.VideoEncoder;
      delete g.VideoFrame;
    }
  });

  it('ccalls every suspending export with { async: true } and sync exports without', async () => {
    await initBridge();
    await bridge.loadShader('a', 'code');
    await bridge.reloadShader('a', 'code');
    await bridge.resizeCanvas(32, 32);
    await bridge.setColorFormat(1);
    bridge.setInputSource('image');

    const wrongShape = mock.ccall.mock.calls
      .filter(([ident, _ret, _types, _args, opts]: any) => (SUSPENDING.has(ident) ? opts?.async !== true : opts !== undefined))
      .map(([ident]) => ident);
    expect(wrongShape).toEqual([]);
    const called = new Set(mock.ccall.mock.calls.map((c) => c[0] as any));
    for (const exp of SUSPENDING) expect(called.has(exp)).toBe(true);
  });

  it('loadShader resolves the C++ result and frees buffers only after it settles', async () => {
    await initBridge();
    mock.hold();
    const p = bridge.loadShader('shader-x', 'wgsl');
    await flush();
    expect(mock.module._free).not.toHaveBeenCalled();
    mock.release();
    await expect(p).resolves.toBe(true);
    expect(mock.module._free).toHaveBeenCalledTimes(2);
    const doneAt = mock.log.indexOf('done:loadShader');
    expect(mock.log.findIndex((l) => l.startsWith('free:'))).toBeGreaterThan(doneAt);
  });

  it('serializes overlapping suspending calls', async () => {
    await initBridge();
    mock.hold();
    const a = bridge.resizeCanvas(32, 32);
    const b = bridge.resizeCanvas(48, 48);
    await flush();
    expect(mock.ccall.mock.calls.filter((c) => c[0] as any === 'resizeCanvas')).toHaveLength(1);
    mock.release();
    await flush();
    mock.release();
    await Promise.all([a, b]);
    const order = mock.log.filter((l) => l.endsWith(':resizeCanvas'));
    expect(order).toEqual(['call:resizeCanvas', 'done:resizeCanvas', 'call:resizeCanvas', 'done:resizeCanvas']);
  });

  it('drops frames and per-frame uploads while suspended, defers image upload', async () => {
    await initBridge();
    mock.hold();
    const p = bridge.resizeCanvas(32, 32);
    await flush();
    mock.ccall.mockClear();

    bridge.updateUniforms({ time: 1 });
    bridge.uploadVideoFrame(new Uint8Array(16), 2, 2);
    bridge.updateDepthMap(new Float32Array(4), 2, 2);
    bridge.uploadImageData(new Uint8Array(16), 2, 2);
    const idents = mock.ccall.mock.calls.map((c) => c[0] as any);
    expect(idents).not.toContain('updateUniforms');
    expect(idents).not.toContain('uploadVideoFrame');
    expect(idents).not.toContain('updateDepthMap');
    expect(idents).not.toContain('loadImageData');

    mock.release();
    await p;
    expect(mock.ccall.mock.calls.map((c) => c[0] as any)).toContain('loadImageData');

    mock.ccall.mockClear();
    bridge.updateUniforms({ time: 2 });
    expect(mock.ccall.mock.calls.map((c) => c[0] as any)).toContain('updateUniforms');
  });

  it('a rejected suspending call does not wedge the queue', async () => {
    await initBridge();
    mock.ccall.mockImplementationOnce(() => Promise.reject(new Error('trap')));
    await expect(bridge.resizeCanvas(8, 8)).rejects.toThrow('trap');
    await expect(bridge.loadShader('after', 'code')).resolves.toBe(true);
    mock.ccall.mockClear();
    bridge.updateUniforms({ time: 3 });
    expect(mock.ccall.mock.calls.map((c) => c[0] as any)).toContain('updateUniforms');
  });
});

describe('artifact selection', () => {
  const wa = globalThis.WebAssembly as unknown as Record<string, unknown>;
  const saved = { Suspending: wa.Suspending, promising: wa.promising };

  afterEach(() => {
    wa.Suspending = saved.Suspending;
    wa.promising = saved.promising;
    delete (window as unknown as { PixelocityWASM?: unknown }).PixelocityWASM;
    vi.restoreAllMocks();
  });

  function setJspi(on: boolean) {
    wa.Suspending = on ? function Suspending() {} : undefined;
    wa.promising = on ? () => undefined : undefined;
  }

  it('orders JSPI first only when WebAssembly.Suspending + promising exist', async () => {
    vi.resetModules();
    const { wasmArtifactOrder } = await import('../wasm/bridge/init');
    setJspi(true);
    expect(wasmArtifactOrder()).toEqual(['jspi', 'asyncify']);
    setJspi(false);
    expect(wasmArtifactOrder()).toEqual(['asyncify']);
  });

  /** Fake <script> loading: per file name, fail to load or register a factory. */
  function fakeScripts(behaviour: Record<string, 'error' | (() => Promise<unknown>)>) {
    const loaded: string[] = [];
    vi.spyOn(document.head, 'appendChild').mockImplementation(<T extends Node>(node: T): T => {
      const script = node as unknown as HTMLScriptElement;
      const name = script.src.split('/').pop() as string;
      loaded.push(name);
      queueMicrotask(() => {
        const b = behaviour[name];
        if (b === 'error' || !b) {
          script.onerror?.(new Event('error'));
        } else {
          (window as unknown as { PixelocityWASM?: unknown }).PixelocityWASM = b;
          script.onload?.(new Event('load'));
        }
      });
      return node;
    });
    return loaded;
  }

  it.each([
    ['JSPI glue 404s', 'error' as const],
    ['JSPI instantiation rejects', () => Promise.reject(new Error('no JSPI'))],
  ])('falls back to ASYNCIFY when %s', async (_label, jspiBehaviour) => {
    vi.resetModules();
    setJspi(true);
    const asyncify = makeModule('asyncify');
    const loaded = fakeScripts({
      'pixelocity_wasm_jspi.js': jspiBehaviour,
      'pixelocity_wasm.js': () => Promise.resolve(asyncify.module),
    });
    const bridge = await import('../wasm/wasm_bridge');
    const canvas = document.createElement('canvas');
    await expect(bridge.initWasmRenderer(canvas)).resolves.toBe(true);
    expect(loaded).toEqual(['pixelocity_wasm_jspi.js', 'pixelocity_wasm.js']);
    expect(bridge.getDiagnostics().wasmArtifact).toBe('asyncify');
    bridge.shutdownWasmRenderer();
  });

  it('loads only the ASYNCIFY build when JSPI is absent', async () => {
    vi.resetModules();
    setJspi(false);
    const asyncify = makeModule('asyncify');
    const loaded = fakeScripts({ 'pixelocity_wasm.js': () => Promise.resolve(asyncify.module) });
    const bridge = await import('../wasm/wasm_bridge');
    await expect(bridge.initWasmRenderer(document.createElement('canvas'))).resolves.toBe(true);
    expect(loaded).toEqual(['pixelocity_wasm.js']);
    bridge.shutdownWasmRenderer();
  });

  it('uses the JSPI build when available', async () => {
    vi.resetModules();
    setJspi(true);
    const jspi = makeModule('jspi');
    const loaded = fakeScripts({ 'pixelocity_wasm_jspi.js': () => Promise.resolve(jspi.module) });
    const bridge = await import('../wasm/wasm_bridge');
    await expect(bridge.initWasmRenderer(document.createElement('canvas'))).resolves.toBe(true);
    expect(loaded).toEqual(['pixelocity_wasm_jspi.js']);
    expect(bridge.getDiagnostics().wasmArtifact).toBe('jspi');
    bridge.shutdownWasmRenderer();
  });

  it('reports failure when no build loads', async () => {
    vi.resetModules();
    setJspi(true);
    fakeScripts({});
    const bridge = await import('../wasm/wasm_bridge');
    await expect(bridge.initWasmRenderer(document.createElement('canvas'))).resolves.toBe(false);
    expect(bridge.getDiagnostics().lastLoadError).toMatch(/pixelocity_wasm\.js/);
  });
});
