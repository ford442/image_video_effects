import React, { useSyncExternalStore } from 'react';
import {
    restoreAction,
    showModeSettings,
    showModeStatus,
    updateShowModeSettings,
    type WakeLockPreference,
} from '../../../showMode/showModeStore';
import { SESSION_ID } from '../../../services/session/sessionId';
import { describeContents, snapshotSavedAt } from '../../showMode/describeSnapshot';

const labelStyle: React.CSSProperties = { display: 'flex', alignItems: 'center', gap: '8px', color: '#c0c0d0', fontSize: '13px' };
const noteStyle: React.CSSProperties = { color: '#9090a8', fontSize: '11px', lineHeight: 1.4, margin: '6px 0' };

/** Show mode, the wake lock setting and the session snapshots (docs/SHOW_MODE.md). */
export const ShowModePanel: React.FC = () => {
    const settings = useSyncExternalStore(showModeSettings.subscribe, showModeSettings.get);
    const status = useSyncExternalStore(showModeStatus.subscribe, showModeStatus.get);
    const restore = useSyncExternalStore(restoreAction.subscribe, restoreAction.get);
    return (
        <div className="control-group glass-panel" style={{ padding: '12px' }} data-testid="show-mode-panel">
            <label style={labelStyle}>
                <input
                    type="checkbox"
                    role="switch"
                    className="gold-checkbox"
                    checked={settings.showMode}
                    onChange={(e) => updateShowModeSettings({ showMode: e.target.checked })}
                    data-testid="show-mode-toggle"
                />
                Show mode
            </label>
            <div style={noteStyle}>Keeps the display awake, asks before the page closes, and shows a status pill.</div>
            <label style={labelStyle}>
                Keep display awake
                <select
                    value={settings.wakeLock}
                    disabled={settings.showMode || status.wakeLock === 'unsupported'}
                    onChange={(e) => updateShowModeSettings({ wakeLock: e.target.value as WakeLockPreference })}
                    data-testid="wake-lock-select"
                >
                    <option value="auto">While on stage or full screen</option>
                    <option value="on">Always</option>
                    <option value="off">Never</option>
                </select>
            </label>
            {status.wakeLock === 'unsupported' && (
                <div style={noteStyle}>This browser cannot keep the display awake. Turn off sleep in the system settings.</div>
            )}
            <div style={{ ...labelStyle, marginTop: '12px' }}>Session snapshots</div>
            {status.saveError && <div role="status" style={{ ...noteStyle, color: '#ffb347' }}>{status.saveError}</div>}
            {status.snapshots.length === 0
                ? <div style={noteStyle}>Changes are saved here every few seconds.</div>
                : (
                    <ul style={{ listStyle: 'none', margin: '6px 0 0', padding: 0 }} data-testid="session-snapshots">
                        {status.snapshots.map((s) => (
                            <li key={s.id} style={{ ...noteStyle, display: 'flex', alignItems: 'center', gap: '8px' }}>
                                <span style={{ flex: 1 }}>
                                    {snapshotSavedAt(s)}: {describeContents(s.contents)}
                                    {s.restoringBy !== undefined && s.restoringBy !== SESSION_ID && ' (the last restore did not finish)'}
                                </span>
                                <button type="button" className="gold-outline-btn" disabled={!restore} onClick={() => restore?.(s)}>
                                    Restore
                                </button>
                            </li>
                        ))}
                    </ul>
                )}
        </div>
    );
};

export default ShowModePanel;
