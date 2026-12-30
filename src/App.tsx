import { useState, useEffect, useCallback, useRef } from 'react';
import { AppShell } from './components/app/AppShell';
import { AppOverlays } from './components/app/AppOverlays';
import { DEFAULT_B3HD_SEGMENT_LENGTH, DEFAULT_B3HD_INTERVAL_SECONDS } from './config/appConfig';
import { RenderQualityMode } from './config/performancePolicy';
import type { InternalColorFormat } from './config/formatPolicy';
import type { RendererDiagnosticsSummary } from './components/controls/panels/AdvancedDebugPanel';
import type { PassTiming } from './renderer/passTimings';
import type { ImageRecord } from './types/aiVj';
import { isRenderQualityMode, loadRenderQualityMode, saveRenderQualityMode } from './services/renderQuality';
import { loadSourceAutoExposure, saveSourceAutoExposure } from './services/sourceAutoExposure';
import { RendererManager } from './renderer/RendererManager';
import { VideoRecord } from './syncTypes';
import { VideoSegment } from './services/videoSegmentManager';
import { saveMyVjSet } from './services/myVjSets';
import { MidiControlAdapter } from './services/midiControl';
import {
    useDepthEstimation,
    useRendererBackend,
    useShaderMode,
    useAudioReactiveParams,
    useContentManifest,
    useShaderCatalogLoad,
    useImageLoading,
    useShaderBoot,
    useAiVjHandlers,
    useWebcam,
    useShareChain,
    useB3hdMode,
    useRoulette,
    useGenerativeShowcase,
    useGeneratorSource,
    useRecording,
    useRemoteSync,
    useTestHarness,
} from './hooks';
import { useThumbnailManifest } from './hooks/useThumbnailManifest';
import { useShaderWarmup } from './hooks/useShaderWarmup';
import { useLocalMediaLoader, useLocalMediaUpload } from './hooks/useLocalMediaUpload';
import { WEBCAM_FUN_SHADERS, getShaderDefaults } from './app/constants/shaderDefaults';
import { defaultSlotParams } from './app/constants/defaultSlotParams';
import { RenderMode, ShaderEntry, ShaderCategory, InputSource, SlotParams } from './renderer/types';
import { touch as touchAudioParam } from './services/audioParamHold';
import { LAYER_OPACITY_PARAM, useSlotCompositing } from './hooks/useSlotCompositing';
import { useHdrToneMap } from './hooks/useHdrToneMap';
import { usePresentQuality } from './hooks/usePresentQuality';
import { useCanvasColor } from './hooks/useCanvasColor';
import { useShaderSound } from './hooks/useShaderSound';
import './styles/index.css';

/** Status-bar text until the renderer is up (instead of a premature "Ready." over a black canvas). */
const STARTING_STATUS = 'Starting renderer…';

