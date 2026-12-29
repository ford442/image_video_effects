import {
  BLIT_MIX_WGSL,
  BLIT_WGSL,
  GENERATIVE_BLIT_MIX_WGSL,
  GENERATIVE_BLIT_WGSL,
  HDR_BLIT_MIX_WGSL,
  HDR_BLIT_WGSL,
  HDR_GENERATIVE_BLIT_MIX_WGSL,
  HDR_GENERATIVE_BLIT_WGSL,
  SCALE_COPY_WGSL,
} from './ShaderTemplates';
import { PRESENT_SAMPLE_WGSL } from './presentWgsl';
import { loadRealNaga } from '../test-utils/nagaWasmNode';

const SDR = { BLIT_WGSL, GENERATIVE_BLIT_WGSL, BLIT_MIX_WGSL, GENERATIVE_BLIT_MIX_WGSL };
const HDR = { HDR_BLIT_WGSL, HDR_GENERATIVE_BLIT_WGSL, HDR_BLIT_MIX_WGSL, HDR_GENERATIVE_BLIT_MIX_WGSL };
const ENCODE_AND_DITHER = 'let rgb = px_present_dither(px_present_encode(c.rgb), vec2u(in.pos.xy), presentParams.z);';

const vertexStage = (wgsl: string) => wgsl.slice(wgsl.indexOf('@vertex'), wgsl.indexOf('@group(0)'));

describe('blit templates', () => {
  it('the ordinary blits have no hold bindings: cues cost nothing until one runs', () => {
    for (const wgsl of [BLIT_WGSL, GENERATIVE_BLIT_WGSL]) {
      expect(wgsl).not.toContain('@group(1)');
      expect(wgsl).not.toContain('holdTex');
      expect(wgsl).toContain('return vec4f(rgb, 1.0);');
    }
  });

  it('the mix variants add the hold and the mix factor as group 1, after the encode and the dither', () => {
    for (const wgsl of [BLIT_MIX_WGSL, GENERATIVE_BLIT_MIX_WGSL]) {
      expect(wgsl).toContain('@group(0) @binding(0) var src: texture_2d<f32>;');
      expect(wgsl).toContain('@group(1) @binding(0) var holdTex: texture_2d<f32>;');
      expect(wgsl).toContain('@group(1) @binding(1) var<uniform> holdMix: HoldMix;');
      // The hold was dithered when it was presented: mix = 1 shows exactly it.
      expect(wgsl).toContain(ENCODE_AND_DITHER);
      expect(wgsl.indexOf(ENCODE_AND_DITHER)).toBeLessThan(wgsl.indexOf('mix(rgb, held'));
      // 0 = the new frame, 1 = the hold; the hold is read pixel for pixel, never flipped.
      expect(wgsl).toContain('mix(rgb, held, clamp(holdMix.amount, 0.0, 1.0))');
      expect(wgsl).toContain('textureLoad(holdTex, clamp(vec2i(in.pos.xy)');
    }
  });

  it('the mix never touches shader state: no compute Uniforms, config, zoom_params or extraBuffer', () => {
    for (const wgsl of [BLIT_MIX_WGSL, GENERATIVE_BLIT_MIX_WGSL]) {
      expect(wgsl).not.toMatch(/struct Uniforms|zoom_params|extraBuffer|\bconfig\b/);
    }
  });

  it('orientation stays what selectPresentPipeline picked: the mix variants share the vertex stage', () => {
    expect(vertexStage(BLIT_MIX_WGSL)).toBe(vertexStage(BLIT_WGSL));
    expect(vertexStage(GENERATIVE_BLIT_MIX_WGSL)).toBe(vertexStage(GENERATIVE_BLIT_WGSL));
    expect(vertexStage(BLIT_MIX_WGSL)).not.toBe(vertexStage(GENERATIVE_BLIT_MIX_WGSL));
  });
});

describe('present quality in the blits', () => {
  it('SDR canvases encode, then dither by the switch in presentParams.z', () => {
    for (const [name, wgsl] of Object.entries(SDR)) expect(wgsl, name).toContain(ENCODE_AND_DITHER);
  });

  it('an HDR canvas never dithers', () => {
    for (const [name, wgsl] of Object.entries(HDR)) expect(wgsl, name).not.toContain('px_present_dither');
  });

  it('every blit reads the working texture through the shared filter', () => {
    for (const [name, wgsl] of Object.entries({ ...SDR, ...HDR })) {
      expect(wgsl, name).toContain(PRESENT_SAMPLE_WGSL);
      expect(wgsl, name).toContain('px_sample(in.uv, texelsPerPixel)');
    }
  });
});

describe('internal passes validate', () => {
  it('naga accepts every present and input-scale module', async () => {
    const naga = await loadRealNaga();
    for (const [name, wgsl] of Object.entries({ ...SDR, ...HDR, SCALE_COPY_WGSL })) {
      expect(naga.validate(wgsl), name).toMatchObject({ ok: true });
    }
  });
});

describe('input scale pass', () => {
  it('reads texels directly (no filterable-float requirement) and takes the target size as binding 1', () => {
    expect(SCALE_COPY_WGSL).toContain('@group(0) @binding(1) var<uniform> scaleParams: vec4u;');
    expect(SCALE_COPY_WGSL).toContain('textureLoad(src, vec2u(x, y), 0)');
    expect(SCALE_COPY_WGSL).not.toMatch(/textureSample|: sampler/);
  });
});
