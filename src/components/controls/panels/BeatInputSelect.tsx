import React from 'react';
import type { BusSource } from '../../../services/audioGraph';

/** What Auto-DJ's onset detector listens to (#1950); shown while a run may use it. */
export const BeatInputSelect: React.FC<{ value: BusSource; onChange: (source: BusSource) => void }> = ({ value, onChange }) => (
    <label style={{ fontSize: '12px' }}>
        Listen to
        <select
            className="glass-select"
            aria-label="Beat input"
            value={value}
            onChange={(e) => onChange(e.target.value as BusSource)}
        >
            <option value="mic">Microphone</option>
            <option value="shader">Shader sound (when on)</option>
            <option value="media">Source video</option>
        </select>
    </label>
);
