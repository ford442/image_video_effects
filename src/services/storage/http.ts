/**
 * HTTP helpers: path encoding, error mapping, JSON fetch.
 */

export class StorageHttpError extends Error {
  readonly status: number;
  readonly statusText: string;
  readonly body?: string;

  constructor(status: number, statusText: string, body?: string) {
    const detail = body?.trim() ? `: ${body.trim()}` : '';
    super(`HTTP ${status} ${statusText}${detail}`);
    this.name = 'StorageHttpError';
    this.status = status;
    this.statusText = statusText;
    this.body = body;
  }
}

/** Encode a single path segment for use in REST URLs (shader id, filename stem, etc.). */
export function encodeResourcePath(segment: string): string {
  return encodeURIComponent(segment.trim());
}

/** Build a static or absolute URL from a relative storage path. */
export function resolveStaticUrl(staticBase: string, path: string): string {
  if (path.startsWith('http://') || path.startsWith('https://')) {
    return path;
  }
  const base = staticBase.replace(/\/$/, '');
  const relative = path.replace(/^\//, '');
  return `${base}/${relative}`;
}

/** Map a failed fetch Response to StorageHttpError. */
export async function mapHttpError(response: Response): Promise<StorageHttpError> {
  let body: string | undefined;
  try {
    body = await response.text();
  } catch {
    body = undefined;
  }
  return new StorageHttpError(response.status, response.statusText, body);
}

/** Throw StorageHttpError when response is not ok. */
export async function assertOk(response: Response): Promise<Response> {
  if (!response.ok) {
    throw await mapHttpError(response);
  }
  return response;
}

export async function fetchJson<T>(url: string, init?: RequestInit): Promise<T> {
  const response = await fetch(url, init);
  await assertOk(response);
  return response.json() as Promise<T>;
}

export async function fetchText(url: string, init?: RequestInit): Promise<string> {
  const response = await fetch(url, init);
  await assertOk(response);
  return response.text();
}

/** Normalize list endpoints that return either a bare array or `{ key: T[] }`. */
export function unwrapListResponse<T>(
  data: T[] | Record<string, unknown>,
  key: string
): T[] {
  if (Array.isArray(data)) {
    return data;
  }
  if (data && typeof data === 'object') {
    const wrapped = (data as Record<string, unknown>)[key];
    if (Array.isArray(wrapped)) {
      return wrapped as T[];
    }
  }
  throw new Error(`Invalid response format: expected array or { ${key}: [] }`);
}

// ─── Retry on 503 / 429 ──────────────────────────────────────────────────────
//
// storage_manager answers 503 {"error":"storage_unavailable"} with a Retry-After
// header while its bucket is down, and the rate limiter answers 429 with one. Both
// are transient. This helper retries them a bounded number of times; it never
// retries any other status, and fetchWithRetry only retries GET/HEAD (the
// token-gated webhook upload drives retryOnUnavailable itself, re-minting a token
// per attempt).

/** Statuses worth retrying: the server says "not now", not "no". */
export const RETRYABLE_STATUSES: ReadonlySet<number> = new Set([429, 503]);

export interface RetryOptions {
  /** Total attempts including the first (default 3). */
  maxAttempts?: number;
  /** Backoff base when there is no usable Retry-After (default 500 ms). */
  baseDelayMs?: number;
  /** Never wait longer than this; a longer Retry-After ends retrying (default 60 s). */
  maxDelayMs?: number;
  /** Called before each wait, e.g. to show a "temporarily unavailable" state meanwhile. */
  onRetry?: (info: { attempt: number; delayMs: number; status: number }) => void;
  /** Injected for tests. */
  sleep?: (ms: number) => Promise<void>;
  random?: () => number;
  now?: () => number;
}

const DEFAULT_MAX_ATTEMPTS = 3;
const DEFAULT_BASE_DELAY_MS = 500;
const DEFAULT_MAX_DELAY_MS = 60_000;

const defaultSleep = (ms: number) => new Promise<void>((resolve) => setTimeout(resolve, ms));

/**
 * Parse a Retry-After value (RFC 9110 §10.2.3): delta-seconds or an HTTP-date.
 * Returns the wait in milliseconds (0 for a date in the past), or undefined when the
 * header is missing or unparsable.
 */
export function parseRetryAfter(value: string | null | undefined, nowMs: number = Date.now()): number | undefined {
  if (value == null) return undefined;
  const trimmed = value.trim();
  if (trimmed === '') return undefined;
  if (/^\d+$/.test(trimmed)) {
    return Number(trimmed) * 1000;
  }
  // HTTP-date (IMF-fixdate, or the obsolete RFC 850 / asctime forms): all start with a
  // day name and carry hh:mm:ss. Anything else is not guessed at by Date.parse.
  if (!/^[A-Za-z]{3}/.test(trimmed) || !/\d{2}:\d{2}:\d{2}/.test(trimmed)) {
    return undefined;
  }
  const at = Date.parse(trimmed);
  if (Number.isNaN(at)) return undefined;
  return Math.max(0, at - nowMs);
}

/**
 * Delay before retry number `retry` (1 = the first retry). A Retry-After is the floor,
 * plus up to one base delay of jitter; without one, exponential backoff with jitter.
 * Returns undefined when the server asks for longer than maxDelayMs: give up instead.
 */
export function computeRetryDelayMs(
  retry: number,
  retryAfter: string | null | undefined,
  options: RetryOptions = {}
): number | undefined {
  const base = options.baseDelayMs ?? DEFAULT_BASE_DELAY_MS;
  const max = options.maxDelayMs ?? DEFAULT_MAX_DELAY_MS;
  const random = options.random ?? Math.random;
  const floor = parseRetryAfter(retryAfter, (options.now ?? Date.now)());
  if (floor !== undefined) {
    if (floor > max) return undefined;
    return Math.min(max, floor + random() * base);
  }
  const exp = base * 2 ** (retry - 1);
  return Math.min(max, exp / 2 + random() * (exp / 2));
}

/**
 * Run `attempt` until it returns a non-retryable response or attempts run out.
 * Returns the last Response (which may still be a 503/429): callers keep their own
 * error handling. Network errors are not retried here.
 */
export async function retryOnUnavailable(
  attempt: (attemptNumber: number) => Promise<Response>,
  options: RetryOptions = {}
): Promise<Response> {
  const maxAttempts = Math.max(1, options.maxAttempts ?? DEFAULT_MAX_ATTEMPTS);
  const sleep = options.sleep ?? defaultSleep;
  for (let n = 1; ; n++) {
    const response = await attempt(n);
    if (!RETRYABLE_STATUSES.has(response.status) || n >= maxAttempts) {
      return response;
    }
    const delay = computeRetryDelayMs(n, response.headers?.get?.('Retry-After'), options);
    if (delay === undefined) {
      return response;
    }
    options.onRetry?.({ attempt: n, delayMs: delay, status: response.status });
    await sleep(delay);
  }
}

/** fetch() with bounded 503/429 retries. Only GET and HEAD are retried. */
export async function fetchWithRetry(
  url: string,
  init?: RequestInit,
  options: RetryOptions = {}
): Promise<Response> {
  const method = (init?.method ?? 'GET').toUpperCase();
  if (method !== 'GET' && method !== 'HEAD') {
    return fetch(url, init);
  }
  return retryOnUnavailable(() => fetch(url, init), options);
}

/** Thrown by callers that detect 503 storage_unavailable without a StorageHttpError. */
export class StorageUnavailableError extends Error {
  constructor(message = 'Storage is temporarily unavailable') {
    super(message);
    this.name = 'StorageUnavailableError';
  }
}

/**
 * True when `error` is storage_manager saying storage is down
 * (503 storage_unavailable), so the UI can show a "temporarily unavailable"
 * state instead of a failure.
 */
export function isStorageUnavailable(error: unknown): boolean {
  if (error instanceof StorageHttpError) {
    return error.status === 503 && /storage_unavailable/.test(error.body ?? '');
  }
  return error instanceof StorageUnavailableError;
}
