import React from 'react';

export interface RecordingSharePanelProps {
    isRecording: boolean;
    recordingCountdown: number;
    onStartRecording?: () => void;
    onStopRecording?: () => void;
    onTakeScreenshot?: () => void;
    /** Opt-in WebCodecs encode; MediaRecorder stays the default and the fallback. */
    gpuEncode?: boolean;
    gpuEncodeAvailable?: boolean;
    onGpuEncodeChange?: (enabled: boolean) => void;
    /** Shader sound is playing, so a clip can have it (#1952). */
    shaderSoundLive?: boolean;
    includeSound?: boolean;
    onIncludeSoundChange?: (include: boolean) => void;
}

export const RecordingSharePanel: React.FC<RecordingSharePanelProps> = ({
    isRecording,
    recordingCountdown,
    onStartRecording,
    onStopRecording,
    onTakeScreenshot,
    gpuEncode = false,
    gpuEncodeAvailable = false,
    onGpuEncodeChange,
    shaderSoundLive = false,
    includeSound = true,
    onIncludeSoundChange,
}) => (
    <div className="glass-panel" style={{ padding: '15px', marginBottom: '15px' }}>
        <button
            onClick={isRecording ? onStopRecording : onStartRecording}
            className={`record-btn-gold ${isRecording ? 'recording' : ''}`}
            disabled={isRecording && recordingCountdown <= 0}
        >
            {isRecording ? (
                <>
                    <span>⏹️</span>
                    <span>Recording {recordingCountdown}s</span>
                    <span className="gold-spinner"></span>
                </>
            ) : (
                <>
                    <span>⏺️</span>
                    <span>Record 8s Clip</span>
                </>
            )}
        </button>

        {onTakeScreenshot && (
            <button
                type="button"
                onClick={onTakeScreenshot}
                className="gold-outline-btn"
                style={{ width: '100%', marginTop: '10px' }}
                disabled={isRecording}
            >
                📸 Save Screenshot
            </button>
        )}

        {isRecording && (
            <div style={{ marginTop: '10px', height: '4px', background: 'rgba(255,255,255,0.1)', borderRadius: '2px', overflow: 'hidden' }}>
                <div
                    style={{
                        height: '100%',
                        background: 'linear-gradient(90deg, #FFD700, #D4AF37)',
                        transition: 'width 0.3s ease',
                        width: `${((8 - recordingCountdown) / 8) * 100}%`,
                    }}
                />
            </div>
        )}

        {shaderSoundLive && onIncludeSoundChange && (
            <label
                style={{ display: 'flex', alignItems: 'center', gap: '6px', fontSize: '12px', marginTop: '10px' }}
                title="Record the shader sound with the picture, at full level whatever the volume is set to."
            >
                <input
                    type="checkbox"
                    checked={includeSound}
                    disabled={isRecording}
                    onChange={(e) => onIncludeSoundChange(e.target.checked)}
                />
                Include shader sound
            </label>
        )}

        {onGpuEncodeChange && (
            <label
                style={{ display: 'flex', alignItems: 'center', gap: '6px', fontSize: '12px', marginTop: '10px', opacity: gpuEncodeAvailable ? 1 : 0.5 }}
                title={gpuEncodeAvailable
                    ? 'Encode with WebCodecs (WebM). Falls back to MediaRecorder if the renderer or codec is unavailable. The WASM renderer always uses WebCodecs when the browser has it.'
                    : 'WebCodecs VideoEncoder is not available in this browser.'}
            >
                <input
                    type="checkbox"
                    checked={gpuEncode && gpuEncodeAvailable}
                    disabled={!gpuEncodeAvailable || isRecording}
                    onChange={(e) => onGpuEncodeChange(e.target.checked)}
                />
                GPU encode (experimental)
            </label>
        )}

        <div style={{ fontSize: '11px', color: '#a0a0b0', textAlign: 'center', marginTop: '8px' }}>
            Capture & share your creation
        </div>
    </div>
);

export default RecordingSharePanel;
