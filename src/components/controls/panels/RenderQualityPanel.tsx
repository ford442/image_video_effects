import React from 'react';
import { RenderQualityMode } from '../../../config/performancePolicy';
import { formatLabel, InternalColorFormat } from '../../../config/formatPolicy';
import { HDR_NITS_LIMITS, type HdrToneMapSettings } from '../../../services/hdrOutput';
import type { PresentQuality, PresentQualitySettings, UpscaleMode } from '../../../services/presentQuality';

export interface RenderQualityPanelProps {
  qualityMode: RenderQualityMode;
  onQualityChange: (mode: RenderQualityMode) => void;
  maxActiveSlots: number;
  internalResolution: number;
  scale: number;
  adaptive: boolean;
  targetFps: number;
  colorFormat?: InternalColorFormat;
  estimatedTextureMiB?: number;
  requestedColorFormat?: InternalColorFormat;
  fp32Pinned?: boolean;
  fp32PinnedBy?: string[];
  maxPassesPerFrame?: number;
  historyLayers?: number;
  workingSizeCap?: number;
  sourceAutoExposure?: boolean;
  onSourceAutoExposureChange?: (enabled: boolean) => void;
  sourceAutoExposureDisabled?: boolean;
  /** Wide-gamut (Display P3) canvas output; default off. */
  displayP3?: boolean;
  onDisplayP3Change?: (enabled: boolean) => void;
  displayP3Disabled?: boolean;
  /** Applied-state / fallback explanation shown under the toggle. */
  displayP3Status?: string;
  /** The canvas is HDR (rgba16float + extended): show the paper white / peak tonemap (#1512). */
  hdrActive?: boolean;
  hdrToneMap?: HdrToneMapSettings;
  onHdrToneMapChange?: (settings: HdrToneMapSettings) => void;
  /** Dither and upscale filter of the present pass (docs/COLOR_PIPELINE.md). */
  presentQuality?: PresentQuality;
  onPresentQualityChange?: (change: Partial<PresentQualitySettings>) => void;
  presentQualityDisabled?: boolean;
}

const MODES: Array<{ id: RenderQualityMode; label: string; hint: string }> = [
  { id: 'battery', label: '🔋 Battery', hint: '0.5× · FP16 · 1 slot · 30 FPS' },
  { id: 'balanced', label: '⚖️ Balanced', hint: '0.75× · FP16 · 2 slots · 60 FPS' },
  { id: 'ultra', label: '✨ Ultra', hint: '1.0× · FP32 · 3 slots · full res' },
  { id: 'auto', label: '🎯 Auto', hint: 'Adapts scale to hold 30/60 FPS' },
];

