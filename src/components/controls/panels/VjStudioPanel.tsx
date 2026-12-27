import React, { useState } from 'react';
import { RenderMode, SlotParams } from '../../../renderer/types';
import { SharedChain } from '../../../services/layerChainShare';
import { UseLiveControlReturn } from '../hooks/useLiveControl';
import { LiveControlPanel } from './LiveControlPanel';
import { OscPanel } from './OscPanel';
import type { UseOscControlReturn } from '../hooks/useOscControl';
import type { UseSetRecorderReturn } from '../../../hooks/useSetRecorder';
import { loadMyVjSets, deleteMyVjSet, mergeMyVjSets } from '../../../services/myVjSets';
import { loadVJHistory, clearVJHistory, VJHistoryEntry } from '../../../services/vjHistory';
import { buildVjSetExport, parseVjSetExport, serializeVjSetExport } from '../../../services/vjSetExport';
import { decodeChain } from '../../../services/layerChainShare';
import { shouldShowMidiControls } from '../../../utils/deviceCapabilities';
import type { MyVjSet } from '../../../services/myVjSets';
import type { UseProjectFileReturn } from '../../../hooks/useProjectFile';
import { ProjectFilePanel } from './ProjectFilePanel';
import { usePersistedToggle } from '../../../hooks/usePersistedToggle';
import type { UseOfflineRenderReturn } from '../../../hooks/useOfflineRender';
import { RenderPanel } from './RenderPanel';
import { GridTransitionControls } from './AiVjStudioPanel';
import type { AutoTransitionGridState, AutoTransitionSource } from '../../../types/aiVj';
import type { BusSource } from '../../../services/audioGraph';
import { BeatInputSelect } from './BeatInputSelect';

export interface VjStudioPanelProps {
    studioOpen: boolean;
    setStudioOpen: React.Dispatch<React.SetStateAction<boolean>>;
    modes: RenderMode[];
    slotParams: SlotParams[];
    activeSlot: number;
    setActiveSlot: (index: number) => void;
    liveControl: UseLiveControlReturn;
    osc?: UseOscControlReturn;
    recorder?: UseSetRecorderReturn;
    /** VJ Studio → Render (#1401): offline export of the recorded set. */
    offlineRender?: UseOfflineRenderReturn;
    isAiVjMode: boolean;
    autoTransitionOpen: boolean;
    setAutoTransitionOpen: React.Dispatch<React.SetStateAction<boolean>>;
    autoTransitionEnabled: boolean;
    setAutoTransitionEnabled: React.Dispatch<React.SetStateAction<boolean>>;
    autoTransitionSource: AutoTransitionSource;
    setAutoTransitionSource: React.Dispatch<React.SetStateAction<AutoTransitionSource>>;
    autoTransitionBeatInput: BusSource;
    setAutoTransitionBeatInput: (source: BusSource) => void;
    autoTransitionGrid: AutoTransitionGridState;
    autoTransitionIntervalMs: number;
    setAutoTransitionIntervalMs: React.Dispatch<React.SetStateAction<number>>;
    autoTransitionDurationMs: number;
    setAutoTransitionDurationMs: React.Dispatch<React.SetStateAction<number>>;
    autoTransitionMode: 'randomize' | 'cyclePresets';
    setAutoTransitionMode: React.Dispatch<React.SetStateAction<'randomize' | 'cyclePresets'>>;
    audioReactiveParams?: boolean;
    setAudioReactiveParams?: (enabled: boolean) => void;
    audioReactiveAmount?: number;
    setAudioReactiveAmount?: (amount: number) => void;
    onCopyChainShareLink?: () => void;
    onShareVjSet?: () => void;
    onSaveVjSet?: (name: string) => void;
    onApplySharedChain?: (chain: SharedChain) => void;
    getCurrentChain?: () => SharedChain | null;
    onUpdateStack?: (ids: string[]) => void;
    onUpdateParams?: (params: Record<string, number>[]) => void;
    onGenerateFromVibe?: (vibe: string) => void;
    projectFile: UseProjectFileReturn;
}

function formatDuration(ms: number): string {
    const total = Math.floor(ms / 1000);
    return `${Math.floor(total / 60)}:${String(total % 60).padStart(2, '0')}`;
}

