/**
 * Internal color storage format tiers — see docs/FORMAT_TIERS.md.
 * Keep numeric / enum mapping in sync with wasm_renderer/performance_policy.h.
 */

import { inferAdapterGpuType, readAdapterIdentity } from './adapterIdentity';
import { scopeFailed, withValidationScope } from '../renderer/webgpu/validationScope';
import type { RenderQualityMode } from './performancePolicy';

export type InternalColorFormat = 'rgba32float' | 'rgba16float';

export type AdapterGpuType = 'discrete' | 'integrated' | 'cpu' | 'unknown';

export interface DeviceFormatCapabilities {
  adapterGpuType: AdapterGpuType;
  isMobile: boolean;
  /** Measured 1×1 STORAGE_BINDING create of rgba32float (never assumed). */
  supportsRgba32FloatStorage: boolean;
  /** Measured 1×1 STORAGE_BINDING create of rgba16float. */
  supportsRgba16FloatStorage: boolean;
  /** Platform Float16Array — used for CPU uploads; missing ⇒ fail-soft FP32. */
  supportsFloat16Array: boolean;
  hasFloat32Filterable: boolean;
  hasFloat32Blendable: boolean;
  /** Compatibility-mode device (#1512): FP16 storage and the documented catalog exclusions. */
  compat?: boolean;
}

export const ULTRA_COLOR_FORMAT: InternalColorFormat = 'rgba32float';
export const BALANCED_COLOR_FORMAT: InternalColorFormat = 'rgba16float';
export const BATTERY_COLOR_FORMAT: InternalColorFormat = 'rgba16float';

/**
 * 2D rgba targets at sim resolution: source, read, write, dataA, dataB, dataC.
 * History is a 2D-array and is counted separately via `historyLayers`.
 */
export const RGBA_INTERNAL_TARGET_COUNT = 6;

export function hasFloat16Array(): boolean {
  return typeof (globalThis as unknown as { Float16Array?: unknown }).Float16Array === 'function';
}

/** IEEE-754 binary16 bits from an f32 (no Float16Array required). */
export function floatToHalfBits(value: number): number {
  const f32 = new Float32Array(1);
  const u32 = new Uint32Array(f32.buffer);
  f32[0] = value;
  const x = u32[0] ?? 0;
  const sign = (x >>> 16) & 0x8000;
  const exp = (x >>> 23) & 0xff;
  const mant = x & 0x7fffff;

  if (exp === 255) {
    if (mant === 0) return sign | 0x7c00;
    return sign | 0x7c00 | (mant >>> 13) | 0x0200;
  }
  if (exp === 0) {
    return sign;
  }

  const newExp = exp - 127 + 15;
  if (newExp >= 31) return sign | 0x7c00;
  if (newExp <= 0) {
    if (newExp < -10) return sign;
    const den = (mant | 0x800000) >>> (1 - newExp);
    return sign | (den >>> 13);
  }
  return sign | (newExp << 10) | (mant >>> 13);
}

export function bytesPerPixel(format: InternalColorFormat): number {
  return format === 'rgba32float' ? 16 : 8;
}

/** CPU upload payload for queue.writeTexture on rgba sim textures. */
export function packRgbaUploadData(
  floats: Float32Array,
  width: number,
  height: number,
  format: InternalColorFormat,
): { data: ArrayBufferView<ArrayBuffer>; bytesPerRow: number; rowsPerImage: number } {
  const bytesPerRow = width * bytesPerPixel(format);
  if (format === 'rgba32float') {
    return { data: floats as Float32Array<ArrayBuffer>, bytesPerRow, rowsPerImage: height };
  }
  const Float16Ctor = (globalThis as unknown as { Float16Array?: new (n: number) => ArrayBufferView<ArrayBuffer> }).Float16Array;
  if (Float16Ctor) {
    const f16 = new Float16Ctor(floats.length);
    const f16View = f16 as unknown as { length: number; [i: number]: number };
    for (let i = 0; i < floats.length; i++) {
      f16View[i] = floats[i] ?? 0;
    }
    return { data: f16, bytesPerRow, rowsPerImage: height };
  }
  const packed = new Uint16Array(floats.length);
  for (let i = 0; i < floats.length; i++) {
    packed[i] = floatToHalfBits(floats[i] ?? 0);
  }
  return { data: packed, bytesPerRow, rowsPerImage: height };
}

export function formatLabel(format: InternalColorFormat): string {
  return format === 'rgba32float' ? 'FP32' : 'FP16';
}

