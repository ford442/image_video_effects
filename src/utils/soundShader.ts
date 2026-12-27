/** What a shader that makes sound is labelled with wherever shaders are picked. */
export const MAKES_SOUND_LABEL = '🔊 Sound';
export const MAKES_SOUND_TITLE = 'Makes sound. Put it in a slot and turn on Shader sound to hear it.';

/** The storage API keeps no flags, only tags; sync_shaders_to_storage.py adds this one. */
const AUDIO_OUTPUT_TAG = 'audio-output';

/** True when the shader makes sound (audio_main, docs/AUDIO_OUT.md), whichever list it came from. */
export function makesSound(shader: { audioOutput?: boolean; tags?: readonly string[] | null }): boolean {
  return shader.audioOutput === true || (shader.tags ?? []).includes(AUDIO_OUTPUT_TAG);
}
