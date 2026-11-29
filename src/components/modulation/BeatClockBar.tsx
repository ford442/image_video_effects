/**
 * BeatClockBar — tempo / beat-clock controls of the mod matrix (#1513 Part A).
 *
 * Clock source (Auto / Audio file / Manual), the BPM (typed, or the analysed file's with a
 * confidence badge), the live bar.beat phase of a file grid, and the fixes for a wrong
 * analysis: tap tempo, ×2, ÷2 and a ±0.05-beat nudge. Amber below LOW_CONFIDENCE.
 */
import React, { useEffect, useRef, useState, useSyncExternalStore } from 'react';
import { modulationStore } from '../../modulation/store';
import {
    BEAT_CLOCK_SOURCES,
    crossRealmNowMs,
    doubleGrid,
    getBeatPosition,
    halveGrid,
    LOW_CONFIDENCE,
    mediaTimeAt,
    nudgeGrid,
    type BeatClockSource,
} from '../../modulation/beatGrid';

const SOURCE_LABEL: Record<BeatClockSource, string> = { auto: 'Auto', file: 'Audio file', manual: 'Manual' };
const AMBER = '#f0b040';
export const NUDGE_BEATS = 0.05;

/** Tempo from tap times (ms): the mean interval of the last taps, ignoring a pause > 2 s. */
export function tapTempo(tapsMs: readonly number[]): number | null {
    const recent: number[] = [];
    for (let i = tapsMs.length - 1; i >= 0 && recent.length < 8; i--) {
        const t = tapsMs[i] as number;
        const prev = recent[recent.length - 1];
        if (prev !== undefined && prev - t > 2000) break;
        recent.push(t);
    }
    if (recent.length < 2) return null;
    const span = (recent[0] as number) - (recent[recent.length - 1] as number);
    const bpm = (60_000 * (recent.length - 1)) / span;
    return Number.isFinite(bpm) && bpm >= 20 && bpm <= 300 ? Math.round(bpm * 10) / 10 : null;
}

function useBeatSnapshot() {
    return useSyncExternalStore((cb) => modulationStore.subscribeBeat(cb), modulationStore.getBeatSnapshot);
}

/** bar.beat readout of the active file grid, refreshed per animation frame. */
function PhaseReadout(): React.ReactElement {
    const ref = useRef<HTMLSpanElement>(null);
    const fillRef = useRef<HTMLSpanElement>(null);
    useEffect(() => {
        let raf = 0;
        const tick = () => {
            const s = modulationStore.getBeatSnapshot();
            const anchor = modulationStore.getBeatAnchor();
            const el = ref.current;
            if (el && s.grid && s.live && anchor) {
                const p = getBeatPosition(mediaTimeAt(anchor, crossRealmNowMs()), s.grid);
                const beat = p.continuousBeat + s.grid.phaseOffsetBeats;
                const stride = s.grid.barStride || 4;
                const bar = Math.floor(beat / stride) + 1;
                const inBar = Math.floor(((beat % stride) + stride) % stride) + 1;
                el.textContent = `${bar}.${inBar}`;
                if (fillRef.current) fillRef.current.style.width = `${Math.round((((beat % 1) + 1) % 1) * 100)}%`;
            } else if (el) {
                el.textContent = '–';
                if (fillRef.current) fillRef.current.style.width = '0%';
            }
            raf = requestAnimationFrame(tick);
        };
        raf = requestAnimationFrame(tick);
        return () => cancelAnimationFrame(raf);
    }, []);
    return (
        <span title="Bar.beat of the audio-file grid" style={{ display: 'inline-flex', alignItems: 'center', gap: '4px' }}>
            <span ref={ref} data-testid="beat-phase" style={{ fontVariantNumeric: 'tabular-nums', minWidth: '34px' }}>–</span>
            <span style={{ width: '36px', height: '4px', background: '#333', display: 'inline-block' }}>
                <span ref={fillRef} style={{ display: 'block', height: '100%', width: '0%', background: '#FFD700' }} />
            </span>
        </span>
    );
}

