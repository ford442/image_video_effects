import type * as Bus from './audioGraph';

const contexts: FakeContext[] = [];

class FakeNode {
  gain = { value: 1 };
  frequency = { value: 0 };
  Q = { value: 0 };
  type = '';
  fftSize = 2048;
  smoothingTimeConstant = 0.8;
  outputs = new Set<FakeNode>();
  constructor(readonly kind: string, readonly context: FakeContext) {}
  connect(to: FakeNode) {
    if (to.context !== this.context) throw new Error('nodes of different contexts');
    this.outputs.add(to);
  }
  disconnect(to?: FakeNode) {
    if (to) this.outputs.delete(to);
    else this.outputs.clear();
  }
  getByteFrequencyData(data: Uint8Array) { data.fill(200); }
  /** The kinds of node this one reaches, sorted. */
  reaches(): string[] {
    const seen = new Set<FakeNode>();
    const walk = (n: FakeNode) => n.outputs.forEach((o) => { if (!seen.has(o)) { seen.add(o); walk(o); } });
    walk(this);
    return [...seen].map((n) => n.kind).filter((k) => k !== 'gain').sort();
  }
}

const routedElements = new WeakSet<object>();

class FakeContext {
  state: AudioContextState = 'running';
  destination = new FakeNode('speakers', this);
  made: FakeNode[] = [];
  /** resume() waits for release(). */
  release: (() => void) | null = null;
  constructor() { contexts.push(this); }
  private make(kind: string) {
    const node = new FakeNode(kind, this);
    this.made.push(node);
    return node;
  }
  createGain() { return this.make('gain'); }
  createAnalyser() { return this.make('analyser'); }
  createBiquadFilter() { return this.make('lowpass'); }
  createMediaStreamSource() { return this.make('mic'); }
  createMediaElementSource(el: object) {
    if (routedElements.has(el)) throw new DOMException('already routed', 'InvalidStateError');
    routedElements.add(el);
    return this.make('media');
  }
  find(kind: string) { return this.made.filter((n) => n.kind === kind); }
  resume = vi.fn(() => new Promise<void>((resolve) => {
    const run = () => { this.state = 'running'; resolve(); };
    if (this.release) this.release = run;
    else run();
  }));
  suspend = vi.fn(async () => { this.state = 'suspended'; });
  close = vi.fn(async () => { this.state = 'closed'; });
}

const tracks: Array<{ stop: ReturnType<typeof vi.fn> }> = [];
const getUserMedia = vi.fn();

let bus: typeof Bus;
beforeEach(async () => {
  contexts.length = 0;
  tracks.length = 0;
  getUserMedia.mockReset().mockImplementation(async () => {
    const track = { stop: vi.fn() };
    tracks.push(track);
    return { getTracks: () => [track] };
  });
  vi.stubGlobal('AudioContext', FakeContext);
  Object.defineProperty(navigator, 'mediaDevices', { configurable: true, value: { getUserMedia } });
  vi.resetModules();
  bus = await import('./audioGraph');
});
afterEach(() => vi.unstubAllGlobals());

const ctx = () => contexts[0]!;
const shaderNode = (context = ctx()) => context.createGain() as unknown as AudioNode & FakeNode;

