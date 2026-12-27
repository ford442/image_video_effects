import type { AudioOutSink } from '../../renderer/audioChannel/channel';

const RATES = { next: 48_000 };
const contexts: FakeContext[] = [];

class FakeNode {
  gain = { value: 1, setTargetAtTime: vi.fn() };
  threshold = { value: 0 };
  knee = { value: 0 };
  ratio = { value: 0 };
  attack = { value: 0 };
  release = { value: 0 };
  fftSize = 0;
  outputs: unknown[] = [];
  connect(to: unknown) { this.outputs.push(to); }
  disconnect() { this.outputs = []; }
  getFloatTimeDomainData(data: Float32Array) { data.fill(-0.25); }
}

class FakeContext extends EventTarget {
  state: AudioContextState = 'suspended';
  sampleRate = RATES.next;
  currentTime = 0;
  destination = new FakeNode();
  /** resume() does nothing, as when the output device is gone. */
  stuck = false;
  audioModule = vi.fn(async (_url: string) => undefined as void);
  get audioWorklet() { return { addModule: this.audioModule }; }
  constructor() { super(); contexts.push(this); }
  createGain() { return new FakeNode(); }
  createDynamicsCompressor() { return new FakeNode(); }
  createChannelSplitter() { return new FakeNode(); }
  createAnalyser() { return new FakeNode(); }
  change(state: AudioContextState) {
    if (state === this.state) return;
    this.state = state;
    this.dispatchEvent(new Event('statechange'));
  }
  async resume() { if (!this.stuck) this.change('running'); }
  async suspend() { this.change('suspended'); }
  async close() { this.change('closed'); }
}

const worklets: FakeWorkletNode[] = [];
class FakeWorkletNode extends FakeNode {
  onprocessorerror: (() => void) | null = null;
  sent: Array<{ type: string }> = [];
  port = {
    onmessage: null as ((e: unknown) => void) | null,
    postMessage: (m: { type: string }) => {
      this.sent.push(m);
      if (m.type === 'stop') this.port.onmessage?.({ data: 'stopped' });
    },
  };
  constructor(readonly context: FakeContext) { super(); worklets.push(this); }
}

async function setup() {
  // The shared context is module state: a fresh module per test.
  vi.resetModules();
  const mod = await import('./shaderSoundPlayer');
  const sinks: Array<AudioOutSink | null> = [];
  const states: string[] = [];
  const messages: string[] = [];
  const player = new mod.ShaderSoundPlayer({
    setSink: (s) => sinks.push(s),
    onStatus: (s) => {
      states.push(s.state);
      if ('message' in s) messages.push(s.message);
    },
  });
  return { ...mod, player, sinks, states, messages };
}

const devices = new EventTarget();

beforeEach(() => {
  contexts.length = 0;
  worklets.length = 0;
  RATES.next = 48_000;
  vi.stubGlobal('AudioContext', FakeContext);
  vi.stubGlobal('AudioWorkletNode', FakeWorkletNode);
  Object.defineProperty(navigator, 'mediaDevices', { value: devices, configurable: true });
});
afterEach(() => {
  vi.useRealTimers();
  vi.unstubAllGlobals();
});

