import React from 'react';
import type { AudioSourcesControl } from '../../../hooks/useAudioSources';
import type { BusSource } from '../../../services/audioGraph';

const ROWS: ReadonlyArray<{ source: BusSource; label: string }> = [
    { source: 'shader', label: 'Shader sound' },
    { source: 'mic', label: 'Microphone' },
    { source: 'media', label: 'Source video' },
];

/** Which sound the shaders react to (#1950). Works with and without "Audio-Reactive" sliders. */
export const AudioInputPanel: React.FC<{ sources: AudioSourcesControl }> = ({ sources }) => {
    const { selected, gains, shaderSoundLive, setSelected, setGain } = sources;
    const hint = selected.mic && selected.shader && shaderSoundLive
        ? 'The microphone also hears the shader from your speakers. Use headphones, or untick one.'
        : null;
    return (
        <div className="control-group glass-panel" style={{ padding: '12px' }} data-testid="audio-input-panel">
            <div style={{ color: '#a0a0b0', fontSize: '12px', marginBottom: '8px' }}>Shaders react to</div>
            {ROWS.map(({ source, label }) => (
                <div key={source} style={{ marginBottom: '6px' }}>
                    <label style={{ display: 'flex', alignItems: 'center', gap: '8px', color: '#c0c0d0', fontSize: '13px' }}>
                        <input
                            type="checkbox"
                            className="gold-checkbox"
                            checked={selected[source]}
                            onChange={(e) => setSelected(source, e.target.checked)}
                            data-testid={`audio-source-${source}`}
                        />
                        {label}
                        {source === 'shader' && selected.shader && !shaderSoundLive && (
                            <span style={{ color: '#9090a8', fontSize: '11px' }}>off</span>
                        )}
                    </label>
                    {selected[source] && (
                        <input
                            type="range"
                            className="glass-range"
                            aria-label={`${label} input gain`}
                            title={`Input gain: ${gains[source].toFixed(2)}×`}
                            min={0}
                            max={4}
                            step={0.05}
                            value={gains[source]}
                            onChange={(e) => setGain(source, Number(e.target.value))}
                            style={{ width: '100%' }}
                        />
                    )}
                </div>
            ))}
            {hint && <div role="status" style={{ color: '#ffd166', fontSize: '11px', lineHeight: 1.4 }}>{hint}</div>}
        </div>
    );
};

export default AudioInputPanel;