describe('audio bus', () => {
  test('the two kinds of tap keep their own settings, on one context', async () => {
    const spectrum = bus.openAudioTap('spectrum');
    const beat = bus.openAudioTap('beat');
    expect(contexts).toHaveLength(1);
    const [a, b] = ctx().find('analyser');
    expect(a).toMatchObject({ fftSize: 256, smoothingTimeConstant: 0.8 });
    expect(b).toMatchObject({ fftSize: 1024, smoothingTimeConstant: 0.6 });
    expect(spectrum.frequencyBinCount).toBe(128);
    expect(beat.frequencyBinCount).toBe(512);

    await Promise.all([spectrum.setSources(['mic']), beat.setSources(['mic'])]);
    // Only the beat tap goes through the low-pass.
    expect(ctx().find('lowpass')).toHaveLength(1);
    expect(ctx().find('lowpass')[0]).toMatchObject({ type: 'lowpass', frequency: { value: 120 }, Q: { value: 0.707 } });
    expect(ctx().find('mic')[0]!.reaches()).toEqual(['analyser', 'analyser', 'lowpass']);
    expect([...ctx().find('mic')[0]!.outputs][0]!.outputs.has(a!)).toBe(true);
  });

  test('shader sound reaches the taps that listen to it, and never asks for the microphone', async () => {
    const tap = bus.openAudioTap('spectrum');
    await tap.setSources(['shader']);
    const node = shaderNode();
    bus.setShaderAudioInput(node);
    expect(node.reaches()).toEqual(['analyser']);
    await tap.setSources([]);
    expect(node.reaches()).toEqual([]);
    await tap.setSources(['shader']);
    expect(node.reaches()).toEqual(['analyser']);
    bus.setShaderAudioInput(null);
    expect(node.reaches()).toEqual([]);
    expect(getUserMedia).not.toHaveBeenCalled();
  });

  test('a recording gets the shader sound ahead of its gain, through a restart of the player', () => {
    bus.setSourceGain('shader', 3);
    const first = shaderNode(bus.acquireSharedAudioContext() as unknown as FakeContext);
    bus.setShaderAudioInput(first);
    const listener = shaderNode();
    const stop = bus.listenToShaderAudio(listener);
    expect(first.outputs.has(listener)).toBe(true);
    bus.setShaderAudioInput(null);
    expect(first.outputs.size).toBe(0);
    const second = shaderNode();
    bus.setShaderAudioInput(second);
    expect(second.outputs.has(listener)).toBe(true);
    stop();
    expect(second.outputs.has(listener)).toBe(false);
    expect(second.outputs.size).toBe(1); // the bus itself
  });

  test('each source has its own gain, before or after it is connected', async () => {
    bus.setSourceGain('shader', 2);
    const tap = bus.openAudioTap('spectrum');
    await tap.setSources(['shader', 'mic']);
    const node = shaderNode();
    bus.setShaderAudioInput(node);
    const gainAfter = (n: FakeNode) => [...n.outputs][0]!.gain.value;
    expect(gainAfter(node)).toBe(2);
    expect(gainAfter(ctx().find('mic')[0]!)).toBe(1);
    bus.setSourceGain('mic', 0.5);
    expect(gainAfter(ctx().find('mic')[0]!)).toBe(0.5);
  });

  test('the microphone is open exactly while a tap listens to it, once for all taps', async () => {
    const a = bus.openAudioTap('spectrum');
    const b = bus.openAudioTap('beat');
    await Promise.all([a.setSources(['mic']), b.setSources(['mic'])]);
    expect(getUserMedia).toHaveBeenCalledTimes(1);
    a.close();
    expect(tracks[0]!.stop).not.toHaveBeenCalled();
    await b.setSources(['shader']);
    expect(tracks[0]!.stop).toHaveBeenCalledTimes(1);
    expect(ctx().find('mic')[0]!.outputs.size).toBe(0);
    await b.setSources(['mic']);
    expect(getUserMedia).toHaveBeenCalledTimes(2);
    b.close();
    expect(tracks[1]!.stop).toHaveBeenCalledTimes(1);
  });

  test('a microphone granted after its tap closed is stopped again', async () => {
    const tap = bus.openAudioTap('beat');
    const ready = tap.setSources(['mic']);
    tap.close();
    await ready;
    expect(tracks).toHaveLength(1);
    expect(tracks[0]!.stop).toHaveBeenCalled();
  });

  test.each([
    ['refused', () => getUserMedia.mockRejectedValueOnce(new DOMException('no', 'NotAllowedError'))],
    ['missing', () => Object.defineProperty(navigator, 'mediaDevices', { configurable: true, value: undefined })],
  ])('a %s microphone rejects, leaves the other sources connected and can be tried again', async (_name, breakIt) => {
    breakIt();
    const tap = bus.openAudioTap('spectrum');
    const node = shaderNode();
    bus.setShaderAudioInput(node);
    await expect(tap.setSources(['shader', 'mic'])).rejects.toMatchObject({ name: 'BusSourceError', source: 'mic' });
    expect(node.reaches()).toEqual(['analyser']);
    Object.defineProperty(navigator, 'mediaDevices', { configurable: true, value: { getUserMedia } });
    await tap.setSources(['shader']);
    await tap.setSources(['shader', 'mic']);
    expect(ctx().find('mic')[0]!.reaches()).toEqual(['analyser']);
  });

  test('lets the audio device go with the last tap, unless shader sound uses it', async () => {
    bus.openAudioTap('spectrum').close();
    expect(ctx().state).toBe('suspended');
    const tap = bus.openAudioTap('spectrum');
    expect(ctx().state).toBe('running');
    bus.setShaderAudioInput(shaderNode());
    tap.close();
    expect(ctx().state).toBe('running');
    expect(contexts).toHaveLength(1);
  });

  test('lets it go when shader sound stops last, but not under a recording', () => {
    bus.setShaderAudioInput(shaderNode(bus.acquireSharedAudioContext() as unknown as FakeContext));
    const stopRecording = bus.listenToShaderAudio(shaderNode());
    bus.setShaderAudioInput(null);
    bus.releaseIdleAudioContext();
    expect(ctx().state).toBe('running');
    stopRecording();
    expect(ctx().state).toBe('suspended');
    ctx().state = 'running';
    bus.setShaderAudioInput(shaderNode());
    bus.setShaderAudioInput(null);
    bus.releaseIdleAudioContext();
    expect(ctx().state).toBe('suspended');
  });

  test('a context the browser suspended resumes with the next gesture while something listens', () => {
    const tap = bus.openAudioTap('spectrum');
    ctx().state = 'suspended';
    window.dispatchEvent(new Event('pointerdown'));
    expect(ctx().state).toBe('running');
    tap.close();
    window.dispatchEvent(new Event('pointerdown'));
    expect(ctx().state).toBe('suspended');
  });

  test('open taps, with their microphone, move to the context that replaces a dead one', async () => {
    const tap = bus.openAudioTap('spectrum');
    await tap.setSources(['shader', 'mic']);
    bus.setShaderAudioInput(shaderNode());
    expect(bus.discardSharedAudioContext()).toBe(true);
    expect(contexts).toHaveLength(2);
    expect(contexts[0]!.state).toBe('closed');
    expect(contexts[1]!.find('mic')[0]!.reaches()).toEqual(['analyser']);
    expect(getUserMedia).toHaveBeenCalledTimes(1);
    const node = shaderNode(contexts[1]);
    bus.setShaderAudioInput(node);
    expect(node.reaches()).toEqual(['analyser']);
    const data = new Uint8Array(4);
    tap.getByteFrequencyData(data);
    expect([...data]).toEqual([200, 200, 200, 200]);
  });
});

