import { buildCatalog, CatalogShader } from './services/shaderCatalog';
import { saveVJStack } from './services/vjHistory';
import { loadPresets, randomizeParams } from './services/vjPresets';
import { openAudioTap, type AudioTap } from './services/audioGraph';
import { BeatDetector } from './services/beatDetector';
import { TransitionOrchestrator, TransitionSchemaSlot, type GridClock, type GridStatus } from './services/transitionOrchestrator';
import { clampGridSettings, gridAvailability } from './services/gridQuantize';
import { mediaTimeAt } from './modulation/beatGrid';
import { modulationStore } from './modulation/store';
import { ParamMap, snapToStep } from './utils/transitionMath';
import { loadTransformersModule } from './services/aiModels/transformersLoader';
import { loadWebLlmModule } from './services/aiModels/webLlmLoader';
import type {
  ImageRecord,
  ShaderRecord,
  AIStatus,
  ImageCaptionPipeline,
  LlmEngine,
  AutoTransitionConfig,
  TriggerTransitionOptions,
} from './types/aiVj';

/** setTimeout as a promise that resolves early (and clears the timer) on abort. */
function abortableDelay(ms: number, signal: AbortSignal): Promise<void> {
  return new Promise((resolve) => {
    if (signal.aborted) return resolve();
    const timer = setTimeout(() => {
      signal.removeEventListener('abort', onAbort);
      resolve();
    }, ms);
    const onAbort = () => {
      clearTimeout(timer);
      resolve();
    };
    signal.addEventListener('abort', onAbort, { once: true });
  });
}

export type {
  ImageRecord,
  ShaderRecord,
  AIStatus,
  ImageCaptionPipeline,
  LlmChatCompletion,
  LlmEngine,
  AutoTransitionConfig,
  TriggerTransitionOptions,
} from './types/aiVj';

/**
 * The beat clock for the 'grid' source: the modulation bus's own (the grid and media-clock
 * anchor `modulationStore` holds for the render worker). `nowMs` is a requestAnimationFrame
 * timestamp (performance.now domain); the anchor's wall time is timeOrigin-based.
 */
export const modulationGridClock: GridClock = (nowMs) => {
  const beat = modulationStore.getBeatSnapshot();
  const anchor = modulationStore.getBeatAnchor();
  const availability = gridAvailability({ grid: beat.grid, live: beat.live, hasAnchor: !!anchor });
  if (!anchor) return { grid: beat.grid, mediaSec: 0, playbackRate: 1, playing: false, availability };
  const wallMs = (typeof performance !== 'undefined' ? performance.timeOrigin || 0 : 0) + nowMs;
  return {
    grid: beat.grid,
    mediaSec: mediaTimeAt(anchor, wallMs),
    playbackRate: anchor.playbackRate > 0 ? anchor.playbackRate : 1,
    playing: anchor.playing,
    availability,
  };
};

/** Does this run read audio onsets (the beat source, or a grid run that falls back to them)? */
const needsOnsets = (config: AutoTransitionConfig | null): boolean =>
  !!config && (config.source === 'beat' || (config.source === 'grid' && config.gridFallback === 'beat'));

// --- Configuration ---
const CAPTIONER_ID = 'Xenova/vit-gpt2-image-captioning';
const LLM_ID = 'gemma-2-2b-it-q4f32_1-MLC';

interface AutoDJOptions {
  applyParamsDirect?: (params: Record<string, number>[]) => void;
}

// --- The AI VJ Director Class ---
export class Alucinate {
  // Manifests & Suggestions
  private imageManifest: ImageRecord[] = [];
  private shaderManifest: ShaderRecord[] = [];
  private imageThemes: string[] = [];

  // AI Models (lazy-loaded)
  private captioner: ImageCaptionPipeline | null = null;
  private llm: LlmEngine | null = null;

  // State
  private loopInterval: number | null = null;
  private isRunning = false;
  private cycleInFlight = false;
  /** One per start()…stop() run: aborting it cancels that run's pending delays/timers. */
  private cycleAbort: AbortController | null = null;
  public status: AIStatus = 'idle';
  public statusMessage: string = "AI Not Initialized";
  public onStatusChange: ((status: AIStatus, message: string) => void) | null = null;
  private lastVibeText: string = '';
  private activeShaderIds: string[] = [];
  
