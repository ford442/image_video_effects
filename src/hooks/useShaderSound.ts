import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import type { RefObject } from 'react';
import type { RendererManager } from '../renderer/RendererManager';
import type { RenderMode, ShaderEntry } from '../renderer/types';
import type { ShaderSoundPlayer, ShaderSoundStatus } from '../services/shaderSound/shaderSoundPlayer';
import { resolveShaderId } from '../utils/resolveShaderId';

const VOLUME_KEY = 'pixelocity.ui.shaderSoundVolume';
const DEFAULT_VOLUME = 0.6;

function loadVolume(): number {
    try {
        const stored = parseFloat(localStorage.getItem(VOLUME_KEY) ?? '');
        if (stored >= 0 && stored <= 1) return stored;
    } catch {
        // ignore privacy errors
    }
    return DEFAULT_VOLUME;
}

function anyMakesSound(modes: readonly RenderMode[], availableModes: readonly ShaderEntry[]): boolean {
    const ids = new Set(modes.map((id) => resolveShaderId(id)));
    return availableModes.some((s) => s.audioOutput && ids.has(s.id));
}

export interface UseShaderSoundReturn {
    /** A shader in a slot makes sound, or the sound is still switched on. */
    visible: boolean;
    /** A shader in a slot makes sound. */
    hasSource: boolean;
    /** It is switched on and the shader a slot is running makes sound, also while the next one loads. */
    live: boolean;
    status: ShaderSoundStatus;
    volume: number;
    setOn: (on: boolean) => void;
    setVolume: (volume: number) => void;
    /** Peak level at the speakers, 0..1. */
    readLevel: () => number;
    /** The renderer was (re)created. */
    onRendererInit: () => void;
}

/**
 * Shader sound (#1949): what the "Shader sound" panel shows and does. Separate from `isMuted`,
 * which is the source video. "On" lives in memory only and nothing but `setOn` sets it, so no
 * shader, link, attract mode or Auto-DJ can start sound.
 */
export function useShaderSound(
    rendererRef: RefObject<RendererManager | null>,
    modes: readonly RenderMode[],
    availableModes: readonly ShaderEntry[],
    /** Per slot; while its shader is loading, or failed to, the slot still runs the one before. */
    slotStatus?: readonly ('idle' | 'loading' | 'error')[],
): UseShaderSoundReturn {
    const [status, setStatus] = useState<ShaderSoundStatus>({ state: 'off' });
    const [volume, setVolumeState] = useState(loadVolume);
    const volumeRef = useRef(volume);
    const playerRef = useRef<ShaderSoundPlayer | null>(null);
    const loadingRef = useRef<Promise<ShaderSoundPlayer> | null>(null);

    const [bound, setBound] = useState(modes);
    useEffect(() => {
        setBound((prev) => {
            const next = modes.map((id, slot) => ((slotStatus?.[slot] ?? 'idle') === 'idle' ? id : prev[slot] ?? 'none'));
            return next.length === prev.length && next.every((id, slot) => id === prev[slot]) ? prev : next;
        });
    }, [modes, slotStatus]);

    const hasSource = useMemo(() => anyMakesSound(modes, availableModes), [modes, availableModes]);
    const boundHasSource = useMemo(() => anyMakesSound(bound, availableModes), [bound, availableModes]);

    const load = useCallback(() => {
        loadingRef.current ??= import(/* webpackChunkName: "shader-sound" */ '../services/shaderSound/shaderSoundPlayer')
            .then(({ ShaderSoundPlayer: Player }) => {
                const player = new Player({
                    setSink: (sink) => rendererRef.current?.setAudioOutSink(sink),
                    onStatus: setStatus,
                });
                player.setVolume(volumeRef.current);
                playerRef.current = player;
                return player;
            })
            .catch((e) => {
                loadingRef.current = null;
                throw e;
            });
        return loadingRef.current;
    }, [rendererRef]);

    // Ahead of the click, so that the click itself can start the AudioContext.
    useEffect(() => {
        if (hasSource) load().catch(() => undefined);
    }, [hasSource, load]);

    useEffect(() => () => { void playerRef.current?.setOn(false); }, []);

    const setOn = useCallback((on: boolean) => {
        if (playerRef.current) {
            void playerRef.current.setOn(on);
            return;
        }
        load().then(
            (player) => player.setOn(on),
            () => setStatus({ state: 'failed', message: 'Shader sound could not be loaded. Check the connection and try again.' }),
        );
    }, [load]);

    const setVolume = useCallback((next: number) => {
        volumeRef.current = next;
        setVolumeState(next);
        playerRef.current?.setVolume(next);
        try {
            localStorage.setItem(VOLUME_KEY, String(next));
        } catch {
            // ignore quota / privacy errors
        }
    }, []);

    const readLevel = useCallback(() => playerRef.current?.readLevel() ?? 0, []);
    const onRendererInit = useCallback(() => playerRef.current?.reattach(), []);

    const on = status.state !== 'off' && status.state !== 'failed';
    return {
        visible: hasSource || on,
        live: boundHasSource && on,
        hasSource, status, volume, setOn, setVolume, readLevel, onRendererInit,
    };
}
