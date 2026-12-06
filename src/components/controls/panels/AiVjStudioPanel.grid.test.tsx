import { useState } from 'react';
import { act, fireEvent, render, screen, within } from '@testing-library/react';
import '@testing-library/jest-dom';
import { GridTransitionControls } from './AiVjStudioPanel';
import { modulationStore } from '../../../modulation/store';
import { resetModulationRuntime } from '../../../modulation/runtime';
import { LOW_CONFIDENCE, type BeatGrid } from '../../../modulation/beatGrid';
import { DEFAULT_GRID_SETTINGS, type GridFallback, type GridQuantizeSettings } from '../../../services/gridQuantize';
import type { AutoTransitionGridState } from '../../../types/aiVj';

const grid = (over: Partial<BeatGrid> = {}): BeatGrid => ({
    version: 1, bpm: 128, firstBeatSec: 0.2, barStride: 4, phaseOffsetBeats: 0, confidence: 0.9, source: 'auto',
    fileIdentity: { name: 'song.mp3', size: 1, durationSec: 2 }, ...over,
});

/** Holds the state the way the hook does, and exposes the latest for assertions. */
let latest: AutoTransitionGridState;
function Harness({ initial }: { initial?: Partial<GridQuantizeSettings> }) {
    const [settings, setSettings] = useState<GridQuantizeSettings>({ ...DEFAULT_GRID_SETTINGS, ...initial });
    const [fallback, setFallback] = useState<GridFallback>('timer');
    const [intervalMs, setIntervalMs] = useState(8000);
    latest = { settings, setSettings, fallback, setFallback };
    return <GridTransitionControls grid={latest} intervalMs={intervalMs} setIntervalMs={setIntervalMs} />;
}

afterEach(() => { modulationStore.reset(); resetModulationRuntime(); });

describe('GridTransitionControls', () => {
    it('offers 1 / 2 / 4 / 8 / 16 bars, phrase alignment and a duration in beats', () => {
        render(<Harness />);
        const bars = screen.getByRole('combobox', { name: 'Start every N bars' });
        expect(within(bars).getAllByRole('option').map((o) => (o as HTMLOptionElement).value)).toEqual(['1', '2', '4', '8', '16']);
        fireEvent.change(bars, { target: { value: '8' } });
        fireEvent.click(screen.getByRole('checkbox', { name: 'Align to phrase' }));
        fireEvent.change(screen.getByRole('slider', { name: 'Duration in beats' }), { target: { value: '16' } });
        expect(latest.settings).toEqual({ everyBars: 8, phrase: true, durationBeats: 16 });
        expect(screen.getByText(/Duration: 16 beats/)).toBeInTheDocument();
    });

    it('shows the duration in seconds at the hand-set tempo without a grid, at the grid tempo with one', () => {
        modulationStore.setBpm(120);
        render(<Harness initial={{ durationBeats: 8 }} />);
        expect(screen.getByText(/8 beats \(~4\.0s\)/)).toBeInTheDocument();
        act(() => {
            modulationStore.setFileGrid(grid({ bpm: 60 }));
            modulationStore.setClockSource('file');
            modulationStore.syncBeatClock({ mediaTimeSec: 0, wallMs: 0, playbackRate: 1, playing: true });
        });
        expect(screen.getByText(/8 beats \(~8\.0s\)/)).toBeInTheDocument();
    });

    it('badge: no grid → falling back to timer', () => {
        render(<Harness />);
        const badge = screen.getByTestId('grid-badge');
        expect(badge).toHaveTextContent('No beat grid → falling back to timer');
        expect(badge).toHaveAttribute('data-level', 'warn');
    });

    it('badge: manual clock source says so, and the fallback choice shows in the text', () => {
        modulationStore.setFileGrid(grid());
        modulationStore.setClockSource('manual');
        render(<Harness />);
        act(() => latest.setFallback('beat'));
        expect(screen.getByTestId('grid-badge')).toHaveTextContent('Clock source is Manual → falling back to audio beats');
    });

    it('badge: low confidence is called out with its percentage', () => {
        modulationStore.setFileGrid(grid({ confidence: LOW_CONFIDENCE - 0.1 }));
        modulationStore.setClockSource('file');
        modulationStore.syncBeatClock({ mediaTimeSec: 0, wallMs: 0, playbackRate: 1, playing: true });
        render(<Harness />);
        expect(screen.getByTestId('grid-badge')).toHaveTextContent('Low grid confidence (25%) → falling back to timer');
    });

    it('badge: grid not on the playing media (Auto, other file) falls back', () => {
        modulationStore.setFileGrid(grid());
        modulationStore.setClockSource('auto'); // file is not the source: resolveBeatClock → live false
        modulationStore.syncBeatClock({ mediaTimeSec: 0, wallMs: 0, playbackRate: 1, playing: true });
        render(<Harness />);
        expect(screen.getByTestId('grid-badge')).toHaveTextContent('Grid file is not the playing media');
    });

    it('badge: locked with BPM / confidence, updates live as the media pauses and the grid is edited', () => {
        modulationStore.setFileGrid(grid({ bpm: 128 }));
        modulationStore.setClockSource('file');
        modulationStore.syncBeatClock({ mediaTimeSec: 0, wallMs: 0, playbackRate: 1, playing: true });
        render(<Harness />);
        const badge = screen.getByTestId('grid-badge');
        expect(badge).toHaveAttribute('data-level', 'ok');
        expect(badge).toHaveTextContent('Grid locked · 128.0 BPM · 90%');
        act(() => modulationStore.syncBeatClock({ mediaTimeSec: 1, wallMs: 5, playbackRate: 1, playing: false }));
        expect(badge).toHaveTextContent('· paused');
        act(() => modulationStore.updateFileGrid((g) => ({ ...g, bpm: 64, confidence: 0.2 })));
        expect(badge).toHaveTextContent('Low grid confidence (20%)');
    });

    it('fallback interval is only offered while the fallback is the timer', () => {
        render(<Harness />);
        expect(screen.getByRole('slider', { name: 'Fallback interval' })).toBeInTheDocument();
        fireEvent.change(screen.getByRole('combobox', { name: 'Fallback source' }), { target: { value: 'beat' } });
        expect(latest.fallback).toBe('beat');
        expect(screen.queryByRole('slider', { name: 'Fallback interval' })).toBeNull();
    });
});
