/**
 * Dither and upscale filter on the way to the GPU (docs/COLOR_PIPELINE.md): the blit reads the
 * dither from the present params uniform and has the filter compiled in as a pipeline constant;
 * the direct-present variants have the dither compiled in.
 */
import { readFileSync } from 'fs';
import { resolve } from 'path';
import { DEFAULT_HDR_TONE_MAP, hdrToneMapUniform } from '../../services/hdrOutput';
import { createFakeGpu } from '../testing/fakeGpu';
import { WebGPUPipelineModule } from './pipeline';

const PRELUDE = readFileSync(resolve(__dirname, '../../../public/shaders/_prelude.wgsl'), 'utf8');
const SHADER = `${PRELUDE}
@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  textureStore(writeTexture, gid.xy, vec4<f32>(0.5));
}
`;

const flush = () => new Promise((resolve) => setTimeout(resolve, 0));

describe('present params uniform', () => {
  function setup() {
    const gpu = createFakeGpu();
    const writeBuffer = vi.spyOn(gpu.device.queue, 'writeBuffer');
    const mod = new WebGPUPipelineModule();
    const last = () => [...(writeBuffer.mock.calls.at(-1)?.[2] as Float32Array)];
    return { gpu, writeBuffer, mod, last };
  }

  it('starts with the setting given before the device was up', () => {
    const { gpu, writeBuffer, mod, last } = setup();
    mod.setPresentQuality(null, { dither: false, upscale: 'sharp' });
    expect(writeBuffer).not.toHaveBeenCalled();
    mod.setupComputeLayout(gpu.device, true);
    mod.setupBlitPipelines(gpu.device, 'bgra8unorm', gpu.texture('readTex'));
    expect(last().slice(2)).toEqual([0, 0]);
  });

  it('a quality change and a tone-map change each keep the other half', () => {
    const { gpu, mod, last } = setup();
    mod.setupComputeLayout(gpu.device, true);
    mod.setupBlitPipelines(gpu.device, 'rgba16float', gpu.texture('readTex'));
    expect(last()).toEqual([...hdrToneMapUniform(DEFAULT_HDR_TONE_MAP).slice(0, 2), 1, 0]);
    const hdr = { paperWhiteNits: 300, peakNits: 1200 };
    mod.setHdrToneMap(gpu.device, hdr);
    mod.setPresentQuality(gpu.device, { dither: false, upscale: 'sharp' });
    expect(last()).toEqual([...hdrToneMapUniform(hdr).slice(0, 2), 0, 0]);
    mod.setHdrToneMap(gpu.device, DEFAULT_HDR_TONE_MAP);
    expect(last()).toEqual([...hdrToneMapUniform(DEFAULT_HDR_TONE_MAP).slice(0, 2), 0, 0]);
  });
});

