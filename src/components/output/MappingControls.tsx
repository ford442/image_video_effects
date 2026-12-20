/**
 * MappingControls — what part of the program an output shows (docs/STAGE_OUTPUTS.md).
 */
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

export function MappingControls({ config, patch }: MappingControlsProps) {
    return (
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
    );
}
