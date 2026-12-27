/**
 * AI VJ / AutoDJ shared types — no ML or runtime imports (safe for main bundle).
 */

import type { Dispatch, SetStateAction } from 'react';
import type { BusSource } from '../services/audioGraph';
import type { GridFallback, GridQuantizeSettings } from '../services/gridQuantize';

export interface ImageRecord {
  url: string;
  tags: string[];
  description?: string;
}

export interface ShaderRecord {
  id: string;
  name: string;
  category: string;
  tags: string[];
  description?: string;
  params?: Array<{ id: string; name: string; default: number; min: number; max: number; step?: number }>;
}

export type AIStatus = 'idle' | 'loading-models' | 'ready' | 'generating' | 'error';

export interface CaptionResult {
  generated_text: string;
}

export interface ImageCaptionPipeline {
  (url: string, options?: { max_new_tokens?: number }): Promise<CaptionResult[]>;
}

export interface LlmChatCompletion {
  choices: Array<{ message: { content: string | null } }>;
}

export interface LlmEngine {
  chat: {
    completions: {
      create(options: {
        messages: Array<{ role: string; content: string }>;
        temperature?: number;
      }): Promise<LlmChatCompletion>;
    };
  };
}

/** What starts an auto-transition: an interval, any audio onset, or a downbeat of the beat grid. */
export type AutoTransitionSource = 'timer' | 'beat' | 'grid';

/** The Grid source's settings as the UI holds them (one object, so panels pass a single prop). */
export interface AutoTransitionGridState {
  settings: GridQuantizeSettings;
  setSettings: Dispatch<SetStateAction<GridQuantizeSettings>>;
  /** What the Grid source degrades to without a usable grid. */
  fallback: GridFallback;
  setFallback: Dispatch<SetStateAction<GridFallback>>;
}

export interface AutoTransitionConfig {
  source: AutoTransitionSource;
  intervalMs?: number;
  /** Ignored for 'grid': its length is `grid.durationBeats` (at the grid tempo, or the manual BPM in fallback). */
  durationMs: number;
  /** 'grid': which downbeats start a transition, and its length in beats. */
  grid?: GridQuantizeSettings;
  /** 'grid' without a usable grid (none / low confidence / not on the playing media). Default 'timer'. */
  gridFallback?: GridFallback;
  mode?: 'randomize' | 'cyclePresets';
  /** What the onset detector listens to. Default 'mic'. */
  beatInput?: BusSource;
}

/** Options for firing the next transition by hand (controller, OSC, the Auto Transition button). */
export interface TriggerTransitionOptions {
  /**
   * Dissolve a shader change from the picture on screen instead of cutting (OSC `crossfade`).
   * Absent keeps today's behavior, so existing MIDI / key bindings do not start fading.
   */
  crossfade?: boolean;
}
