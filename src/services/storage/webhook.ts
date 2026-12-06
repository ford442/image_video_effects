/**
 * Webhook writes to the VPS storage manager.
 *
 * Each write is authorized by a short-lived token that storage_manager issues
 * for that action + name (`POST {webhookUrl}/upload-token`). The HMAC signing
 * secret lives only on the server: it used to be inlined into the client bundle
 * through a REACT_APP_* env var, which let anyone read it and forge uploads.
 */

import { assertOk, resolveStaticUrl, retryOnUnavailable, type RetryOptions } from './http';
import type {
  EffectConfigPayload,
  ShaderItem,
  StorageClientConfig,
  StorageSaveOptions,
  StorageSaveResponse,
  UploadTokenResponse,
  VideoConfigPayload,
} from './types';

/** Ask storage_manager for a token scoped to one write. */
export async function requestUploadToken(
  config: Pick<StorageClientConfig, 'webhookUrl'>,
  options: Pick<StorageSaveOptions, 'action' | 'name'>
): Promise<string> {
  const response = await fetch(`${config.webhookUrl}/upload-token`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ action: options.action, name: options.name }),
  });
  await assertOk(response);
  const body = (await response.json()) as Partial<UploadTokenResponse>;
  if (typeof body.token !== 'string' || body.token.length === 0) {
    throw new Error('storage_manager returned no upload token');
  }
  return body.token;
}

export async function webhookSave(
  config: StorageClientConfig,
  options: StorageSaveOptions,
  retry: RetryOptions = {}
): Promise<StorageSaveResponse> {
  const payload = JSON.stringify({
    action: options.action,
    name: options.name,
    data: options.data,
    timestamp: new Date().toISOString(),
  });

  // A 503 storage_unavailable (or 429) is retried, bounded, honouring Retry-After.
  // Every attempt mints a fresh token: by the time Retry-After has elapsed the old
  // one (60 s TTL) may have expired, and if storage failed mid-write the server has
  // already spent it.
  const response = await retryOnUnavailable(async () => {
    const token = await requestUploadToken(config, options);
    return fetch(`${config.webhookUrl}/image-effects`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${token}`,
      },
      body: payload,
    });
  }, retry);

  await assertOk(response);
  const result = (await response.json()) as StorageSaveResponse;

  const firstFile = result.files?.[0];
  if (firstFile !== undefined) {
    result.url = resolveStaticUrl(config.staticUrl, firstFile);
  }

  return result;
}

export function saveShaderPayload(
  name: string,
  wgslCode: string,
  metadata: Partial<ShaderItem> = {}
): StorageSaveOptions {
  return {
    action: 'save_shader',
    name,
    data: {
      name,
      wgsl_code: wgslCode,
      ...metadata,
      saved_at: new Date().toISOString(),
    },
  };
}

export function saveEffectConfigPayload(
  name: string,
  config: EffectConfigPayload
): StorageSaveOptions {
  return {
    action: 'save_metadata',
    name,
    data: {
      type: 'effect_config',
      name,
      ...config,
      saved_at: new Date().toISOString(),
    },
  };
}

export function saveOutputPayload(
  name: string,
  imageData: string,
  metadata: Record<string, unknown> = {}
): StorageSaveOptions {
  return {
    action: 'save_output',
    name,
    data: {
      image_data: imageData,
      ...metadata,
      saved_at: new Date().toISOString(),
    },
  };
}

export function saveVideoConfigPayload(
  name: string,
  config: VideoConfigPayload
): StorageSaveOptions {
  return {
    action: 'save_video_config',
    name,
    data: {
      type: 'video_config',
      ...config,
      saved_at: new Date().toISOString(),
    },
  };
}

export function uploadTexturePayload(
  name: string,
  textureData: string,
  metadata: Record<string, unknown> = {}
): StorageSaveOptions {
  return {
    action: 'upload_texture',
    name,
    data: {
      texture_data: textureData,
      ...metadata,
      saved_at: new Date().toISOString(),
    },
  };
}

export type UploadFileType = 'image' | 'video' | 'audio' | 'shader';

const UPLOAD_ACTION: Record<UploadFileType, StorageSaveOptions['action'] | 'upload_audio'> = {
  image: 'upload_texture',
  video: 'save_video_config',
  audio: 'upload_audio',
  shader: 'save_shader',
};

export function fileUploadPayload(
  file: File,
  base64Data: string,
  type: UploadFileType
): StorageSaveOptions {
  const action = UPLOAD_ACTION[type];
  if (!action) {
    throw new Error(`Unsupported file type: ${type}`);
  }

  return {
    action,
    name: file.name,
    data: {
      file_data: base64Data,
      file_name: file.name,
      file_type: file.type,
      file_size: file.size,
      upload_type: type,
      saved_at: new Date().toISOString(),
    },
  };
}

export function readFileAsBase64(file: File): Promise<string> {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => {
      const result = reader.result as string;
      resolve(result.split(',')[1] ?? '');
    };
    reader.onerror = reject;
    reader.readAsDataURL(file);
  });
}
