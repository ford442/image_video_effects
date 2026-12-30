import { useEffect, useRef } from 'react';
import type { UseProjectFileOptions, UseProjectFileReturn } from './useProjectFile';
import { sessionBridge } from '../services/session/sessionBridge';

/**
 * Lets show mode's autosave (services/session) read and restore the session, and tells it when
 * something a project file saves has changed. The modulation bus and the stage layout have
 * stores of their own; the autosave listens to those directly.
 */
export function useSessionBridge(
  projectFile: UseProjectFileReturn,
  state: UseProjectFileOptions,
  exporting: boolean,
): void {
  const latest = useRef(projectFile);
  latest.current = projectFile;

  useEffect(() => {
    sessionBridge.setAccess({
      exportSession: () => latest.current.exportProject().contents,
      importSession: (contents) => latest.current.importProject(contents, { trustMediaRefs: true }),
    });
    return () => sessionBridge.setAccess(null);
  }, []);

  useEffect(() => { sessionBridge.emit('changed'); }, [
    state.modes, state.slotParams, state.slotModes, state.slotLayers, state.hdrToneMap, state.activeSlot,
    state.inputSource, state.currentImageUrl, state.selectedVideo, state.liveStreamUrl,
    state.activeGenerativeShader, state.renderQualityMode, state.bindings, state.timeline, state.recorderState,
  ]);

  const setRecording = state.recorderState === 'recording';
  useEffect(() => {
    sessionBridge.activity.set({ setRecording, exporting });
    return () => sessionBridge.activity.set({ setRecording: false, exporting: false });
  }, [setRecording, exporting]);
}