describe('ShaderSoundPlayer', () => {
  test('creates no context until it is switched on, and reports the real sample rate', async () => {
    RATES.next = 44_100;
    const { player, sinks, states } = await setup();
    player.setVolume(0.5);
    player.reattach();
    expect(contexts).toHaveLength(0);
    expect(sinks).toEqual([]);

    await player.setOn(true);
    expect(contexts).toHaveLength(1);
    expect(sinks).toHaveLength(1);
    expect(sinks[0]?.sampleRate).toBe(44_100);
    expect(states).toEqual(['starting', 'on']);

    // worklet → volume → limiter → trim → destination, and worklet → audio bus at full level
    const node = worklets[0]!;
    const busGain = (node.outputs[0] as FakeNode).outputs[0] as FakeNode;
    expect(busGain.gain.value).toBe(1);
    const volume = node.outputs[1] as FakeNode;
    expect(volume.gain.value).toBe(0.25);
    const limiter = volume.outputs[0] as FakeNode;
    expect(limiter.ratio.value).toBe(20);
    expect((limiter.outputs[0] as FakeNode).outputs[0]).toBe(contexts[0]!.destination);
    expect(player.readLevel()).toBe(0.25);

    sinks[0]!.connect({ kind: 'sab', buffer: new SharedArrayBuffer(8) });
    expect(node.sent.map((m) => m.type)).toEqual(['connect']);
  });

  test('off fades the worklet out before it lets go of the stream', async () => {
    const { player, sinks, states } = await setup();
    await player.setOn(true);
    const node = worklets[0]!;
    const tap = node.outputs[0] as FakeNode;
    const off = player.setOn(false);
    await vi.waitFor(() => expect(node.sent.map((m) => m.type)).toEqual(['stop']), { interval: 1 });
    expect(sinks).toHaveLength(1);
    expect(node.outputs).not.toEqual([]);
    await off;
    expect(sinks[1]).toBeNull();
    expect(node.outputs).toEqual([]);
    expect(tap.outputs).toEqual([]);
    expect(states.at(-1)).toBe('off');
    expect(contexts[0]!.state).toBe('suspended'); // nothing else uses the audio device
    expect(player.readLevel()).toBe(0);

    // Next time: the same context, a new node.
    await player.setOn(true);
    expect(contexts).toHaveLength(1);
    expect(contexts[0]!.audioModule).toHaveBeenCalledTimes(1);
    expect(worklets).toHaveLength(2);
  });

  test('the last click wins', async () => {
    const { player, sinks, states } = await setup();
    void player.setOn(true);
    void player.setOn(false);
    await player.setOn(true);
    expect(states.at(-1)).toBe('on');
    void player.setOn(false);
    void player.setOn(true);
    await player.setOn(false);
    expect(states.at(-1)).toBe('off');
    expect(sinks.at(-1) ?? null).toBeNull();
  });

  test('a suspended context shows as paused and carries on with the same stream', async () => {
    const { player, sinks, states } = await setup();
    await player.setOn(true);
    const context = contexts[0]!;
    context.stuck = true;
    context.change('suspended');
    expect(states.at(-1)).toBe('paused');
    context.stuck = false;
    window.dispatchEvent(new Event('pointerdown'));
    expect(states.at(-1)).toBe('on');
    expect(sinks).toHaveLength(1);
    // Switched off, it leaves the context alone.
    await player.setOn(false);
    context.change('suspended');
    window.dispatchEvent(new Event('pointerdown'));
    expect(context.state).toBe('suspended');
  });

  test('a device that changes the sample rate restarts the stream at the new one', async () => {
    const { player, sinks } = await setup();
    await player.setOn(true);
    contexts[0]!.sampleRate = 44_100;
    devices.dispatchEvent(new Event('devicechange'));
    await vi.waitFor(() => expect(sinks.map((s) => s?.sampleRate)).toEqual([48_000, undefined, 44_100]));
    expect(contexts).toHaveLength(1);
  });

  test('a context that no longer resumes after a device change is replaced', async () => {
    const { player, sinks, states } = await setup();
    await player.setOn(true);
    vi.useFakeTimers();
    contexts[0]!.stuck = true;
    contexts[0]!.change('suspended');
    RATES.next = 44_100;
    devices.dispatchEvent(new Event('devicechange'));
    await vi.advanceTimersByTimeAsync(5000);
    expect(contexts).toHaveLength(2);
    expect(contexts[0]!.state).toBe('closed');
    // The new context waits for a click, like any other.
    window.dispatchEvent(new Event('pointerdown'));
    await vi.advanceTimersByTimeAsync(5000);
    expect(states.at(-1)).toBe('on');
    expect(sinks.at(-1)?.sampleRate).toBe(44_100);
    expect(worklets).toHaveLength(2);
  });

  test('says so when AudioWorklet is missing, and makes no context', async () => {
    vi.stubGlobal('AudioWorkletNode', undefined);
    const { player, messages, states, sinks, shaderSoundSupported, UNSUPPORTED_MESSAGE } = await setup();
    expect(shaderSoundSupported()).toBe(false);
    await player.setOn(true);
    expect(states).toEqual(['failed']);
    expect(messages).toEqual([UNSUPPORTED_MESSAGE]);
    expect(contexts).toHaveLength(0);
    expect(sinks).toEqual([]);
  });

  test('a worklet that failed to load can be tried again', async () => {
    const error = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    const { player, states } = await setup();
    const { acquireSharedAudioContext } = await import('../audioGraph');
    const context = acquireSharedAudioContext() as unknown as FakeContext;
    context.audioModule.mockRejectedValueOnce(new Error('404'));
    await player.setOn(true);
    expect(states.at(-1)).toBe('failed');
    expect(error).toHaveBeenCalled();
    await player.setOn(true);
    expect(states.at(-1)).toBe('on');
  });

  test('the limiter trim undoes the compressor make-up gain', async () => {
    const { LIMITER_TRIM } = await setup();
    // threshold -3 dB, ratio 20: 0 dBFS in is -2.85 dB out, made up by 0.6 of that.
    expect(20 * Math.log10(LIMITER_TRIM)).toBeCloseTo(-1.71, 5);
  });
});
