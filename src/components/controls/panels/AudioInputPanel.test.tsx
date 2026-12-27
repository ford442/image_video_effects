import { fireEvent, render, screen } from '@testing-library/react';
import type { AudioSourcesControl } from '../../../hooks/useAudioSources';
import { AudioInputPanel } from './AudioInputPanel';

const control = (over: Partial<AudioSourcesControl> = {}): AudioSourcesControl => ({
  selected: { shader: true, mic: false, media: false },
  gains: { shader: 1, mic: 1, media: 1 },
  shaderSoundLive: true,
  setSelected: vi.fn(),
  setGain: vi.fn(),
  ...over,
});

describe('AudioInputPanel', () => {
  test('one tick per source, and a gain for each ticked one', () => {
    const c = control();
    render(<AudioInputPanel sources={c} />);
    expect(screen.getByLabelText('Shader sound')).toBeChecked();
    expect(screen.getByLabelText('Microphone')).not.toBeChecked();
    fireEvent.click(screen.getByLabelText('Source video'));
    expect(c.setSelected).toHaveBeenCalledWith('media', true);
    fireEvent.change(screen.getByLabelText('Shader sound input gain'), { target: { value: '2' } });
    expect(c.setGain).toHaveBeenCalledWith('shader', 2);
    expect(screen.queryByLabelText('Microphone input gain')).toBeNull();
    expect(screen.queryByRole('status')).toBeNull();
  });

  test('warns when the microphone can hear the shader', () => {
    const selected = { shader: true, mic: true, media: false };
    const { rerender } = render(<AudioInputPanel sources={control({ selected })} />);
    expect(screen.getByRole('status')).toHaveTextContent(/headphones/);
    rerender(<AudioInputPanel sources={control({ selected, shaderSoundLive: false })} />);
    expect(screen.queryByRole('status')).toBeNull();
  });
});
