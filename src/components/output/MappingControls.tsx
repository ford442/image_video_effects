/**
 * MappingControls — what part of the program an output shows, and its soft edges
 * (docs/STAGE_OUTPUTS.md).
 */
import { BLEND_RANGES, DEFAULT_BLEND, type OutputBlend } from '../../output/edgeBlend';
import { FULL_CROP, setCropField, type OutputConfig, type OutputCrop } from '../../output/outputConfig';
import { NumberField } from './NumberField';

export interface MappingControlsProps {
    config: OutputConfig;
    patch: (fn: (c: OutputConfig) => OutputConfig) => void;
}

const CROP_FIELDS: ReadonlyArray<{ key: keyof OutputCrop; label: string; min: number }> = [
    { key: 'x', label: 'Crop X', min: 0 },
    { key: 'y', label: 'Crop Y', min: 0 },
    { key: 'width', label: 'Crop W', min: 0.01 },
    { key: 'height', label: 'Crop H', min: 0.01 },
];

const EDGES: ReadonlyArray<{ key: 'left' | 'right' | 'top' | 'bottom'; label: string; axis: 'width' | 'height' }> = [
    { key: 'left', label: 'Left', axis: 'width' },
    { key: 'right', label: 'Right', axis: 'width' },
    { key: 'top', label: 'Top', axis: 'height' },
    { key: 'bottom', label: 'Bottom', axis: 'height' },
];

const SHAPE: ReadonlyArray<{ key: 'curve' | 'gamma' | 'blackLift'; label: string; step: number; title: string }> = [
    { key: 'curve', label: 'Curve', step: 0.1, title: '1 = straight ramp, 2 = smooth. Matching outputs add up either way.' },
    { key: 'gamma', label: 'Blend gamma', step: 0.05, title: 'The projector\'s gamma. 2.2 unless the middle of the overlap looks brighter or darker than the rest.' },
    { key: 'blackLift', label: 'Black lift', step: 0.005, title: 'Show a black picture and raise this until the black outside the overlap matches the black inside it.' },
];

function BlendControls({ config, patch }: MappingControlsProps) {
    const { blend, crop } = config;
    const set = (key: keyof OutputBlend, value: number) => patch((c) => ({ ...c, blend: { ...c.blend, [key]: value } }));
    const tooWide = blend.left + blend.right > 1 || blend.top + blend.bottom > 1;
    return (
        <fieldset style={{ border: '1px solid #2a2a38', borderRadius: 4, padding: 6 }}>
            <legend title="Soft edges where this output overlaps another. A width is a fraction of this output's picture: overlap ÷ crop width.">
                Edge blend
            </legend>
            {EDGES.map((edge) => (
                <div key={edge.key} style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
                    <NumberField label={edge.label} value={blend[edge.key]} min={0} max={1} step={0.005}
                        onCommit={(v) => set(edge.key, v)} />
                    {blend[edge.key] > 0
                        ? <span style={{ color: '#888' }}>= {(blend[edge.key] * crop[edge.axis]).toFixed(3)} of the program</span>
                        : null}
                </div>
            ))}
            {tooWide ? <div style={{ color: '#e0b84a' }}>Opposite ramps cross: this output cannot add up with its neighbours.</div> : null}
            {SHAPE.map((f) => (
                <label key={f.key} title={f.title} style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
                    <span style={{ width: 70 }}>{f.label}</span>
                    <input type="range" aria-label={f.label} min={BLEND_RANGES[f.key][0]} max={BLEND_RANGES[f.key][1]} step={f.step}
                        value={blend[f.key]} onChange={(e) => set(f.key, parseFloat(e.target.value))} />
                    <span style={{ width: 36, textAlign: 'right' }}>{blend[f.key].toFixed(f.key === 'blackLift' ? 3 : 2)}</span>
                </label>
            ))}
            <button style={{ marginTop: 4 }} onClick={() => patch((c) => ({ ...c, blend: { ...DEFAULT_BLEND } }))}>Hard edges</button>
        </fieldset>
    );
}

export function MappingControls({ config, patch }: MappingControlsProps) {
    return (
        <>
        <fieldset style={{ border: '1px solid #2a2a38', borderRadius: 4, padding: 6 }}>
            <legend title="Which part of the program this output shows (0..1). Two projectors sharing a wide picture each take a slice, overlapping a little.">
                Program crop
            </legend>
            <div style={{ display: 'grid', gridTemplateColumns: 'auto auto', gap: 4 }}>
                {CROP_FIELDS.map((f) => (
                    <NumberField key={f.key} label={f.label} value={config.crop[f.key]} min={f.min} max={1} step={0.005}
                        onCommit={(v) => patch((c) => ({ ...c, crop: setCropField(c.crop, f.key, v) }))} />
                ))}
            </div>
            <button style={{ marginTop: 4 }} onClick={() => patch((c) => ({ ...c, crop: { ...FULL_CROP } }))}>Whole program</button>
        </fieldset>
        <BlendControls config={config} patch={patch} />
        </>
    );
}
