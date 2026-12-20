// @vitest-environment node
import { resolveConfig } from 'vite';

describe('WoF build isolation', () => {
  it('only changes the output directory in the build configuration', async () => {
    const production = await resolveConfig({ mode: 'production' }, 'build');
    const wof = await resolveConfig({ mode: 'wof' }, 'build');

    expect(production.base).toBe('./');
    expect(production.build.outDir).toBe('build');
    expect(wof.build.outDir).toBe('build-wof');
    const normalize = (value: unknown) => JSON.stringify(value, (_key, item: unknown) =>
      typeof item === 'function' ? item.toString() : item);
    expect(normalize({ ...wof.build, outDir: production.build.outDir })).toBe(normalize(production.build));
    expect(production.build).toMatchObject({
      target: 'es2022',
      emptyOutDir: true,
      sourcemap: 'hidden',
    });
    expect(production.env.VITE_WOF_KIOSK).toBeUndefined();
    expect(production.env.VITE_USE_STORAGE_API_MEDIA).toBeUndefined();
    expect(production.env.VITE_IMAGE_MANIFEST_URL).toBeUndefined();
    expect(production.env.VITE_VIDEO_MANIFEST_URL).toBeUndefined();
    expect(production.env.VITE_AUDIO_MANIFEST_URL).toBeUndefined();
    expect(wof.env).toMatchObject({
      VITE_WOF_KIOSK: '1',
      VITE_USE_STORAGE_API_MEDIA: 'true',
      VITE_IMAGE_MANIFEST_URL: './wof/images.json',
      VITE_VIDEO_MANIFEST_URL: './wof/videos.json',
      VITE_AUDIO_MANIFEST_URL: './wof/songs.json',
    });
  });
});
