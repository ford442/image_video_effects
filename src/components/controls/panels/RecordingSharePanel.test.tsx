import { fireEvent, render, screen } from '@testing-library/react';
import { RecordingSharePanel } from './RecordingSharePanel';

describe('RecordingSharePanel (#1952)', () => {
  it('offers to include shader sound only while it plays', () => {
    const onChange = vi.fn();
    const props = { isRecording: false, recordingCountdown: 8, onIncludeSoundChange: onChange };
    const { rerender } = render(<RecordingSharePanel {...props} />);
    expect(screen.queryByLabelText('Include shader sound')).toBeNull();
    rerender(<RecordingSharePanel {...props} shaderSoundLive />);
    const box = screen.getByLabelText<HTMLInputElement>('Include shader sound');
    expect(box.checked).toBe(true);
    fireEvent.click(box);
    expect(onChange).toHaveBeenCalledWith(false);
  });
});
