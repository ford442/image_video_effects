import {
  StorageHttpError,
  StorageUnavailableError,
  computeRetryDelayMs,
  encodeResourcePath,
  fetchWithRetry,
  isStorageUnavailable,
  parseRetryAfter,
  mapHttpError,
  resolveStaticUrl,
  unwrapListResponse,
} from '../http';

describe('storage/http', () => {
  describe('encodeResourcePath', () => {
    it('encodes spaces and special characters in path segments', () => {
      expect(encodeResourcePath('neon pulse')).toBe('neon%20pulse');
      expect(encodeResourcePath('shader/with/slash')).toBe('shader%2Fwith%2Fslash');
      expect(encodeResourcePath('café-shader')).toBe('caf%C3%A9-shader');
    });

    it('trims whitespace before encoding', () => {
      expect(encodeResourcePath('  liquid-chrome  ')).toBe('liquid-chrome');
    });
  });

  describe('resolveStaticUrl', () => {
    it('joins base and relative path without duplicate slashes', () => {
      expect(resolveStaticUrl('https://storage.example.com/', 'image-effects/shaders/foo.json'))
        .toBe('https://storage.example.com/image-effects/shaders/foo.json');
      expect(resolveStaticUrl('https://storage.example.com', '/metadata/preset.json'))
        .toBe('https://storage.example.com/metadata/preset.json');
    });

    it('returns absolute URLs unchanged', () => {
      const url = 'https://cdn.example.com/shaders/liquid.wgsl';
      expect(resolveStaticUrl('https://storage.example.com', url)).toBe(url);
    });
  });

  describe('mapHttpError', () => {
    it('maps response status and body to StorageHttpError', async () => {
      const response = new Response('Shader not found', {
        status: 404,
        statusText: 'Not Found',
      });
      const error = await mapHttpError(response);
      expect(error).toBeInstanceOf(StorageHttpError);
      expect(error.status).toBe(404);
      expect(error.statusText).toBe('Not Found');
      expect(error.message).toContain('404');
      expect(error.message).toContain('Shader not found');
      expect(error.body).toBe('Shader not found');
    });

    it('handles empty error bodies', async () => {
      const response = new Response('', { status: 500, statusText: 'Internal Server Error' });
      const error = await mapHttpError(response);
      expect(error.message).toBe('HTTP 500 Internal Server Error');
    });
  });

  describe('unwrapListResponse', () => {
    it('returns bare arrays as-is', () => {
      const data = [{ id: 'a' }, { id: 'b' }];
      expect(unwrapListResponse(data, 'shaders')).toEqual(data);
    });

    it('unwraps keyed object responses', () => {
      const data = { shaders: [{ id: 'liquid' }] };
      expect(unwrapListResponse(data, 'shaders')).toEqual([{ id: 'liquid' }]);
    });

    it('throws on invalid shapes', () => {
      expect(() => unwrapListResponse({ ok: true }, 'shaders')).toThrow(/Invalid response format/);
    });
  });
});

