/**
 * NumberField — a typed value that commits on Enter or blur.
 *
 * Projector setup is arithmetic ("this one shows 0.4..1.0"), so crop and blend values are
 * typed, not dragged. A plain controlled input would clamp each keystroke ("0." → 0), so the
 * text is a draft until the operator is done with it.
 */
import { useState } from 'react';

export interface NumberFieldProps {
    label: string;
    value: number;
    min: number;
    max: number;
    step: number;
    onCommit: (value: number) => void;
}

const show = (v: number) => String(Math.round(v * 10000) / 10000);

export function NumberField({ label, value, min, max, step, onCommit }: NumberFieldProps) {
    const [draft, setDraft] = useState<string | null>(null);
    const commit = (text: string) => {
        const v = parseFloat(text);
        if (Number.isFinite(v)) onCommit(Math.min(max, Math.max(min, v)));
        setDraft(null);
    };
    return (
        <label style={{ display: 'flex', alignItems: 'center', gap: 4 }}>
            <span style={{ minWidth: 40 }}>{label}</span>
            <input
                type="number"
                aria-label={label}
                min={min}
                max={max}
                step={step}
                value={draft ?? show(value)}
                style={{ width: 66 }}
                onChange={(e) => {
                    const text = e.target.value;
                    const v = parseFloat(text);
                    // The spinner and arrow keys land on whole steps: apply those at once.
                    const stepped = (e.nativeEvent as InputEvent).inputType === undefined;
                    if (stepped && Number.isFinite(v)) commit(text);
                    else setDraft(text);
                }}
                onBlur={() => { if (draft !== null) commit(draft); }}
                onKeyDown={(e) => {
                    e.stopPropagation(); // the panel's and the corner editor's keys are not for this field
                    if (e.key === 'Enter' && draft !== null) commit(draft);
                    if (e.key === 'Escape') setDraft(null);
                }}
            />
        </label>
    );
}
