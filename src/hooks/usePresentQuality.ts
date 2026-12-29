/**
 * usePresentQuality.ts
 *
 * Dither and upscale filter of the present pass (Render quality). Persisted in
 * localStorage; pushed to the renderer on change and once it is ready.
 */

import { RefObject, useCallback, useEffect, useState } from 'react';
import type { RendererManager } from '../renderer/RendererManager';
import type { AdapterGpuType } from '../config/formatPolicy';
import {
    loadPresentQuality,
    normalizePresentQuality,
    resolvePresentQuality,
    savePresentQuality,
    type PresentQuality,
    type PresentQualitySettings,
} from '../services/presentQuality';

export interface UsePresentQualityReturn {
    /** What the renderer uses: an untouched upscale setting shows the adapter's default. */
    quality: PresentQuality;
    setQuality: (change: Partial<PresentQualitySettings>) => void;
}

export function usePresentQuality(rendererRef: RefObject<RendererManager | null>, rendererReady: boolean): UsePresentQualityReturn {
    const [settings, setSettings] = useState<PresentQualitySettings>(() => loadPresentQuality());
    const [adapter, setAdapter] = useState<AdapterGpuType | undefined>(undefined);

    useEffect(() => {
        if (!rendererReady) return;
        rendererRef.current?.setPresentQuality(settings);
        setAdapter(rendererRef.current?.getFormatCapabilities()?.adapterGpuType);
    }, [rendererReady, rendererRef, settings]);

    const setQuality = useCallback((change: Partial<PresentQualitySettings>) => {
        const next = normalizePresentQuality({ ...settings, ...change });
        savePresentQuality(next);
        setSettings(next);
    }, [settings]);

    return { quality: resolvePresentQuality(settings, adapter), setQuality };
}
