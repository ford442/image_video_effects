import {
  DEFAULT_PRESENT_QUALITY,
  defaultUpscaleMode,
  ditherAmount,
  loadPresentQuality,
  normalizePresentQuality,
  PRESENT_QUALITY_STORAGE_KEY,
  presentConstants,
  presentParamsUniform,
  resolvePresentQuality,
  savePresentQuality,
  SHARP_UPSCALE_STRENGTH,
  upscaleSharpness,
} from './presentQuality';
import { PRESENT_SAMPLE_WGSL } from '../renderer/presentWgsl';
import { hdrToneMapUniform } from './hdrOutput';

beforeEach(() => localStorage.clear());

describe('present quality settings', () => {
  it('defaults: dither on, sharp upscale on a discrete adapter and bilinear elsewhere', () => {
    expect(resolvePresentQuality(DEFAULT_PRESENT_QUALITY, 'discrete')).toEqual({ dither: true, upscale: 'sharp' });
    expect(resolvePresentQuality(DEFAULT_PRESENT_QUALITY, 'integrated')).toEqual({ dither: true, upscale: 'bilinear' });
    expect(defaultUpscaleMode(undefined)).toBe('bilinear');
  });

  it('a chosen filter wins over the adapter', () => {
    expect(resolvePresentQuality({ dither: false, upscale: 'bilinear' }, 'discrete')).toEqual({ dither: false, upscale: 'bilinear' });
    expect(resolvePresentQuality({ dither: true, upscale: 'sharp' }, 'integrated').upscale).toBe('sharp');
  });

  it('normalizes unusable values to the defaults', () => {
    expect(normalizePresentQuality(null)).toEqual(DEFAULT_PRESENT_QUALITY);
    expect(normalizePresentQuality({ dither: 'no', upscale: 'lanczos' } as never)).toEqual(DEFAULT_PRESENT_QUALITY);
    expect(normalizePresentQuality({ dither: false })).toEqual({ dither: false, upscale: null });
  });

  it('stores only what was chosen, so an untouched upscale keeps following the adapter', () => {
    expect(loadPresentQuality()).toEqual(DEFAULT_PRESENT_QUALITY);
    savePresentQuality({ dither: false, upscale: null });
    expect(loadPresentQuality()).toEqual({ dither: false, upscale: null });
    savePresentQuality({ dither: true, upscale: 'sharp' });
    expect(loadPresentQuality()).toEqual({ dither: true, upscale: 'sharp' });
    localStorage.setItem(PRESENT_QUALITY_STORAGE_KEY, '{broken');
    expect(loadPresentQuality()).toEqual(DEFAULT_PRESENT_QUALITY);
  });
});

describe('present quality on the GPU', () => {
  it('maps the settings to a dither amount and a sharpness', () => {
    expect([true, false].map((dither) => ditherAmount({ dither, upscale: 'sharp' }))).toEqual([1, 0]);
    expect(upscaleSharpness({ dither: true, upscale: 'sharp' })).toBe(SHARP_UPSCALE_STRENGTH);
    expect(upscaleSharpness({ dither: true, upscale: 'bilinear' })).toBe(0);
  });

  it('the pipeline constant is the one the shared WGSL declares', () => {
    expect(PRESENT_SAMPLE_WGSL).toContain('override px_sharpness: f32 = 0.0;');
    expect(presentConstants(0.5)).toEqual({ px_sharpness: 0.5 });
  });

  it('presentParams: the HDR tone map keeps xy, the dither takes z', () => {
    const hdr = { paperWhiteNits: 250, peakNits: 900 };
    const params = presentParamsUniform({ dither: true, upscale: 'sharp' }, hdr);
    expect(params).toHaveLength(4);
    expect([...params.slice(0, 2)]).toEqual([...hdrToneMapUniform(hdr).slice(0, 2)]);
    expect([...params.slice(2)]).toEqual([1, 0]);
  });
});
