/**
 * stageOpenStore.ts — how many stage windows are open. Written by the (lazy) stage
 * controller; read by show mode, which must not load the controller to know.
 */
import { createExternalStore } from '../utils/externalStore';

const store = createExternalStore(0);

export const stageOpenStore = { get: store.get, subscribe: store.subscribe };
export const setOpenStageCount = store.set;