function MainApp() {
    const [activeTab, setActiveTab] = useState<'main' | 'live-studio'>('main');
    const [shaderCategory, setShaderCategory] = useState<ShaderCategory>('image');
    const [modes, setModes] = useState<RenderMode[]>(['none', 'none', 'none', 'none', 'none', 'none']);
    const [activeSlot, setActiveSlot] = useState<number>(0);
    const [slotParams, setSlotParams] = useState<SlotParams[]>([
        defaultSlotParams,
        defaultSlotParams,
        defaultSlotParams,
        defaultSlotParams,
        defaultSlotParams,
        defaultSlotParams,
    ]);
    const [autoChangeEnabled, setAutoChangeEnabled] = useState(false);
    const [autoChangeDelay, setAutoChangeDelay] = useState(10);
    const [status, setStatus] = useState(STARTING_STATUS);
    const [slotShaderStatus, setSlotShaderStatus] = useState<Array<'idle' | 'loading' | 'error'>>(['idle', 'idle', 'idle', 'idle', 'idle', 'idle']);
    const [imageManifest, setImageManifest] = useState<ImageRecord[]>([]);
    const [videoList, setVideoList] = useState<VideoRecord[]>([]);
    const [currentImageUrl, setCurrentImageUrl] = useState<string | undefined>();
    const [availableModes, setAvailableModes] = useState<ShaderEntry[]>([]);
    const [inputSource, setInputSource] = useState<InputSource>('image');
    const [activeGenerativeShader, setActiveGenerativeShader] = useState<string>('gen-orb');
    const [videoSourceUrl] = useState<string | undefined>(undefined);
    const [isMuted, setIsMuted] = useState(true);
    const [selectedVideo, setSelectedVideo] = useState<string>('');
    const [videoB3hdMode, setVideoB3hdMode] = useState(false);
    const [b3hdSegmentLength, setB3hdSegmentLength] = useState(DEFAULT_B3HD_SEGMENT_LENGTH);
    const [b3hdIntervalSeconds, setB3hdIntervalSeconds] = useState(DEFAULT_B3HD_INTERVAL_SECONDS);
    const [currentSegment, setCurrentSegment] = useState<VideoSegment | null>(null);
    const [showSidebar, setShowSidebar] = useState(true);
    const [showShaderScanner, setShowShaderScanner] = useState(false);
    const [showStorageBrowser, setShowStorageBrowser] = useState(false);
    const [storageBrowserTab] = useState<'shaders' | 'images' | 'videos'>('shaders');
    const [mousePosition, setMousePosition] = useState({ x: 0.5, y: 0.5 });
    const [isMouseDown, setIsMouseDown] = useState(false);
    const [midiEngageSignal, setMidiEngageSignal] = useState(0);
    const previewBlobUrlsRef = useRef<string[]>([]);
    const [shadersReady, setShadersReady] = useState(false);
    const [renderQualityMode, setRenderQualityMode] = useState<RenderQualityMode>(() => {
        if (typeof window !== 'undefined') {
            const fromUrl = new URLSearchParams(window.location.search).get('renderQuality');
            if (isRenderQualityMode(fromUrl)) return fromUrl;
        }
        return loadRenderQualityMode();
    });
    const [sourceAutoExposure, setSourceAutoExposure] = useState(() => loadSourceAutoExposure());
    const [performanceHud, setPerformanceHud] = useState<{
        internalWidth: number;
        internalHeight: number;
        scale: number;
        targetFps: number;
        adaptive: boolean;
        maxActiveSlots: number;
        colorFormat: InternalColorFormat;
        estimatedTextureMiB: number;
        requestedColorFormat: InternalColorFormat;
        fp32Pinned: boolean;
        fp32PinnedBy: string[];
        maxPassesPerFrame: number;
        historyLayers: number;
        workingSizeCap: number;
    }>({
        internalWidth: 2048,
        internalHeight: 2048,
        scale: 1,
        targetFps: 60,
        adaptive: true,
        maxActiveSlots: 3,
        colorFormat: 'rgba32float',
        estimatedTextureMiB: 0,
        requestedColorFormat: 'rgba32float',
        fp32Pinned: false,
        fp32PinnedBy: [],
        maxPassesPerFrame: 12,
        historyLayers: 8,
        workingSizeCap: 1024,
    });

    const [rendererDiagnostics, setRendererDiagnostics] =
        useState<RendererDiagnosticsSummary | null>(null);

    const rendererRef = useRef<RendererManager | null>(null);
    const modesRef = useRef<RenderMode[]>(modes);
    const availableModesRef = useRef<ShaderEntry[]>(availableModes);
    const slotParamsRef = useRef<SlotParams[]>(slotParams);
    const inputSourceRef = useRef<InputSource>(inputSource);
    const fileInputImageRef = useRef<HTMLInputElement>(null);
    const fileInputVideoRef = useRef<HTMLInputElement>(null);
    const slotShaderStatusRef = useRef<Array<'idle' | 'loading' | 'error'>>(['idle', 'idle', 'idle', 'idle', 'idle', 'idle']);
    const webgpuCanvasRef = useRef<HTMLCanvasElement | null>(null);

    useEffect(() => { modesRef.current = modes; }, [modes]);
    useEffect(() => { availableModesRef.current = availableModes; }, [availableModes]);
    useEffect(() => { slotParamsRef.current = slotParams; }, [slotParams]);
    useEffect(() => { inputSourceRef.current = inputSource; }, [inputSource]);

    const {
        activeRendererType,
        jsFps,
        wasmFps,
        isRendererSwitching,
        rendererReady,
        supportsDeepWorkgroup,
        handleSwitchRenderer,
        onInitCanvas,
    } = useRendererBackend({
        rendererRef,
        modesRef,
        slotParamsRef,
        availableModesRef,
        inputSourceRef,
        setStatus,
    });

    const {
        setMode,
        updateSlotParam,
        mapShaderParamUpdates,
        handleApplyParamsDirect,
        syncInputSourceToRenderer,
    } = useShaderMode({
        rendererRef,
        availableModes,
        availableModesRef,
        modesRef,
        slotParamsRef,
        inputSourceRef,
        slotShaderStatusRef,
        setModes,
        setSlotParams,
        setSlotShaderStatus,
        setInputSource,
    });
    useShaderWarmup(rendererRef, availableModesRef);
    const compositing = useSlotCompositing(rendererRef, rendererReady);
    const shaderSound = useShaderSound(rendererRef, modes, availableModes, slotShaderStatus);
    const { onRendererInit: attachShaderSound } = shaderSound;
    const handleInitCanvas = useCallback(() => {
        onInitCanvas();
        attachShaderSound();
    }, [onInitCanvas, attachShaderSound]);
    const hdr = useHdrToneMap(rendererRef, rendererReady);
    const presentQuality = usePresentQuality(rendererRef, rendererReady);

    const {
                isModelLoaded,
        loadDepthModel,
        runDepthAnalysis,
    } = useDepthEstimation({
        rendererRef,
        currentImageUrl,
        setStatus,
    });

    const {
        audioSources,
        audioReactiveParams,
        setAudioReactiveParams,
        audioReactiveAmount,
        setAudioReactiveAmount,
    } = useAudioReactiveParams({
        rendererRef,
        modes,
        availableModes,
        updateSlotParam,
        getShaderDefaults,
        setStatus,
        maxActiveSlots: performanceHud.maxActiveSlots,
        shaderSoundLive: shaderSound.live,
    });

    useContentManifest({
        rendererRef,
        setImageManifest,
        setVideoList,
        setStatus,
    });

    useShaderCatalogLoad({
        setAvailableModes,
        setShadersReady,
        setStatus,
        rendererReady,
        supportsDeepWorkgroup,
        availableModes,
        // Measured only on the TS backend (its boot probe); WASM reports no storage caps.
        getFormatCapabilities: () => rendererRef.current?.getActiveRendererType() === 'webgpu'
            ? rendererRef.current.getFormatCapabilities()
            : undefined,
    });

    const { handleLoadImage, handleNewRandomImage } = useImageLoading({
        rendererRef,
        isModelLoaded,
        runDepthAnalysis,
        imageManifest,
        setCurrentImageUrl,
        setStatus,
    });

    const bootSettled = useShaderBoot({
        rendererReady,
        shadersReady,
        modes,
        setMode,
        setStatus,
        imageManifest,
        currentImageUrl,
        inputSource,
        handleNewRandomImage,
        availableModes,
        autoChangeEnabled,
        autoChangeDelay,
        shaderCategory,
        syncInputSourceToRenderer,
    });

    const handleUpdateStack = useCallback((ids: string[]) => {
        setModes(prev => {
            const next = [...prev];
            ids.slice(0, 3).forEach((id, i) => { next[i] = id; });
            return next;
        });
    }, []);

    const handleUpdateParams = useCallback((paramsList: Record<string, number>[]) => {
        paramsList.forEach((slotParamsUpdates, slotIndex) => {
            const updates = mapShaderParamUpdates(slotParamsUpdates, slotIndex);
            if (Object.keys(updates).length > 0) {
                updateSlotParam(slotIndex, updates);
            }
        });
    }, [mapShaderParamUpdates, updateSlotParam]);

    // A shader-stack change (set recall, a preset swap) dissolves instead of cutting once this is
    // armed; param moves never fire it. TS WebGPU only: the manager ignores it on WASM / Canvas2D.
    const armCrossfade = useCallback((durationMs: number) => {
        rendererRef.current?.armCrossfade(durationMs);
    }, []);

    const {
        aiVj,
        aiVjStatus,
        aiVjMessage,
        isAiVjMode,
        toggleAiVj,
        handleGenerateFromVibe,
        handleRandomizeParams,
        handleTriggerNextTransition,
        handleSavePreset,
        startAutoTransition,
        stopAutoTransition,
    } = useAiVjHandlers({
        imageManifest,
        availableModes,
        modes,
        currentImageUrl,
        handleLoadImage,
        handleUpdateStack,
        handleUpdateParams,
        handleApplyParamsDirect,
        armCrossfade,
        setStatus,
    });

    const {
        isWebcamActive,
        webcamError,
        showWebcamShaderSuggestions,
        videoElementRef,
        startWebcam,
        stopWebcam,
        applyWebcamFunShader,
    } = useWebcam({
        syncInputSourceToRenderer,
        setShaderCategory,
        setStatus,
        setMode,
        setActiveSlot,
    });

    const {
        showShareModal,
        setShowShareModal,
        shareableLink,
        shareVibeText,
        buildVjChainString,
        handleShareVjSet,
        applySharedChain,
        copyChainShareLink,
        getCurrentChain,
        openRecordingShareModal,
    } = useShareChain({
        modes,
        activeSlot,
        slotParams,
        inputSource,
        currentImageUrl,
        activeGenerativeShader,
        availableModesRef,
        aiVj,
        setMode,
        setActiveSlot,
        updateSlotParam,
        syncInputSourceToRenderer,
        setActiveGenerativeShader,
        handleLoadImage,
        startWebcam,
        setStatus,
        slotModes: compositing.slotModes,
        slotLayers: compositing.slotLayers,
        applySlotCompositing: compositing.applySlotCompositing,
    });

    useB3hdMode({
        videoB3hdMode,
        inputSource,
        videoList,
        b3hdSegmentLength,
        b3hdIntervalSeconds,
        setCurrentSegment,
        setSelectedVideo,
        setVideoList,
    });

    const { hasHealthyThumbnail } = useThumbnailManifest();

    const {
        isRouletteActive,
        chaosModeEnabled,
        setChaosModeEnabled,
        showConfetti,
        rouletteFlashRef,
        handleRandomizeSlot,
        triggerRoulette,
        triggerRandomizeAllSlots,
    } = useRoulette({
        availableModes,
        modes,
        activeSlot,
        setMode,
        updateSlotParam,
        setStatus,
        hasThumbnail: hasHealthyThumbnail,
    });

    const {
        generativeShowcaseActive,
        generativeShowcaseLocked,
        generativeShowcaseDelay,
        setGenerativeShowcaseDelay,
        startGenerativeShowcase,
        stopGenerativeShowcase,
    } = useGenerativeShowcase({
        availableModes,
        setMode,
        updateSlotParam,
        syncInputSourceToRenderer,
        setActiveGenerativeShader,
        setStatus,
        hasThumbnail: hasHealthyThumbnail,
        isMouseDown,
        mousePosition,
        midiEngageSignal,
    });

    // Generative input: the picked shader runs as the source, ahead of the effect slots.
    const { generatorParams, setGeneratorParam } = useGeneratorSource({
        rendererRef,
        rendererReady,
        inputSource,
        activeGenerativeShader,
        availableModes,
        setActiveGenerativeShader,
        setMode,
        setStatus,
    });

    // MIDI engagement while attract mode is active (independent of Live Control panel)
    useEffect(() => {
        if (!generativeShowcaseActive || generativeShowcaseLocked) return;
        const adapter = new MidiControlAdapter();
        let cancelled = false;
        void adapter.requestAccess().then((ok) => {
            if (!ok || cancelled) return;
            adapter.subscribe(() => {
                setMidiEngageSignal((s) => s + 1);
            });
        });
        return () => {
            cancelled = true;
            adapter.disable();
        };
    }, [generativeShowcaseActive, generativeShowcaseLocked]);

    const handlePreviewImportShader = useCallback(async (id: string, wgsl: string, name: string) => {
        const manager = rendererRef.current;
        if (!manager) {
            setStatus('Renderer not ready for preview');
            return;
        }
        const blobUrl = URL.createObjectURL(new Blob([wgsl], { type: 'text/plain' }));
        previewBlobUrlsRef.current.push(blobUrl);
        const loaded = await manager.loadShader(id, blobUrl);
        if (!loaded) {
            setStatus(`Failed to load preview shader: ${name}`);
            return;
        }
        syncInputSourceToRenderer('generative');
        setActiveGenerativeShader(id);
        // The preview is not in the catalog, so the generator hook leaves it alone: arm it here.
        // Backends without a generator stage fall back to slot 0.
        if (!(await manager.setGenerator(id))) void setMode(0, id as RenderMode);
        setShaderCategory('generative');
        setStatus(`Preview loaded: ${name}`);
    }, [syncInputSourceToRenderer, setMode, setStatus]);

    useEffect(() => () => {
        previewBlobUrlsRef.current.forEach((url) => URL.revokeObjectURL(url));
    }, []);

    const {
        isRecording,
        recordingCountdown,
        startRecording,
        stopRecording,
        gpuEncode,
        gpuEncodeAvailable,
        setGpuEncode,
        includeSound,
        setIncludeSound,
    } = useRecording({
        shaderSoundLive: shaderSound.live,
        rendererRef,
        webgpuCanvasRef,
        openRecordingShareModal,
        setStatus,
    });

    const canvasColor = useCanvasColor(rendererRef, rendererReady, isRecording);

    const { loadLocalMedia } = useLocalMediaLoader({
        loadImage: async (url) => {
            syncInputSourceToRenderer('image');
            setStatus('Loading image...');
            await handleLoadImage(url);
            setStatus('Image loaded');
        },
        loadVideo: (url) => {
            setSelectedVideo(url);
            syncInputSourceToRenderer('video');
        },
    });
    const { handleFileChange: handleUploadFileChange } = useLocalMediaUpload(loadLocalMedia);

    useRemoteSync({
        modes,
        activeSlot,
        slotParams,
        shaderCategory,
        inputSource,
        autoChangeEnabled,
        autoChangeDelay,
        isModelLoaded,
        availableModes,
        videoList,
        selectedVideo,
        isMuted,
        setMode,
        setActiveSlot,
        updateSlotParam,
        setShaderCategory,
        syncInputSourceToRenderer,
        setAutoChangeEnabled,
        setAutoChangeDelay,
        handleNewRandomImage,
        loadDepthModel,
        setSelectedVideo,
        setIsMuted,
        handleRandomizeSlot,
        triggerRandomizeAllSlots,
        triggerRoulette,
        loadLocalMedia,
    });

    useTestHarness({ rendererRef, rendererReady });

    // Boot paths that set no status of their own (e.g. a ?mode= start) must not leave "Starting…" up.
    useEffect(() => {
        if (rendererReady) setStatus(prev => (prev === STARTING_STATUS ? 'Ready.' : prev));
    }, [rendererReady]);

    useEffect(() => {
        if (!rendererReady) return;
        const manager = rendererRef.current;
        if (!manager) return;
        manager.setRenderQuality(renderQualityMode, {
            supportsDeepWorkgroup: manager.getSupportsDeepWorkgroup(),
            formatCaps: manager.getFormatCapabilities(),
        });
    }, [rendererReady, renderQualityMode]);

    useEffect(() => {
        if (!rendererReady) return;
        rendererRef.current?.setSourceAutoExposure(sourceAutoExposure);
    }, [rendererReady, sourceAutoExposure]);

    const handleSaveVjSet = useCallback(async (name: string) => {
        const encoded = await buildVjChainString();
        if (!encoded) {
            setStatus('❌ No active VJ stack to save');
            return;
        }
        saveMyVjSet(name, aiVj?.getLastVibeText() ?? '', encoded);
        setStatus(`💾 Saved VJ set "${name}"`);
    }, [buildVjChainString, aiVj, setStatus]);

    const handleRenderQualityChange = useCallback((mode: RenderQualityMode) => {
        setRenderQualityMode(mode);
        saveRenderQualityMode(mode);
        const manager = rendererRef.current;
        if (manager) {
            manager.setRenderQuality(mode, {
                supportsDeepWorkgroup: manager.getSupportsDeepWorkgroup(),
                formatCaps: manager.getFormatCapabilities(),
            });
        }
    }, []);

    const handleSourceAutoExposureChange = useCallback((enabled: boolean) => {
        setSourceAutoExposure(enabled);
        saveSourceAutoExposure(enabled);
        rendererRef.current?.setSourceAutoExposure(enabled);
    }, []);

    const { setSlotOpacity } = compositing;
    const handleSetSlotParam = useCallback((slot: number, param: string, value: number) => {
        // Layer opacity is a slot param for bindings (#1512), but lives in the compositor state.
        if (param === LAYER_OPACITY_PARAM) {
            setSlotOpacity(slot, value);
            return;
        }
        const updates: Partial<SlotParams> = { [param]: value };
        // MIDI / keyboard / OSC drive this param: host audio backs off until it settles.
        touchAudioParam(slot, param, value);
        updateSlotParam(slot, updates);
        rendererRef.current?.updateSlotParams(updates, slot);
    }, [updateSlotParam, setSlotOpacity]);

    const handleTakeScreenshot = useCallback(async () => {
        const manager = rendererRef.current;
        if (!manager) return;
        try {
            const filename = `pixelocity-${Date.now()}.png`;
            await manager.takeScreenshot(filename);
            setStatus(`📸 Screenshot saved (${filename})`);
        } catch (err) {
            console.error('Screenshot failed:', err);
            setStatus('❌ Screenshot failed');
        }
    }, [setStatus]);

    useEffect(() => {
        if (!rendererReady) return;
        const tick = () => {
            const manager = rendererRef.current;
            if (!manager) return;
            const perf = manager.getPerformanceStatus();
            const nextHud = {
                internalWidth: perf.internalWidth,
                internalHeight: perf.internalHeight,
                scale: perf.scale,
                targetFps: perf.targetFps,
                adaptive: perf.adaptive,
                maxActiveSlots: perf.maxActiveSlots,
                colorFormat: perf.colorFormat,
                estimatedTextureMiB: perf.estimatedTextureMiB,
                requestedColorFormat: perf.requestedColorFormat,
                fp32Pinned: perf.fp32Pinned,
                fp32PinnedBy: perf.fp32PinnedBy,
                maxPassesPerFrame: perf.maxPassesPerFrame,
                historyLayers: perf.historyLayers,
                workingSizeCap: perf.workingSizeCap,
            };
            // Avoid re-rendering the full App shell every second when nothing changed.
            setPerformanceHud((prev) => {
                if (
                    prev &&
                    prev.internalWidth === nextHud.internalWidth &&
                    prev.internalHeight === nextHud.internalHeight &&
                    prev.scale === nextHud.scale &&
                    prev.targetFps === nextHud.targetFps &&
                    prev.adaptive === nextHud.adaptive &&
                    prev.maxActiveSlots === nextHud.maxActiveSlots &&
                    prev.colorFormat === nextHud.colorFormat &&
                    prev.estimatedTextureMiB === nextHud.estimatedTextureMiB &&
                    prev.requestedColorFormat === nextHud.requestedColorFormat &&
                    prev.fp32Pinned === nextHud.fp32Pinned &&
                    prev.maxPassesPerFrame === nextHud.maxPassesPerFrame &&
                    prev.historyLayers === nextHud.historyLayers &&
                    prev.workingSizeCap === nextHud.workingSizeCap &&
                    prev.fp32PinnedBy.length === nextHud.fp32PinnedBy.length &&
                    prev.fp32PinnedBy.every((id, i) => id === nextHud.fp32PinnedBy[i])
                ) {
                    return prev;
                }
                return nextHud;
            });

            // Backend health for the debug panel — adapter identity is Tier B promotion
            // evidence (WASM_BACKEND_POLICY.md gate 2) and should never require a console.
            const diags = manager.getDiagnostics();
            const nextDiags = {
                backend: diags.rendererType,
                fps: diags.metrics?.fps,
                adapterInfo: diags.rendererType === 'wasm'
                    ? diags.wasm?.adapterInfo ?? ''
                    : diags.webgpu?.adapterInfo ?? '',
                adapterAttemptLabel: diags.webgpu?.adapterAttemptLabel ?? null,
                wasmInitSummary: diags.wasm?.initSummary,
                wasmAdapterInfo: diags.wasm?.adapterInfo,
                wasmFailedStageName: diags.wasm?.failedStageName,
                wasmLastInitError: diags.wasm?.lastInitError || undefined,
                graphShaderId: diags.webgpu?.graph?.shaderId ?? null,
                graphRequested: diags.webgpu?.graph?.requested,
                graphExecuted: diags.webgpu?.graph?.executed,
                graphTruncated: diags.webgpu?.graph?.truncated,
                graphCap: diags.webgpu?.graph?.cap,
                graphErrors: diags.webgpu?.graph?.errors,
                gpuComputeAvailable: diags.webgpu?.gpuChores?.gpuComputeAvailable,
                gpuChoresReason: diags.webgpu?.gpuChores?.reason,
                gpuChoresLastOp: diags.webgpu?.gpuChores?.lastOp ?? null,
                gpuChoresBackend: diags.webgpu?.gpuChores?.backend,
                gpuChoresEv: diags.webgpu?.gpuChores?.autoUniforms.exposureEv,
                gpuChoresSourceGain: diags.webgpu?.gpuChores?.sourceGain,
                gpuChoresClassify: diags.webgpu?.gpuChores?.classifyPreview,
                passTimings: diags.webgpu?.passTimings,
                timingSource: diags.webgpu?.timing?.source,
            };
            // Pass timings are EMA'd every readback: compare at display precision.
            const passesEq = (a?: PassTiming[], b?: PassTiming[]) =>
                (a?.length ?? 0) === (b?.length ?? 0) &&
                (a ?? []).every((p, i) => p.key === b?.[i]?.key && p.gpuMs.toFixed(2) === b?.[i]?.gpuMs.toFixed(2));
            setRendererDiagnostics((prev) => {
                const errEq = (a?: string[], b?: string[]) =>
                    (a?.length ?? 0) === (b?.length ?? 0) && (a ?? []).every((e, i) => e === (b ?? [])[i]);
                if (
                    prev &&
                    prev.backend === nextDiags.backend &&
                    prev.fps === nextDiags.fps &&
                    prev.adapterInfo === nextDiags.adapterInfo &&
                    prev.adapterAttemptLabel === nextDiags.adapterAttemptLabel &&
                    prev.wasmInitSummary === nextDiags.wasmInitSummary &&
                    prev.wasmAdapterInfo === nextDiags.wasmAdapterInfo &&
                    prev.wasmFailedStageName === nextDiags.wasmFailedStageName &&
                    prev.wasmLastInitError === nextDiags.wasmLastInitError &&
                    prev.graphShaderId === nextDiags.graphShaderId &&
                    prev.graphRequested === nextDiags.graphRequested &&
                    prev.graphExecuted === nextDiags.graphExecuted &&
                    prev.graphTruncated === nextDiags.graphTruncated &&
                    prev.graphCap === nextDiags.graphCap &&
                    errEq(prev.graphErrors, nextDiags.graphErrors) &&
                    prev.gpuComputeAvailable === nextDiags.gpuComputeAvailable &&
                    prev.gpuChoresReason === nextDiags.gpuChoresReason &&
                    prev.gpuChoresLastOp === nextDiags.gpuChoresLastOp &&
                    prev.gpuChoresBackend === nextDiags.gpuChoresBackend &&
                    prev.gpuChoresEv === nextDiags.gpuChoresEv &&
                    prev.gpuChoresSourceGain === nextDiags.gpuChoresSourceGain &&
                    (prev.gpuChoresClassify?.bands.length ?? 0) === (nextDiags.gpuChoresClassify?.bands.length ?? 0) &&
                    prev.timingSource === nextDiags.timingSource &&
                    passesEq(prev.passTimings, nextDiags.passTimings)
                ) {
                    return prev;
                }
                return nextDiags;
            });
        };
        tick();
        const interval = setInterval(tick, 1000);
        return () => clearInterval(interval);
    }, [rendererReady, activeRendererType, renderQualityMode]);

    return (
        <div className="App">
            <AppShell
                compositing={compositing}
                hdrToneMap={hdr}
                presentQuality={presentQuality}
                canvasColor={canvasColor}
                shaderSound={shaderSound}
                audioSources={audioSources}
                rendererDiagnostics={rendererDiagnostics}
                activeTab={activeTab}
                setActiveTab={setActiveTab}
                showSidebar={showSidebar}
                setShowSidebar={setShowSidebar}
                modes={modes}
                setMode={setMode}
                activeSlot={activeSlot}
                setActiveSlot={setActiveSlot}
                slotParams={slotParams}
                updateSlotParam={updateSlotParam}
                slotShaderStatus={slotShaderStatus}
                shaderCategory={shaderCategory}
                setShaderCategory={setShaderCategory}
                handleNewRandomImage={handleNewRandomImage}
                autoChangeEnabled={autoChangeEnabled}
                setAutoChangeEnabled={setAutoChangeEnabled}
                autoChangeDelay={autoChangeDelay}
                setAutoChangeDelay={setAutoChangeDelay}
                loadDepthModel={loadDepthModel}
                isModelLoaded={isModelLoaded}
                availableModes={availableModes}
                imageManifest={imageManifest}
                currentImageUrl={currentImageUrl}
                handleLoadImage={handleLoadImage}
                inputSource={inputSource}
                syncInputSourceToRenderer={syncInputSourceToRenderer}
                videoList={videoList}
                selectedVideo={selectedVideo}
                setSelectedVideo={setSelectedVideo}
                videoB3hdMode={videoB3hdMode}
                setVideoB3hdMode={setVideoB3hdMode}
                b3hdSegmentLength={b3hdSegmentLength}
                setB3hdSegmentLength={setB3hdSegmentLength}
                b3hdIntervalSeconds={b3hdIntervalSeconds}
                setB3hdIntervalSeconds={setB3hdIntervalSeconds}
                currentSegment={currentSegment}
                isMuted={isMuted}
                setIsMuted={setIsMuted}
                activeGenerativeShader={activeGenerativeShader}
                setActiveGenerativeShader={setActiveGenerativeShader}
                generatorParams={generatorParams}
                onGeneratorParam={setGeneratorParam}
                fileInputImageRef={fileInputImageRef}
                fileInputVideoRef={fileInputVideoRef}
                onFileSelected={handleUploadFileChange}
                isAiVjMode={isAiVjMode}
                toggleAiVj={toggleAiVj}
                aiVjStatus={aiVjStatus}
                aiVjMessage={aiVjMessage}
                handleGenerateFromVibe={handleGenerateFromVibe}
                handleUpdateStack={handleUpdateStack}
                handleUpdateParams={handleUpdateParams}
                handleRandomizeParams={handleRandomizeParams}
                handleSavePreset={handleSavePreset}
                handleTriggerNextTransition={handleTriggerNextTransition}
                handleArmCrossfade={armCrossfade}
                handleRandomizeSlot={handleRandomizeSlot}
                handleSetSlotParam={handleSetSlotParam}
                handleShareVjSet={handleShareVjSet}
                handleSaveVjSet={handleSaveVjSet}
                startAutoTransition={startAutoTransition}
                stopAutoTransition={stopAutoTransition}
                isWebcamActive={isWebcamActive}
                startWebcam={startWebcam}
                stopWebcam={stopWebcam}
                webcamError={webcamError}
                showWebcamShaderSuggestions={showWebcamShaderSuggestions}
                webcamFunShaders={WEBCAM_FUN_SHADERS}
                applyWebcamFunShader={applyWebcamFunShader}
                triggerRoulette={triggerRoulette}
                triggerRandomizeAllSlots={triggerRandomizeAllSlots}
                isRouletteActive={isRouletteActive}
                chaosModeEnabled={chaosModeEnabled}
                setChaosModeEnabled={setChaosModeEnabled}
                audioReactiveParams={audioReactiveParams}
                setAudioReactiveParams={setAudioReactiveParams}
                audioReactiveAmount={audioReactiveAmount}
                setAudioReactiveAmount={setAudioReactiveAmount}
                isRecording={isRecording}
                recordingCountdown={recordingCountdown}
                startRecording={startRecording}
                stopRecording={stopRecording}
                gpuEncode={gpuEncode}
                gpuEncodeAvailable={gpuEncodeAvailable}
                setGpuEncode={setGpuEncode}
                includeSound={includeSound}
                setIncludeSound={setIncludeSound}
                handleTakeScreenshot={handleTakeScreenshot}
                setShowShaderScanner={setShowShaderScanner}
                activeRendererType={activeRendererType}
                handleSwitchRenderer={handleSwitchRenderer}
                setShowStorageBrowser={setShowStorageBrowser}
                copyChainShareLink={copyChainShareLink}
                applySharedChain={applySharedChain}
                getCurrentChain={getCurrentChain}
                rendererRef={rendererRef}
                mousePosition={mousePosition}
                setMousePosition={setMousePosition}
                isMouseDown={isMouseDown}
                setIsMouseDown={setIsMouseDown}
                onInitCanvas={handleInitCanvas}
                videoSourceUrl={videoSourceUrl}
                webgpuCanvasRef={webgpuCanvasRef}
                videoElementRef={videoElementRef}
                status={status}
                generativeShowcaseActive={generativeShowcaseActive}
                generativeShowcaseLocked={generativeShowcaseLocked}
                generativeShowcaseDelay={generativeShowcaseDelay}
                onStartGenerativeShowcase={startGenerativeShowcase}
                onStopGenerativeShowcase={stopGenerativeShowcase}
                onSetGenerativeShowcaseDelay={setGenerativeShowcaseDelay}
                onPreviewImportShader={handlePreviewImportShader}
                onImportStatus={setStatus}
                isRendererSwitching={isRendererSwitching}
                jsFps={jsFps}
                wasmFps={wasmFps}
                renderQualityMode={renderQualityMode}
                onRenderQualityChange={handleRenderQualityChange}
                sourceAutoExposure={sourceAutoExposure}
                onSourceAutoExposureChange={handleSourceAutoExposureChange}
                performanceHud={performanceHud}
            />

            <AppOverlays
                rouletteFlashRef={rouletteFlashRef}
                showConfetti={showConfetti}
                chaosModeEnabled={chaosModeEnabled}
                isRecording={isRecording}
                recordingCountdown={recordingCountdown}
                showShareModal={showShareModal}
                setShowShareModal={setShowShareModal}
                shareableLink={shareableLink}
                shareVibeText={shareVibeText}
                setStatus={setStatus}
                showShaderScanner={showShaderScanner}
                setShowShaderScanner={setShowShaderScanner}
                availableModes={availableModes}
                setMode={setMode}
                updateSlotParam={updateSlotParam}
                showStorageBrowser={showStorageBrowser}
                setShowStorageBrowser={setShowStorageBrowser}
                storageBrowserTab={storageBrowserTab}
                activeSlot={activeSlot}
                handleLoadImage={handleLoadImage}
                setSelectedVideo={setSelectedVideo}
                syncInputSourceToRenderer={syncInputSourceToRenderer}
                setSlotParams={setSlotParams}
                rendererRef={rendererRef}
                modes={modes}
                slotParams={slotParams}
                inputSource={inputSource}
                currentImageUrl={currentImageUrl}
                sessionReady={bootSettled}
                rendering={rendererReady && activeTab === 'main'}
                canvasFull={!showSidebar && activeTab === 'main'}
            />
        </div>
    );
}

export default MainApp;
