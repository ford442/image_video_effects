import { RETRY_MS, WakeLockController, type WakeLockState } from './wakeLock';
import { setUnloadGuard } from './unloadGuard';
import { parseShowModeSettings, wantsUnloadGuard, wantsWakeLock } from './showModeStore';

class FakeSentinel extends EventTarget {
  released = false;
  release = vi.fn(async () => {
    if (this.released) return;
    this.released = true;
    this.dispatchEvent(new Event('release'));
  });
}

const flush = async () => { for (let i = 0; i < 5; i++) await Promise.resolve(); };

describe('WakeLockController', () => {
  let sentinels: FakeSentinel[];
  let request: ReturnType<typeof vi.fn>;
  let visibility: DocumentVisibilityState;
  let states: WakeLockState[];
  let lock: WakeLockController;

  const show = (next: DocumentVisibilityState) => {
    visibility = next;
    document.dispatchEvent(new Event('visibilitychange'));
  };

  beforeEach(() => {
    vi.useFakeTimers();
    sentinels = [];
    states = [];
    visibility = 'visible';
    request = vi.fn(async () => {
      const s = new FakeSentinel();
      sentinels.push(s);
      return s;
    });
    Object.defineProperty(navigator, 'wakeLock', { configurable: true, value: { request } });
    Object.defineProperty(document, 'visibilityState', { configurable: true, get: () => visibility });
    lock = new WakeLockController(window, (s) => states.push(s));
  });

  afterEach(() => {
    lock.dispose();
    vi.useRealTimers();
    delete (navigator as { wakeLock?: unknown }).wakeLock;
    delete (document as { visibilityState?: unknown }).visibilityState;
  });

  it('acquires when wanted and releases when not', async () => {
    lock.want(true);
    lock.want(true);
    await flush();
    expect(request).toHaveBeenCalledTimes(1);
    expect(request).toHaveBeenCalledWith('screen');
    expect(lock.state).toBe('held');
    lock.want(false);
    await flush();
    expect(sentinels[0]?.release).toHaveBeenCalled();
    expect(states).toEqual(['waiting', 'held', 'off']);
  });

  it('asks again when the page is visible after the browser dropped the lock', async () => {
    lock.want(true);
    await flush();
    visibility = 'hidden';
    await sentinels[0]?.release();
    show('hidden');
    expect(lock.state).toBe('waiting');
    await vi.advanceTimersByTimeAsync(RETRY_MS * 3);
    expect(request).toHaveBeenCalledTimes(1);
    show('visible');
    await flush();
    expect(request).toHaveBeenCalledTimes(2);
    expect(lock.state).toBe('held');
  });

  it('keeps trying, slowly, while the browser refuses', async () => {
    request.mockRejectedValueOnce(new DOMException('battery', 'NotAllowedError'));
    lock.want(true);
    await flush();
    expect(lock.state).toBe('waiting');
    expect(request).toHaveBeenCalledTimes(1);
    await vi.advanceTimersByTimeAsync(RETRY_MS);
    expect(lock.state).toBe('held');
  });

  it('lets go of a lock that arrives after it was turned off', async () => {
    lock.want(true);
    lock.want(false);
    await flush();
    expect(sentinels[0]?.released).toBe(true);
    expect(lock.state).toBe('off');
  });

  it('says so when the browser has no wake lock', () => {
    delete (navigator as { wakeLock?: unknown }).wakeLock;
    const none = new WakeLockController(window);
    none.want(true);
    expect(none.state).toBe('unsupported');
    none.dispose();
  });
});

describe('show mode rules', () => {
  const auto = parseShowModeSettings(null);
  const idle = { rendering: true, stagesOpen: 0, fullScreen: false };

  it('by default holds the wake lock on stage or full screen, and only while rendering', () => {
    expect(wantsWakeLock(auto, idle)).toBe(false);
    expect(wantsWakeLock(auto, { ...idle, stagesOpen: 1 })).toBe(true);
    expect(wantsWakeLock(auto, { ...idle, fullScreen: true })).toBe(true);
    expect(wantsWakeLock(auto, { rendering: false, stagesOpen: 1, fullScreen: true })).toBe(false);
    expect(wantsWakeLock({ ...auto, wakeLock: 'off' }, { ...idle, stagesOpen: 1 })).toBe(false);
    expect(wantsWakeLock({ ...auto, wakeLock: 'on' }, idle)).toBe(true);
    expect(wantsWakeLock({ showMode: true, wakeLock: 'off' }, idle)).toBe(true);
  });

  it('guards the page only while there is something to lose', () => {
    const none = { recording: false, exporting: false, stagesOpen: 0 };
    expect(wantsUnloadGuard(auto, none)).toBe(false);
    expect(wantsUnloadGuard(auto, { ...none, recording: true })).toBe(true);
    expect(wantsUnloadGuard(auto, { ...none, exporting: true })).toBe(true);
    expect(wantsUnloadGuard(auto, { ...none, stagesOpen: 1 })).toBe(true);
    expect(wantsUnloadGuard({ ...auto, showMode: true }, none)).toBe(true);
  });

  it('reads damaged settings as the defaults', () => {
    for (const raw of ['', '{', 'null', '{"showMode":1,"wakeLock":"x"}']) expect(parseShowModeSettings(raw)).toEqual(auto);
  });

  it('setUnloadGuard asks before unload only while on', () => {
    const leave = () => {
      const e = new Event('beforeunload', { cancelable: true });
      window.dispatchEvent(e);
      return e.defaultPrevented;
    };
    setUnloadGuard(true);
    setUnloadGuard(true);
    expect(leave()).toBe(true);
    setUnloadGuard(false);
    expect(leave()).toBe(false);
  });
});
