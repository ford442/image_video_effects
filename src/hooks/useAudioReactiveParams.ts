import { useState, useEffect, useCallback, useRef, RefObject, Dispatch, SetStateAction } from 'react';
import { RenderMode, ShaderEntry, SlotParams } from '../renderer/types';
import { RendererManager } from '../renderer/RendererManager';
import { AUDIO_FFT_BINS, useAudioAnalyzer } from './useAudioAnalyzer';
import { useAudioSources, type AudioSourcesControl } from './useAudioSources';
import { AudioSlotInput, computeAudioSlotUpdates, resolveAudioTargets } from '../utils/audioParamMapping';
import { baseFor, isHeld } from '../services/audioParamHold';

const SILENT_BINS = new Float32Array(AUDIO_FFT_BINS);

export interface UseAudioReactiveParamsOptions {
    rendererRef: RefObject<RendererManager | null>;
    modes: RenderMode[];
    availableModes: ShaderEntry[];
    updateSlotParam: (slotIndex: number, updates: Partial<SlotParams>) => void;
    getShaderDefaults: (shaderId: string, numParams?: number) => number[];
    setStatus: (status: string) => void;
    /** Quality-tier slot cap; falls back to the renderer's policy. */
    maxActiveSlots?: number;
    /** "Shader sound" is on and a shader in a slot makes sound. */
    shaderSoundLive?: boolean;
}

export interface UseAudioReactiveParamsReturn {
    /** Which sound the shaders and the sliders follow (#1950). */
    audioSources: AudioSourcesControl;
    /** Audio also moves the sliders. The shader buffers are fed with or without it. */
    audioReactiveParams: boolean;
    setAudioReactiveParams: Dispatch<SetStateAction<boolean>>;
    audioReactiveAmount: number;
    setAudioReactiveAmount: Dispatch<SetStateAction<number>>;
}

/**
 * Feeds the audio bus's spectrum to the shaders (extraBuffer / plasmaBuffer) while any source
 * is live, and moves the slot sliders by it while "audio-reactive params" is on.
 */
