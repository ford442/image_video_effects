import { useRef, useCallback, useEffect, useState } from 'react';
import { BusSourceError, openAudioTap, type AudioTap, type BusSource } from '../services/audioGraph';

interface AudioData {
  bass: number;
  mid: number;
  treble: number;
  overall: number;
}

/** Number of FFT frequency bins exposed to shaders via extraBuffer[5..132]. */
export const AUDIO_FFT_BINS = 128;

const MIC_ONLY: readonly BusSource[] = ['mic'];

/** A 'spectrum' tap on the audio bus (services/audioGraph.ts), reduced to what the shaders read. */
export const useAudioAnalyzer = () => {
  const tapRef = useRef<AudioTap | null>(null);
  const dataArrayRef = useRef(new Uint8Array(AUDIO_FFT_BINS));
  // Reusable Float32Array for bin data to avoid per-frame allocations
  const binsRef = useRef<Float32Array>(new Float32Array(AUDIO_FFT_BINS));
  const [isActive, setIsActive] = useState(false);
  const requestRef = useRef(0);

  /**
   * Listen to `sources`, or change to them while running. Resolves with the source that could
   * not be opened (the others are connected), null when all is well.
   */
  const startAudio = useCallback(async (sources: readonly BusSource[] = MIC_ONLY): Promise<BusSource | null> => {
    const request = ++requestRef.current;
    try {
      tapRef.current ??= openAudioTap('spectrum');
      setIsActive(true);
      await tapRef.current.setSources(sources);
      return null;
    } catch (err) {
      console.error('❌ Audio source unavailable:', err);
      // It was all there was to listen to: do not keep the audio device open for nothing.
      if (sources.length === 1 && request === requestRef.current) {
        tapRef.current?.close();
        tapRef.current = null;
        setIsActive(false);
      }
      return err instanceof BusSourceError ? err.source : null;
    }
  }, []);

  const stopAudio = useCallback(() => {
    requestRef.current++;
    tapRef.current?.close();
    tapRef.current = null;
    setIsActive(false);
  }, []);

  const getAudioData = useCallback((): AudioData => {
    const tap = tapRef.current;
    const dataArray = dataArrayRef.current;

    if (!tap) {
      return { bass: 0, mid: 0, treble: 0, overall: 0 };
    }

    tap.getByteFrequencyData(dataArray);

    const bufferLength = dataArray.length;
    const bassEnd = Math.floor(bufferLength * 0.1);
    const midEnd = Math.floor(bufferLength * 0.5);

    let bass = 0, mid = 0, treble = 0, overall = 0;

    for (let i = 0; i < bufferLength; i++) {
      const value = (dataArray[i] ?? 0) / 255;
      overall += value;

      if (i < bassEnd) {
        bass += value;
      } else if (i < midEnd) {
        mid += value;
      } else {
        treble += value;
      }
    }

    bass /= bassEnd || 1;
    mid /= (midEnd - bassEnd) || 1;
    treble /= (bufferLength - midEnd) || 1;
    overall /= bufferLength;

    return { bass, mid, treble, overall };
  }, []);

  /**
   * Returns the raw 128-bin FFT magnitude array (values normalised to [0, 1]).
   * The returned Float32Array is reused each frame — copy it if you need to
   * keep it beyond the current frame.
   *
   * These bins map directly to extraBuffer[5..132] in shaders:
   *   bin k → extraBuffer[5 + k], centred on k · sampleRate / 256 (187.5 Hz apart at 48 kHz)
   */
  const getAudioBins = useCallback((): Float32Array => {
    const tap = tapRef.current;
    const dataArray = dataArrayRef.current;
    const bins = binsRef.current;

    if (!tap) {
      bins.fill(0);
      return bins;
    }

    // Fetch fresh FFT data each call.  When both getAudioData() and
    // getAudioBins() are called in the same interval, the second
    // getByteFrequencyData() is redundant (same underlying FFT snapshot).
    // The cost is negligible (<1 µs) compared to a 50 ms polling interval,
    // so we keep the two methods independent rather than sharing hidden state.
    tap.getByteFrequencyData(dataArray);

    const len = Math.min(dataArray.length, AUDIO_FFT_BINS);
    for (let i = 0; i < len; i++) {
      bins[i] = (dataArray[i] ?? 0) / 255;
    }
    // Zero any remaining slots if bin count < AUDIO_FFT_BINS
    for (let i = len; i < AUDIO_FFT_BINS; i++) {
      bins[i] = 0;
    }

    return bins;
  }, []);

  useEffect(() => {
    return () => {
      stopAudio();
    };
  }, [stopAudio]);

  return {
    startAudio,
    stopAudio,
    getAudioData,
    getAudioBins,
    isActive,
  };
};

export default useAudioAnalyzer;