  // Callbacks
  private onNextImage: (url: string) => void;
  // UPDATED: Now accepts an array of strings for the stack
  private onUpdateStack: (ids: string[]) => void;
  public onUpdateParams?: (params: Record<string, number>[]) => void;
  public onApplyParamsDirect?: (params: Record<string, number>[]) => void;
  /**
   * A transition is about to swap the shader stack and asked to dissolve instead of cutting:
   * arm the renderer's cue crossfade (called before onUpdateStack, with the transition duration).
   */
  public onCrossfade?: (durationMs: number) => void;
  public getCurrentState: () => { currentImage: ImageRecord | null, currentShader: ShaderRecord | null };
  private currentParams: Record<string, number>[] = [];
  private currentParamsSignature = '';
  private catalogCache: CatalogShader[] | null = null;
  private transitionOrchestrator: TransitionOrchestrator | null = null;
  private transitionRafId: number | null = null;
  private autoTransitionConfig: AutoTransitionConfig | null = null;
  private beatDetector: BeatDetector | null = null;
  private beatTap: AudioTap | null = null;
  /**
   * Bumped by every start/stop of the auto-transition. A startAutoTransition() that
   * resumes after an await with a stale generation gives up instead of opening the
   * mic or starting a second rAF loop; the loop itself exits on a stale generation.
   */
  private transitionGeneration = 0;
  private presetCursor = 0;
  /** The transition being built was fired with { crossfade: true } (OSC cue, button). */
  private crossfadeRequested = false;

  constructor(
    onNextImage: (url: string) => void,
    // UPDATED Constructor signature
    onUpdateStack: (ids: string[]) => void,
    getCurrentState: () => { currentImage: ImageRecord | null, currentShader: ShaderRecord | null },
    options?: AutoDJOptions
  ) {
    this.onNextImage = onNextImage;
    this.onUpdateStack = onUpdateStack;
    this.getCurrentState = getCurrentState;
    this.onApplyParamsDirect = options?.applyParamsDirect;
  }

  private setStatus(status: AIStatus, message: string) {
    this.status = status;
    this.statusMessage = message;
    console.log(`[Alucinate] Status: ${status} - ${message}`);
    if (this.onStatusChange) {
        this.onStatusChange(status, message);
    }
  }

  public async initialize(imageManifest: ImageRecord[], imageSuggestionsUrl: string) {
    if (this.status === 'ready' || this.status === 'loading-models') return;

    this.setStatus('loading-models', 'Starting AI model initialization...');
    
    try {
        this.imageManifest = imageManifest;

        this.setStatus('loading-models', 'Fetching suggestions...');
        try {
            const suggestionsResponse = await fetch(imageSuggestionsUrl);
            const suggestionsMarkdown = await suggestionsResponse.text();
            this.imageThemes = this.parseImageSuggestions(suggestionsMarkdown);
        } catch {
            console.warn("Could not load suggestions, using defaults.");
            this.imageThemes = ["abstract digital art", "neon geometric shapes", "fluid dynamics"];
        }

        this.setStatus('loading-models', 'Loading shader manifest...');
        this.shaderManifest = await Alucinate.buildShaderManifest();

        this.setStatus('loading-models', 'Loading AI libraries...');
        const transformers = await loadTransformersModule();
        const webllm = await loadWebLlmModule();

        this.setStatus('loading-models', 'Loading image captioning model...');
        this.captioner = (await transformers.pipeline('image-to-text', CAPTIONER_ID, {
          progress_callback: (progress: { status?: string; progress?: number }) => {
            const pct =
              typeof progress.progress === 'number'
                ? ` (${(progress.progress * 100).toFixed(2)}%)`
                : '';
            this.setStatus('loading-models', `Captioner: ${progress.status || '...'}${pct}`);
          },
        })) as ImageCaptionPipeline;

        this.setStatus('loading-models', 'Loading large language model...');
        this.llm = (await webllm.CreateMLCEngine(LLM_ID, {
          initProgressCallback: (progress: { text: string; progress: number }) => {
            this.setStatus(
              'loading-models',
              `LLM: ${progress.text.replace('[...]', `(${(progress.progress * 100).toFixed(2)}%)`)}`
            );
          },
          appConfig: {
            model_list: [
              {
                model: 'https://huggingface.co/mlc-ai/gemma-2-2b-it-q4f32_1-MLC',
                model_id: 'gemma-2-2b-it-q4f32_1-MLC',
                model_lib:
                  'https://raw.githubusercontent.com/mlc-ai/binary-mlc-llm-libs/main/web-llm-models/v0_2_80/gemma-2-2b-it-q4f32_1-ctx4k_cs1k-webgpu.wasm',
              },
            ],
          },
        })) as LlmEngine;

        this.setStatus('ready', 'AI models initialized successfully.');
    } catch (error) {
        const errorMessage = error instanceof Error ? error.message : String(error);
        const lower = errorMessage.toLowerCase();
        const offline =
          lower.includes('failed to fetch') ||
          lower.includes('network') ||
          lower.includes('offline');
        this.setStatus(
          'error',
          offline
            ? `AI init failed: model download blocked (offline/restricted network). ${errorMessage}`
            : `Initialization failed: ${errorMessage}`
        );
        console.error("Failed to initialize Alucinate:", error);
    }
  }

