import React, { useEffect, useRef } from 'react';
import type { UseShaderSoundReturn } from '../../../hooks/useShaderSound';
import { shaderSoundSupported, UNSUPPORTED_MESSAGE } from '../../../services/shaderSound/shaderSoundPlayer';

const METER_FLOOR_DB = -60;

/** Peak 0..1 to a bar length 0..1 on a decibel scale. */
export function meterFraction(peak: number): number {
    if (!(peak > 0)) return 0;
    return Math.min(1, Math.max(0, 1 - (20 * Math.log10(peak)) / METER_FLOOR_DB));
}

const LevelMeter: React.FC<{ readLevel: () => number }> = ({ readLevel }) => {
    const bar = useRef<HTMLDivElement>(null);
    useEffect(() => {
        let shown = 0;
        let raf = 0;
        const tick = () => {
            // Up at once, down slowly.
            shown = Math.max(meterFraction(readLevel()), shown - 0.02);
            if (bar.current) bar.current.style.clipPath = `inset(0 ${(1 - shown) * 100}% 0 0)`;
            raf = requestAnimationFrame(tick);
        };
        raf = requestAnimationFrame(tick);
        return () => cancelAnimationFrame(raf);
    }, [readLevel]);
    return (
        <div
            data-testid="shader-sound-meter"
            aria-hidden="true"
            style={{ height: '6px', marginTop: '8px', borderRadius: '3px', background: 'rgba(0,0,0,0.4)', overflow: 'hidden' }}
        >
            <div
                ref={bar}
                style={{
                    height: '100%',
                    clipPath: 'inset(0 100% 0 0)', // not a scale: red has to stay at the loud end
                    background: 'linear-gradient(90deg, #3ddc84, #ffd700 80%, #ff5252)',
                }}
            />
        </div>
    );
};

/** Sound made by the shaders themselves (#1949). The source video has its own "Mute Audio". */
export const ShaderSoundPanel: React.FC<{ sound: UseShaderSoundReturn }> = ({ sound }) => {
    const { status, hasSource, volume, setOn, setVolume, readLevel } = sound;
    const supported = shaderSoundSupported();
    const on = status.state !== 'off' && status.state !== 'failed';
    const problem = !supported ? UNSUPPORTED_MESSAGE : 'message' in status ? status.message : null;
    return (
        <div className="control-group glass-panel" style={{ padding: '12px' }} data-testid="shader-sound-panel">
            <label style={{ display: 'flex', alignItems: 'center', gap: '8px', color: '#c0c0d0', fontSize: '13px' }}>
                <input
                    type="checkbox"
                    role="switch"
                    className="gold-checkbox"
                    checked={on}
                    disabled={!supported}
                    onChange={(e) => setOn(e.target.checked)}
                    data-testid="shader-sound-toggle"
                />
                Shader sound
            </label>
            <label style={{ display: 'block', marginTop: '10px', color: '#a0a0b0', fontSize: '12px' }}>
                Volume: {Math.round(volume * 100)}%
                <input
                    type="range"
                    className="glass-range"
                    aria-label="Shader sound volume"
                    min={0}
                    max={1}
                    step={0.01}
                    value={volume}
                    disabled={!supported}
                    onChange={(e) => setVolume(Number(e.target.value))}
                    style={{ width: '100%' }}
                />
            </label>
            {on && <LevelMeter readLevel={readLevel} />}
            {problem && (
                <div role="status" style={{ marginTop: '8px', color: '#ffd166', fontSize: '11px', lineHeight: 1.4 }}>{problem}</div>
            )}
            {on && !hasSource && !problem && (
                <div style={{ marginTop: '8px', color: '#9090a8', fontSize: '11px' }}>
                    No shader in the slots makes sound right now.
                </div>
            )}
        </div>
    );
};

export default ShaderSoundPanel;
