import { act, fireEvent, render, screen } from '@testing-library/react';
import '@testing-library/jest-dom';
import { BeatClockBar, NUDGE_BEATS, tapTempo } from './BeatClockBar';
import { modulationStore } from '../../modulation/store';
import { resetModulationRuntime } from '../../modulation/runtime';
import type { BeatGrid } from '../../modulation/beatGrid';

const grid = (over: Partial<BeatGrid> = {}): BeatGrid => ({
    version: 1, bpm: 128, firstBeatSec: 0.2, beatsSec: [0.2, 0.669, 1.138, 1.606], barStride: 4, phaseOffsetBeats: 0,
    confidence: 0.9, source: 'auto', fileIdentity: { name: 'song.mp3', size: 1, durationSec: 2 }, ...over,
});

afterEach(() => { modulationStore.reset(); resetModulationRuntime(); });

describe('tapTempo', () => {
    it('averages the recent taps and ignores a long pause', () => {
        expect(tapTempo([0])).toBeNull();
        expect(tapTempo([0, 500, 1000, 1500])).toBe(120);
        expect(tapTempo([0, 500, 5000, 5400])).toBe(150);
        expect(tapTempo([0, 10])).toBeNull(); // 6000 BPM: out of range
    });
});

describe('BeatClockBar', () => {
    it('manual: typed BPM, ×2 / ÷2 scale it, no nudge without a file grid', () => {
        render(<BeatClockBar />);
        fireEvent.change(screen.getByRole('spinbutton', { name: 'BPM' }), { target: { value: '100' } });
        expect(modulationStore.getBpm()).toBe(100);
        fireEvent.click(screen.getByRole('button', { name: 'Double tempo' }));
        expect(modulationStore.getBpm()).toBe(200);
        fireEvent.click(screen.getByRole('button', { name: 'Halve tempo' }));
        expect(modulationStore.getBpm()).toBe(100);
        expect(screen.queryByRole('button', { name: 'Nudge beat later' })).toBeNull();
        expect(screen.getByRole('option', { name: 'Audio file' })).toBeDisabled();
    });

    it('file grid: BPM + confidence badge, phase readout, ×2 / ÷2 / nudge edit the grid', () => {
        modulationStore.setFileGrid(grid());
        modulationStore.setFileIsSource(true);
        modulationStore.syncBeatClock({ mediaTimeSec: 0.2, wallMs: 0, playbackRate: 1, playing: false });
        render(<BeatClockBar />);
        expect(screen.getByTestId('beat-bpm')).toHaveTextContent('128.0 BPM');
        expect(screen.getByTestId('beat-confidence')).toHaveTextContent('90%');
        expect(screen.getByTestId('beat-phase')).toBeInTheDocument();
        fireEvent.click(screen.getByRole('button', { name: 'Nudge beat later' }));
        expect(modulationStore.getBeatSnapshot().fileGrid?.phaseOffsetBeats).toBe(NUDGE_BEATS);
        fireEvent.click(screen.getByRole('button', { name: 'Double tempo' }));
        expect(modulationStore.getBeatSnapshot().fileGrid?.bpm).toBe(256);
        expect(screen.getByTestId('beat-bpm')).toHaveTextContent('256.0 BPM');
        fireEvent.click(screen.getByRole('button', { name: 'Halve tempo' }));
        expect(modulationStore.getBeatSnapshot().fileGrid?.beatsSec).toEqual(grid().beatsSec);
        expect(modulationStore.getBpm()).toBe(120); // the manual BPM is untouched
    });

    it('low confidence is flagged; tap tempo switches to the manual clock', () => {
        modulationStore.setFileGrid(grid({ confidence: 0.2 }));
        modulationStore.setFileIsSource(true);
        render(<BeatClockBar />);
        expect(screen.getByTestId('beat-confidence')).toHaveTextContent('low 20%');
        const now = vi.spyOn(performance, 'now');
        for (const t of [1000, 1600, 2200]) {
            now.mockReturnValue(t);
            fireEvent.click(screen.getByRole('button', { name: 'Tap tempo' }));
        }
        now.mockRestore();
        expect(modulationStore.getBpm()).toBe(100);
        expect(modulationStore.getBeatSnapshot()).toMatchObject({ mode: 'manual', active: 'manual' });
        expect(screen.getByRole('spinbutton', { name: 'BPM' })).toHaveValue(100);
    });

    it('auto with the file not playing says so and falls back to the manual BPM', () => {
        modulationStore.setFileGrid(grid());
        render(<BeatClockBar />);
        expect(screen.getByText(/file not playing/)).toBeInTheDocument();
        act(() => modulationStore.setClockSource('file'));
        expect(screen.getByTestId('beat-bpm')).toBeInTheDocument();
    });
});