  private parseImageSuggestions(markdown: string): string[] {
      const suggestions: string[] = [];
      const promptRegex = /- \*\*Prompt:\*\*\s*"(.*?)"/g;
      let match;
      while ((match = promptRegex.exec(markdown)) !== null) {
          suggestions.push(match[1] ?? '');
      }
      return suggestions.length > 0 ? suggestions : ["vibrant colorful patterns"];
  }

  public static async buildShaderManifest(): Promise<ShaderRecord[]> {
      const catalog = await buildCatalog();
      const manifest: ShaderRecord[] = catalog.map((s: CatalogShader) => ({
          id: s.id,
          name: s.name,
          category: s.category,
          tags: s.tags,
          description: s.description,
          params: s.params.map(p => ({
              id: p.id,
              name: p.name,
              default: p.default,
              min: p.min,
              max: p.max,
              step: p.step,
          })),
      }));

      console.log(`[Alucinate] Loaded unified manifest: ${manifest.length} shaders`);
      return manifest;
  }

  public start(): boolean {
    if (this.isRunning) return false;
    // 'error' after a failed cycle or vibe still has loaded models and can restart.
    const modelsLoaded = this.status === 'ready' || (this.status === 'error' && !!this.llm);
    if (!modelsLoaded) {
        console.warn('Alucinate is not ready. Please initialize models first.');
        this.setStatus('idle', 'Cannot start: AI not initialized.');
        return false;
    }
    console.log('Starting Alucinate loop...');
    this.isRunning = true;
    this.cycleAbort = new AbortController();
    void this.runCycle(); 
    this.loopInterval = window.setInterval(() => this.runCycle(), 25000);
    return true;
  }

  public stop() {
    if (!this.isRunning || this.loopInterval === null) return;
    console.log('Stopping Alucinate loop.');
    this.stopAutoTransition();
    this.isRunning = false;
    this.cycleAbort?.abort();
    this.cycleAbort = null;
    clearInterval(this.loopInterval);
    this.loopInterval = null;
    if (this.status === 'generating') {
        this.setStatus('ready', 'AI VJ stopped.');
    }
  }

  public async generateFromVibe(vibeText: string): Promise<boolean> {
    if (!this.llm || this.status === 'loading-models') return false;
    try {
        this.stopAutoTransition();
        this.lastVibeText = vibeText;
        this.setStatus('generating', `Vibe: "${vibeText}"`);
        const result = await this.selectShadersFromLLM(vibeText, vibeText);
        if (result) {
            const ids = result.map(r => r.id);
            const params = result.map(r => r.params);
            const readableStack = ids.map(id => {
                const s = this.shaderManifest.find(m => m.id === id);
                return s ? s.name : id;
            }).join(' + ');
            this.setStatus('ready', `Mixing stack: ${readableStack}`);
            this.activeShaderIds = ids;
            this.onUpdateStack(ids);
            this.currentParams = params.map(p => ({ ...p }));
            this.currentParamsSignature = this.shaderSignature(ids);
            if (this.onUpdateParams) {
                this.onUpdateParams(params);
            }
            saveVJStack({ vibeText: this.lastVibeText, shaderIds: ids, params });
            return true;
        }
        return false;
    } catch (error) {
        const errorMessage = error instanceof Error ? error.message : String(error);
        this.setStatus('error', `Vibe generation failed: ${errorMessage}`);
        console.error('[Alucinate] generateFromVibe error:', error);
        return false;
    }
  }

