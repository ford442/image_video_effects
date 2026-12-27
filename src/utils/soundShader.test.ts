import { makesSound } from './soundShader';

describe('makesSound', () => {
  it('accepts the definition flag and the storage API tag', () => {
    expect(makesSound({ audioOutput: true, tags: [] })).toBe(true);
    expect(makesSound({ tags: ['drone', 'audio-output'] })).toBe(true);
  });

  it('is not about audio input', () => {
    expect(makesSound({ tags: ['audio-reactive', 'audio'] })).toBe(false);
    expect(makesSound({ audioOutput: false, tags: null })).toBe(false);
  });
});
