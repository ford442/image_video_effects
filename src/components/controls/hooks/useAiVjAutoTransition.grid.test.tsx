import { act, renderHook } from '@testing-library/react';
import { useAiVjAutoTransition } from './useAiVjAutoTransition';
import { useLiveControl } from './useLiveControl';
import type { AutoTransitionConfig } from '../../../types/aiVj';
import { DEFAULT_GRID_SETTINGS } from '../../../services/gridQuantize';

/** The pair ControlsContainer wires: the settings hook feeding the one that starts the run. */
function useBoth(onStart: (c: AutoTransitionConfig) => boolean) {
    const at = useAiVjAutoTransition();
    useLiveControl({
        isAiVjMode: true,
        autoTransitionEnabled: at.autoTransitionEnabled,
        setAutoTransitionEnabled: at.setAutoTransitionEnabled,
        onStartAutoTransition: onStart,
        onStopAutoTransition: () => {},
        autoTransitionSource: at.autoTransitionSource,
        autoTransitionGrid: at.autoTransitionGrid,
        autoTransitionBeatInput: at.autoTransitionBeatInput,
        autoTransitionIntervalMs: at.autoTransitionIntervalMs,
        autoTransitionDurationMs: at.autoTransitionDurationMs,
        autoTransitionMode: at.autoTransitionMode,
    });
    return at;
}

describe('Grid source settings reach the auto-transition run', () => {
    it('defaults: 4 bars, no phrase, 4 beats, timer fallback', () => {
        const { result } = renderHook(() => useAiVjAutoTransition());
        expect(result.current.autoTransitionGrid.settings).toEqual(DEFAULT_GRID_SETTINGS);
        expect(result.current.autoTransitionGrid.fallback).toBe('timer');
    });

    it('a grid run carries settings + fallback; changing them restarts it; timer runs carry none', () => {
        const onStart = vi.fn<(c: AutoTransitionConfig) => boolean>(() => true);
        const lastConfig = () => onStart.mock.calls.at(-1)?.[0];
        const { result } = renderHook(() => useBoth(onStart));
        act(() => result.current.setAutoTransitionEnabled(true));
        expect(onStart).toHaveBeenLastCalledWith(expect.not.objectContaining({ grid: expect.anything() }));
        expect(lastConfig()?.source).toBe('timer');

        act(() => result.current.setAutoTransitionSource('grid'));
        act(() => result.current.autoTransitionGrid.setSettings((s) => ({ ...s, everyBars: 8, phrase: true, durationBeats: 12 })));
        act(() => result.current.autoTransitionGrid.setFallback('beat'));
        const last = lastConfig();
        expect(last?.source).toBe('grid');
        expect(last?.grid).toEqual({ everyBars: 8, phrase: true, durationBeats: 12 });
        expect(last?.gridFallback).toBe('beat');

        act(() => result.current.setAutoTransitionSource('beat'));
        expect(lastConfig()?.grid).toBeUndefined();
        expect(lastConfig()?.beatInput).toBe('mic');
        act(() => result.current.setAutoTransitionBeatInput('shader'));
        expect(lastConfig()?.beatInput).toBe('shader');
    });
});