  private async runCycle() {
    // Gate on an in-flight flag, not on status: a failed caption leaves 'error' and a
    // kept image leaves 'generating', and either used to stop the loop for good (#1395).
    if (!this.isRunning || this.cycleInFlight || this.status === 'loading-models') return;
    this.cycleInFlight = true;
    try {
      await this.runCycleOnce();
    } finally {
      this.cycleInFlight = false;
    }
  }

  private async runCycleOnce() {
    const signal = this.cycleAbort?.signal;
    if (!signal) return;

    const { currentImage } = this.getCurrentState();
    if (!currentImage || !currentImage.url) {
      console.warn('Alucinate: No current image. Kicking things off with a random one.');
      const firstImage = this.imageManifest[Math.floor(Math.random() * this.imageManifest.length)];
      if (firstImage) this.onNextImage(firstImage.url);
      return; 
    }

    try {
        this.setStatus('generating', 'Analyzing current scene...');
        const caption = await this.generateCaption(currentImage.url);
        if (signal.aborted) return;
        if (!caption) {
            this.setStatus('error', 'Failed to generate image caption.');
            // Fallback: Random single shader
            const random = this.shaderManifest[Math.floor(Math.random() * this.shaderManifest.length)];
            if (random) this.onUpdateStack([random.id, 'none', 'none']);
            return;
        }
        this.setStatus('generating', `Image caption: "${caption}"`);

        // NEW: Get a full stack with params instead of just IDs
        const shaderStack = await this.selectShadersFromLLM(caption, caption);
        
        if (signal.aborted) return;
        if (shaderStack) {
            const ids = shaderStack.map(s => s.id);
            const params = shaderStack.map(s => s.params);
            const readableStack = ids.map(id => {
                const s = this.shaderManifest.find(m => m.id === id);
                return s ? s.name : id;
            }).join(' + ');
            
            this.setStatus('generating', `Mixing stack: ${readableStack}`);
            this.stopAutoTransition();
            this.activeShaderIds = ids;
            this.onUpdateStack(ids);
            this.currentParams = params.map(p => ({ ...p }));
            this.currentParamsSignature = this.shaderSignature(ids);
            if (this.onUpdateParams) {
                this.onUpdateParams(params);
            }
        } else {
            // Fallback
            const random = this.shaderManifest[Math.floor(Math.random() * this.shaderManifest.length)];
            if (random) this.onUpdateStack([random.id, 'none', 'none']);
        }
        
        await abortableDelay(2000, signal);
        if (signal.aborted) return;

        this.setStatus('generating', 'Dreaming up the next scene...');
        // Use the first shader in the stack for context
        const primaryShaderName = this.shaderManifest.find(s => s.id === (shaderStack?.[0]?.id ?? ''))?.name || 'effect';
        
        const nextTheme = await this.getNextImageThemeFromLLM(caption, primaryShaderName);
        if (signal.aborted) return;
        if (!nextTheme) {
            this.setStatus('ready', 'Kept the current image.');
            return;
        }
        
        this.setStatus('generating', `Next theme: "${nextTheme}"`);

        const nextImage = this.findBestMatchingImage(nextTheme, currentImage.url);
        
        // Not awaited (the cycle is done), but cancelled with the run on stop().
        void abortableDelay(5000, signal).then(() => {
            if (signal.aborted) return;
            this.onNextImage(nextImage.url);
            this.setStatus('ready', 'Visuals updated. Enjoy the vibe.');
        });

    } catch (error) {
        const errorMessage = error instanceof Error ? error.message : String(error);
        this.setStatus('error', `Cycle error: ${errorMessage}`);
        console.error('[Alucinate] runCycle error:', error);
        this.stop();
    }
  }

  private async generateCaption(imageUrl: string): Promise<string | null> {
    if (!this.captioner) return null;
    try {
        const result = await this.captioner(imageUrl, { max_new_tokens: 30 });
        return result[0]?.generated_text || null;
    } catch (error) {
        console.error('Caption generation failed:', error);
        return null;
    }
  }
  
