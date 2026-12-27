import React, { useRef, useEffect, useLayoutEffect, useState, useCallback } from 'react';
import { RendererManager, getRendererTypeFromURL, type DeviceRecoveryStatus } from '../renderer/RendererManager';
import { resolveShaderId } from '../utils/resolveShaderId';
import { resolveRenderThread } from '../renderer/backendLifecycle';
import { RenderMode, InputSource, SlotParams, ShaderEntry } from '../renderer/types';
import { INTERNAL_RENDER_RESOLUTION } from '../config/appConfig';
import {
    publishWebGpuProbe,
    publishWasmProbeFailure,
    runWebGpuBootProbe,
    toWebGpuProbeBreadcrumb,
    type WebGpuProbeSerializable,
} from '../renderer/webgpuBootProbe';
import { LiveStreamBridge } from './LiveStreamBridge';
import { attachMediaElement, setMediaMuted } from '../services/audioGraph';
import { attachMediaBeatClock } from '../services/beatGrid/mediaBeatClock';
import { WebGpuProbeFailureOverlay } from './WebGpuProbeFailureOverlay';

interface WebGPUCanvasProps {
    modes: RenderMode[];
    slotParams: SlotParams[];
    rendererRef: React.MutableRefObject<RendererManager | null>;
    farthestPoint: { x: number; y: number };
    mousePosition: { x: number; y: number };
    setMousePosition: React.Dispatch<React.SetStateAction<{ x: number, y: number }>>;
    isMouseDown: boolean;
    setIsMouseDown: (down: boolean) => void;
    onInit?: () => void;
    inputSource: InputSource;
    selectedVideo: string; // Used for "Stock" videos
    videoSourceUrl?: string; // NEW: Used for "Uploaded" videos (Blob URL)
    isMuted: boolean;
    setInputSource?: (source: InputSource) => void; // Added for error handling
    activeSlot: number;
    activeGenerativeShader?: string;
    apiBaseUrl: string;
    // Webcam Props
    isWebcamActive?: boolean;
    webcamVideoElement?: HTMLVideoElement | null;
    // Live Stream Props
    liveStreamUrl?: string; // NEW: HLS live stream URL
    // Expose the canvas element to the parent (e.g. for recording)
    onCanvasRef?: (canvas: HTMLCanvasElement | null) => void;
    /** Fires with the probe record when the renderer is blocked, and null when cleared. */
    onProbeFailure?: (probe: WebGpuProbeSerializable | null) => void;
    /** Shader catalog for interactive-feature detection (from App manifest). */
    shaderCatalog?: ShaderEntry[];
    // B3HD segment
    segment?: { start: number; end: number } | null;
}

/**
 * Teardown of the previous RendererManager (and any probed-but-unused device). A remount
 * (StrictMode, HMR, key change) awaits it before re-probing so two devices never overlap.
 */
let pendingTeardown: Promise<void> = Promise.resolve();

function queueTeardown(release: () => Promise<void> | void): Promise<void> {
    pendingTeardown = pendingTeardown
        .then(release)
        .catch((err) => console.warn('[WebGPUCanvas] renderer teardown failed:', err));
    return pendingTeardown;
}

/** Test seam: resolves once every queued renderer teardown has finished. */
export function waitForCanvasTeardown(): Promise<void> {
    return pendingTeardown;
}

