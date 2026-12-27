import { fireEvent, render, screen } from '@testing-library/react';
import type { UseShaderSoundReturn } from '../../../hooks/useShaderSound';
import { UNSUPPORTED_MESSAGE } from '../../../services/shaderSound/shaderSoundPlayer';
import { meterFraction, ShaderSoundPanel } from './ShaderSoundPanel';

const sound = (over: Partial<UseShaderSoundReturn> = {}): UseShaderSoundReturn => ({
  visible: true, live: false, hasSource: true, status: { state: 'off' }, volume: 0.6,
  setOn: vi.fn(), setVolume: vi.fn(), readLevel: () => 0, onRendererInit: vi.fn(), ...over,
});

describe('ShaderSoundPanel', () => {
  beforeEach(() => {
    vi.stubGlobal('AudioContext', class { get audioWorklet() { return {}; } });
    vi.stubGlobal('AudioWorkletNode', class {});
  });
  afterEach(() => vi.unstubAllGlobals());

  test('switch, volume, and a meter only while on', () => {
    const s = sound();
    const { rerender } = render(<ShaderSoundPanel sound={s} />);
    const toggle = screen.getByRole('switch', { name: 'Shader sound' });
    expect(toggle).not.toBeChecked();
    expect(screen.queryByTestId('shader-sound-meter')).toBeNull();
    fireEvent.click(toggle);
    expect(s.setOn).toHaveBeenCalledWith(true);
    fireEvent.change(screen.getByLabelText('Shader sound volume'), { target: { value: '0.25' } });
    expect(s.setVolume).toHaveBeenCalledWith(0.25);

    rerender(<ShaderSoundPanel sound={sound({ status: { state: 'on' }, hasSource: false })} />);
    expect(screen.getByRole('switch')).toBeChecked();
    expect(screen.getByTestId('shader-sound-meter')).toBeInTheDocument();
    expect(screen.getByText(/No shader in the slots makes sound/)).toBeInTheDocument();
  });

  test('shows why it is paused or failed', () => {
    render(<ShaderSoundPanel sound={sound({ status: { state: 'paused', message: 'Click to resume' } })} />);
    expect(screen.getByRole('status')).toHaveTextContent('Click to resume');
    expect(screen.getByRole('switch')).toBeChecked();
  });

  test('explains a browser without AudioWorklet instead of offering the switch', () => {
    vi.stubGlobal('AudioWorkletNode', undefined);
    render(<ShaderSoundPanel sound={sound()} />);
    expect(screen.getByRole('switch')).toBeDisabled();
    expect(screen.getByRole('status')).toHaveTextContent(UNSUPPORTED_MESSAGE);
  });

  test('meter scale is decibels with a -60 dB floor', () => {
    expect(meterFraction(0)).toBe(0);
    expect(meterFraction(1)).toBe(1);
    expect(meterFraction(0.0005)).toBe(0);
    expect(meterFraction(0.0316)).toBeCloseTo(0.5, 2);
  });
});