export function estimateInternalTextureMiB(
  width: number,
  height: number,
  format: InternalColorFormat,
  targetCount = RGBA_INTERNAL_TARGET_COUNT,
  historyLayers = 8,
): number {
  const bpp = bytesPerPixel(format);
  const bytes = width * height * bpp * (targetCount + historyLayers);
  return Math.round((bytes / (1024 * 1024)) * 10) / 10;
}

export interface FormatProbeOptions {
  isMobile?: boolean;
  /** Boot-probe GPUDevice — same requestDevice; never a second device. */
  device?: GPUDevice | null;
  /** The device came from the compatibility rung. */
  compat?: boolean;
}

/**
 * 1×1 STORAGE_BINDING create inside a validation scope. An illegal storage format
 * usually yields an invalid texture plus an async validation error rather than a
 * throw, so the scope is what makes this probe able to say no (#1395).
 */
async function probeStorageTexture(
  device: GPUDevice | null | undefined,
  format: GPUTextureFormat,
): Promise<boolean> {
  if (!device || typeof device.createTexture !== 'function') return false;
  const usage: GPUTextureUsageFlags = typeof GPUTextureUsage !== 'undefined'
    ? GPUTextureUsage.STORAGE_BINDING | GPUTextureUsage.COPY_DST | GPUTextureUsage.TEXTURE_BINDING
    : 0x0e;
  const result = await withValidationScope(device, () =>
    device.createTexture({ label: `format-probe-${format}`, size: [1, 1], format, usage }),
  );
  try {
    result.value?.destroy();
  } catch {
    /* invalid texture */
  }
  return !scopeFailed(result);
}

export async function probeFormatCapabilities(
  adapter: GPUAdapter,
  isMobileOrOptions: boolean | FormatProbeOptions = false,
): Promise<DeviceFormatCapabilities> {
  const options: FormatProbeOptions = typeof isMobileOrOptions === 'boolean'
    ? { isMobile: isMobileOrOptions }
    : isMobileOrOptions;
  const isMobile = options.isMobile ?? false;
  const features = adapter?.features;
  const hasFloat32Filterable = !!features?.has('float32-filterable');
  // The device is never asked for float32-blendable, so with a device in hand report what it
  // was granted; the adapter's offer only counts for an adapter-only (pre-device) probe.
  const hasFloat32Blendable = options.device
    ? !!options.device.features?.has('float32-blendable' as GPUFeatureName)
    : !!features?.has('float32-blendable' as GPUFeatureName);
  const float16 = hasFloat16Array();
  const supportsRgba16FloatStorage = await probeStorageTexture(options.device, 'rgba16float');
  const supportsRgba32FloatStorage = await probeStorageTexture(options.device, 'rgba32float');

  if (!float16) {
    console.warn(
      '[formatPolicy] Float16Array is unavailable — fail-soft staying on rgba32float for CPU uploads. '
      + 'Balanced/battery will not demote storage.',
    );
  }

  return {
    adapterGpuType: inferAdapterGpuType(readAdapterIdentity(adapter)),
    isMobile,
    supportsRgba32FloatStorage,
    supportsRgba16FloatStorage,
    supportsFloat16Array: float16,
    hasFloat32Filterable,
    hasFloat32Blendable,
    ...(options.compat ? { compat: true } : {}),
  };
}

function canUseRgba16Float(caps: DeviceFormatCapabilities): boolean {
  return caps.supportsRgba16FloatStorage && caps.supportsFloat16Array;
}

/**
 * Sample type for the colour-format texture bindings (1/9/13). Keyed on the
 * *format*: rgba16float is always filterable; rgba32float only with the
 * `float32-filterable` device feature. Most shaders pair `readTexture` with the
 * filtering `u_sampler`, which is a validation error on `unfilterable-float`.
 */
export function colorTextureSampleType(
  colorFormat: InternalColorFormat,
  hasFloat32Filterable: boolean,
): GPUTextureSampleType {
  return colorFormat === 'rgba32float' && !hasFloat32Filterable ? 'unfilterable-float' : 'float';
}

/** Default capabilities before adapter init (unmeasured FP32 storage; FP16 assumed for unit tests). */
export const DEFAULT_FORMAT_CAPABILITIES: DeviceFormatCapabilities = {
  adapterGpuType: 'unknown',
  isMobile: false,
  supportsRgba32FloatStorage: false,
  supportsRgba16FloatStorage: true,
  supportsFloat16Array: true,
  hasFloat32Filterable: false,
  hasFloat32Blendable: false,
};

