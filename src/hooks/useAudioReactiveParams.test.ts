import { act, renderHook, waitFor } from '@testing-library/react';
import type { RenderMode, ShaderEntry } from '../renderer/types';
import { useAudioReactiveParams } from './useAudioReactiveParams';

const bus = vi.hoisted(() => ({
  open: 0,
  sources: [] as string[],
  level: 128,
  fail: null as string | null,
}));
vi.mock('../services/audioGraph', () => {
  class BusSourceError extends Error { constructor(readonly source: string) { super(source); } }
  return {
    BUS_SOURCES: ['shader', 'mic', 'media'],
    BusSourceError,
    setSourceGain: vi.fn(),
    openAudioTap: () => {
      bus.open++;
      return {
        setSources: async (sources: string[]) => {
          bus.sources = sources;
          if (bus.fail && sources.includes(bus.fail)) throw new BusSourceError(bus.fail);
        },
        close: () => { bus.open--; bus.sources = []; },
        getByteFrequencyData: (d: Uint8Array) => d.fill(bus.level),
      };
    },
  };
});

const catalog = [{
  id: 'fx', name: 'fx', url: '', category: 'generative',
  params: [{ id: 'a', name: 'a', default: 0.2, min: 0, max: 1 }],
}] as unknown as ShaderEntry[];

function setup(shaderSoundLive = false) {
  const manager = { updateAudioData: vi.fn(), updateAudioFrequencyBins: vi.fn(), getMaxActiveSlots: () => 3 };
  const updateSlotParam = vi.fn();
  const setStatus = vi.fn();
  const fixed = {
    rendererRef: { current: manager as any },
    modes: ['fx'] as unknown as RenderMode[],
    availableModes: catalog,
    updateSlotParam,
    getShaderDefaults: () => [0.2, 0.5, 0.5, 0.5],
    setStatus,
  };
  const view = renderHook(({ live }) => useAudioReactiveParams({ ...fixed, shaderSoundLive: live }), {
    initialProps: { live: shaderSoundLive },
  });
  return { ...view, manager, updateSlotParam, setStatus };
}
const frames = () => act(async () => { await new Promise((r) => setTimeout(r, 60)); });

beforeEach(() => {
  Object.assign(bus, { open: 0, sources: [], level: 128, fail: null });
});

describe('feeding the shaders and moving the sliders', () => {
  test('nothing is opened or written until there is something to listen to', async () => {
    const { manager } = setup();
    await frames();
    expect(bus.open).toBe(0);
    expect(manager.updateAudioData).not.toHaveBeenCalled();
  });

  test('shader sound feeds the buffers by itself; the sliders stay put and no microphone is opened', async () => {
    const { manager, updateSlotParam, rerender } = setup();
    rerender({ live: true });
    await waitFor(() => expect(manager.updateAudioData).toHaveBeenCalled());
    expect(bus.sources).toEqual(['shader']);
    const [bass] = manager.updateAudioData.mock.lastCall!;
    expect(bass).toBeCloseTo(128 / 255);
    expect(manager.updateAudioFrequencyBins.mock.lastCall![0]).toHaveLength(128);
    expect(updateSlotParam).not.toHaveBeenCalled();

    // Off: one last write of silence, so the shaders do not keep the last value.
    rerender({ live: false });
    await waitFor(() => expect(manager.updateAudioData).toHaveBeenLastCalledWith(0, 0, 0));
    expect(manager.updateAudioFrequencyBins.mock.lastCall![0].every((v: number) => v === 0)).toBe(true);
    expect(bus.open).toBe(0);
    const calls = manager.updateAudioData.mock.calls.length;
    await frames();
    expect(manager.updateAudioData.mock.calls.length).toBe(calls);
  });

  test('audio-reactive params without shader sound: microphone, buffers and sliders, as before', async () => {
    const { result, manager, updateSlotParam } = setup();
    act(() => result.current.setAudioReactiveParams(true));
    await waitFor(() => expect(updateSlotParam).toHaveBeenCalled());
    expect(bus.sources).toEqual(['mic']);
    expect(result.current.audioSources.selected.mic).toBe(true);
    expect(manager.updateAudioData).toHaveBeenCalled();
    act(() => result.current.setAudioReactiveParams(false));
    expect(bus.open).toBe(0);
    expect(result.current.audioSources.selected.mic).toBe(false);
  });

  test('with shader sound on, audio-reactive params follow it, and never fall back to the microphone', async () => {
    const { result, updateSlotParam, rerender } = setup(true);
    act(() => result.current.setAudioReactiveParams(true));
    await waitFor(() => expect(updateSlotParam).toHaveBeenCalled());
    expect(bus.sources).toEqual(['shader']);
    rerender({ live: false });
    expect(bus.sources).toEqual([]);
    expect(bus.open).toBe(0);
  });

  test('shader sound takes over from a microphone nobody ticked, and gives it back', () => {
    const { result, rerender } = setup();
    act(() => result.current.setAudioReactiveParams(true));
    rerender({ live: true });
    expect(bus.sources).toEqual(['shader']);
    rerender({ live: false });
    expect(bus.sources).toEqual(['mic']);
    act(() => result.current.audioSources.setSelected('mic', false));
    expect(bus.open).toBe(0);
  });

  test('ticking the microphone unticks shader sound; both only on purpose', () => {
    const { result } = setup(true);
    act(() => result.current.audioSources.setSelected('mic', true));
    expect(bus.sources).toEqual(['mic']);
    act(() => result.current.audioSources.setSelected('shader', true));
    expect(bus.sources).toEqual(['shader', 'mic']);
    act(() => result.current.audioSources.setSelected('media', true));
    expect(bus.sources).toEqual(['shader', 'mic', 'media']);
  });

  test('a refused microphone is unticked and said so', async () => {
    const error = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    bus.fail = 'mic';
    const { result, setStatus } = setup();
    act(() => result.current.audioSources.setSelected('mic', true));
    await waitFor(() => expect(result.current.audioSources.selected.mic).toBe(false));
    expect(setStatus).toHaveBeenCalledWith(expect.stringContaining('Microphone'));
    expect(bus.open).toBe(0);
    error.mockRestore();
  });
});