function formatRelativeTime(timestamp: number): string {
    const seconds = Math.floor((Date.now() - timestamp) / 1000);
    if (seconds < 60) return `${seconds}s ago`;
    const minutes = Math.floor(seconds / 60);
    if (minutes < 60) return `${minutes} min ago`;
    const hours = Math.floor(minutes / 60);
    if (hours < 24) return `${hours}h ago`;
    return `${Math.floor(hours / 24)}d ago`;
}

export const VjStudioPanel: React.FC<VjStudioPanelProps> = ({
    studioOpen,
    setStudioOpen,
    modes,
    activeSlot,
    setActiveSlot,
    liveControl,
    osc,
    recorder,
    offlineRender,
    isAiVjMode,
    autoTransitionOpen,
    setAutoTransitionOpen,
    autoTransitionEnabled,
    setAutoTransitionEnabled,
    autoTransitionSource,
    setAutoTransitionSource,
    autoTransitionBeatInput,
    setAutoTransitionBeatInput,
    autoTransitionGrid,
    autoTransitionIntervalMs,
    setAutoTransitionIntervalMs,
    autoTransitionDurationMs,
    setAutoTransitionDurationMs,
    autoTransitionMode,
    setAutoTransitionMode,
    audioReactiveParams = false,
    setAudioReactiveParams,
    audioReactiveAmount = 0.8,
    setAudioReactiveAmount,
    onCopyChainShareLink,
    onShareVjSet,
    onSaveVjSet,
    onApplySharedChain,
    getCurrentChain,
    onUpdateStack,
    onUpdateParams,
    projectFile,
}) => {
    const [historyOpen, setHistoryOpen] = usePersistedToggle('vj.history', false);
    const [setsOpen, setSetsOpen] = usePersistedToggle('vj.sets', false);
    const [shareOpen, setShareOpen] = usePersistedToggle('vj.share', true);
    const [midiOpen, setMidiOpen] = usePersistedToggle('vj.midi', true);
    const [oscOpen, setOscOpen] = usePersistedToggle('vj.osc', () => osc?.oscEnabled ?? false);
    const [renderOpen, setRenderOpen] = usePersistedToggle('vj.render', false);
    // A section restored as open never fires its open handler, so seed its data here.
    const [history, setHistory] = useState<VJHistoryEntry[]>(() => (historyOpen ? loadVJHistory() : []));
    const [myVjSets, setMyVjSets] = useState<MyVjSet[]>(() => (setsOpen ? loadMyVjSets() : []));
    const [vjSetName, setVjSetName] = useState('');
    const [importStatus, setImportStatus] = useState<string | null>(null);
    const [includeTimeline, setIncludeTimeline] = useState(true);
    const fileInputRef = React.useRef<HTMLInputElement>(null);

    const showMidi = shouldShowMidiControls();

    const handleExportJson = () => {
        const chain = getCurrentChain?.();
        if (!chain) {
            setImportStatus('No chain to export');
            return;
        }
        const timeline = includeTimeline && recorder?.recorderState !== 'recording' ? recorder?.timeline ?? undefined : undefined;
        const payload = buildVjSetExport(vjSetName.trim() || 'VJ Set', chain, {
            bindings: liveControl.bindings,
            timeline,
        });
        const blob = new Blob([serializeVjSetExport(payload)], { type: 'application/json' });
        const url = URL.createObjectURL(blob);
        const a = document.createElement('a');
        a.href = url;
        a.download = `${payload.name.replace(/\s+/g, '-').toLowerCase()}.vjset.json`;
        a.click();
        URL.revokeObjectURL(url);
        setImportStatus('Exported JSON');
    };

    const handleImportJson = (file: File) => {
        const reader = new FileReader();
        reader.onload = () => {
            const parsed = parseVjSetExport(String(reader.result ?? ''));
            if (!parsed) {
                setImportStatus('Invalid VJ set file');
                return;
            }
            onApplySharedChain?.(parsed.chain);
            if (parsed.bindings?.length) {
                liveControl.setBindings(parsed.bindings);
            }
            if (parsed.timeline) {
                recorder?.setTimeline(parsed.timeline);
            }
            const imported: MyVjSet = {
                id: crypto.randomUUID(),
                name: parsed.name,
                vibePrompt: parsed.vibePrompt ?? '',
                chainString: parsed.chainString,
                savedAt: parsed.savedAt,
            };
            mergeMyVjSets([imported]);
            setMyVjSets(loadMyVjSets());
            setImportStatus(`Imported "${parsed.name}"${parsed.timeline ? ` (+ ${formatDuration(parsed.timeline.durationMs)} recording)` : ''}`);
        };
        reader.readAsText(file);
    };

    return (
        <div className="control-group glass-panel" style={{ padding: '12px', marginTop: '10px', border: '1px solid rgba(255,215,0,0.25)' }}>
            <div
                className="gold-section-header"
                style={{ fontSize: '13px', marginTop: 0, display: 'flex', alignItems: 'center', justifyContent: 'space-between', cursor: 'pointer' }}
                onClick={() => setStudioOpen(o => !o)}
            >
                <span>🎬 VJ Studio</span>
                <span style={{ transform: studioOpen ? 'rotate(180deg)' : 'rotate(0deg)', transition: 'transform 0.2s' }}>▼</span>
            </div>

            {studioOpen && (
                <div style={{ display: 'flex', flexDirection: 'column', gap: '12px', marginTop: '12px' }}>
                    {/* Slots overview */}
                    <div>
                        <div style={{ fontSize: '11px', color: '#a0a0b0', marginBottom: '6px' }}>Active slots</div>
                        <div style={{ display: 'flex', flexWrap: 'wrap', gap: '6px' }}>
                            {modes.map((mode, i) => (
                                <button
                                    key={i}
                                    type="button"
                                    className={`gold-outline-btn ${activeSlot === i ? 'gold-active' : ''}`}
                                    style={{ fontSize: '10px', padding: '4px 8px' }}
                                    onClick={() => setActiveSlot(i)}
                                    title={mode || 'empty'}
                                >
                                    {i + 1}: {(mode || '—').slice(0, 12)}
                                </button>
                            ))}
                        </div>
                    </div>

                    {/* Transitions */}
                    <div>
                        <div
                            className="gold-section-header"
                            style={{ fontSize: '11px', marginTop: 0, cursor: 'pointer', display: 'flex', justifyContent: 'space-between' }}
                            onClick={() => setAutoTransitionOpen(o => !o)}
                        >
                            <span>Transitions</span>
                            <span>{autoTransitionOpen ? '▼' : '▶'}</span>
                        </div>
                        {autoTransitionOpen && (
                            <div style={{ display: 'flex', flexDirection: 'column', gap: '8px', marginTop: '8px' }}>
                                <label style={{ display: 'flex', justifyContent: 'space-between', fontSize: '12px' }}>
                                    <span>Auto transition</span>
                                    <input
                                        type="checkbox"
                                        checked={autoTransitionEnabled}
                                        onChange={(e) => setAutoTransitionEnabled(e.target.checked)}
                                        disabled={!isAiVjMode}
                                    />
                                </label>
                                <label style={{ fontSize: '12px' }}>
                                    Source
                                    <select className="glass-select" value={autoTransitionSource} onChange={(e) => setAutoTransitionSource(e.target.value as AutoTransitionSource)}>
                                        <option value="timer">Timer</option>
                                        <option value="beat">Audio beat</option>
                                        <option value="grid">Grid (downbeat)</option>
                                    </select>
                                </label>
                                {(autoTransitionSource === 'beat' || (autoTransitionSource === 'grid' && autoTransitionGrid.fallback === 'beat')) && (
                                    <BeatInputSelect value={autoTransitionBeatInput} onChange={setAutoTransitionBeatInput} />
                                )}
                                {autoTransitionSource === 'timer' && (
                                    <label style={{ fontSize: '12px' }}>
                                        Interval: {(autoTransitionIntervalMs / 1000).toFixed(1)}s
                                        <input type="range" min={1000} max={20000} step={250} value={autoTransitionIntervalMs} onChange={(e) => setAutoTransitionIntervalMs(Number(e.target.value))} style={{ width: '100%' }} />
                                    </label>
                                )}
                                {autoTransitionSource === 'grid' ? (
                                    <GridTransitionControls grid={autoTransitionGrid} intervalMs={autoTransitionIntervalMs} setIntervalMs={setAutoTransitionIntervalMs} />
                                ) : (
                                <label style={{ fontSize: '12px' }}>
                                    Duration: {(autoTransitionDurationMs / 1000).toFixed(1)}s
                                    <input type="range" min={0} max={10000} step={100} value={autoTransitionDurationMs} onChange={(e) => setAutoTransitionDurationMs(Number(e.target.value))} style={{ width: '100%' }} />
                                </label>
                                )}
                                <label style={{ fontSize: '12px' }}>
                                    Mode
                                    <select className="glass-select" value={autoTransitionMode} onChange={(e) => setAutoTransitionMode(e.target.value as 'randomize' | 'cyclePresets')}>
                                        <option value="randomize">Randomize</option>
                                        <option value="cyclePresets">Cycle presets</option>
                                    </select>
                                </label>
                            </div>
                        )}
                    </div>

                    {/* Audio reactive */}
                    {setAudioReactiveParams && (
                        <div style={{ fontSize: '12px' }}>
                            <label style={{ display: 'flex', alignItems: 'center', gap: '8px' }}>
                                <input type="checkbox" checked={audioReactiveParams} onChange={(e) => setAudioReactiveParams(e.target.checked)} />
                                <span>Audio-reactive parameters</span>
                            </label>
                            {audioReactiveParams && setAudioReactiveAmount && (
                                <label style={{ display: 'block', marginTop: '8px' }}>
                                    Amount: {audioReactiveAmount.toFixed(2)}
                                    <input type="range" min={0} max={1} step={0.05} value={audioReactiveAmount} onChange={(e) => setAudioReactiveAmount(parseFloat(e.target.value))} style={{ width: '100%' }} />
                                </label>
                            )}
                        </div>
                    )}

                    {/* MIDI */}
                    <div>
                        <div
                            className="gold-section-header"
                            style={{ fontSize: '11px', marginTop: 0, cursor: 'pointer', display: 'flex', justifyContent: 'space-between' }}
                            onClick={() => setMidiOpen(o => !o)}
                        >
                            <span>{showMidi ? 'MIDI & keyboard' : 'Keyboard controls'}</span>
                            <span>{midiOpen ? '▼' : '▶'}</span>
                        </div>
                        {midiOpen && (
                            <LiveControlPanel
                                {...liveControl}
                                modes={modes}
                                learnTarget={liveControl.learnTarget}
                                cancelLearn={liveControl.cancelLearn}
                                confirmLearnBinding={liveControl.confirmLearnBinding}
                                embedded
                            />
                        )}
                        {showMidi && (
                            <div style={{ fontSize: '10px', color: '#a0a0b0', marginTop: '6px' }}>
                                Tip: click 🎛 on a parameter slider to map MIDI without the console.
                            </div>
                        )}
                    </div>

                    {/* OSC */}
                    {osc && (
                        <div>
                            <div
                                className="gold-section-header"
                                style={{ fontSize: '11px', marginTop: 0, cursor: 'pointer', display: 'flex', justifyContent: 'space-between' }}
                                onClick={() => setOscOpen(o => !o)}
                            >
                                <span>OSC{osc.oscStatus === 'open' ? ' ●' : ''}</span>
                                <span>{oscOpen ? '▼' : '▶'}</span>
                            </div>
                            {oscOpen && <OscPanel osc={osc} />}
                        </div>
                    )}

                    {/* Share & export */}
                    <div>
                        <div
                            className="gold-section-header"
                            style={{ fontSize: '11px', marginTop: 0, cursor: 'pointer', display: 'flex', justifyContent: 'space-between' }}
                            onClick={() => setShareOpen(o => !o)}
                        >
                            <span>Share & export</span>
                            <span>{shareOpen ? '▼' : '▶'}</span>
                        </div>
                        {shareOpen && (
                            <div style={{ display: 'flex', flexDirection: 'column', gap: '8px', marginTop: '8px' }}>
                                {onCopyChainShareLink && (
                                    <button type="button" className="gold-outline-btn" style={{ width: '100%', fontSize: '11px' }} onClick={onCopyChainShareLink}>
                                        🔗 Copy chain URL
                                    </button>
                                )}
                                {onShareVjSet && (
                                    <button type="button" className="gold-outline-btn" style={{ width: '100%', fontSize: '11px' }} onClick={onShareVjSet}>
                                        Share VJ set link
                                    </button>
                                )}
                                {recorder && (
                                    <div style={{ display: 'flex', flexDirection: 'column', gap: '6px', padding: '6px', background: 'rgba(20,20,30,0.5)', borderRadius: '4px' }}>
                                        <div style={{ display: 'flex', gap: '6px', alignItems: 'center' }}>
                                            {recorder.recorderState === 'recording' ? (
                                                <button type="button" className="gold-outline-btn gold-active" style={{ flex: 1, fontSize: '11px' }} onClick={recorder.stopRecording}>
                                                    ■ Stop recording
                                                </button>
                                            ) : (
                                                <button type="button" className="gold-outline-btn" style={{ flex: 1, fontSize: '11px' }} onClick={recorder.startRecording} disabled={recorder.recorderState === 'playing'}>
                                                    ● Record set
                                                </button>
                                            )}
                                            {recorder.recorderState === 'playing' ? (
                                                <button type="button" className="gold-outline-btn gold-active" style={{ flex: 1, fontSize: '11px' }} onClick={recorder.stopPlayback}>
                                                    ■ Stop
                                                </button>
                                            ) : (
                                                <button type="button" className="gold-outline-btn" style={{ flex: 1, fontSize: '11px' }} onClick={recorder.startPlayback} disabled={!recorder.timeline || recorder.recorderState === 'recording'}>
                                                    ▶ Play
                                                </button>
                                            )}
                                        </div>
                                        <div style={{ fontSize: '10px', color: '#a0a0b0' }}>
                                            {recorder.recorderState === 'recording' && `Recording ${formatDuration(recorder.elapsedMs)} · ${recorder.timeline?.events.length ?? 0} events`}
                                            {recorder.recorderState === 'playing' && recorder.timeline && `Playing ${formatDuration(recorder.elapsedMs)} / ${formatDuration(recorder.timeline.durationMs)} — grab a slider to override it`}
                                            {recorder.recorderState === 'idle' && (recorder.timeline
                                                ? `Recording: ${formatDuration(recorder.timeline.durationMs)} · ${recorder.timeline.events.length} events${recorder.hitCap ? ' (stopped at size cap)' : ''}`
                                                : 'Record slot shaders + sliders, then play back or export with the set.')}
                                        </div>
                                        {recorder.timeline && (
                                            <label style={{ display: 'flex', alignItems: 'center', gap: '6px', fontSize: '11px' }}>
                                                <input type="checkbox" checked={includeTimeline} onChange={(e) => setIncludeTimeline(e.target.checked)} />
                                                <span>Include recording in Export JSON</span>
                                            </label>
                                        )}
                                    </div>
                                )}
                                <div style={{ display: 'flex', gap: '8px' }}>
                                    <input type="text" className="glass-input" placeholder="Set name for export…" value={vjSetName} onChange={(e) => setVjSetName(e.target.value)} style={{ flex: 1, fontSize: '11px' }} />
                                    <button type="button" className="gold-outline-btn" style={{ fontSize: '11px' }} onClick={handleExportJson} disabled={!getCurrentChain}>
                                        Export JSON
                                    </button>
                                </div>
                                <div style={{ display: 'flex', gap: '8px' }}>
                                    <button type="button" className="gold-outline-btn" style={{ flex: 1, fontSize: '11px' }} onClick={() => fileInputRef.current?.click()}>
                                        Import JSON
                                    </button>
                                    {onSaveVjSet && (
                                        <button
                                            type="button"
                                            className="gold-outline-btn"
                                            style={{ flex: 1, fontSize: '11px' }}
                                            disabled={!vjSetName.trim()}
                                            onClick={() => {
                                                onSaveVjSet(vjSetName.trim());
                                                setMyVjSets(loadMyVjSets());
                                                setVjSetName('');
                                            }}
                                        >
                                            Save to My Sets
                                        </button>
                                    )}
                                </div>
                                <ProjectFilePanel projectFile={projectFile} />
                                <input ref={fileInputRef} type="file" accept=".json,.vjset.json,application/json" style={{ display: 'none' }} onChange={(e) => {
                                    const f = e.target.files?.[0];
                                    if (f) handleImportJson(f);
                                    e.target.value = '';
                                }} />
                                {importStatus && <div style={{ fontSize: '10px', color: '#a0a0b0' }}>{importStatus}</div>}
                            </div>
                        )}
                    </div>

                    {/* Render (#1401): offline, frame-accurate export of the recorded set */}
                    {recorder && offlineRender && (
                        <div>
                            <div
                                className="gold-section-header"
                                style={{ fontSize: '11px', marginTop: 0, cursor: 'pointer', display: 'flex', justifyContent: 'space-between' }}
                                onClick={() => setRenderOpen(o => !o)}
                            >
                                <span>🎞 Render{offlineRender.busy ? ' ●' : ''}</span>
                                <span>{renderOpen ? '▼' : '▶'}</span>
                            </div>
                            {renderOpen && <RenderPanel offline={offlineRender} recorder={recorder} slotCount={modes.length} />}
                        </div>
                    )}

                    {/* My sets */}
                    {onApplySharedChain && (
                        <div>
                            <div
                                className="gold-section-header"
                                style={{ fontSize: '11px', marginTop: 0, cursor: 'pointer', display: 'flex', justifyContent: 'space-between' }}
                                onClick={() => {
                                    setSetsOpen(o => !o);
                                    if (!setsOpen) setMyVjSets(loadMyVjSets());
                                }}
                            >
                                <span>My VJ sets</span>
                                <span>{setsOpen ? '▼' : '▶'}</span>
                            </div>
                            {setsOpen && (
                                <div style={{ maxHeight: '160px', overflowY: 'auto', marginTop: '8px' }}>
                                    {myVjSets.length === 0 && <div style={{ fontSize: '11px', color: '#a0a0b0' }}>No saved sets</div>}
                                    {myVjSets.map(set => (
                                        <div key={set.id} style={{ display: 'flex', gap: '6px', marginBottom: '6px', fontSize: '11px' }}>
                                            <span style={{ flex: 1, color: '#ffd700' }}>{set.name}</span>
                                            <button type="button" className="gold-outline-btn" style={{ fontSize: '10px', padding: '2px 6px' }} onClick={() => {
                                                const chain = decodeChain(set.chainString);
                                                if (chain) onApplySharedChain(chain);
                                            }}>Load</button>
                                            <button type="button" className="gold-outline-btn" style={{ fontSize: '10px', padding: '2px 6px' }} onClick={() => {
                                                deleteMyVjSet(set.id);
                                                setMyVjSets(loadMyVjSets());
                                            }}>✕</button>
                                        </div>
                                    ))}
                                </div>
                            )}
                        </div>
                    )}

                    {/* History */}
                    <div>
                        <div
                            className="gold-section-header"
                            style={{ fontSize: '11px', marginTop: 0, cursor: 'pointer', display: 'flex', justifyContent: 'space-between' }}
                            onClick={() => {
                                setHistoryOpen(o => !o);
                                if (!historyOpen) setHistory(loadVJHistory());
                            }}
                        >
                            <span>VJ history</span>
                            <span>{historyOpen ? '▼' : '▶'}</span>
                        </div>
                        {historyOpen && (
                            <div style={{ maxHeight: '160px', overflowY: 'auto', marginTop: '8px' }}>
                                {history.length === 0 && <div style={{ fontSize: '11px', color: '#a0a0b0' }}>No history yet</div>}
                                {history.map(entry => (
                                    <div key={entry.id} style={{ marginBottom: '8px', fontSize: '11px', padding: '6px', background: 'rgba(20,20,30,0.5)', borderRadius: '4px' }}>
                                        <div style={{ color: '#ffd700' }}>{entry.vibeText.slice(0, 40)}…</div>
                                        <div style={{ color: '#888', fontSize: '10px' }}>{formatRelativeTime(entry.timestamp)}</div>
                                        <button type="button" className="gold-outline-btn" style={{ fontSize: '10px', marginTop: '4px', width: '100%' }} onClick={() => {
                                            onUpdateStack?.(entry.shaderIds);
                                            onUpdateParams?.(entry.params);
                                        }}>Restore</button>
                                    </div>
                                ))}
                                <button type="button" className="gold-outline-btn" style={{ fontSize: '10px', width: '100%' }} onClick={() => { clearVJHistory(); setHistory([]); }}>Clear history</button>
                            </div>
                        )}
                    </div>
                </div>
            )}
        </div>
    );
};

export default VjStudioPanel;