export function useAudioReactiveParams({
    rendererRef,
    modes,
    availableModes,
    updateSlotParam,
    getShaderDefaults,
    setStatus,
    maxActiveSlots,
    shaderSoundLive = false,
}: UseAudioReactiveParamsOptions): UseAudioReactiveParamsReturn {
    const [audioReactiveParams, setAudioReactiveParams] = useState(false);
    const [audioReactiveAmount, setAudioReactiveAmount] = useState(0.8);

    const { startAudio: startAudioAnalyzer, stopAudio: stopAudioAnalyzer, getAudioData: getAudioAnalyzerData, getAudioBins } =
        useAudioAnalyzer();
    const { control: audioSources, live, fail } = useAudioSources(audioReactiveParams, shaderSoundLive);

    const audioParamSmoothedRef = useRef<Record<string, number>>({});
    const slotShaderIdsRef = useRef<Array<RenderMode | undefined>>([]);

    const feedShaders = useCallback((bass: number, mid: number, treble: number, bins: Float32Array) => {
        rendererRef.current?.updateAudioData(bass, mid, treble);
        rendererRef.current?.updateAudioFrequencyBins(bins);
    }, [rendererRef]);

    const updateAudio = useCallback(() => {
        const manager = rendererRef.current;
        if (!manager) return;

        const { bass, mid, treble } = getAudioAnalyzerData();
        const fftBins = getAudioBins();
        feedShaders(bass, mid, treble, fftBins);
        if (!audioReactiveParams) return;

        const overall = (bass + mid + treble) / 3.0;
        const bands = { bass, mid, treble, overall };

        // Every active slot (bounded by the quality-tier cap), every category
        // whose params declare `audio` — generative keeps positional fallback.
        const cap = Math.max(1, maxActiveSlots ?? manager.getMaxActiveSlots());
        const slots: AudioSlotInput[] = [];
        const lastIds = slotShaderIdsRef.current;
        for (let slot = 0; slot < Math.min(cap, modes.length); slot++) {
            const shaderId = modes[slot];
            if (lastIds[slot] !== shaderId) {
                // Shader swapped under this slot: drop its smoothing (performer
                // bases are cleared by setMode via audioParamHold.clearSlot).
                for (const k of Object.keys(audioParamSmoothedRef.current)) {
                    if (k.startsWith(`${slot}:`)) delete audioParamSmoothedRef.current[k];
                }
                lastIds[slot] = shaderId;
            }
            if (!shaderId || shaderId === 'none') continue;
            const shaderEntry = availableModes.find(m => m.id === shaderId);
            if (!shaderEntry) continue;
            const targets = resolveAudioTargets(shaderEntry);
            if (targets.length === 0) continue;
            slots.push({ slot, targets, defaults: getShaderDefaults(shaderId, 4) });
        }

        const updates = computeAudioSlotUpdates({
            slots,
            bands,
            fftBins,
            amount: audioReactiveAmount,
            smoothed: audioParamSmoothedRef.current,
            isHeld,
            baseFor,
        });
        // updateSlotParam already pushes to the renderer; one write per slot.
        for (const { slot, updates: u } of updates) updateSlotParam(slot, u);
    }, [
        audioReactiveParams,
        audioReactiveAmount,
        maxActiveSlots,
        modes,
        availableModes,
        updateSlotParam,
        getAudioAnalyzerData,
        getAudioBins,
        feedShaders,
        getShaderDefaults,
        rendererRef,
    ]);

    const updateAudioRef = useRef(updateAudio);
    useEffect(() => { updateAudioRef.current = updateAudio; }, [updateAudio]);

    // Sliders keep running without a source, so that they settle on their base values.
    const running = live.length > 0 || audioReactiveParams;
    useEffect(() => {
        if (!running) return;

        let rafId: number;
        const tick = () => {
            updateAudioRef.current();
            rafId = requestAnimationFrame(tick);
        };
        rafId = requestAnimationFrame(tick);

        return () => {
            cancelAnimationFrame(rafId);
            // Nobody writes the buffers from here on: do not leave the last sound in them.
            feedShaders(0, 0, 0, SILENT_BINS);
        };
    }, [running, feedShaders]);

    useEffect(() => {
        if (live.length === 0) {
            stopAudioAnalyzer();
            return;
        }
        let current = true;
        void startAudioAnalyzer(live).then((failed) => {
            if (!failed || !current) return;
            fail(failed);
            setStatus(failed === 'mic' ? '🎤 Microphone is not available' : '🎬 The video\'s sound is not available');
        });
        return () => { current = false; };
    }, [live, fail, setStatus, startAudioAnalyzer, stopAudioAnalyzer]);

    useEffect(() => {
        if (audioReactiveParams) return;
        audioParamSmoothedRef.current = {};
        slotShaderIdsRef.current = [];
    }, [audioReactiveParams]);

    // Keyboard shortcuts: A toggles audio-reactive; [ ] adjust amount
    useEffect(() => {
        const handleKeyDown = (e: KeyboardEvent) => {
            if (e.target instanceof HTMLInputElement || e.target instanceof HTMLTextAreaElement) return;

            if (e.key === 'a' || e.key === 'A') {
                setAudioReactiveParams(prev => {
                    const next = !prev;
                    setStatus(next ? '🔊 Audio-reactive params ON' : '🔇 Audio-reactive params OFF');
                    return next;
                });
            }
            if (e.key === '[') {
                setAudioReactiveAmount(prev => {
                    const next = Math.max(0, Math.min(1, prev - 0.1));
                    setStatus(`🔊 Audio React Amount: ${Math.round(next * 100)}%`);
                    return next;
                });
            }
            if (e.key === ']') {
                setAudioReactiveAmount(prev => {
                    const next = Math.max(0, Math.min(1, prev + 0.1));
                    setStatus(`🔊 Audio React Amount: ${Math.round(next * 100)}%`);
                    return next;
                });
            }
        };

        window.addEventListener('keydown', handleKeyDown);
        return () => window.removeEventListener('keydown', handleKeyDown);
    }, [setStatus]);

    return {
        audioSources,
        audioReactiveParams,
        setAudioReactiveParams,
        audioReactiveAmount,
        setAudioReactiveAmount,
    };
}
