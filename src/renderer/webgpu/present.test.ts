import { createFakeGpu } from '../testing/fakeGpu';
import { createFakeFrameState } from '../testing/fakeFrameState';
import {
  needsBlitBindGroupRefresh,
  needsScaledInputCopy,
  selectPresentPipeline,
  WebGPUPresenter,
} from './present';

describe('present helpers', () => {
  it('keeps a blit bind group only while texture identity and dimensions match', () => {
    expect(needsBlitBindGroupRefresh({
      hasBindGroup: true,
      readTextureMatches: true,
      scaledWidthMatches: true,
      scaledHeightMatches: true,
    })).toBe(false);

    expect(needsBlitBindGroupRefresh({
      hasBindGroup: true,
      readTextureMatches: false,
      scaledWidthMatches: true,
      scaledHeightMatches: true,
    })).toBe(true);
  });

  it('selects the orientation-preserving pipeline only for generative input', () => {
    const standard = { id: 'standard' };
    const generative = { id: 'generative' };

    expect(selectPresentPipeline('image', standard, generative)).toBe(standard);
    expect(selectPresentPipeline('generative', standard, generative)).toBe(generative);
  });

  it('resamples the input whenever readTex is smaller than the canvas, not only below scale 1', () => {
    const full = { resolutionScale: 1, canvasW: 2048, canvasH: 2048, scaledW: 2048, scaledH: 2048 };
    expect(needsScaledInputCopy(full)).toBe(false);
    // Non-discrete adapters cap the working size at 1024 while the canvas stays 2048.
    expect(needsScaledInputCopy({ ...full, scaledW: 1024, scaledH: 1024 })).toBe(true);
    expect(needsScaledInputCopy({ ...full, resolutionScale: 0.5, scaledW: 1024, scaledH: 1024 })).toBe(true);
    // Workgroup round-up can make readTex larger than the canvas: a plain copy still fits.
    expect(needsScaledInputCopy({ ...full, canvasW: 1000, canvasH: 1000, scaledW: 1008, scaledH: 1008 })).toBe(false);
  });
});

describe('input scale pass', () => {
  function setup() {
    const fake = createFakeGpu();
    const state = createFakeFrameState(fake, { size: 2048 });
    state.scaledW = 1024;
    state.scaledH = 512;
    const writeBuffer = vi.spyOn(fake.device.queue, 'writeBuffer');
    const createBuffer = vi.spyOn(fake.device, 'createBuffer');
    const createBindGroup = vi.spyOn(fake.device, 'createBindGroup');
    const presenter = new WebGPUPresenter();
    const frame = () => presenter.encodeInputCopy(state, fake.device.createCommandEncoder());
    /** Target sizes written so far. */
    const written = () => writeBuffer.mock.calls.map(([, , data]) => [...(data as Uint32Array)]);
    return { state, presenter, frame, written, createBuffer, createBindGroup };
  }

  it('tells the shader the target size once, not every frame', () => {
    const { frame, written, createBuffer, createBindGroup } = setup();
    for (let i = 0; i < 3; i++) frame();
    expect(written()).toEqual([[1024, 512, 0, 0]]);
    expect(createBuffer).toHaveBeenCalledTimes(1);
    expect(createBindGroup).toHaveBeenCalledTimes(1);
  });

  it('writes the new size when the working size changes, into the same buffer', () => {
    const { state, frame, written, createBuffer, createBindGroup } = setup();
    frame();
    state.scaledW = 512;
    state.scaledH = 256;
    frame();
    expect(written()).toEqual([[1024, 512, 0, 0], [512, 256, 0, 0]]);
    expect(createBuffer).toHaveBeenCalledTimes(1);
    expect(createBindGroup).toHaveBeenCalledTimes(1);
  });

  it('binds again when the source texture or the blit layout is rebuilt', () => {
    const { state, frame, createBindGroup } = setup();
    frame();
    state.sourceTex = { ...state.sourceTex };
    frame();
    state.blitBindGroupLayout = { ...state.blitBindGroupLayout };
    frame();
    frame();
    expect(createBindGroup).toHaveBeenCalledTimes(3);
  });

  it('release frees the uniform; a later frame makes a fresh one', () => {
    const { presenter, frame, written, createBuffer } = setup();
    frame();
    const buffer = createBuffer.mock.results[0]?.value as GPUBuffer;
    const destroy = vi.spyOn(buffer, 'destroy');
    presenter.release();
    presenter.release();
    expect(destroy).toHaveBeenCalledTimes(1);
    frame();
    expect(createBuffer).toHaveBeenCalledTimes(2);
    expect(written()).toHaveLength(2);
  });
});