describe('storage/http retry on 503 / 429', () => {
  const realFetch = global.fetch;
  afterEach(() => {
    global.fetch = realFetch;
  });

  const NOW = Date.UTC(2026, 11, 6, 12, 0, 0);

  function res(status: number, retryAfter?: string, body = ''): Response {
    const headers = new Headers();
    if (retryAfter !== undefined) headers.set('Retry-After', retryAfter);
    return new Response(status === 204 ? null : body, { status, headers });
  }

  function harness(responses: Response[]) {
    const fetchMock = vi.fn(async () => {
      const next = responses.shift();
      if (!next) throw new Error('no more responses');
      return next;
    });
    global.fetch = fetchMock as unknown as typeof fetch;
    const sleeps: number[] = [];
    const options = {
      sleep: async (ms: number) => { sleeps.push(ms); },
      random: () => 0.5,
      now: () => NOW,
    };
    return { fetchMock, sleeps, options };
  }

  describe('parseRetryAfter (RFC 9110)', () => {
    it('reads delta-seconds', () => {
      expect(parseRetryAfter('30', NOW)).toBe(30_000);
      expect(parseRetryAfter(' 0 ', NOW)).toBe(0);
    });

    it('reads an IMF-fixdate HTTP-date relative to now', () => {
      expect(parseRetryAfter('Sun, 06 Dec 2026 12:00:45 GMT', NOW)).toBe(45_000);
    });

    it('treats a date in the past as no wait', () => {
      expect(parseRetryAfter('Sun, 06 Dec 2026 11:00:00 GMT', NOW)).toBe(0);
    });

    it('returns undefined for missing or unparsable values', () => {
      expect(parseRetryAfter(null, NOW)).toBeUndefined();
      expect(parseRetryAfter('', NOW)).toBeUndefined();
      expect(parseRetryAfter('soon', NOW)).toBeUndefined();
      expect(parseRetryAfter('-5', NOW)).toBeUndefined();
      expect(parseRetryAfter('1.5', NOW)).toBeUndefined();
    });
  });

  describe('computeRetryDelayMs', () => {
    const opts = { random: () => 0.5, now: () => NOW, baseDelayMs: 500 };

    it('uses Retry-After as a floor plus jitter', () => {
      expect(computeRetryDelayMs(1, '2', opts)).toBe(2_000 + 250);
      expect(computeRetryDelayMs(1, '2', { ...opts, random: () => 0 })).toBe(2_000);
    });

    it('falls back to exponential backoff with jitter', () => {
      expect(computeRetryDelayMs(1, null, opts)).toBe(375); // 500/2 + 0.5*250
      expect(computeRetryDelayMs(2, null, opts)).toBe(750);
      expect(computeRetryDelayMs(3, 'garbage', opts)).toBe(1_500);
    });

    it('gives up when the server asks for longer than maxDelayMs', () => {
      expect(computeRetryDelayMs(1, '120', { ...opts, maxDelayMs: 60_000 })).toBeUndefined();
    });
  });

  describe('fetchWithRetry', () => {
    it('retries a 503 and returns the 200', async () => {
      const { fetchMock, sleeps, options } = harness([res(503, '1'), res(200, undefined, '[]')]);
      const response = await fetchWithRetry('https://api.example/api/shaders', undefined, options);
      expect(response.status).toBe(200);
      expect(fetchMock).toHaveBeenCalledTimes(2);
      expect(sleeps).toEqual([1_250]);
    });

    it('honours a date-form Retry-After', async () => {
      const { sleeps, options } = harness([res(503, 'Sun, 06 Dec 2026 12:00:03 GMT'), res(200)]);
      await fetchWithRetry('https://api.example/x', undefined, options);
      expect(sleeps).toEqual([3_250]);
    });

    it('retries a 429 too', async () => {
      const { fetchMock, options } = harness([res(429, '0'), res(200)]);
      expect((await fetchWithRetry('https://api.example/x', undefined, options)).status).toBe(200);
      expect(fetchMock).toHaveBeenCalledTimes(2);
    });

    it('falls back to backoff when Retry-After is missing', async () => {
      const { sleeps, options } = harness([res(503), res(503), res(200)]);
      await fetchWithRetry('https://api.example/x', undefined, options);
      expect(sleeps).toEqual([375, 750]);
    });

    it('gives up after 3 attempts and returns the last 503', async () => {
      const { fetchMock, sleeps, options } = harness([res(503, '1'), res(503, '1'), res(503, '1'), res(200)]);
      const response = await fetchWithRetry('https://api.example/x', undefined, options);
      expect(response.status).toBe(503);
      expect(fetchMock).toHaveBeenCalledTimes(3);
      expect(sleeps).toHaveLength(2);
    });

    it('does not retry other errors', async () => {
      const { fetchMock, options } = harness([res(500), res(200)]);
      expect((await fetchWithRetry('https://api.example/x', undefined, options)).status).toBe(500);
      expect(fetchMock).toHaveBeenCalledTimes(1);
    });

    it('does not retry non-GET requests', async () => {
      const { fetchMock, options } = harness([res(503, '1'), res(200)]);
      const response = await fetchWithRetry('https://api.example/x', { method: 'POST' }, options);
      expect(response.status).toBe(503);
      expect(fetchMock).toHaveBeenCalledTimes(1);
    });

    it('reports each wait through onRetry', async () => {
      const { options } = harness([res(503, '1'), res(200)]);
      const onRetry = vi.fn();
      await fetchWithRetry('https://api.example/x', undefined, { ...options, onRetry });
      expect(onRetry).toHaveBeenCalledWith({ attempt: 1, delayMs: 1_250, status: 503 });
    });
  });

  describe('isStorageUnavailable', () => {
    it('recognises a 503 storage_unavailable', () => {
      const body = JSON.stringify({ error: 'storage_unavailable', message: 'down' });
      expect(isStorageUnavailable(new StorageHttpError(503, 'Service Unavailable', body))).toBe(true);
      expect(isStorageUnavailable(new StorageUnavailableError())).toBe(true);
    });

    it('does not treat other failures as an outage', () => {
      expect(isStorageUnavailable(new StorageHttpError(500, 'Internal Server Error', 'boom'))).toBe(false);
      const tokenStore = JSON.stringify({ error: 'token_store_unavailable' });
      expect(isStorageUnavailable(new StorageHttpError(503, 'Service Unavailable', tokenStore))).toBe(false);
      expect(isStorageUnavailable(new Error('x'))).toBe(false);
    });
  });
});