describe('present pipelines carry the upscale filter', () => {
  function setup(before?: 'sharp') {
    const gpu = createFakeGpu();
    const createPipeline = vi.spyOn(gpu.device, 'createRenderPipeline');
    const mod = new WebGPUPipelineModule();
    if (before) mod.setPresentQuality(null, { dither: true, upscale: before });
    mod.setupComputeLayout(gpu.device, true);
    mod.setupBlitPipelines(gpu.device, 'bgra8unorm', gpu.texture('readTex'));
    /** [label, sharpness] of the present pipelines built since the last call. */
    const built = () => {
      const out = createPipeline.mock.calls
        .filter(([d]) => /blitPipeline$/i.test(d.label ?? ''))
        .map(([d]) => [d.label, d.fragment?.constants?.px_sharpness]);
      createPipeline.mockClear();
      return out;
    };
    return { gpu, mod, built };
  }
  const pair = (sharpness: number) => [['blitPipeline', sharpness], ['generativeBlitPipeline', sharpness]];

  it('bilinear unless told otherwise, and a filter chosen before the device was up is used', () => {
    expect(setup().built()).toEqual(pair(0));
    expect(setup('sharp').built()).toEqual(pair(0.5));
  });

  it('a new filter rebuilds the two present pipelines and nothing else; the dither rebuilds nothing', () => {
    const { gpu, mod, built } = setup();
    built();
    const { blitPipeline, scaleCopyPipeline, blitBindGroup } = mod;
    mod.setPresentQuality(gpu.device, { dither: false, upscale: 'bilinear' });
    expect(built()).toEqual([]);
    expect(mod.blitPipeline).toBe(blitPipeline);
    mod.setPresentQuality(gpu.device, { dither: false, upscale: 'sharp' });
    expect(built()).toEqual(pair(0.5));
    expect(mod.presentSharpness).toBe(0.5);
    expect(mod.blitPipeline).not.toBe(blitPipeline);
    expect(mod.scaleCopyPipeline).toBe(scaleCopyPipeline);
    expect(mod.blitBindGroup).toBe(blitBindGroup);
    // A later format change keeps the filter.
    mod.setCanvasFormat(gpu.device, 'rgba16float');
    expect(built()).toEqual(pair(0.5));
  });

  it('never builds on a device its pipelines do not belong to', () => {
    const { mod, built } = setup();
    built();
    const other = createFakeGpu();
    const createPipeline = vi.spyOn(other.device, 'createRenderPipeline');
    mod.setPresentQuality(other.device, { dither: true, upscale: 'sharp' });
    expect(createPipeline).not.toHaveBeenCalled();
    expect(built()).toEqual([]);
  });
});

describe('direct-present variants follow the dither switch', () => {
  async function setup() {
    const gpu = createFakeGpu();
    const createShaderModule = vi.spyOn(gpu.device, 'createShaderModule');
    const mod = new WebGPUPipelineModule();
    mod.setupComputeLayout(gpu.device, true);
    const manager = mod.shaderManager;
    expect(await manager.compile(gpu.device, mod.pipelineLayout, 'fx', SHADER)).toBe(true);
    const request = () => manager.requestDirectPipeline(gpu.device, mod.getDirectLayout(gpu.device).pipelineLayout, 'fx');
    /** The dither amount compiled into each direct variant so far. */
    const amounts = () => createShaderModule.mock.calls
      .filter(([d]) => d.label === 'fx-direct')
      .map(([d]) => /vec2<u32>\(p\), (\d\.\d)\)/.exec(d.code)?.[1]);
    return { gpu, mod, manager, request, amounts };
  }

  it('drops the variants on a toggle and compiles them again; the catalog pipeline stays', async () => {
    const { gpu, mod, manager, request, amounts } = await setup();
    request();
    await flush();
    expect(manager.getDirectPipeline('fx')).toBeTruthy();
    const catalog = manager.getPipeline('fx');

    mod.setPresentQuality(gpu.device, { dither: false, upscale: 'bilinear' });
    expect(manager.getDirectPipeline('fx')).toBeUndefined(); // frames use the blit meanwhile
    expect(manager.getPipeline('fx')).toBe(catalog);
    request();
    await flush();
    expect(amounts()).toEqual(['1.0', '0.0']);

    // The upscale filter is not the direct path's business: it only runs unscaled.
    const variant = manager.getDirectPipeline('fx');
    mod.setPresentQuality(gpu.device, { dither: false, upscale: 'sharp' });
    expect(manager.getDirectPipeline('fx')).toBe(variant);
  });

  it('a compile still running when the switch flips is dropped', async () => {
    const { gpu, mod, manager, request, amounts } = await setup();
    request();
    mod.setPresentQuality(gpu.device, { dither: false, upscale: 'bilinear' });
    await flush();
    expect(manager.getDirectPipeline('fx')).toBeUndefined();
    request();
    await flush();
    expect(manager.getDirectPipeline('fx')).toBeTruthy();
    expect(amounts().at(-1)).toBe('0.0');
  });
});
