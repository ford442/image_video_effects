import { act, renderHook, waitFor } from '@testing-library/react';
import type { RenderMode, ShaderEntry } from '../renderer/types';
import { useShaderSound } from './useShaderSound';

const { players } = vi.hoisted(() => ({
  players: [] as Array<{ host: any; setOn: any; setVolume: any; reattach: any; readLevel: any }>,
}));
vi.mock('../services/shaderSound/shaderSoundPlayer', () => ({
  ShaderSoundPlayer: class {
    setOn = vi.fn((on: boolean) => { this.host.onStatus({ state: on ? 'on' : 'off' }); return Promise.resolve(); });
    setVolume = vi.fn();
    reattach = vi.fn();
    readLevel = vi.fn(() => 0.5);
    constructor(readonly host: any) { players.push(this); }
  },
}));

const entry = (id: string, audioOutput = false) =>
  ({ id, name: id, url: `shaders/${id}.wgsl`, category: 'generative', audioOutput }) as unknown as ShaderEntry;
const catalog = [entry('silent'), entry('tone', true)];
const slots = (...ids: string[]) => ids as unknown as RenderMode[];

function setup(modes = slots('silent', 'none')) {
  const setAudioOutSink = vi.fn();
  const rendererRef = { current: { setAudioOutSink } as any };
  const view = renderHook(({ m }) => useShaderSound(rendererRef, m, catalog), { initialProps: { m: modes } });
  return { ...view, setAudioOutSink };
}

beforeEach(() => {
  players.length = 0;
  localStorage.clear();
});

describe('useShaderSound', () => {
  test('hidden and nothing loaded without a sound shader', async () => {
    const { result } = setup();
    await act(async () => undefined);
    expect(result.current.visible).toBe(false);
    expect(players).toHaveLength(0);
  });

  test('loading a sound shader shows the control and starts nothing', async () => {
    const { result, rerender, setAudioOutSink } = setup();
    rerender({ m: slots('silent', 'tone') });
    expect(result.current.visible).toBe(true);
    await waitFor(() => expect(players).toHaveLength(1));
    expect(players[0]!.setOn).not.toHaveBeenCalled();
    expect(setAudioOutSink).not.toHaveBeenCalled();
    expect(result.current.status.state).toBe('off');
  });

  test('stays visible while on, so it can always be switched off', async () => {
    const { result, rerender } = setup(slots('tone'));
    await waitFor(() => expect(players).toHaveLength(1));
    expect(result.current.live).toBe(false);
    act(() => result.current.setOn(true));
    expect(result.current.live).toBe(true);
    rerender({ m: slots('silent') });
    expect(result.current).toMatchObject({ visible: true, hasSource: false, live: false });
    act(() => result.current.setOn(false));
    expect(result.current.visible).toBe(false);
  });

  test('live follows what the slot runs: the old shader until the next one has loaded', async () => {
    type Status = 'idle' | 'loading' | 'error';
    const rendererRef = { current: { setAudioOutSink: vi.fn() } as any };
    const view = renderHook(({ m, s }) => useShaderSound(rendererRef, m, catalog, s), {
      initialProps: { m: slots('tone'), s: ['idle'] as Status[] },
    });
    await waitFor(() => expect(players).toHaveLength(1));
    act(() => view.result.current.setOn(true));
    const silent = slots('silent');
    view.rerender({ m: silent, s: ['loading'] });
    expect(view.result.current).toMatchObject({ hasSource: false, live: true });
    view.rerender({ m: silent, s: ['error'] });
    expect(view.result.current.live).toBe(true);
    view.rerender({ m: silent, s: ['idle'] });
    expect(view.result.current.live).toBe(false);
  });

  test('remembers the volume but not that it was on', async () => {
    const first = setup(slots('tone'));
    await waitFor(() => expect(players).toHaveLength(1));
    act(() => { first.result.current.setVolume(0.3); first.result.current.setOn(true); });
    expect(players[0]!.setVolume).toHaveBeenLastCalledWith(0.3);
    first.unmount();
    expect(players[0]!.setOn).toHaveBeenLastCalledWith(false);

    const second = setup(slots('tone'));
    expect(second.result.current.volume).toBe(0.3);
    expect(second.result.current.status.state).toBe('off');
    await waitFor(() => expect(players).toHaveLength(2));
    expect(players[1]!.setVolume).toHaveBeenCalledWith(0.3);
  });
});