const WebGPUCanvas: React.FC<WebGPUCanvasProps> = ({
    modes, slotParams, rendererRef,
    setMousePosition,
    isMouseDown, setIsMouseDown, onInit,
    inputSource, selectedVideo, videoSourceUrl, isMuted,
    setInputSource, apiBaseUrl,
    isWebcamActive = false,
    webcamVideoElement,
    liveStreamUrl,
    onCanvasRef,
    onProbeFailure,
    shaderCatalog = [],
    segment,
}) => {
    const containerRef = useRef<HTMLDivElement>(null);
    const canvasRef = useRef<HTMLCanvasElement>(null);
    const videoRef = useRef<HTMLVideoElement>(null);
    const animationFrameId = useRef<number>(0);
    const lastMouseAddTime = useRef(0);
    const dragStartPos = useRef<{ x: number, y: number } | null>(null);
    const dragStartTime = useRef<number>(0);
    const streamRef = useRef<MediaStream | null>(null);
    const hlsVideoRef = useRef<HTMLVideoElement | null>(null); // NEW: Live stream video element

    // Track the CSS display size of the canvas element
    const [displaySize, setDisplaySize] = useState({ width: 1, height: 1 });

    // Track if canvas has valid dimensions before initializing WebGPU
    const [canvasReady, setCanvasReady] = useState(false);
    // Track when RendererManager finished init so input-source sync runs once
    const [managerReady, setManagerReady] = useState(false);
    const [probeFailure, setProbeFailure] = useState<WebGpuProbeSerializable | null>(null);
    useEffect(() => { onProbeFailure?.(probeFailure); }, [probeFailure, onProbeFailure]);
    // GPUDevice-loss recovery (lost → recovering → idle | failed); null until the first loss.
    const [deviceRecovery, setDeviceRecovery] = useState<DeviceRecoveryStatus | null>(null);
    const managerRef = useRef<RendererManager | null>(null);
    // The live session a recovered renderer replays (read lazily, never stale).
    const sessionRef = useRef({ modes, slotParams, inputSource, shaderCatalog });
    sessionRef.current = { modes, slotParams, inputSource, shaderCatalog };

    // Track if there are active interactive/mouse-driven effects
    const [hasInteractiveEffects, setHasInteractiveEffects] = useState(false);

    const modeHasInteractiveFeatures = useCallback((activeModes: RenderMode[]) => {
        for (const mm of activeModes) {
            const entry = shaderCatalog.find(s => s.id === mm);
            if (
                entry?.features?.includes('mouse-driven')
                || entry?.features?.includes('splat')
                || mm === 'ripple'
                || mm === 'vortex'
                || mm.startsWith('liquid')
            ) {
                return true;
            }
        }
        return false;
    }, [shaderCatalog]);

    // Beat grid (#1513): the live <video> is the media clock tempo-synced sources follow
    // when it plays the analysed soundtrack (Auto) or always (Audio file clock source).
    useEffect(() => {
        const el = videoRef.current;
        if (!el) return;
        return attachMediaBeatClock(el);
    }, []);

    // The 'media' source of the audio bus (#1950).
    useEffect(() => (videoRef.current ? attachMediaElement(videoRef.current) : undefined), []);

    // Expose canvas element to parent (e.g. for recording) via onCanvasRef callback
    useEffect(() => {
        if (!canvasRef.current) return;
        onCanvasRef?.(canvasRef.current);
        return () => onCanvasRef?.(null);
    // canvasRef.current is stable; we only need to re-run if the callback identity changes
    // eslint-disable-next-line react-hooks/exhaustive-deps
    }, [onCanvasRef]);

    // The render worker (#1314) takes the <canvas> for good. Switching to WASM /
    // Canvas2D, or retrying on the page after a worker failure, remounts a new
    // one by bumping the key; RendererManager awaits it through acquireFreshCanvas.
    const [canvasKey, setCanvasKey] = useState(0);
    const freshCanvasWaiters = useRef<Array<(canvas: HTMLCanvasElement) => void>>([]);
    const acquireFreshCanvas = useCallback(() => new Promise<HTMLCanvasElement>((resolve) => {
        freshCanvasWaiters.current.push(resolve);
        setCanvasKey((k) => k + 1);
    }), []);
    useLayoutEffect(() => {
        const canvas = canvasRef.current;
        if (!canvas || freshCanvasWaiters.current.length === 0) return;
        canvas.width = INTERNAL_RENDER_RESOLUTION;
        canvas.height = INTERNAL_RENDER_RESOLUTION;
        onCanvasRef?.(canvas);
        for (const resolve of freshCanvasWaiters.current.splice(0)) resolve(canvas);
    }, [canvasKey, onCanvasRef]);

    // JSRenderer may replace the <canvas> after WebGPU permanently claims its
    // context type. Keep React's ref + parent onCanvasRef in sync.
    useEffect(() => {
        const onReplaced = (ev: Event) => {
            const next = (ev as CustomEvent<HTMLCanvasElement>).detail;
            if (!next || !(next instanceof HTMLCanvasElement)) return;
            canvasRef.current = next;
            onCanvasRef?.(next);
        };
        window.addEventListener('pixelocity-canvas-replaced', onReplaced);
        return () => window.removeEventListener('pixelocity-canvas-replaced', onReplaced);
    }, [onCanvasRef]);

    // Ensure canvas has valid dimensions before WebGPU initialization
    const ensureCanvasSize = (canvas: HTMLCanvasElement) => {
        // Only check the on-screen CSS box here; the backing buffer is fixed separately.
        const rect = canvas.getBoundingClientRect();
        const width = Math.max(1, Math.floor(rect.width));
        const height = Math.max(1, Math.floor(rect.height));
        
        // Log for debugging - should NOT be 0x0
        if (width <= 1 || height <= 1) {
            if (process.env.NODE_ENV === 'development') {
                console.warn(`Canvas has near-zero dimensions: ${width}x${height}, delaying WebGPU init`);
            }
            return false;
        }
        
        return true;
    };

    // Initialize Renderer (with StrictMode guard)
    useEffect(() => {
        if (!canvasRef.current || !canvasReady) return;
        const canvas = canvasRef.current;

        // Guard: Ensure canvas has actual dimensions before creating textures
        if (!ensureCanvasSize(canvas)) {
            if (process.env.NODE_ENV === 'development') {
                console.warn('Canvas not ready for WebGPU initialization, skipping...');
            }
            return;
        }

        // Enforce the high-res buffer size
        canvas.width = INTERNAL_RENDER_RESOLUTION;
        canvas.height = INTERNAL_RENDER_RESOLUTION;
        if (process.env.NODE_ENV === 'development') {
            console.log(`Initializing WebGPU with canvas: ${canvas.width}x${canvas.height}`);
        }

        let mounted = true;
        const renderer = new RendererManager(
            {
                width: INTERNAL_RENDER_RESOLUTION,
                height: INTERNAL_RENDER_RESOLUTION,
                agentCount: 50000
            },
            undefined,
            {
                acquireFreshCanvas,
                onBackendFailure: (failedType, message) => {
                    if (!mounted) return;
                    // A failed device-loss recovery keeps the real boot-probe diagnostics.
                    if (failedType !== 'webgpu' || renderer.getDeviceRecoveryStatus().state !== 'failed') {
                        publishWasmProbeFailure(`${failedType} renderer stopped: ${message}`);
                    }
                    setProbeFailure(window.webgpuProbe ?? null);
                    setManagerReady(false);
                },
                getSessionState: () => {
                    const session = sessionRef.current;
                    return {
                        modes: session.modes,
                        slotParams: session.slotParams,
                        inputSource: session.inputSource,
                        resolveShader: (shaderId) =>
                            session.shaderCatalog.find((s) => s.id === resolveShaderId(shaderId)),
                    };
                },
                onDeviceRecovery: (status) => {
                    if (!mounted) return;
                    setDeviceRecovery(status);
                    if (status.state === 'lost' || status.state === 'recovering') {
                        setManagerReady(false);
                    } else if (status.state === 'idle') {
                        setProbeFailure(null);
                        setManagerReady(true);
                        if (onInit) onInit();
                    }
                },
            },
        );
        managerRef.current = renderer;
        const urlRenderer = getRendererTypeFromURL();
        // In worker mode the render worker runs the probe on the transferred canvas.
        const probeInWorker = resolveRenderThread() === 'worker';

        const initDone = (async () => {
            // The previous mount's device must be fully released before requesting a new one.
            await pendingTeardown;
            if (!mounted) return;

            let initOptions: { webGpuHandoff?: import('../renderer/webgpuBootProbe').WebGpuProbeHandoff } | undefined;

            if (urlRenderer !== 'js' && urlRenderer !== 'wasm' && !probeInWorker) {
                const probe = await runWebGpuBootProbe(
                    canvasRef.current!,
                    INTERNAL_RENDER_RESOLUTION,
                    INTERNAL_RENDER_RESOLUTION,
                );
                publishWebGpuProbe(probe);
                if (!mounted) {
                    // Unmounted mid-probe: nobody will adopt the handoff device.
                    const orphan = probe.handoff?.device;
                    if (orphan) {
                        const lost = orphan.lost;
                        orphan.destroy();
                        await lost;
                    }
                    return;
                }
                if (!probe.ok) {
                    setProbeFailure(toWebGpuProbeBreadcrumb(probe));
                    await renderer.destroy();
                    return;
                }
                initOptions = { webGpuHandoff: probe.handoff };
            }

            const success = await renderer.init(canvasRef.current!, initOptions);
            // StrictMode guard: if unmounted during async init, discard the result
            if (!mounted) return; // cleanup's queued teardown destroys it
            if (success) {
                if (rendererRef) {
                    rendererRef.current = renderer;
                }
                if (videoRef.current) {
                    renderer.setVideo(videoRef.current);
                }
                renderer.setInputSource(inputSource);
                if (slotParams.length > 0) {
                    renderer.syncAllSlotParams(slotParams);
                }
                setManagerReady(true);

                // Expose renderer on window in development mode so developers can
                // switch renderers from the browser console, e.g.:
                //   window.__rendererManager?.switchRenderer('wasm')
                if (process.env.NODE_ENV === 'development') {
                    (window as any).__rendererManager = renderer;
                }

                if (onInit) onInit();
            } else {
                if (probeInWorker && urlRenderer !== 'wasm' && urlRenderer !== 'js') {
                    setProbeFailure(window.webgpuProbe ?? null);
                }
                if (urlRenderer === 'wasm') {
                    const diags = renderer.getDiagnostics();
                    publishWasmProbeFailure(
                        diags.wasm?.lastInitError ?? 'WASM renderer initialization failed',
                        diags.wasm?.initSummary ?? diags.wasm?.adapterInfo ?? '',
                    );
                    setProbeFailure(window.webgpuProbe ?? null);
                }
                await renderer.destroy();
            }
        })().catch((err) => console.error('[WebGPUCanvas] renderer init failed:', err));
        return () => {
            mounted = false;
            if (managerRef.current === renderer) managerRef.current = null;
            setManagerReady(false);
            setProbeFailure(null);
            setDeviceRecovery(null);
            cancelAnimationFrame(animationFrameId.current);
            // Wait for an in-flight init so its device is included in the release.
            void queueTeardown(async () => {
                await initDone;
                await renderer.destroy();
            });
            // Remove the dev-mode console handle when the component unmounts
            if (process.env.NODE_ENV === 'development') {
                delete (window as any).__rendererManager;
            }
            // Stop webcam stream if active
            if (streamRef.current) {
                streamRef.current.getTracks().forEach(track => track.stop());
            }
        };
        // eslint-disable-next-line react-hooks/exhaustive-deps
    }, [rendererRef, onInit, apiBaseUrl, canvasReady]);

    // Handle Canvas Resizing (Track Display Size Only)
    useLayoutEffect(() => {
        const container = containerRef.current;
        if (!container) return;

        // Try to get initial size from container
        const rect = container.getBoundingClientRect();
        if (rect.width > 0 && rect.height > 0 && displaySize.width === 1) {
            if (process.env.NODE_ENV === 'development') {
                console.log(`📦 Initial container size from getBoundingClientRect: ${rect.width}x${rect.height}`);
            }
            setDisplaySize({ width: rect.width, height: rect.height });
            if (!canvasReady) {
                setCanvasReady(true);
            }
        }

        const observer = new ResizeObserver((entries) => {
            for (const entry of entries) {
                // Get the displayed size (CSS pixels)
                const width = entry.contentRect.width;
                const height = entry.contentRect.height;

                if (process.env.NODE_ENV === 'development') {
                    console.log(`🔍 ResizeObserver fired: ${width}x${height}`);
                }

                if (width > 0 && height > 0) {
                    setDisplaySize({ width, height });
                    // Mark canvas as ready for WebGPU initialization
                    if (!canvasReady) {
                        if (process.env.NODE_ENV === 'development') {
                            console.log(`✅ Canvas ready: ${width}x${height}`);
                        }
                        setCanvasReady(true);
                    }
                } else {
                    if (process.env.NODE_ENV === 'development') {
                        console.warn(`⚠️ Container has zero dimensions: ${width}x${height}`);
                    }
                }
            }
        });

        observer.observe(container);
        return () => observer.disconnect();
    }, [canvasReady, displaySize.width]); // Add displaySize.width to re-run if needed



    // Sync inputSource to renderer (re-run when manager becomes ready or source changes)
    useEffect(() => {
        if (managerReady && rendererRef.current) {
            rendererRef.current.setInputSource(inputSource);
        }
    }, [inputSource, managerReady, rendererRef]);

    // Check for interactive effects
    useEffect(() => {
        setHasInteractiveEffects(modeHasInteractiveFeatures(modes));
    }, [modes, modeHasInteractiveFeatures]);

    // Handle webcam video element
    useEffect(() => {
        if (isWebcamActive && webcamVideoElement && videoRef.current) {
            // Use the provided webcam video element
            videoRef.current.srcObject = webcamVideoElement.srcObject;
            videoRef.current.play().catch(console.error);
        }
    }, [isWebcamActive, webcamVideoElement, videoRef]);

    // Handle Live Stream Video Ready
    const handleLiveVideoReady = (video: HTMLVideoElement) => {
        if (process.env.NODE_ENV === 'development') {
            console.log('🔴 WebGPUCanvas: Live video ready');
        }
        hlsVideoRef.current = video;
        // If we're in live mode, sync the video element
        if (inputSource === 'live' && videoRef.current) {
            videoRef.current.src = video.src;
            videoRef.current.srcObject = video.srcObject;
            videoRef.current.play().catch(console.error);
        }
    };

    // Handle Input Source & Video Source Changes
    useEffect(() => {
        if (!videoRef.current) return;

        const handleVideoSource = async () => {
            // Stop previous webcam stream if switching away or re-requesting
            if (streamRef.current && inputSource !== 'webcam') {
                streamRef.current.getTracks().forEach(track => track.stop());
                streamRef.current = null;
            }

            if (inputSource === 'webcam') {
                // Use the webcam stream already acquired by App.tsx (via startWebcam)
                // to avoid duplicate getUserMedia calls and leaked MediaStreams.
                if (webcamVideoElement && webcamVideoElement.srcObject) {
                    videoRef.current!.srcObject = webcamVideoElement.srcObject;
                    videoRef.current!.play().catch(console.error);
                }
            } else if (inputSource === 'live') {
                // Live stream mode - use the HLS video element
                if (hlsVideoRef.current) {
                    videoRef.current!.src = hlsVideoRef.current.src;
                    videoRef.current!.srcObject = hlsVideoRef.current.srcObject;
                    videoRef.current!.play().catch(console.error);
                }
            } else if (inputSource === 'video') {
                // Clean up srcObject if coming from webcam or live
                if (videoRef.current!.srcObject) {
                    videoRef.current!.srcObject = null;
                }

                // Determine URL
                let src = '';
                if (videoSourceUrl) {
                    src = videoSourceUrl; // Uploaded video (blob:)
                } else if (selectedVideo) {
                    // Handle local files, full bucket URLs and uploaded blob: URLs
                    src = /^(https?:|blob:)/.test(selectedVideo)
                        ? selectedVideo
                        : `videos/${selectedVideo}`;
                }

                if (process.env.NODE_ENV === 'development') {
                    console.log('[WebGPUCanvas] Video source:', { src, selectedVideo, videoSourceUrl, inputSource });
                }

                if (src && videoRef.current!.src !== src) {
                    console.log('[WebGPUCanvas] Setting video src:', src);
                    videoRef.current!.src = src;

                    // Add error handler to catch load failures
                    const errorHandler = (event: Event) => {
                        const video = event.target as HTMLVideoElement;
                        const errorCode = video.error?.code;
                        const errorMessages: Record<number, string> = {
                            1: 'Video loading aborted',
                            2: 'Network error while loading video',
                            3: 'Video decoding error (corrupt file?)',
                            4: 'Video format not supported'
                        };
                        console.error('[WebGPUCanvas] Video error:', errorMessages[errorCode || 0] || 'Unknown error');
                    };
                    videoRef.current!.addEventListener('error', errorHandler, { once: true });

                    videoRef.current!.load(); // Force browser to acknowledge the new source immediately
                    const playPromise = videoRef.current!.play();
                    if (playPromise !== undefined) {
                        playPromise
                            .then(() => console.log('[WebGPUCanvas] Video playing'))
                            .catch(e => console.log("[WebGPUCanvas] Video play failed:", e));
                    }
                }

                // Handle B3HD segment seeking
                if (segment && videoRef.current) {
                    const seek = () => {
                        if (videoRef.current) {
                            videoRef.current.currentTime = segment.start;
                        }
                    };
                    if (videoRef.current.readyState >= 1) {
                        seek();
                    } else {
                        videoRef.current.addEventListener('loadedmetadata', seek, { once: true });
                    }
                }
            } else {
                // Image or Generative mode: pause video to save resources
                videoRef.current!.pause();
            }
        };

        void handleVideoSource();

        // Ensure the renderer is aware of the video element whenever source changes
        if (managerReady && rendererRef.current && videoRef.current) {
            rendererRef.current.setVideo(videoRef.current);
        }

    }, [inputSource, selectedVideo, videoSourceUrl, setInputSource, webcamVideoElement, rendererRef, segment, managerReady]);

    // Handle Mute. Through the bus: visuals may still be listening to a video muted for the speakers.
    useEffect(() => setMediaMuted(isMuted), [isMuted]);

    // Sync mouseDown state to renderer
    useEffect(() => {
        if (rendererRef.current?.setParam) {
            rendererRef.current.setParam('mouseDown', isMouseDown ? 1 : 0);
        }
    }, [isMouseDown, rendererRef]);

    // Sync slotParams to renderer — push all slots (WASM needs per-slot params)
    useEffect(() => {
        if (rendererRef.current && slotParams.length > 0) {
            rendererRef.current.syncAllSlotParams(slotParams);
        }
    }, [slotParams, rendererRef]);

    // Animation Loop: one long-lived rAF loop. Mouse, params and modes reach the renderer
    // through their own effects/handlers, so pointer moves must not restart this loop.
    useEffect(() => {
        let active = true;
        const animate = () => {
            if (!active) return;
            if (rendererRef.current && videoRef.current) {
                // Upload video frames (WASM); the TS backend drives its own frame loop.
                rendererRef.current.setVideo(videoRef.current);
                rendererRef.current.render();
            }
            animationFrameId.current = requestAnimationFrame(animate);
        };
        animate();
        return () => { active = false; cancelAnimationFrame(animationFrameId.current); };
    }, [rendererRef]);

    // Mouse Handlers
    const updateMousePosition = (event: React.MouseEvent<HTMLCanvasElement>) => {
        if (!canvasRef.current) return;
        const canvas = canvasRef.current;
        const rect = canvas.getBoundingClientRect();
        const x = (event.clientX - rect.left) / rect.width;
        const y = (event.clientY - rect.top) / rect.height;
        setMousePosition({ x, y });
        
        // Sync to renderer
        if (rendererRef.current?.updateMouse) {
            rendererRef.current.updateMouse(x, y);
        }
    };

    const handleMouseLeave = () => {
        setIsMouseDown(false);
        setMousePosition({ x: -1, y: -1 });
    };

    const addRippleAtMouseEvent = (event: React.MouseEvent<HTMLCanvasElement>) => {
        if (!rendererRef.current) return;
        const canvas = canvasRef.current!;
        const rect = canvas.getBoundingClientRect();
        const x = (event.clientX - rect.left) / rect.width;
        const y = (event.clientY - rect.top) / rect.height;
        rendererRef.current.addRipplePoint(x, y);
    };

    const handleMouseDown = (event: React.MouseEvent<HTMLCanvasElement>) => {
        setIsMouseDown(true);
        updateMousePosition(event);

        const hasInteractiveMode = modeHasInteractiveFeatures(modes);

        if (hasInteractiveMode) addRippleAtMouseEvent(event);

        const plasmaMode = modes.includes('plasma');
        if (plasmaMode) {
            if (!canvasRef.current) return;
            const canvas = canvasRef.current;
            const rect = canvas.getBoundingClientRect();
            dragStartPos.current = { x: (event.clientX - rect.left) / rect.width, y: (event.clientY - rect.top) / rect.height };
            dragStartTime.current = performance.now();
        }
    };

    const handleMouseUp = (event: React.MouseEvent<HTMLCanvasElement>) => {
        setIsMouseDown(false);
        const plasmaMode = modes.includes('plasma');
        if (plasmaMode && dragStartPos.current && rendererRef.current) {
            const canvas = canvasRef.current!;
            const rect = canvas.getBoundingClientRect();
            const currentX = (event.clientX - rect.left) / rect.width;
            const currentY = (event.clientY - rect.top) / rect.height;
            const dt = (performance.now() - dragStartTime.current) / 1000.0;
            const dx = currentX - dragStartPos.current.x;
            const dy = currentY - dragStartPos.current.y;
            if (dt > 0.01) {
                const vx = dx / dt; const vy = dy / dt;
            if (Math.sqrt(vx * vx + vy * vy) > 0.1) {
                rendererRef.current.firePlasma(currentX, currentY, vx * 0.5, vy * 0.5);
            }
            }
            dragStartPos.current = null;
        }
    };

    const handleCanvasMouseMove = (event: React.MouseEvent<HTMLCanvasElement> | React.PointerEvent<HTMLCanvasElement>) => {
        updateMousePosition(event as React.MouseEvent<HTMLCanvasElement>);
        const hasInteractiveMode = modeHasInteractiveFeatures(modes);

        if (isMouseDown && hasInteractiveMode) {
            const now = performance.now();
            if (now - lastMouseAddTime.current < 10) return;
            lastMouseAddTime.current = now;
            addRippleAtMouseEvent(event as any);
        }
    };

    // Calculate canvas style to be a square that fits within the container
    const canvasSize = Math.min(displaySize.width, displaySize.height);
    const finalCanvasSize = Math.max(canvasSize, 100); // Ensure minimum visible size

    // Debug logging only in development
    if (process.env.NODE_ENV === 'development') {
        if (displaySize.width !== 1 || displaySize.height !== 1) {
            console.log(`📐 Canvas size calculated: ${finalCanvasSize}px (from ${displaySize.width}x${displaySize.height})`);
        } else {
            console.warn(`⚠️ Canvas size is still using default (1x1), using fallback display size`);
        }
    }

    const canvasStyle: React.CSSProperties = {
        position: 'absolute',
        width: `${finalCanvasSize}px`,
        height: `${finalCanvasSize}px`,
        left: '50%',
        top: '50%',
        transform: 'translate(-50%, -50%)',
        display: 'block',
        touchAction: 'none',
        // Ensure it doesn't overflow
        maxWidth: '100%',
        maxHeight: '100%'
    };

    return (
        <div
            ref={containerRef}
            className={`canvas-wrapper ${isWebcamActive ? 'webcam-active' : ''}`}
            style={{
                width: '100%',
                height: '100%',
                position: 'relative',
                overflow: 'hidden',
                // Center the canvas content
                display: 'flex',
                justifyContent: 'center',
                alignItems: 'center',
                backgroundColor: '#000' // Optional: letterboxing color
            }}
        >
            {isWebcamActive && (
                <div className="webcam-indicator">
                    <span className="recording-dot"></span>
                    LIVE
                </div>
            )}
            
            {/* Live Stream Bridge - hidden HLS video */}
            {liveStreamUrl && (
                <LiveStreamBridge
                    streamUrl={liveStreamUrl}
                    onVideoReady={handleLiveVideoReady}
                    onError={(err) => console.error('Live stream error:', err)}
                />
            )}
            <canvas
                key={canvasKey}
                ref={canvasRef}
                data-testid="webgpu-canvas"
                width={INTERNAL_RENDER_RESOLUTION}
                height={INTERNAL_RENDER_RESOLUTION}
                onPointerMove={handleCanvasMouseMove}
                onPointerDown={handleMouseDown}
                onPointerUp={handleMouseUp}
                onPointerLeave={handleMouseLeave}
                style={canvasStyle}
                className={`webgpu-canvas ${isWebcamActive ? 'webcam-canvas' : ''} ${hasInteractiveEffects ? 'interactive-effects' : ''}`}
            />
            {deviceRecovery && deviceRecovery.state !== 'idle' ? (
                <WebGpuProbeFailureOverlay
                    probe={deviceRecovery.state === 'failed' ? probeFailure : null}
                    deviceLoss={{
                        state: deviceRecovery.state === 'failed' ? 'failed' : 'recovering',
                        reason: deviceRecovery.lastLoss?.reason ?? 'unknown',
                        error: deviceRecovery.lastError,
                        onRetry: () => { void managerRef.current?.recoverFromDeviceLoss(); },
                    }}
                />
            ) : (
                probeFailure && <WebGpuProbeFailureOverlay probe={probeFailure} />
            )}
            <video
                ref={videoRef}
                crossOrigin="anonymous"
                muted={isMuted}
                loop
                autoPlay
                playsInline
                preload="auto"
                onLoadStart={() => {
                    if (process.env.NODE_ENV === 'development') {
                        console.log('[Video] Load started:', videoRef.current?.src);
                    }
                }}
                onCanPlay={() => {
                    // Ensure video plays when loaded
                    if (process.env.NODE_ENV === 'development') {
                        console.log('[Video] Can play, starting playback');
                    }
                    videoRef.current?.play().catch((e) => {
                        console.error('[Video] Play failed:', e.message);
                    });
                }}
                onPlay={() => {
                    if (process.env.NODE_ENV === 'development') {
                        console.log('[Video] Playing');
                    }
                }}
                onPause={() => {
                    if (process.env.NODE_ENV === 'development') {
                        console.log('[Video] Paused');
                    }
                }}
                onError={(e) => {
                    const video = e.target as HTMLVideoElement;
                    const errorCode = video.error?.code;
                    const errorMessages: Record<number, string> = {
                        1: 'Video loading aborted',
                        2: 'Network error while loading video',
                        3: 'Video decoding error (corrupt file?)',
                        4: 'Video format not supported'
                    };
                    console.error('[Video] Error:', errorMessages[errorCode || 0]);
                }}
                style={{
                    position: 'absolute',
                    width: '1px',
                    height: '1px',
                    opacity: 0,
                    pointerEvents: 'none',
                    zIndex: -1
                }}
            />
        </div>
    );
};

export default WebGPUCanvas;
