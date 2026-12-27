import { useCallback, useEffect, useMemo, useState } from 'react';
import { BUS_SOURCES, setSourceGain, type BusSource } from '../services/audioGraph';

/** What the "Audio Input" panel shows and does. */
export interface AudioSourcesControl {
    /** Drives the visuals, or will as soon as it makes sound. */
    selected: Record<BusSource, boolean>;
    gains: Record<BusSource, number>;
    /** Shader sound is on right now. */
    shaderSoundLive: boolean;
    setSelected: (source: BusSource, on: boolean) => void;
    setGain: (source: BusSource, gain: number) => void;
}

/**
 * Which sources of the audio bus drive the visuals (#1950). Shader sound does unless it is
 * unticked; the microphone and the video only when ticked. Nothing is remembered, so that no
 * page load asks for the microphone.
 *
 * "Audio-reactive params" switched on with nothing to listen to uses the microphone, as it always
 * has. Shader sound or the video replaces it: a microphone next to the speakers hears both.
 */
export function useAudioSources(audioReactiveParams: boolean, shaderSoundLive: boolean) {
    const [picked, setPicked] = useState<Record<BusSource, boolean>>({ shader: true, mic: false, media: false });
    const [gains, setGains] = useState<Record<BusSource, number>>({ shader: 1, mic: 1, media: 1 });
    const [micByDefault, setMicByDefault] = useState(false);

    const otherSource = (picked.shader && shaderSoundLive) || picked.media;
    const mic = picked.mic || (micByDefault && !otherSource);
    const hasSource = otherSource || picked.mic;

    // Decided when the switch is flipped: shader sound that ends later must not open a microphone.
    const [paramsWere, setParamsWere] = useState(audioReactiveParams);
    if (paramsWere !== audioReactiveParams) {
        setParamsWere(audioReactiveParams);
        setMicByDefault(audioReactiveParams && !hasSource);
    }

    const shader = picked.shader;
    const media = picked.media;
    const live = useMemo(() => {
        const on = { shader: shader && shaderSoundLive, mic, media };
        return BUS_SOURCES.filter((source) => on[source]);
    }, [shader, shaderSoundLive, mic, media]);

    const setSelected = useCallback((source: BusSource, on: boolean) => {
        // The microphone would hear the shader too. Both only if shader sound is ticked again.
        setPicked((p) => ({ ...p, [source]: on, ...(source === 'mic' && on ? { shader: false } : {}) }));
        if (source === 'mic' && !on) setMicByDefault(false);
    }, []);

    /** The browser refused it: untick it, so that ticking it again asks again. */
    const fail = useCallback((source: BusSource) => setSelected(source, false), [setSelected]);

    const setGain = useCallback((source: BusSource, gain: number) => {
        setGains((g) => ({ ...g, [source]: gain }));
    }, []);
    useEffect(() => {
        for (const source of BUS_SOURCES) setSourceGain(source, gains[source]);
    }, [gains]);

    const control = useMemo<AudioSourcesControl>(
        () => ({ selected: { shader, mic, media }, gains, shaderSoundLive, setSelected, setGain }),
        [shader, mic, media, gains, shaderSoundLive, setSelected, setGain],
    );
    return { control, live, fail };
}
