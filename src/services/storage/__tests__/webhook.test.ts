import { requestUploadToken, webhookSave } from '../webhook';
import { StorageClient } from '../client';
import * as appConfig from '../../../config/appConfig';

const CONFIG = {
  webhookUrl: 'https://vps.example/webhook',
  staticUrl: 'https://static.example',
  apiUrl: 'https://api.example',
  shaderFilesBaseUrl: 'https://app.example/',
};

function jsonResponse(body: unknown, status = 200): Response {
  return {
    ok: status >= 200 && status < 300,
    status,
    statusText: status === 200 ? 'OK' : 'Error',
    json: async () => body,
    text: async () => JSON.stringify(body),
  } as unknown as Response;
}

describe('storage webhook auth (regression: HMAC secret shipped in the bundle)', () => {
  const realFetch = global.fetch;
  afterEach(() => {
    global.fetch = realFetch;
  });

  it('asks storage_manager for a scoped token, then sends it as a bearer token — no client signature', async () => {
    const fetchMock = vi.fn(async (url: string) =>
      url.endsWith('/upload-token')
        ? jsonResponse({ token: 'tok-123', expires_at: Date.now() + 60_000 })
        : jsonResponse({ success: true, files: ['image-effects/shaders/a.json'] }),
    );
    global.fetch = fetchMock as unknown as typeof fetch;

    const result = await webhookSave(CONFIG, { action: 'save_shader', name: 'a', data: { x: 1 } });

    expect(fetchMock).toHaveBeenCalledTimes(2);
    const [tokenUrl, tokenInit] = fetchMock.mock.calls[0] as unknown as [string, RequestInit];
    expect(tokenUrl).toBe('https://vps.example/webhook/upload-token');
    expect(JSON.parse(tokenInit.body as string)).toEqual({ action: 'save_shader', name: 'a' });

    const [saveUrl, saveInit] = fetchMock.mock.calls[1] as unknown as [string, RequestInit];
    expect(saveUrl).toBe('https://vps.example/webhook/image-effects');
    const headers = saveInit.headers as Record<string, string>;
    expect(headers.Authorization).toBe('Bearer tok-123');
    expect(headers).not.toHaveProperty('X-Hub-Signature-256');
    expect(result.url).toBe('https://static.example/image-effects/shaders/a.json');
  });

  it('on 503 storage_unavailable, mints a fresh token before retrying the write', async () => {
    let tokens = 0;
    let writes = 0;
    const fetchMock = vi.fn(async (url: string, _init?: RequestInit) => {
      if (url.endsWith('/upload-token')) {
        tokens += 1;
        return jsonResponse({ token: `tok-${tokens}`, expires_at: Date.now() + 60_000 });
      }
      writes += 1;
      if (writes === 1) {
        return {
          ...jsonResponse({ status: 'error', error: 'storage_unavailable', message: 'down' }, 503),
          headers: new Headers({ 'Retry-After': '1' }),
        } as unknown as Response;
      }
      return jsonResponse({ success: true, files: ['image-effects/shaders/a.json'] });
    });
    global.fetch = fetchMock as unknown as typeof fetch;
    const sleeps: number[] = [];

    const result = await webhookSave(
      CONFIG,
      { action: 'save_shader', name: 'a', data: { x: 1 } },
      { sleep: async (ms) => { sleeps.push(ms); }, random: () => 0 }
    );

    expect(result.url).toBe('https://static.example/image-effects/shaders/a.json');
    expect(sleeps).toEqual([1_000]); // Retry-After honoured
    const calls = fetchMock.mock.calls.map(([url, init]) => [
      String(url).split('/').pop(),
      ((init as RequestInit | undefined)?.headers as Record<string, string> | undefined)?.Authorization,
    ]);
    expect(calls).toEqual([
      ['upload-token', undefined],
      ['image-effects', 'Bearer tok-1'],
      ['upload-token', undefined],
      ['image-effects', 'Bearer tok-2'],
    ]);
  });

  it('gives up after 3 attempts on a persistent outage', async () => {
    const fetchMock = vi.fn(async (url: string) =>
      url.endsWith('/upload-token')
        ? jsonResponse({ token: 'tok', expires_at: Date.now() + 60_000 })
        : ({
            ...jsonResponse({ error: 'storage_unavailable' }, 503),
            headers: new Headers(),
          } as unknown as Response),
    );
    global.fetch = fetchMock as unknown as typeof fetch;

    await expect(
      webhookSave(CONFIG, { action: 'save_shader', name: 'a', data: {} }, { sleep: async () => {} }),
    ).rejects.toMatchObject({ status: 503 });
    expect(fetchMock.mock.calls.filter(([u]) => String(u).endsWith('/image-effects'))).toHaveLength(3);
  });

  it('fails the save when no token is issued', async () => {
    global.fetch = vi.fn(async () => jsonResponse({})) as unknown as typeof fetch;
    await expect(requestUploadToken(CONFIG, { action: 'save_shader', name: 'a' })).rejects.toThrow(/no upload token/);
  });

  it('exposes no webhook secret from config or the client', () => {
    expect(Object.keys(appConfig)).not.toContain('STORAGE_WEBHOOK_SECRET');
    const client = new StorageClient() as unknown as { config: Record<string, unknown> };
    expect(client.config).not.toHaveProperty('secret');
  });
});
