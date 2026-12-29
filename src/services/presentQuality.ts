/**
 * presentQuality.ts
 *
 * The two user settings of the last step of a frame (docs/COLOR_PIPELINE.md):
 *
 *   dither   ±1 code of noise after the encode, so slow gradients do not band on
 *            an 8-bit canvas. Default on. An HDR (rgba16float) canvas never dithers.
 *   upscale  how the working texture is enlarged to the canvas and to stage outputs:
 *            'bilinear', or 'sharp' (Catmull-Rom + a light contrast-adaptive sharpen).
 *            Unset follows the adapter: 'sharp' on discrete GPUs, 'bilinear' elsewhere.
 *
 * Persisted per browser (localStorage). Only what the user chose is stored, so an
 * untouched upscale setting keeps following the adapter.
 */

import type { AdapterGpuType } from '../config/formatPolicy';
import { DEFAULT_HDR_TONE_MAP, hdrToneMapUniform, type HdrToneMapSettings } from './hdrOutput';

export type UpscaleMode = 'bilinear' | 'sharp';

export interface PresentQualitySettings {
  dither: boolean;
  /** null: the adapter's default (defaultUpscaleMode). */
  upscale: UpscaleMode | null;
}

/** The settings resolved for one adapter: what the present passes are told. */
export interface PresentQuality {
  dither: boolean;
  upscale: UpscaleMode;
}

export const PRESENT_QUALITY_STORAGE_KEY = 'px_present_quality';

export const DEFAULT_PRESENT_QUALITY: PresentQualitySettings = { dither: true, upscale: null };

/** Gain of the sharpen in 'sharp' mode (presentWgsl.ts); its contrast term only lowers it. */
export const SHARP_UPSCALE_STRENGTH = 0.5;

/** 12 texel loads per output pixel instead of 4: the default only where they are cheap. */
export function defaultUpscaleMode(adapterGpuType: AdapterGpuType | undefined): UpscaleMode {
  return adapterGpuType === 'discrete' ? 'sharp' : 'bilinear';
}

export function normalizePresentQuality(raw: Partial<PresentQualitySettings> | null | undefined): PresentQualitySettings {
  return {
    dither: typeof raw?.dither === 'boolean' ? raw.dither : DEFAULT_PRESENT_QUALITY.dither,
    upscale: raw?.upscale === 'bilinear' || raw?.upscale === 'sharp' ? raw.upscale : null,
  };
}

export function resolvePresentQuality(
  settings: PresentQualitySettings,
  adapterGpuType: AdapterGpuType | undefined,
): PresentQuality {
  return { dither: settings.dither, upscale: settings.upscale ?? defaultUpscaleMode(adapterGpuType) };
}

/** The dither amount the present passes take as a uniform. */
export function ditherAmount(quality: PresentQuality): number {
  return quality.dither ? 1 : 0;
}

/** `px_sharpness` of presentWgsl.ts, compiled into the present pipelines: 0 is bilinear. */
export function upscaleSharpness(quality: PresentQuality): number {
  return quality.upscale === 'sharp' ? SHARP_UPSCALE_STRENGTH : 0;
}

/** Fragment-stage pipeline constants of every present pass that samples with `px_sample`. */
export function presentConstants(sharpness: number): Record<string, number> {
  return { px_sharpness: sharpness };
}

/** The blit's `presentParams` vec4: x exposure, y headroom (HDR), z dither, w unused. */
export function presentParamsUniform(
  quality: PresentQuality,
  hdr: HdrToneMapSettings = DEFAULT_HDR_TONE_MAP,
): Float32Array<ArrayBuffer> {
  const params = hdrToneMapUniform(hdr);
  params[2] = ditherAmount(quality);
  return params;
}

export function loadPresentQuality(): PresentQualitySettings {
  if (typeof localStorage === 'undefined') return { ...DEFAULT_PRESENT_QUALITY };
  try {
    const raw = localStorage.getItem(PRESENT_QUALITY_STORAGE_KEY);
    return normalizePresentQuality(raw ? (JSON.parse(raw) as Partial<PresentQualitySettings>) : null);
  } catch {
    return { ...DEFAULT_PRESENT_QUALITY };
  }
}

export function savePresentQuality(settings: PresentQualitySettings): void {
  if (typeof localStorage === 'undefined') return;
  try {
    localStorage.setItem(PRESENT_QUALITY_STORAGE_KEY, JSON.stringify(normalizePresentQuality(settings)));
  } catch {
    // ignore quota / privacy errors
  }
}
