import { fireEvent, render, screen } from '@testing-library/react';
import '@testing-library/jest-dom';
import { RenderQualityPanel } from './RenderQualityPanel';

test('source auto-exposure toggle defaults off and fires the handler', () => {
  const onSource = vi.fn();
  render(
    <RenderQualityPanel
      qualityMode="auto"
      onQualityChange={() => {}}
      maxActiveSlots={2}
      internalResolution={512}
      scale={0.75}
      adaptive
      targetFps={60}
      sourceAutoExposure={false}
      onSourceAutoExposureChange={onSource}
    />,
  );
  const box = screen.getByTestId('source-auto-exposure-toggle');
  expect(box).not.toBeChecked();
  fireEvent.click(box);
  expect(onSource).toHaveBeenCalledWith(true);
});

test('Display P3 toggle defaults off, shows the status, and fires the handler', () => {
  const onP3 = vi.fn();
  render(
    <RenderQualityPanel
      qualityMode="auto"
      onQualityChange={() => {}}
      maxActiveSlots={2}
      internalResolution={512}
      scale={0.75}
      adaptive
      targetFps={60}
      displayP3={false}
      onDisplayP3Change={onP3}
      displayP3Status="Using sRGB: this browser/display rejected Display P3"
    />,
  );
  const box = screen.getByTestId('display-p3-toggle');
  expect(box).not.toBeChecked();
  expect(screen.getByTestId('display-p3-status')).toHaveTextContent('Using sRGB');
  fireEvent.click(box);
  expect(onP3).toHaveBeenCalledWith(true);
});

test('Display P3 toggle is disabled off the WebGPU backend', () => {
  render(
    <RenderQualityPanel
      qualityMode="auto"
      onQualityChange={() => {}}
      maxActiveSlots={2}
      internalResolution={512}
      scale={0.75}
      adaptive
      targetFps={60}
      onDisplayP3Change={() => {}}
      displayP3Disabled
    />,
  );
  expect(screen.getByTestId('display-p3-toggle')).toBeDisabled();
});

describe('present quality', () => {
  const base = {
    qualityMode: 'auto' as const,
    onQualityChange: () => {},
    maxActiveSlots: 2,
    internalResolution: 512,
    scale: 0.75,
    adaptive: true,
    targetFps: 60,
  };

  test('dither toggle and upscale select show the settings and report only what changed', () => {
    const onChange = vi.fn();
    render(<RenderQualityPanel {...base} presentQuality={{ dither: true, upscale: 'bilinear' }} onPresentQualityChange={onChange} />);
    const dither = screen.getByTestId('dither-toggle');
    const upscale = screen.getByTestId('upscale-select');
    expect(dither).toBeChecked();
    expect(upscale).toHaveValue('bilinear');
    fireEvent.click(dither);
    fireEvent.change(upscale, { target: { value: 'sharp' } });
    expect(onChange.mock.calls).toEqual([[{ dither: false }], [{ upscale: 'sharp' }]]);
  });

  test('both are disabled off the WebGPU backend and absent without a handler', () => {
    const { rerender } = render(
      <RenderQualityPanel {...base} presentQuality={{ dither: true, upscale: 'sharp' }} onPresentQualityChange={() => {}} presentQualityDisabled />,
    );
    expect(screen.getByTestId('dither-toggle')).toBeDisabled();
    expect(screen.getByTestId('upscale-select')).toBeDisabled();
    rerender(<RenderQualityPanel {...base} />);
    expect(screen.queryByTestId('dither-toggle')).toBeNull();
  });
});
