import { useMemo, useState } from 'react';
import { usePersistedToggle } from '../../../hooks/usePersistedToggle';
import { DEFAULT_GRID_SETTINGS, type GridFallback, type GridQuantizeSettings } from '../../../services/gridQuantize';
import type { BusSource } from '../../../services/audioGraph';
import type { AutoTransitionGridState, AutoTransitionSource } from '../../../types/aiVj';

export function useAiVjAutoTransition() {
    const [autoTransitionOpen, setAutoTransitionOpen] = usePersistedToggle('vj.autoTransition', false);
    const [autoTransitionEnabled, setAutoTransitionEnabled] = useState(false);
    const [autoTransitionSource, setAutoTransitionSource] = useState<AutoTransitionSource>('timer');
    const [autoTransitionIntervalMs, setAutoTransitionIntervalMs] = useState(8000);
    const [autoTransitionDurationMs, setAutoTransitionDurationMs] = useState(2000);
    const [autoTransitionMode, setAutoTransitionMode] = useState<'randomize' | 'cyclePresets'>('randomize');
    const [autoTransitionBeatInput, setAutoTransitionBeatInput] = useState<BusSource>('mic');
    const [gridSettings, setGridSettings] = useState<GridQuantizeSettings>(DEFAULT_GRID_SETTINGS);
    const [gridFallback, setGridFallback] = useState<GridFallback>('timer');
    // One stable object per change: it is an effect dependency of the run that starts the transition.
    const autoTransitionGrid = useMemo<AutoTransitionGridState>(
        () => ({ settings: gridSettings, setSettings: setGridSettings, fallback: gridFallback, setFallback: setGridFallback }),
        [gridSettings, gridFallback],
    );

    return {
        autoTransitionOpen,
        setAutoTransitionOpen,
        autoTransitionEnabled,
        setAutoTransitionEnabled,
        autoTransitionSource,
        setAutoTransitionSource,
        autoTransitionIntervalMs,
        setAutoTransitionIntervalMs,
        autoTransitionDurationMs,
        setAutoTransitionDurationMs,
        autoTransitionMode,
        setAutoTransitionMode,
        autoTransitionGrid,
        autoTransitionBeatInput,
        setAutoTransitionBeatInput,
    };
}
