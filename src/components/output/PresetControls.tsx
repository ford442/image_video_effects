/**
 * PresetControls — save the whole rig per venue, restore it, move it between machines as a
 * JSON file (docs/STAGE_OUTPUTS.md, "Rig presets").
 */
import { useRef, useState } from 'react';
import { CalibrationPresetStore, MAX_PRESET_FILE_BYTES, MAX_PRESET_NAME, presetFilename } from '../../output/calibrationPresets';
import type { StageController } from '../../output/stageController';

export interface PresetControlsProps {
    controller: StageController;
    /** How many outputs have a window: there is no rig to save without one. */
    openOutputs: number;
}

function download(filename: string, contents: string): void {
    const url = URL.createObjectURL(new Blob([contents], { type: 'application/json' }));
    const a = document.createElement('a');
    a.href = url;
    a.download = filename;
    a.click();
    URL.revokeObjectURL(url);
}

export function PresetControls({ controller, openOutputs }: PresetControlsProps) {
    const [store] = useState(() => new CalibrationPresetStore());
    const [names, setNames] = useState(() => store.list());
    const [selected, setSelected] = useState('');
    const [name, setName] = useState('');
    const [notes, setNotes] = useState<string[]>([]);
    const fileRef = useRef<HTMLInputElement>(null);
    const typed = name.trim();

    const refresh = (select: string) => {
        setNames(store.list());
        setSelected(select);
    };
    const save = () => {
        if (!store.save(typed, controller.rig())) {
            setNotes(['Could not save this preset (storage is blocked or full).']);
            return;
        }
        refresh(typed);
        setName('');
        setNotes([`Saved "${typed}" (${openOutputs} output${openOutputs === 1 ? '' : 's'}).`]);
    };
    const restore = () => {
        const preset = store.load(selected);
        if (!preset) return;
        const { live, parked, skipped } = controller.applyRig(preset.outputs);
        setNotes([
            `Restored "${selected}"${live.length > 0 ? ` on ${live.join(', ')}` : ''}.`,
            ...(parked.length > 0 ? [`${parked.join(', ')}: no window open. Use Reopen outputs to bring it up calibrated.`] : []),
            ...(skipped.length > 0 ? [`${skipped.join(', ')}: skipped, the output limit is reached.`] : []),
        ]);
    };
    const exportSelected = () => {
        const contents = store.exportPreset(selected);
        if (contents) download(presetFilename(selected), contents);
    };
    const importFile = async (file: File) => {
        if (file.size > MAX_PRESET_FILE_BYTES) {
            setNotes(['This file is too large to be a calibration preset.']);
            return;
        }
        let text: string;
        try {
            text = await file.text();
        } catch {
            setNotes(['The file could not be read.']);
            return;
        }
        const result = store.importPresets(text);
        if (result.added[0]) refresh(result.added[0]);
        setNotes([
            result.error ?? `Imported ${result.added.map((n) => `"${n}"`).join(', ')}. Press Restore to use it.`,
            ...result.warnings,
        ]);
    };

    return (
        <fieldset style={{ border: '1px solid #2a2a38', borderRadius: 6, padding: 8, marginTop: 8 }}>
            <legend title="Every open output's corners, crop, blend, mesh and colour, saved together. Kept in this browser, apart from the project file.">
                Rig presets
            </legend>
            <div style={{ display: 'flex', gap: 6, flexWrap: 'wrap', alignItems: 'center' }}>
                <input aria-label="Preset name" placeholder="Venue name" value={name} maxLength={MAX_PRESET_NAME} style={{ width: 130 }}
                    onChange={(e) => setName(e.target.value)} />
                <button disabled={!typed || openOutputs === 0} onClick={save}>{names.includes(typed) ? 'Overwrite rig' : 'Save rig'}</button>
                <select aria-label="Rig preset" value={selected} onChange={(e) => setSelected(e.target.value)}>
                    <option value="">Choose a preset…</option>
                    {names.map((n) => <option key={n} value={n}>{n}</option>)}
                </select>
                <button disabled={!selected} onClick={restore}>Restore rig</button>
                <button disabled={!selected} onClick={exportSelected}>Export JSON</button>
                <button disabled={!selected} onClick={() => {
                    const removed = store.remove(selected);
                    refresh(removed ? '' : selected);
                    setNotes([removed ? `Deleted "${selected}".` : `Could not delete "${selected}".`]);
                }}>Delete preset</button>
                <button onClick={() => fileRef.current?.click()}>Import JSON</button>
                <input ref={fileRef} type="file" accept=".json,application/json" aria-label="Import preset file" hidden
                    onChange={(e) => {
                        const file = e.target.files?.[0];
                        e.target.value = '';
                        if (file) void importFile(file);
                    }} />
            </div>
            {notes.length > 0 ? (
                <div role="status" aria-label="Preset status" style={{ color: '#e0b84a', marginTop: 4 }}>
                    {notes.map((n, i) => <div key={i}>{n}</div>)}
                </div>
            ) : null}
        </fieldset>
    );
}
