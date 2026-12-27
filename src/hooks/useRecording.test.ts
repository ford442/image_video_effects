import { act, renderHook } from '@testing-library/react';
import { useRecording } from './useRecording';

const stop = vi.fn(async () => new Blob(['x'], { type: 'video/webm' }));
const startSoundRecorder = vi.hoisted(() => vi.fn());
vi.mock('../recording/liveSound', () => ({ startSoundRecorder, openSoundCapture: vi.fn() }));

const mediaRecorders: MediaStream[] = [];
beforeEach(() => {
  vi.useFakeTimers();
  mediaRecorders.length = 0;
  startSoundRecorder.mockReset().mockReturnValue({ stop });
  vi.stubGlobal('MediaRecorder', class {
    static isTypeSupported = () => true;
    state = 'recording';
    constructor(stream: MediaStream) { mediaRecorders.push(stream); }
    start() {}
    stop() { this.state = 'inactive'; }
  });
});
afterEach(() => {
  vi.useRealTimers();
  vi.unstubAllGlobals();
});

function setup(shaderSoundLive: boolean) {
  const stream = {} as MediaStream;
  const canvas = { captureStream: vi.fn(() => stream) } as unknown as HTMLCanvasElement;
  const manager = { usesInternalRecording: () => false, setRecording: vi.fn() };
  const hook = renderHook(() => useRecording({
    rendererRef: { current: manager as never },
    webgpuCanvasRef: { current: canvas },
    openRecordingShareModal: vi.fn(),
    setStatus: vi.fn(),
    shaderSoundLive,
  }));
  return { hook, stream, canvas };
}

describe('useRecording with shader sound (#1952)', () => {
  it('records as before when no shader sound plays, or it is left out', async () => {
    const silent = setup(false);
    await act(() => silent.hook.result.current.startRecording());
    const optedOut = setup(true);
    act(() => optedOut.hook.result.current.setIncludeSound(false));
    await act(() => optedOut.hook.result.current.startRecording());
    expect(mediaRecorders).toEqual([silent.stream, optedOut.stream]); // the canvas's own stream
    expect(startSoundRecorder).not.toHaveBeenCalled();
  });

  it('records with sound while it plays', async () => {
    const { hook, canvas } = setup(true);
    await act(() => hook.result.current.startRecording());
    expect(startSoundRecorder).toHaveBeenCalledWith(canvas, 60, 8_000_000);
    expect(mediaRecorders).toEqual([]);
    expect(hook.result.current.isRecording).toBe(true);
    act(() => hook.result.current.stopRecording());
    expect(stop).toHaveBeenCalledTimes(1);
    expect(hook.result.current.isRecording).toBe(false);
  });
});
