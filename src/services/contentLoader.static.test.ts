import { fetchContentManifest } from './contentLoader';
import { LOCAL_MANIFEST_URL, MEDIA_BASE_URL } from '../config/appConfig';

describe('fetchContentManifest (static media source, default)', () => {
    const fetchMock = vi.fn();

    beforeEach(() => {
        fetchMock.mockReset();
        global.fetch = fetchMock as unknown as typeof fetch;
        vi.spyOn(console, 'log').mockImplementation(() => undefined);
        vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    });

    afterEach(() => {
        vi.restoreAllMocks();
    });

    it('reads only the local manifest and resolves relative paths against MEDIA_BASE_URL', async () => {
        fetchMock.mockImplementation((url: RequestInfo | URL) => {
            if (url === LOCAL_MANIFEST_URL) {
                return Promise.resolve({
                    ok: true,
                    json: async () => ({
                        images: [{ url: 'images/a b (1).jpg', tags: ['x'] }],
                        videos: [{ url: 'videos/clip.mp4' }],
                    }),
                });
            }
            return Promise.reject(new Error(`Unexpected url: ${String(url)}`));
        });

        const result = await fetchContentManifest();

        expect(fetchMock).toHaveBeenCalledTimes(1);
        expect(result.manifest[0]?.url).toBe(`${MEDIA_BASE_URL}/images/a%20b%20(1).jpg`);
        expect(result.videos).toEqual([{ url: `${MEDIA_BASE_URL}/videos/clip.mp4` }]);
    });

    it('never points at the old GCS bucket', () => {
        expect(MEDIA_BASE_URL).not.toMatch(/googleapis|my-sd35-space-images/);
    });
});