export const RenderQualityPanel: React.FC<RenderQualityPanelProps> = ({
  qualityMode,
  onQualityChange,
  maxActiveSlots,
  internalResolution,
  scale,
  adaptive,
  targetFps,
  colorFormat = 'rgba32float',
  estimatedTextureMiB,
  requestedColorFormat,
  fp32Pinned = false,
  fp32PinnedBy = [],
  maxPassesPerFrame,
  historyLayers,
  workingSizeCap,
  sourceAutoExposure = false,
  onSourceAutoExposureChange,
  sourceAutoExposureDisabled = false,
  displayP3 = false,
  onDisplayP3Change,
  displayP3Disabled = false,
  displayP3Status,
  hdrActive = false,
  hdrToneMap,
  onHdrToneMapChange,
  presentQuality,
  onPresentQualityChange,
  presentQualityDisabled = false,
}) => (
  <div className="control-group glass-panel" style={{ padding: '12px' }}>
    <div className="gold-section-header" style={{ fontSize: '12px', marginTop: 0 }}>
      Render Quality
    </div>
    <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '6px', marginTop: '8px' }}>
      {MODES.map((mode) => (
        <button
          key={mode.id}
          type="button"
          onClick={() => onQualityChange(mode.id)}
          title={mode.hint}
          style={{
            fontSize: '11px',
            padding: '8px 6px',
            borderRadius: '6px',
            cursor: 'pointer',
            border: `1px solid ${qualityMode === mode.id ? '#FFD700' : 'rgba(255,215,0,0.25)'}`,
            background: qualityMode === mode.id ? 'rgba(255,215,0,0.18)' : 'rgba(0,0,0,0.2)',
            color: qualityMode === mode.id ? '#FFD700' : '#c0c0d0',
          }}
        >
          {mode.label}
        </button>
      ))}
    </div>
    <div style={{ fontSize: '10px', color: '#9090a8', marginTop: '8px', lineHeight: 1.5 }}>
      Tier: {qualityMode}
      {' · '}
      Internal: {internalResolution}² ({Math.round(scale * 100)}%)
      {' · '}
      {formatLabel(colorFormat)} ({colorFormat})
      {estimatedTextureMiB !== undefined && ` · ~${estimatedTextureMiB} MiB tex`}
      {historyLayers !== undefined &&
        ` · history ${internalResolution}²×${historyLayers}${workingSizeCap === 1024 ? ' (VRAM cap 1024)' : ''}`}
      {' · '}
      Slots: {maxActiveSlots}
      {maxPassesPerFrame !== undefined && ` · ≤${maxPassesPerFrame} passes/frame`}
      {adaptive && ` · Auto ${targetFps} FPS`}
    </div>
    {onSourceAutoExposureChange && (
      <label
        style={{
          display: 'flex',
          alignItems: 'center',
          gap: '8px',
          marginTop: '10px',
          fontSize: '11px',
          color: sourceAutoExposureDisabled ? '#707088' : '#c0c0d0',
          cursor: sourceAutoExposureDisabled ? 'not-allowed' : 'pointer',
        }}
      >
        <input
          type="checkbox"
          checked={sourceAutoExposure}
          disabled={sourceAutoExposureDisabled}
          onChange={(e) => onSourceAutoExposureChange(e.target.checked)}
          data-testid="source-auto-exposure-toggle"
        />
        Auto exposure (source)
      </label>
    )}
    {presentQuality && onPresentQualityChange && (
      <div style={{ marginTop: '10px', fontSize: '11px', color: presentQualityDisabled ? '#707088' : '#c0c0d0' }}>
        <label
          style={{ display: 'flex', alignItems: 'center', gap: '8px', cursor: presentQualityDisabled ? 'not-allowed' : 'pointer' }}
          title="Adds ±1 step of fine noise to the picture so slow gradients do not show bands. Not used on an HDR canvas."
        >
          <input
            type="checkbox"
            checked={presentQuality.dither}
            disabled={presentQualityDisabled}
            onChange={(e) => onPresentQualityChange({ dither: e.target.checked })}
            data-testid="dither-toggle"
          />
          Dither (hides banding)
        </label>
        <label
          style={{ display: 'flex', alignItems: 'center', gap: '8px', marginTop: '6px' }}
          title="How the picture is enlarged when it renders below the canvas or stage size. Sharp costs a little more GPU time."
        >
          Upscale
          <select
            value={presentQuality.upscale}
            disabled={presentQualityDisabled}
            onChange={(e) => onPresentQualityChange({ upscale: e.target.value as UpscaleMode })}
            data-testid="upscale-select"
          >
            <option value="bilinear">Bilinear</option>
            <option value="sharp">Sharp</option>
          </select>
        </label>
      </div>
    )}
    {onDisplayP3Change && (
      <>
        <label
          style={{
            display: 'flex',
            alignItems: 'center',
            gap: '8px',
            marginTop: '10px',
            fontSize: '11px',
            color: displayP3Disabled ? '#707088' : '#c0c0d0',
            cursor: displayP3Disabled ? 'not-allowed' : 'pointer',
          }}
          title="Wide-gamut canvas output. Affects the on-screen canvas; encoded recordings carry no color metadata."
        >
          <input
            type="checkbox"
            checked={displayP3}
            disabled={displayP3Disabled}
            onChange={(e) => onDisplayP3Change(e.target.checked)}
            data-testid="display-p3-toggle"
          />
          Wide-gamut output (Display P3)
        </label>
        {displayP3Status && (
          <div
            data-testid="display-p3-status"
            style={{ fontSize: '10px', color: '#9090a8', marginTop: '2px', lineHeight: 1.4 }}
          >
            {displayP3Status}
          </div>
        )}
        {hdrActive && hdrToneMap && onHdrToneMapChange && (
          <div data-testid="hdr-tonemap" style={{ marginTop: '6px', fontSize: '11px', color: '#c0c0d0' }}>
            {([
              ['paperWhiteNits', 'Paper white'],
              ['peakNits', 'Peak'],
            ] as const).map(([key, label]) => (
              <label key={key} style={{ display: 'block', marginTop: '4px' }}>
                {label}: {Math.round(hdrToneMap[key])} nits
                <input
                  type="range"
                  className="glass-range"
                  aria-label={`HDR ${label.toLowerCase()} (nits)`}
                  min={HDR_NITS_LIMITS.min}
                  max={key === 'paperWhiteNits' ? 1000 : 4000}
                  step={key === 'paperWhiteNits' ? 1 : 10}
                  value={hdrToneMap[key]}
                  onChange={(e) => onHdrToneMapChange({ ...hdrToneMap, [key]: Number(e.target.value) })}
                  style={{ width: '100%' }}
                />
              </label>
            ))}
          </div>
        )}
      </>
    )}
    {maxPassesPerFrame !== undefined && (
      <div style={{ fontSize: '10px', color: '#808098', marginTop: '4px', lineHeight: 1.4 }}>
        Pass budget caps Tier C graph dispatches per frame (battery 4 / balanced 8 / ultra 16).
        Over budget, iterative repeats shrink first so the color write still lands.
        7-pass stacks like Ripple Tank need balanced+ for full Jacobi; Photonic Caustics (4) fits battery.
      </div>
    )}
    {fp32Pinned && (
      <div
        style={{ fontSize: '10px', color: '#ffd166', marginTop: '4px', lineHeight: 1.4 }}
        title={
          `Tier requested ${requestedColorFormat ?? 'rgba16float'}; storage held at rgba32float by: `
          + (fp32PinnedBy.length ? fp32PinnedBy.join(', ') : 'an FP32-required shader')
        }
      >
        ⚠ FP32 pinned — precision-critical shader active
        {requestedColorFormat && requestedColorFormat !== colorFormat
          && ` (tier wanted ${formatLabel(requestedColorFormat)})`}
      </div>
    )}
  </div>
);

export default RenderQualityPanel;