export function BeatClockBar(): React.ReactElement {
    const beat = useBeatSnapshot();
    const bpm = useSyncExternalStore((cb) => modulationStore.subscribe(cb), () => modulationStore.getBpm());
    const [taps, setTaps] = useState<number[]>([]);
    const fileActive = beat.active === 'file' && !!beat.grid;
    const grid = beat.fileGrid;
    const low = !!grid && grid.confidence < LOW_CONFIDENCE;

    const onTap = () => {
        const now = performance.now();
        const next = [...taps.filter((t) => now - t < 8000), now];
        setTaps(next);
        const tapped = tapTempo(next);
        if (tapped !== null) {
            // Tap tempo is the hand-set clock: it never rewrites the file's analysis.
            modulationStore.setBpm(tapped);
            if (fileActive) modulationStore.setClockSource('manual');
        }
    };
    const scale = (factor: 2 | 0.5) => {
        if (grid && beat.mode !== 'manual') modulationStore.updateFileGrid(factor === 2 ? doubleGrid : halveGrid);
        else modulationStore.setBpm(Math.min(300, Math.max(20, bpm * factor)));
    };
    const btn: React.CSSProperties = { fontSize: '10px', padding: '1px 5px' };

    return (
        <span style={{ display: 'inline-flex', alignItems: 'center', gap: '6px', flexWrap: 'wrap' }}>
            <label>Clock <select aria-label="Clock source" value={beat.mode}
                onChange={(e) => modulationStore.setClockSource(e.target.value as BeatClockSource)}>
                {BEAT_CLOCK_SOURCES.map((s) => (
                    <option key={s} value={s} disabled={s === 'file' && !grid}>{SOURCE_LABEL[s]}</option>
                ))}
            </select></label>
            {fileActive && grid ? (
                <span data-testid="beat-bpm" title={`Analysed from ${grid.fileIdentity?.name ?? 'the audio file'}`}>
                    {grid.bpm.toFixed(1)} BPM{' '}
                    <span data-testid="beat-confidence" style={{ color: low ? AMBER : '#7fd07f', border: `1px solid ${low ? AMBER : '#3a6'}`, borderRadius: '3px', padding: '0 3px' }}>
                        {low ? 'low ' : ''}{Math.round(grid.confidence * 100)}%
                    </span>
                </span>
            ) : (
                <label>BPM <input aria-label="BPM" type="number" min={20} max={300} value={bpm} style={{ width: '56px' }}
                    onChange={(e) => modulationStore.setBpm(parseFloat(e.target.value))} /></label>
            )}
            {fileActive && <PhaseReadout />}
            <button type="button" className="gold-outline-btn" style={{ ...btn, ...(low ? { borderColor: AMBER } : {}) }} onClick={onTap} aria-label="Tap tempo">Tap</button>
            <button type="button" className="gold-outline-btn" style={btn} onClick={() => scale(2)} aria-label="Double tempo">×2</button>
            <button type="button" className="gold-outline-btn" style={btn} onClick={() => scale(0.5)} aria-label="Halve tempo">÷2</button>
            {grid && beat.mode !== 'manual' && (
                <>
                    <button type="button" className="gold-outline-btn" style={btn} aria-label="Nudge beat earlier"
                        onClick={() => modulationStore.updateFileGrid((g) => nudgeGrid(g, -NUDGE_BEATS))}>◀</button>
                    <span style={{ fontVariantNumeric: 'tabular-nums' }} title="Phase offset (beats)">{grid.phaseOffsetBeats >= 0 ? '+' : ''}{grid.phaseOffsetBeats.toFixed(2)}</span>
                    <button type="button" className="gold-outline-btn" style={btn} aria-label="Nudge beat later"
                        onClick={() => modulationStore.updateFileGrid((g) => nudgeGrid(g, NUDGE_BEATS))}>▶</button>
                </>
            )}
            {beat.mode === 'auto' && grid && !beat.fileIsSource && (
                <span style={{ color: '#a0a0b0' }} title="Auto uses the file grid only while that file is playing">(file not playing: manual BPM)</span>
            )}
        </span>
    );
}
