import { act, renderHook, waitFor } from '@testing-library/react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { useCoordinateNavigation } from './useCoordinateNavigation';
import { resetShaderCoordinatesForTests } from '../../../services/shaderCoordinates';
import type { ShaderEntry } from '../../../renderer/types';

const COORDINATES = {
  calm: { coordinate: 50, name: 'Calm', category: 'liquid-effects', features: [], tags: [] },
  edge: { coordinate: 1000, name: 'Edge', category: 'distortion', features: [], tags: [] },
  unplaced: { coordinate: null, name: 'Unplaced', category: 'image', features: [], tags: [] },
};

const availableModes = [{ id: 'calm' }, { id: 'edge' }] as ShaderEntry[];

describe('useCoordinateNavigation', () => {
  beforeEach(() => {
    resetShaderCoordinatesForTests();
    global.fetch = vi.fn().mockResolvedValue({ ok: true, json: async () => COORDINATES });
  });

  afterEach(() => {
    vi.useRealTimers();
  });

  it('loads the map lazily and navigates by typed number once it resolves', async () => {
    const setMode = vi.fn();
    const { result } = renderHook(() =>
      useCoordinateNavigation({ availableModes, activeSlot: 1, setMode })
    );
    expect(result.current.coordMap).toEqual({});

    await waitFor(() => expect(result.current.getShaderCoordinate('calm')).toBe(50));
    expect(fetch).toHaveBeenCalledWith('./shader_coordinates.json');
    expect(result.current.coordMap).not.toHaveProperty('unplaced');
    expect(result.current.shadersByZone.flatMap(z => z.shaders.map(s => s.id))).toEqual(['calm', 'edge']);

    vi.useFakeTimers();
    act(() => {
      window.dispatchEvent(new KeyboardEvent('keydown', { key: '4' }));
    });
    act(() => {
      vi.advanceTimersByTime(800);
    });
    expect(setMode).toHaveBeenCalledWith(1, 'calm');
  });

  it('retries after a failed load', async () => {
    vi.spyOn(console, 'warn').mockImplementation(() => {});
    global.fetch = vi.fn()
      .mockResolvedValueOnce({ ok: false, status: 404 })
      .mockResolvedValue({ ok: true, json: async () => COORDINATES });
    const first = renderHook(() =>
      useCoordinateNavigation({ availableModes, activeSlot: 0, setMode: vi.fn() })
    );
    await waitFor(() => expect(console.warn).toHaveBeenCalled());
    first.unmount();

    const second = renderHook(() =>
      useCoordinateNavigation({ availableModes, activeSlot: 0, setMode: vi.fn() })
    );
    await waitFor(() => expect(second.result.current.getShaderCoordinate('calm')).toBe(50));
  });
});