describe('source video', () => {
  const video = () => {
    const el = document.createElement('video');
    el.muted = true;
    return el;
  };

  test('is left alone until something listens to it', () => {
    const el = video();
    bus.attachMediaElement(el);
    bus.setMediaMuted(false);
    expect(el.muted).toBe(false);
    expect(contexts).toHaveLength(0);
    expect(bus.getRoutedMediaElement()).toBeNull();
  });

  test('routed, it still plays on the speakers, and stays routed when nobody listens', async () => {
    const el = video();
    bus.attachMediaElement(el);
    bus.setMediaMuted(false);
    const tap = bus.openAudioTap('spectrum');
    await tap.setSources(['media']);
    const source = ctx().find('media')[0]!;
    expect(source.reaches()).toEqual(['analyser', 'speakers']);
    expect(bus.getRoutedMediaElement()?.element).toBe(el);
    tap.close();
    expect(source.reaches()).toEqual(['speakers']);
    // Neither may stop the playback.
    expect(ctx().state).toBe('running');
    expect(bus.discardSharedAudioContext()).toBe(false);
    // A second createMediaElementSource would throw.
    await bus.openAudioTap('beat').setSources(['media']);
    expect(source.reaches()).toEqual(['analyser', 'lowpass', 'speakers']);
  });

  test('muted, it is silent on the speakers and still drives the visuals', async () => {
    const el = video();
    bus.attachMediaElement(el);
    bus.setMediaMuted(true);
    await bus.openAudioTap('spectrum').setSources(['media']);
    const speakers = [...ctx().find('media')[0]!.outputs].find((n) => n.outputs.has(ctx().destination))!;
    expect(el.muted).toBe(false);
    expect(speakers.gain.value).toBe(0);
    bus.setMediaMuted(false);
    expect(speakers.gain.value).toBe(1);
  });

  test('is not routed into a context that does not run: that would stop the playback', async () => {
    const el = video();
    bus.attachMediaElement(el);
    ctxSuspended();
    const ready = bus.openAudioTap('spectrum').setSources(['media']);
    await Promise.resolve();
    expect(bus.getRoutedMediaElement()).toBeNull();
    ctx().release?.();
    await ready;
    expect(bus.getRoutedMediaElement()?.element).toBe(el);
  });

  function ctxSuspended() {
    const context = bus.acquireSharedAudioContext() as unknown as FakeContext;
    context.state = 'suspended';
    context.release = () => undefined;
  }

  test('an element that mounts again is connected again; a new one takes over', async () => {
    const tap = bus.openAudioTap('spectrum');
    await tap.setSources(['media']); // none on the page yet
    const first = video();
    const detach = bus.attachMediaElement(first);
    await vi.waitFor(() => expect(bus.getRoutedMediaElement()?.element).toBe(first));
    const source = ctx().find('media')[0]!;
    detach();
    expect(source.reaches()).toEqual([]);
    bus.attachMediaElement(first)();
    expect(ctx().find('media')).toHaveLength(1);
    const second = video();
    bus.attachMediaElement(second);
    await vi.waitFor(() => expect(bus.getRoutedMediaElement()?.element).toBe(second));
    expect(source.reaches()).toEqual([]);
  });
});
