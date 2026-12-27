import { describe, it, expect, vi, beforeEach } from 'vitest';
import { renderHook, act } from '@testing-library/react';
import { useAudioAnalyzer } from './useAudioAnalyzer';

const { taps } = vi.hoisted(() => ({ taps: [] as Array<{ setSources: any; close: any }> }));
vi.mock('../services/audioGraph', () => ({
    BusSourceError: class extends Error { constructor(readonly source: string) { super(source); } },
    openAudioTap: vi.fn(() => {
        const tap = {
            setSources: vi.fn(async (_sources: string[]) => {}),
            close: vi.fn(),
            // A tone in bin 3 and a quieter one in bin 100.
            getByteFrequencyData: (d: Uint8Array) => { d.fill(0); d[3] = 255; d[100] = 51; },
        };
        taps.push(tap);
        return tap;
    }),
}));

describe('useAudioAnalyzer', () => {
    beforeEach(() => { taps.length = 0; });

    it('listens to the microphone unless told otherwise, and changes sources on one tap', async () => {
        const { result, unmount } = renderHook(() => useAudioAnalyzer());
        await act(async () => { await result.current.startAudio(); });
        expect(result.current.isActive).toBe(true);
        await act(async () => { await result.current.startAudio(['shader', 'media']); });
        expect(taps).toHaveLength(1);
        expect(taps[0]?.setSources.mock.calls).toEqual([[['mic']], [['shader', 'media']]]);
        unmount();
        expect(taps[0]?.close).toHaveBeenCalled();
    });

    it('stopAudio closes the tap; there is silence without one', async () => {
        const { result } = renderHook(() => useAudioAnalyzer());
        expect(result.current.getAudioData()).toEqual({ bass: 0, mid: 0, treble: 0, overall: 0 });
        await act(async () => { await result.current.startAudio(); });
        const { bass, mid, treble } = result.current.getAudioData();
        expect(bass).toBeCloseTo(1 / 12);
        expect(mid).toBe(0);
        expect(treble).toBeCloseTo(0.2 / 64);
        expect(result.current.getAudioBins()[3]).toBe(1);
        act(() => result.current.stopAudio());
        expect(taps[0]?.close).toHaveBeenCalled();
        expect(result.current.isActive).toBe(false);
        expect(result.current.getAudioBins().every((v) => v === 0)).toBe(true);
    });

    it('reports the source that could not be opened', async () => {
        const error = vi.spyOn(console, 'error').mockImplementation(() => undefined);
        const { BusSourceError } = await import('../services/audioGraph');
        const { result } = renderHook(() => useAudioAnalyzer());
        await act(async () => { await result.current.startAudio(['shader']); });
        taps[0]?.setSources.mockRejectedValueOnce(new BusSourceError('mic', 'denied'));
        await act(async () => { expect(await result.current.startAudio(['shader', 'mic'])).toBe('mic'); });
        expect(error).toHaveBeenCalled();
        expect(taps[0]?.close).not.toHaveBeenCalled(); // shader sound is still connected
        error.mockRestore();
    });

    it('closes the tap when all it was asked for failed, unless something newer was asked for', async () => {
        const error = vi.spyOn(console, 'error').mockImplementation(() => undefined);
        const { BusSourceError, openAudioTap } = await import('../services/audioGraph');
        const { result } = renderHook(() => useAudioAnalyzer());
        await act(async () => { await result.current.startAudio(['shader']); });
        taps[0]?.setSources.mockRejectedValueOnce(new BusSourceError('mic', 'denied'));
        await act(async () => { await Promise.all([result.current.startAudio(), result.current.startAudio(['media'])]); });
        expect(taps[0]?.close).not.toHaveBeenCalled();
        taps[0]?.setSources.mockRejectedValueOnce(new BusSourceError('mic', 'denied'));
        await act(async () => { expect(await result.current.startAudio()).toBe('mic'); });
        expect(taps[0]?.close).toHaveBeenCalled();
        expect(result.current.isActive).toBe(false);
        await act(async () => { await result.current.startAudio(); });
        expect(openAudioTap).toHaveBeenCalled();
        expect(taps).toHaveLength(2);
        error.mockRestore();
    });
});