export function resolveColorFormat(
  mode: RenderQualityMode,
  caps: DeviceFormatCapabilities = DEFAULT_FORMAT_CAPABILITIES,
): InternalColorFormat {
  // Compat devices (GL ES class) run FP16 whatever the tier asks for (#1512): half the
  // bandwidth, and the one float storage format every compat backend has.
  if (caps.compat && canUseRgba16Float(caps)) return BALANCED_COLOR_FORMAT;
  // rgba32float without float32-filterable can only be bound unfilterable, which breaks
  // every shader sampling readTexture through u_sampler — prefer FP16 whenever legal.
  const fp32Filterable = caps.hasFloat32Filterable;
  if (mode === 'ultra') {
    if (!fp32Filterable && canUseRgba16Float(caps)) return BALANCED_COLOR_FORMAT;
    return ULTRA_COLOR_FORMAT;
  }
  if (mode === 'balanced' || mode === 'battery') {
    if (canUseRgba16Float(caps)) return BALANCED_COLOR_FORMAT;
    return ULTRA_COLOR_FORMAT;
  }

  // auto — discrete desktop starts FP32 only when storage was measured legal and filterable
  if (
    caps.adapterGpuType === 'discrete'
    && !caps.isMobile
    && caps.supportsRgba32FloatStorage
    && fp32Filterable
  ) {
    return ULTRA_COLOR_FORMAT;
  }
  if (canUseRgba16Float(caps)) return BALANCED_COLOR_FORMAT;
  return ULTRA_COLOR_FORMAT;
}

export function toGpuTextureFormat(format: InternalColorFormat): GPUTextureFormat {
  return format;
}

export function internalColorFormatFromWasm(value: number): InternalColorFormat {
  return value === 0 ? ULTRA_COLOR_FORMAT : BALANCED_COLOR_FORMAT;
}

export function internalColorFormatToWasm(format: InternalColorFormat): number {
  return format === 'rgba32float' ? 0 : 1;
}

/**
 * True Jacobi / RD / fluid *state* graphs that must stay on FP32 even if the
 * generated catalog dropped `requiresRgba32Float`. Visual shaders that merely
 * tag `physics` / `fluid` are not in this set — see docs/FORMAT_TIERS.md.
 */
export const FP32_REQUIRED_SHADER_IDS = new Set([
  'ripple-tank',
  'fabric-of-reality',
  'chromatographic-fluid',
  'gray-scott-tank',
  'wave-tank',
  'optical-flow-dream',
  'photonic-caustics-graph',
  'sim-fluid-feedback-coupled',
  'sph-fluid',
]);

export interface Fp32PinDecision {
  /** Format that must actually be used, after honouring FP32-required shaders. */
  colorFormat: InternalColorFormat;
  /** True when the tier asked for FP16 but an active shader forced FP32. */
  pinned: boolean;
  /** Shader ids that forced the pin (sorted, for logging). */
  pinnedBy: string[];
}

/**
 * Guard against the silent FP16 path: a tier switch (or auto probe) must never demote
 * storage below rgba32float while an FP32-required shader is loaded in a slot.
 * See docs/FORMAT_TIERS.md — "Do not silently run physics sims at FP16."
 */
export function resolveFp32Pin(
  requestedFormat: InternalColorFormat,
  fp32ShaderIds: Iterable<string>,
): Fp32PinDecision {
  const pinnedBy = Array.from(fp32ShaderIds).sort();
  if (requestedFormat === ULTRA_COLOR_FORMAT || pinnedBy.length === 0) {
    return { colorFormat: requestedFormat, pinned: false, pinnedBy: [] };
  }
  return { colorFormat: ULTRA_COLOR_FORMAT, pinned: true, pinnedBy };
}

export type CatalogExclusionReason = 'deep-workgroup' | 'rgba32float-storage';

/**
 * Why a catalog entry cannot run on this device, or null (#1512: the catalog
 * degrades instead of failing on compat / limited adapters). Call with measured
 * capabilities only — DEFAULT_FORMAT_CAPABILITIES has no rgba32float storage.
 */
export function catalogExclusionReason(
  shader: { id?: string; requiresDeepWorkgroup?: boolean; requiresRgba32Float?: boolean },
  device: { supportsDeepWorkgroup: boolean; formatCaps: DeviceFormatCapabilities },
): CatalogExclusionReason | null {
  if (shader.requiresDeepWorkgroup && !device.supportsDeepWorkgroup) return 'deep-workgroup';
  if (inferRequiresRgba32Float(shader) && !device.formatCaps.supportsRgba32FloatStorage) return 'rgba32float-storage';
  return null;
}

/** Infer FP32 requirement from the explicit JSON flag or the state-shader allowlist. */
export function inferRequiresRgba32Float(shader: {
  id?: string;
  requiresRgba32Float?: boolean;
  category?: string;
  tags?: string[];
}): boolean {
  if (shader.requiresRgba32Float === true) return true;
  if (shader.id && FP32_REQUIRED_SHADER_IDS.has(shader.id)) return true;
  return false;
}
