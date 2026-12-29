/**
 * Lazy loader for public/shader_coordinates.json (scripts/generate_shader_coordinates.mjs).
 * Fetched on first use so the map is not part of the main bundle.
 */
export interface ShaderCoordData {
  coordinate: number;
  name: string;
  category: string;
  features: string[];
  tags: string[];
}

export type ShaderCoordMap = Record<string, ShaderCoordData>;

let pending: Promise<ShaderCoordMap> | null = null;

async function fetchCoordinates(): Promise<ShaderCoordMap> {
  const response = await fetch('./shader_coordinates.json');
  if (!response.ok) throw new Error(`HTTP ${response.status}`);
  const raw = (await response.json()) as Record<string, ShaderCoordData | { coordinate: null }>;
  // `coordinate: null` marks a shader as deliberately unplaced.
  return Object.fromEntries(
    Object.entries(raw).filter((e): e is [string, ShaderCoordData] => e[1].coordinate !== null)
  );
}

/** Resolves to an empty map if the file cannot be read; the next call tries again. */
export function loadShaderCoordinates(): Promise<ShaderCoordMap> {
  pending ??= fetchCoordinates().catch((error) => {
    console.warn('[shaderCoordinates] failed to load shader_coordinates.json:', error);
    pending = null;
    return {};
  });
  return pending;
}

export function resetShaderCoordinatesForTests(): void {
  pending = null;
}
