import { act, renderHook } from '@testing-library/react';
import type { RendererManager } from '../renderer/RendererManager';
import { loadPresentQuality } from '../services/presentQuality';
import { usePresentQuality } from './usePresentQuality';

function setup(adapterGpuType: string, ready = true) {
  const setPresentQuality = vi.fn();
  const rendererRef = {
    current: { setPresentQuality, getFormatCapabilities: () => ({ adapterGpuType }) } as unknown as RendererManager,
  };
  const view = renderHook(({ r }) => usePresentQuality(rendererRef, r), { initialProps: { r: ready } });
  return { ...view, setPresentQuality };
}

beforeEach(() => localStorage.clear());

describe('usePresentQuality', () => {
  test('waits for the renderer, then pushes the settings and shows the adapter default', () => {
    const { result, rerender, setPresentQuality } = setup('discrete', false);
    expect(setPresentQuality).not.toHaveBeenCalled();
    rerender({ r: true });
    expect(setPresentQuality.mock.calls).toEqual([[{ dither: true, upscale: null }]]);
    expect(result.current.quality).toEqual({ dither: true, upscale: 'sharp' });
  });

  test('a change is pushed, stored, and leaves the other setting alone', () => {
    const { result, setPresentQuality } = setup('integrated');
    act(() => result.current.setQuality({ dither: false }));
    expect(setPresentQuality).toHaveBeenLastCalledWith({ dither: false, upscale: null });
    expect(result.current.quality).toEqual({ dither: false, upscale: 'bilinear' });
    act(() => result.current.setQuality({ upscale: 'sharp' }));
    expect(setPresentQuality).toHaveBeenLastCalledWith({ dither: false, upscale: 'sharp' });
    expect(loadPresentQuality()).toEqual({ dither: false, upscale: 'sharp' });
  });
});