  private buildCandidateShortlist(caption: string, vibe: string): ShaderRecord[] {
    const text = `${caption} ${vibe}`.toLowerCase();
    const words = new Set(text.split(/\W+/).filter(w => w.length > 2));

    const scored = this.shaderManifest.map(s => {
        let score = 0;
        const tags = s.tags.map(t => t.toLowerCase());
        const desc = (s.description || '').toLowerCase();
        for (const word of words) {
            if (tags.some(t => t.includes(word))) score += 2;
            if (desc.includes(word)) score += 1;
        }
        return { shader: s, score };
    });

    scored.sort((a, b) => b.score - a.score);
    return scored.slice(0, 40).map(x => x.shader);
  }

  private async selectShadersFromLLM(caption: string, vibe: string): Promise<Array<{id: string, params: Record<string, number>}> | null> {
    if (!this.llm) return null;
    
    const candidates = this.buildCandidateShortlist(caption, vibe);

    const shaderOptions = candidates
        .map(s => {
            const paramInfo = (s.params || [])
                .map(p => `${p.id}:${p.min}-${p.max}(${p.default})`)
                .join(',');
            return `"${s.id}" (${s.tags.slice(0,2).join(',')})${paramInfo ? ' params:[' + paramInfo + ']' : ''}`;
        })
        .join(', ');

    const prompt = `
You are an expert VJ creating a 3-layer visual effect stack for an image described as: "${caption}".
Your goal is to choose 3 shader IDs (or "none") to combine into a coherent visual style, and suggest parameter values for each.

Roles:
1. Base: The primary effect.
2. Modifier: Distorts or changes the base.
3. Overlay: Adds texture, glitch, or lighting.

Candidate shaders (pick from these): ${shaderOptions}

Respond with a JSON array of 3 objects. Use "none" for empty slots and empty params.
Example: [{"id":"neon-pulse","params":{"speed":0.8,"intensity":0.3}},{"id":"liquid-warp","params":{}},{"id":"none","params":{}}]
Your Selection:
`;

    try {
        const reply = await this.llm.chat.completions.create({ 
            messages: [{ role: "user", content: prompt }],
            temperature: 0.7
        });
        
        const content = reply.choices[0]?.message.content || "";
        console.log("[Alucinate] LLM Raw Reply:", content);

        // Try object array format first
        const jsonMatch = content.match(/\[.*\]/s);
        if (jsonMatch) {
            try {
                const jsonStr = jsonMatch[0].replace(/'/g, '"');
                const parsed = JSON.parse(jsonStr);
                if (Array.isArray(parsed) && parsed.length > 0) {
                    const result: Array<{id: string, params: Record<string, number>}> = [];
                    for (let i = 0; i < 3; i++) {
                        const item = parsed[i];
                        if (item && typeof item === 'object' && item.id) {
                            const id = item.id;
                            if (id === 'none' || this.shaderManifest.some(s => s.id === id)) {
                                const params: Record<string, number> = {};
                                if (item.params && typeof item.params === 'object') {
                                    for (const [k, v] of Object.entries(item.params)) {
                                        if (typeof v === 'number') params[k] = v;
                                    }
                                }
                                result.push({ id, params });
                            } else {
                                result.push({ id: 'none', params: {} });
                            }
                        } else if (typeof item === 'string') {
                            // Fallback: old string array format
                            result.push({ id: item === 'none' || this.shaderManifest.some(s => s.id === item) ? item : 'none', params: {} });
                        } else {
                            result.push({ id: 'none', params: {} });
                        }
                    }
                    if (result.length > 0) return result;
                }
            } catch {
                console.warn("[Alucinate] Failed to parse LLM object array, falling back to string array.");
            }
        }

        // Fallback: Grab the first 3 valid IDs found in the text
        const allIds = this.shaderManifest.map(s => s.id);
        // eslint-disable-next-line no-useless-escape
        const foundIds = content.split(/[\s,"\[\]{}:]+/).filter(word => allIds.includes(word) || word === 'none');
        
        if (foundIds.length > 0) {
            return [
                { id: foundIds[0] || 'none', params: {} },
                { id: foundIds[1] || 'none', params: {} },
                { id: foundIds[2] || 'none', params: {} }
            ];
        }

        return null;
    } catch (error) {
        console.error('LLM shader selection failed:', error);
        return null;
    }
  }

  public async randomizeActiveParams(): Promise<void> {
    if (!this.shaderManifest || this.activeShaderIds.length === 0) return;
    const catalog = await this.getCatalog();
    const params = randomizeParams(this.activeShaderIds, catalog);
    this.currentParams = params.map((p) => ({ ...p }));
    this.currentParamsSignature = this.shaderSignature(this.activeShaderIds);
    if (this.onUpdateParams) this.onUpdateParams(params);
  }

  public getActiveShaderIds(): string[] {
    return [...this.activeShaderIds];
  }

  public getCurrentParams(): Record<string, number>[] {
    return this.currentParams.map((p) => ({ ...p }));
  }

  /** The most recent user vibe prompt that produced the active stack ('' if none). */
  public getLastVibeText(): string {
    return this.lastVibeText;
  }

  public async startAutoTransition(config: AutoTransitionConfig): Promise<boolean> {
    if (this.activeShaderIds.length === 0) return false;
    this.stopAutoTransition();
    const generation = this.transitionGeneration;
    // A stop() or an overlapping start() bumps the generation while we await.
    const stale = () => generation !== this.transitionGeneration;

    const catalog = await this.getCatalog();
    if (stale()) return false;
    const schema = this.buildTransitionSchema(this.activeShaderIds, catalog);
    if (schema.length === 0) return false;
    const activeSignature = this.shaderSignature(this.activeShaderIds);

    const baselineSource = this.currentParams.length > 0 && this.currentParamsSignature === activeSignature
      ? this.currentParams
      : this.buildDefaultsFromSchema(schema);
    const baseline = this.sanitizeParamsToSchema(baselineSource, schema);

    const runConfig: AutoTransitionConfig = {
      mode: 'randomize',
      beatInput: 'mic',
      ...config,
    };
    this.autoTransitionConfig = runConfig;

    // Connect audio before anything starts, so a stop during the (permission-gated)
    // connect leaves no orchestrator, beat detector or rAF loop behind.
    let tap: AudioTap | null = null;
    if (needsOnsets(runConfig)) {
      tap = this.beatTap = openAudioTap('beat');
      try {
        await tap.setSources([runConfig.beatInput ?? 'mic']);
      } catch (e) {
        tap.close();
        throw e;
      }
      if (stale()) return false; // whoever bumped the generation has closed the tap
    }

    const grid = runConfig.source === 'grid' ? clampGridSettings(runConfig.grid) : undefined;
    const orchestrator = new TransitionOrchestrator({
      source: runConfig.source,
      intervalMs: runConfig.intervalMs,
      // Fallback length (timer / onset regime): the same beats at the hand-set tempo.
      durationMs: grid ? (grid.durationBeats * 60_000) / modulationStore.getBpm() : runConfig.durationMs,
      ...(grid ? { grid, gridFallback: runConfig.gridFallback ?? 'timer' } : {}),
    });
    if (grid) orchestrator.setGridClock(modulationGridClock);
    this.transitionOrchestrator = orchestrator;
    orchestrator.setTargetFactory(async () => this.buildTransitionTarget(runConfig));
    orchestrator.start({
      params: baseline,
      schema,
      shaderSignature: activeSignature,
    });

    if (tap) {
      this.beatDetector = new BeatDetector(tap, (timestamp) => {
        orchestrator.enqueueBeat(timestamp);
      });
      this.beatDetector.start();
    }

    this.transitionRafId = requestAnimationFrame((ts) => {
      void this.transitionLoop(ts, generation);
    });
    return true;
  }

  /** Grid-quantised run: is it quantising, or degraded to its fallback (and why)? null: not a grid run. */
  public getGridStatus(): GridStatus | null {
    return this.autoTransitionConfig?.source === 'grid' ? this.transitionOrchestrator?.getGridStatus() ?? null : null;
  }

  public stopAutoTransition() {
    this.transitionGeneration++;
    if (this.transitionOrchestrator?.getState() === 'TRANSITIONING') {
      this.currentParams = this.transitionOrchestrator.getCurrentParams();
      this.currentParamsSignature = this.transitionOrchestrator.getShaderSignature();
    }
    if (this.transitionRafId !== null) {
      cancelAnimationFrame(this.transitionRafId);
      this.transitionRafId = null;
    }
    this.beatDetector?.stop();
    this.beatDetector = null;
    this.transitionOrchestrator?.stop();
    this.transitionOrchestrator = null;
    this.autoTransitionConfig = null;
    if (this.currentParams.length > 0) {
      this.onUpdateParams?.(this.currentParams.map((p) => ({ ...p })));
    }
    this.beatTap?.close();
    this.beatTap = null;
  }

  /**
   * Fire the next transition by hand. Bare, it behaves exactly as before; with
   * `{ crossfade: true }` a preset that swaps the shader stack dissolves from the picture on
   * screen instead of cutting. A param-only transition keeps lerping its sliders either way.
   */
  public async triggerNextTransition(options?: TriggerTransitionOptions): Promise<boolean> {
    if (!this.transitionOrchestrator || !this.autoTransitionConfig) return false;
    this.crossfadeRequested = !!options?.crossfade;
    let target;
    try {
      target = await this.buildTransitionTarget(this.autoTransitionConfig);
    } finally {
      this.crossfadeRequested = false;
    }
    if (!target) return false;
    return this.transitionOrchestrator.trigger(target);
  }

  private async transitionLoop(now: number, generation: number) {
    const orchestrator = this.transitionOrchestrator;
    if (!orchestrator || generation !== this.transitionGeneration) return;
    const result = await orchestrator.update(now);
    // Stopped (or restarted) while update() was pending: this loop is orphaned.
    if (generation !== this.transitionGeneration) return;
    if (result?.params) {
      this.currentParams = result.params.map((p) => ({ ...p }));
      this.currentParamsSignature = orchestrator.getShaderSignature();
      if (this.onApplyParamsDirect) {
        this.onApplyParamsDirect(result.params);
      }
      if (result.settled && this.onUpdateParams) {
        this.onUpdateParams(result.params);
      }
    }
    this.transitionRafId = requestAnimationFrame((ts) => {
      void this.transitionLoop(ts, generation);
    });
  }

  private async getCatalog(): Promise<CatalogShader[]> {
    if (this.catalogCache) return this.catalogCache;
    this.catalogCache = await buildCatalog();
    return this.catalogCache;
  }

  private shaderSignature(shaderIds: string[]): string {
    return shaderIds.join('|');
  }

  private buildTransitionSchema(shaderIds: string[], catalog: CatalogShader[]): TransitionSchemaSlot[] {
    return shaderIds.map((id) => {
      const shader = catalog.find((entry) => entry.id === id);
      const params = (shader?.params || []).slice(0, 4);
      return {
        params: params.reduce((acc, param) => {
          acc[param.id] = {
            min: param.min,
            max: param.max,
            step: param.step,
          };
          return acc;
        }, {} as TransitionSchemaSlot['params']),
      };
    });
  }

  private sanitizeParamsToSchema(params: ParamMap[], schema: TransitionSchemaSlot[]): ParamMap[] {
    return schema.map((slotSchema, index) => {
      const source = params[index] || {};
      const out: ParamMap = {};
      for (const [key, rule] of Object.entries(slotSchema.params)) {
        const value = source[key];
        const raw = typeof value === 'number' ? value : (rule.min + rule.max) / 2;
        out[key] = Math.max(rule.min, Math.min(rule.max, raw));
      }
      return out;
    });
  }

  private buildDefaultsFromSchema(schema: TransitionSchemaSlot[]): ParamMap[] {
    return schema.map((slotSchema) => {
      const out: ParamMap = {};
      for (const [key, rule] of Object.entries(slotSchema.params)) {
        out[key] = (rule.min + rule.max) / 2;
      }
      return out;
    });
  }

  private snapTargetToSchema(params: ParamMap[], schema: TransitionSchemaSlot[]): ParamMap[] {
    return params.map((map, index) => {
      const rules = schema[index]?.params || {};
      const out: ParamMap = {};
      for (const [key, value] of Object.entries(map)) {
        const rule = rules[key];
        if (!rule) continue;
        out[key] = snapToStep(value, rule.min, rule.max, rule.step);
      }
      return out;
    });
  }

  private async buildTransitionTarget(config: AutoTransitionConfig) {
    const catalog = await this.getCatalog();
    const signature = this.shaderSignature(this.activeShaderIds);
    const schema = this.buildTransitionSchema(this.activeShaderIds, catalog);

    if (config.mode === 'cyclePresets') {
      const presets = loadPresets();
      if (presets.length > 0) {
        for (let i = 0; i < presets.length; i++) {
          const index = (this.presetCursor + i) % presets.length;
          const preset = presets[index]!;
          if (this.shaderSignature(preset.shaderIds) === signature) {
            this.presetCursor = index + 1;
            return {
              params: this.snapTargetToSchema(this.sanitizeParamsToSchema(preset.params, schema), schema),
              schema,
              shaderSignature: signature,
            };
          }
        }

        const hardPreset = presets[this.presetCursor % presets.length]!;
        this.presetCursor += 1;
        this.activeShaderIds = [...hardPreset.shaderIds];
        this.currentParams = hardPreset.params.map((p) => ({ ...p }));
        const nextSignature = this.shaderSignature(hardPreset.shaderIds);
        this.currentParamsSignature = nextSignature;
        // The shader identity changes: dissolve from the picture on screen when asked to.
        // Armed before the stack swap, so the first slot change lands inside the cue.
        const hold = this.crossfadeRequested ? this.transitionOrchestrator?.requestHold(nextSignature) : null;
        if (hold) this.onCrossfade?.(hold.durationMs);
        this.onUpdateStack(hardPreset.shaderIds);
        this.onApplyParamsDirect?.(hardPreset.params);
        this.onUpdateParams?.(hardPreset.params);
        const hardSchema = this.buildTransitionSchema(hardPreset.shaderIds, catalog);
        this.transitionOrchestrator?.setBaseline({
          params: this.sanitizeParamsToSchema(hardPreset.params, hardSchema),
          schema: hardSchema,
          shaderSignature: nextSignature,
        });
        return null;
      }
    }

    const randomized = randomizeParams(this.activeShaderIds, catalog);
    const filtered = this.sanitizeParamsToSchema(randomized, schema);
    return {
      params: this.snapTargetToSchema(filtered, schema),
      schema,
      shaderSignature: signature,
    };
  }

  private async getNextImageThemeFromLLM(currentCaption: string, currentShader: string): Promise<string | null> {
      if (!this.llm) return null;
      const themeExamples = this.imageThemes.slice(0, 3).join(', ');
      const prompt = `
Context: Last scene was "${currentCaption}" with "${currentShader}" effect.
Task: Describe the next scene in one short sentence. Be creative.
Inspiration: ${themeExamples}.
Next Scene:`;

      try {
          const reply = await this.llm.chat.completions.create({ messages: [{ role: "user", content: prompt}]});
          const choice = reply.choices[0]?.message.content;
          return choice ? choice.trim() : null;
      } catch (error) {
          console.error('LLM theme suggestion failed:', error);
          return "abstract geometric neon"; 
      }
  }

  private findBestMatchingImage(theme: string, currentUrl: string): ImageRecord {
      const themeWords = new Set(theme.toLowerCase().replace(/[^a-z\s]/g, '').split(/\s+/).filter(w => w.length > 2));
      let bestScore = -1;
      let bestImage: ImageRecord | null = null;

      let candidates = this.imageManifest.filter(image => image.url !== currentUrl);
      if (candidates.length === 0 && this.imageManifest.length > 0) candidates = this.imageManifest;
      if (candidates.length === 0) return { url: currentUrl, tags: [] };

      for (const image of candidates) {
          let score = 0;
          const imageTags = new Set(image.tags.map(t => t.toLowerCase()));
          for (const word of themeWords) {
              if (imageTags.has(word)) score += 2;
          }
          // Bonus for description matching
          if (image.description && themeWords.size > 0) {
              const descWords = image.description.toLowerCase().split(/\s+/);
              for(const word of descWords) if(themeWords.has(word)) score += 1;
          }

          if (score > bestScore) {
              bestScore = score;
              bestImage = image;
          }
      }

      return bestImage || candidates[Math.floor(Math.random() * candidates.length)]!;
  }
}
