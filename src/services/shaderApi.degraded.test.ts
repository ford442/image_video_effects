import { ShaderApi } from './shaderApi';

describe('ShaderApi list during a storage outage', () => {
  const realFetch = global.fetch;
  afterEach(() => {
    global.fetch = realFetch;
    ShaderApi.clearCache();
  });

  it('falls back to the built-in lists at once on a long Retry-After and reports degraded', async () => {
    const fetchMock = vi.fn(async (url: string) => {
      if (String(url).includes('/api/shaders')) {
        return {
          ok: false,
          status: 503,
          headers: new Headers({ 'Retry-After': '30' }),
          json: async () => ({ error: 'storage_unavailable' }),
        } as unknown as Response;
      }
      return { ok: true, json: async () => [] } as unknown as Response; // ./shader-lists/*.json
    });
    global.fetch = fetchMock as unknown as typeof fetch;

    const list = await ShaderApi.getShaderList();

    expect(Array.isArray(list)).toBe(true);
    // One API attempt: a 30 s Retry-After exceeds the catalog's 5 s cap, so no boot stall.
    expect(fetchMock.mock.calls.filter(([u]) => String(u).includes('/api/shaders'))).toHaveLength(1);
    expect(ShaderApi.isListDegraded()).toBe(true);
  });
});
