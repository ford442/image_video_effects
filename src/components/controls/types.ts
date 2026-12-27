import { RenderMode, ShaderEntry, ShaderCategory, InputSource, SlotParams } from '../../renderer/types';
import type { AIStatus, AutoTransitionConfig, TriggerTransitionOptions } from '../../types/aiVj';
import { VideoRecord } from '../../syncTypes';
import type { SharedChain } from '../../services/layerChainShare';
import type { RenderQualityMode } from '../../config/performancePolicy';
import type { ImageRecord } from '../../types/aiVj';
import type { UseSlotCompositingReturn } from '../../hooks/useSlotCompositing';
import type { UseHdrToneMapReturn } from '../../hooks/useHdrToneMap';
import type { UseCanvasColorReturn } from '../../hooks/useCanvasColor';
import type { UseShaderSoundReturn } from '../../hooks/useShaderSound';
import type { AudioSourcesControl } from '../../hooks/useAudioSources';

export interface ShaderCoordData {
    coordinate: number;
    name: string;
    category: string;
    features: string[];
    tags: string[];
}

export interface ControlsProps {
    /** Layer strip (#1512): slot modes + compositing layers; absent → no layer row. */
    compositing?: UseSlotCompositingReturn;
    /** HDR canvas tonemap settings (shown while the canvas is HDR). */
    hdrToneMap?: UseHdrToneMapReturn;
    /** Display P3 / HDR canvas toggle and its applied state. */
    canvasColor?: UseCanvasColorReturn;
    /** Shader sound switch and volume (#1949); absent where there is no renderer (remote). */
    shaderSound?: UseShaderSoundReturn;
    audioSources?: AudioSourcesControl;
    modes: RenderMode[];
    setMode: (index: number, mode: RenderMode) => void;
    activeSlot: number;
    setActiveSlot: (index: number) => void;
    slotParams: SlotParams[];
    updateSlotParam: (slotIndex: number, updates: Partial<SlotParams>) => void;
    slotShaderStatus?: Array<'idle' | 'loading' | 'error'>;
    shaderCategory: ShaderCategory;
    setShaderCategory: (category: ShaderCategory) => void;
    onNewImage: () => void;
    autoChangeEnabled: boolean;
    setAutoChangeEnabled: (enabled: boolean) => void;
    autoChangeDelay: number;
    setAutoChangeDelay: (delay: number) => void;
    onLoadModel: () => void;
    isModelLoaded: boolean;
    availableModes: ShaderEntry[];
    imageManifest?: ImageRecord[];
    currentImageUrl?: string;
    onLoadProjectImage?: (url: string) => Promise<void>;
    inputSource: InputSource;
    setInputSource: (source: InputSource) => void;
    videoList: VideoRecord[];
    selectedVideo: string;
    setSelectedVideo: (video: string) => void;
    videoB3hdMode?: boolean;
    setVideoB3hdMode?: (enabled: boolean) => void;
    b3hdSegmentLength?: number;
    setB3hdSegmentLength?: (len: number) => void;
    b3hdIntervalSeconds?: number;
    setB3hdIntervalSeconds?: (sec: number) => void;
    currentSegment?: { video: VideoRecord; start: number; end: number } | null;
    isMuted: boolean;
    setIsMuted: (muted: boolean) => void;
    onUploadImageTrigger: () => void;
    onUploadVideoTrigger: () => void;
    activeGenerativeShader?: string;
    setActiveGenerativeShader?: (id: string) => void;
    /** The generative source's four sliders (zoom_params p1..p4) and their setter. */
    generatorParams?: number[];
    onGeneratorParam?: (index: number, value: number) => void;
    isAiVjMode: boolean;
    onToggleAiVj: () => void;
    aiVjStatus: AIStatus;
    aiVjMessage?: string;
    onGenerateFromVibe?: (vibe: string) => void;
    onUpdateStack?: (ids: string[]) => void;
    onUpdateParams?: (params: Record<string, number>[]) => void;
    onRandomizeParams?: () => void;
    onSavePreset?: (name: string) => void;
    onShareVjSet?: () => void;
    onSaveVjSet?: (name: string) => void;
    onStartAutoTransition?: (config: AutoTransitionConfig) => Promise<boolean> | boolean;
    onStopAutoTransition?: () => void;
    isWebcamActive?: boolean;
    onStartWebcam?: () => void;
    onStopWebcam?: () => void;
    webcamError?: string | null;
    showWebcamShaderSuggestions?: boolean;
    webcamFunShaders?: string[];
    onApplyWebcamShader?: (shaderId: string) => void;
    onRoulette?: () => void;
    onRandomizeAllSlots?: () => void;
    isRouletteActive?: boolean;
    chaosModeEnabled?: boolean;
    setChaosModeEnabled?: (enabled: boolean) => void;
    audioReactiveParams?: boolean;
    setAudioReactiveParams?: (enabled: boolean) => void;
    audioReactiveAmount?: number;
    setAudioReactiveAmount?: (amount: number) => void;
    isRecording?: boolean;
    recordingCountdown?: number;
    onStartRecording?: () => void;
    onStopRecording?: () => void;
    gpuEncode?: boolean;
    gpuEncodeAvailable?: boolean;
    onGpuEncodeChange?: (enabled: boolean) => void;
    /** Record the shader sound too, when it is live (#1952). */
    includeSound?: boolean;
    onIncludeSoundChange?: (include: boolean) => void;
    onTakeScreenshot?: () => void;
    liveStreamUrl?: string;
    onLiveStreamLoaded?: (url: string) => void;
    onExitLiveStream?: () => void;
    onOpenShaderScanner?: () => void;
    activeRendererType?: 'webgpu' | 'wasm' | 'js';
    rendererDiagnostics?: import('./panels/AdvancedDebugPanel').RendererDiagnosticsSummary | null;
    onSwitchRenderer?: (type: 'webgpu' | 'wasm' | 'js') => Promise<void>;
    onOpenStorageBrowser?: () => void;
    onCopyChainShareLink?: () => void;
    onApplySharedChain?: (chain: SharedChain) => void;
    getCurrentChain?: () => SharedChain | null;
    onTriggerNextTransition?: (options?: TriggerTransitionOptions) => Promise<void> | void;
    /** Arm the renderer's cue crossfade for the next shader-stack change (VJ set recall). */
    onArmCrossfade?: (durationMs: number) => void;
    onRandomizeSlot?: (slot: number) => void;
    onSetSlotParam?: (slot: number, param: string, value: number) => void;
    renderQualityMode?: RenderQualityMode;
    onRenderQualityChange?: (mode: RenderQualityMode) => void;
    sourceAutoExposure?: boolean;
    onSourceAutoExposureChange?: (enabled: boolean) => void;
    maxActiveSlots?: number;
    performanceHud?: {
        internalWidth: number;
        internalHeight: number;
        scale: number;
        targetFps: number;
        adaptive: boolean;
        colorFormat?: import('../../config/formatPolicy').InternalColorFormat;
        estimatedTextureMiB?: number;
        requestedColorFormat?: import('../../config/formatPolicy').InternalColorFormat;
        fp32Pinned?: boolean;
        fp32PinnedBy?: string[];
        maxPassesPerFrame?: number;
        historyLayers?: number;
        workingSizeCap?: number;
    };
    generativeShowcaseActive?: boolean;
    generativeShowcaseLocked?: boolean;
    generativeShowcaseDelay?: number;
    onStartGenerativeShowcase?: () => void;
    onStopGenerativeShowcase?: () => void;
    onSetGenerativeShowcaseDelay?: (seconds: number) => void;
    onPreviewImportShader?: (id: string, wgsl: string, name: string) => void;
    onImportStatus?: (message: string) => void;
    /** The renderer manager (VJ Studio → Render drives offline export through it, #1401). */
    getRenderer?: () => import('../../renderer/RendererManager').RendererManager | null;
}
