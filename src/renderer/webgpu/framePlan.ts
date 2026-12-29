/**
 * framePlan.ts
 *
 * Frame-plan IR (#1314 WP-3). Every enabled slot — a linear chain or a Tier C
 * graph — compiles into one flat op list, and a single executor encodes it
 * into the frame encoder. A slot and a graph node are the same thing here: a
 * compute op with an entry, a slot, and a dispatch shape.
 *
 * Order reproduces the pre-IR dispatch exactly: parallel slots → writeTex→readTex
 * → feedback; then each chained slot followed by its copy + feedback.
 * docs/BINDING_CONTRACT.md freezes the feedback order (B → C, then A → C).
 *
 * Layer compositor (#1512): a parallel group with any non-replace layer
 * captures each member's output into the layer stack and composites them in
 * one pass before the group's writeTex→readTex copy; a chained slot with a
 * non-replace layer composites over its own input the same way. Replace-only
 * stacks compile to exactly the ops they always did.
 */

import type { GraphRunReport, GraphSimRingBindings } from '../GraphRunner';
import {
  cappedDispatches,
  ExpandedDispatch,
  graphPlanErrors,
  graphRequestedPasses,
  MultipassGraphDef,
  SIM_HASH_BUILD_ENTRY,
} from '../multipassGraph';
import { SIM_HASH_WORKGROUP_SIZE_X } from './simHash';
import type { FrameSlotDispatchPlan, SlotDispatchPlan } from './slotDispatch';
import {
  groupNeedsCompositor,
  LayerStackBuilder,
  maskSourceSlots,
  type CaptureLayerOp,
  type CompositeOp,
} from './compositorPlan';
import { isPassThroughLayer } from '../layerState';
import type { SlotTimingMode } from './WebGPUTiming';
import type { ShaderSlot } from './webgpuConstants';
import { IslandRole, PassProfiler, snapNodeScale } from './nodeScale';

export type FeedbackCopySource = 'dataTexB' | 'dataTexA';

/**
 * Feedback contract: secondary/detail B copies first; primary simulation state A
 * copies last and therefore wins when both buffers were written.
 */
export function getFeedbackCopyOrder(
  readsDataC: boolean,
  writesDataA: boolean,
  writesDataB: boolean,
): FeedbackCopySource[] {
  if (!readsDataC) return [];
  const copies: FeedbackCopySource[] = [];
  if (writesDataB) copies.push('dataTexB');
  if (writesDataA) copies.push('dataTexA');
  return copies;
}

export type FrameTexture = 'readTex' | 'writeTex' | 'dataTexA' | 'dataTexB' | 'dataTexC';

export interface ComputeOp {
  kind: 'compute';
  label: string;
  mode: SlotTimingMode;
  slotIndex: number;
  /** The slot's shader id (graph root for graph nodes). */
  shaderId: string;
  /** Pipeline id actually dispatched (chain step or graph entry). */
  entry: string;
  pipeline: GPUComputePipeline;
  workgroup: { x: number; y: number };
  nodeId?: string;
  iteration?: number;
  /** `simHashBuild` is the planner's scatter pass: it resets the heads, then binds only its own group. */
  dispatch: 'pixels' | 'simState' | 'simHashBuild';
  /** Bind the group-1 sim ring for this pass. */
  bindSimRing: boolean;
  /** Bind the 4-binding group-1 layout (the entry declares simHash). Implies bindSimRing. */
  bindSimHash: boolean;
  /** Requested resolution scale (< 1 only inside an island of an opt-in node). */
  scale: number;
}

export type FrameOp =
  | ComputeOp
  /** Slot boundary: per-slot uniform patch + wall-clock attribution. */
  | { kind: 'slotStart'; slot: ShaderSlot; mode: SlotTimingMode }
  | { kind: 'copy'; from: FrameTexture; to: FrameTexture }
  /** Graph barrier: snapshot simState → simIndex (buffer twin of dataA → dataC). */
  | { kind: 'simBarrier' }
  /** Scaled island around one opt-in node dispatch (see nodeScale.ts). */
  | { kind: 'islandEnter'; scale: number }
  | { kind: 'islandExit'; scale: number; writes: IslandRole[] }
  /** Copy writeTex (a slot's output) into a layer-stack layer (#1512). */
  | CaptureLayerOp
  /** Masks + one blend dispatch over captured layers; writes writeTex (#1512). */
  | CompositeOp;

export interface FramePlan {
  ops: FrameOp[];
  computeCount: number;
  /** Texture the frame's final image lives in (present + history read it). */
  output: 'readTex' | 'writeTex';
  /** One report per graph slot, in encode order. */
  graphReports: GraphRunReport[];
  /** Layer-stack layers the compositor needs this frame (0 = compositor idle). */
  stackLayers: number;
}

export interface FramePlanContext {
  getPipeline(id: string): GPUComputePipeline | undefined;
  getWorkgroupSize(id: string): { x: number; y: number };
  usesSimRing(id: string): boolean;
  /** True when the entry's pipeline was built against the 4-binding (simHash) group-1 layout. */
  usesSimHash?(id: string): boolean;
  /** The compiled scatter pass, or null before the first simHash shader compiled. */
  getSimHashBuildPipeline?(): GPUComputePipeline | null;
  /** Armed sim ring, or null when none is allocated. */
  simRing: GraphSimRingBindings | null;
  /** Per-graph pass cap from the render-quality policy. */
  maxPassesPerFrame: number;
  /** Total compute passes allowed this frame across all slots (Infinity = no frame cap). */
  framePassBudget: number;
  /** Requested scale for an opt-in graph node (1 when absent / not demoted). */
  nodeScale?: (slotIndex: number, nodeId: string) => number;
  warn?: (message: string) => void;
}

// Plans compile every frame: report each condition once, not 60× a second.
let warnedIds = new Set<string>();
let warnedGraphs = new WeakMap<MultipassGraphDef, Set<string>>();

function warnOnce(ctx: FramePlanContext, key: string, message: string): void {
  if (warnedIds.has(key)) return;
  warnedIds.add(key);
  (ctx.warn ?? console.warn)(message);
}

function warnOncePerGraph(ctx: FramePlanContext, graph: MultipassGraphDef, key: string, message: string): void {
  let keys = warnedGraphs.get(graph);
  if (!keys) {
    keys = new Set();
    warnedGraphs.set(graph, keys);
  }
  if (keys.has(key)) return;
  keys.add(key);
  (ctx.warn ?? console.warn)(message);
}

/** Test hook: forget which one-time warnings were emitted. */
export function resetFramePlanWarnings(): void {
  warnedIds = new Set();
  warnedGraphs = new WeakMap();
}

/**
 * Split the frame pass budget: linear chains are mandatory (truncating one
 * changes the image), so they are charged first; graphs then share what is
 * left in encode order, each still capped by the per-graph quality cap and
 * never below 1 (shrinkGraphToCap always keeps the color writer).
 */
export function allocateGraphCaps(
  programs: SlotDispatchPlan['program'][],
  maxPassesPerFrame: number,
  framePassBudget: number,
): number[] {
  let remaining = framePassBudget;
  for (const program of programs) {
    if (program.kind === 'chain') remaining -= program.shaderIds.length;
  }
  return programs.map((program) => {
    if (program.kind !== 'graph') return 0;
    const cap = Math.max(1, Math.min(maxPassesPerFrame, remaining));
    const passes = cappedDispatches(program.graph, cap).length;
    remaining -= passes;
    return cap;
  });
}

function compileChain(
  ops: FrameOp[],
  slotPlan: SlotDispatchPlan,
  shaderIds: string[],
  mode: SlotTimingMode,
  ctx: FramePlanContext,
): void {
  for (const shaderId of shaderIds) {
    const pipeline = ctx.getPipeline(shaderId);
    if (!pipeline) {
      warnOnce(ctx, `missing:${shaderId}`, `[WebGPURenderer] Pipeline missing for multipass step "${shaderId}"`);
      continue;
    }
    const bindSimRing = ctx.usesSimRing(shaderId);
    if (bindSimRing && !ctx.simRing) {
      warnOnce(ctx, `ring:${shaderId}`, `[WebGPURenderer] "${shaderId}" needs the sim ring but none is armed — skipped`);
      continue;
    }
    // Only graphs rebuild the hash, so a chain step reads whatever the last graph left in it.
    const bindSimHash = bindSimRing && !!ctx.usesSimHash?.(shaderId);
    if (bindSimHash && !ctx.simRing?.hash) {
      warnOnce(ctx, `hash:${shaderId}`, `[WebGPURenderer] "${shaderId}" needs the sim hash but none is armed — skipped`);
      continue;
    }
    ops.push({
      kind: 'compute',
      label: `${mode}-${shaderId}`,
      mode,
      slotIndex: slotPlan.slotIndex,
      shaderId: slotPlan.slot.shaderId ?? shaderId,
      entry: shaderId,
      pipeline,
      workgroup: ctx.getWorkgroupSize(shaderId),
      dispatch: 'pixels',
      bindSimRing,
      bindSimHash,
      scale: 1,
    });
  }
}

/** Compile one Tier C graph into ops (barriers + compute) and its run report. */
export function compileGraphOps(
  ops: FrameOp[],
  graph: MultipassGraphDef,
  slotIndex: number,
  shaderId: string | null,
  mode: SlotTimingMode,
  cap: number,
  ctx: FramePlanContext,
): GraphRunReport {
  const errors = graphPlanErrors(graph);
  const requested = graphRequestedPasses(graph);
  if (errors.length > 0) {
    warnOncePerGraph(ctx, graph, 'invalid', `[GraphRunner] Invalid graph: ${errors.join('; ')}`);
    return {
      shaderId,
      requested,
      executed: 0,
      truncated: 0,
      cap: Math.min(graph.maxPassesPerFrame || 0, cap),
      errors,
    };
  }

  const effectiveCap = Math.min(graph.maxPassesPerFrame, cap);
  const expanded: ExpandedDispatch[] = cappedDispatches(graph, cap);
  const truncated = Math.max(0, requested - expanded.length);
  if (truncated > 0) {
    warnOncePerGraph(
      ctx,
      graph,
      `cap:${effectiveCap}`,
      `[GraphRunner] Pass cap ${effectiveCap} — truncated ${truncated} dispatch(es) (kept color write)`,
    );
  }

  let executed = 0;
  for (const dispatch of expanded) {
    for (const copy of dispatch.copiesBefore) {
      if (copy.from === 'simState') {
        if (ctx.simRing) ops.push({ kind: 'simBarrier' });
      } else {
        ops.push({ kind: 'copy', from: copy.from === 'dataA' ? 'dataTexA' : 'dataTexB', to: 'dataTexC' });
      }
    }
    if (dispatch.dispatch === 'simHashBuild') {
      // The scatter pass is planner-owned, so its pipeline comes from the context, not the shader cache.
      const buildPipeline = ctx.getSimHashBuildPipeline?.() ?? null;
      if (!buildPipeline || !ctx.simRing?.hash) {
        warnOnce(
          ctx,
          `hash-build:${shaderId ?? ''}`,
          `[GraphRunner] ${SIM_HASH_BUILD_ENTRY} needs the sim hash but none is armed — skipped`,
        );
        continue;
      }
      ops.push({
        kind: 'compute',
        label: `graph-${dispatch.nodeId}-${dispatch.iteration}`,
        mode,
        slotIndex,
        shaderId: shaderId ?? dispatch.entry,
        entry: dispatch.entry,
        pipeline: buildPipeline,
        workgroup: { x: SIM_HASH_WORKGROUP_SIZE_X, y: 1 },
        nodeId: dispatch.nodeId,
        iteration: dispatch.iteration,
        dispatch: 'simHashBuild',
        bindSimRing: false,
        bindSimHash: false,
        scale: 1,
      });
      executed++;
      continue;
    }
    const pipeline = ctx.getPipeline(dispatch.entry);
    if (!pipeline) {
      warnOnce(ctx, `missing:${dispatch.entry}`, `[GraphRunner] Pipeline missing for "${dispatch.entry}"`);
      continue;
    }
    const needsRing = ctx.usesSimRing(dispatch.entry) || dispatch.dispatch === 'simState';
    if (needsRing && (!ctx.simRing || ctx.simRing.stateCount === 0)) {
      warnOnce(ctx, `ring:${dispatch.entry}`, `[GraphRunner] "${dispatch.entry}" needs the sim ring but none is armed — skipped`);
      continue;
    }
    const bindSimHash = needsRing && ctx.usesSimRing(dispatch.entry) && !!ctx.usesSimHash?.(dispatch.entry);
    if (bindSimHash && !ctx.simRing?.hash) {
      warnOnce(ctx, `hash:${dispatch.entry}`, `[GraphRunner] "${dispatch.entry}" needs the sim hash but none is armed — skipped`);
      continue;
    }
    const scale = dispatch.scalable && dispatch.dispatch === 'pixels'
      ? snapNodeScale(ctx.nodeScale?.(slotIndex, dispatch.nodeId) ?? 1, dispatch.minScale)
      : 1;
    const writes = dispatch.writes.filter(
      (role): role is IslandRole => role === 'color' || role === 'dataA' || role === 'dataB',
    );
    if (scale < 1) ops.push({ kind: 'islandEnter', scale });
    ops.push({
      kind: 'compute',
      label: `graph-${dispatch.nodeId}-${dispatch.iteration}-${dispatch.entry}`,
      mode,
      slotIndex,
      shaderId: shaderId ?? dispatch.entry,
      entry: dispatch.entry,
      pipeline,
      workgroup: ctx.getWorkgroupSize(dispatch.entry),
      nodeId: dispatch.nodeId,
      iteration: dispatch.iteration,
      dispatch: dispatch.dispatch,
      bindSimRing: needsRing && ctx.usesSimRing(dispatch.entry),
      bindSimHash,
      scale,
    });
    if (scale < 1) ops.push({ kind: 'islandExit', scale, writes });
    executed++;
  }

  return { shaderId, requested, executed, truncated, cap: effectiveCap, errors: [] };
}

function pushFeedback(ops: FrameOp[], sources: FeedbackCopySource[]): void {
  for (const from of sources) ops.push({ kind: 'copy', from, to: 'dataTexC' });
}

/** Compile the frame's slot plan into the flat op list (pure: no GPU calls). */
export function compileFramePlan(plan: FrameSlotDispatchPlan, ctx: FramePlanContext): FramePlan {
  const ops: FrameOp[] = [];
  const graphReports: GraphRunReport[] = [];
  const ordered = [...plan.parallel, ...plan.chained];
  const caps = allocateGraphCaps(
    ordered.map((p) => p.program),
    ctx.maxPassesPerFrame,
    ctx.framePassBudget,
  );
  const singleChained = plan.enabledCount === 1 && plan.chained.length === 1;
  const stack = new LayerStackBuilder();
  const maskSources = maskSourceSlots(ordered);

  const compileSlot = (slotPlan: SlotDispatchPlan, mode: SlotTimingMode, index: number) => {
    ops.push({ kind: 'slotStart', slot: slotPlan.slot, mode });
    const program = slotPlan.program;
    if (program.kind === 'graph') {
      graphReports.push(compileGraphOps(
        ops, program.graph, slotPlan.slotIndex, slotPlan.slot.shaderId, mode, caps[index] ?? 0, ctx,
      ));
    } else {
      compileChain(ops, slotPlan, program.shaderIds, mode, ctx);
    }
  };
  const capture = (slotPlan: SlotDispatchPlan) => {
    const op = stack.capture(slotPlan.slotIndex, slotPlan.slot);
    if (op) ops.push(op);
  };

  const compositeParallel = groupNeedsCompositor(plan.parallel);
  plan.parallel.forEach((slotPlan, i) => {
    compileSlot(slotPlan, 'parallel', i);
    if (compositeParallel || maskSources.has(slotPlan.slotIndex)) capture(slotPlan);
  });
  if (plan.parallel.length > 0) {
    if (compositeParallel) ops.push(stack.composite('parallel', plan.parallel));
    ops.push({ kind: 'copy', from: 'writeTex', to: 'readTex' });
    pushFeedback(ops, getFeedbackCopyOrder(
      plan.anyReadsDataC,
      plan.parallel.some((p) => p.writesDataA),
      plan.parallel.some((p) => p.writesDataB),
    ));
  }

  plan.chained.forEach((slotPlan, i) => {
    compileSlot(slotPlan, 'chained', plan.parallel.length + i);
    const composites = !isPassThroughLayer(slotPlan.slot.layer);
    if (composites || maskSources.has(slotPlan.slotIndex)) capture(slotPlan);
    // Over this slot's own input: readTex still holds it (chained slots read 1, write 2).
    if (composites && stack.has(slotPlan.slotIndex)) ops.push(stack.composite('chained', [slotPlan]));
    if (!singleChained) ops.push({ kind: 'copy', from: 'writeTex', to: 'readTex' });
    pushFeedback(ops, getFeedbackCopyOrder(plan.anyReadsDataC, slotPlan.writesDataA, slotPlan.writesDataB));
  });

  return {
    ops,
    computeCount: ops.reduce((n, op) => n + (op.kind === 'compute' ? 1 : 0), 0),
    output: singleChained ? 'writeTex' : 'readTex',
    graphReports,
    stackLayers: stack.size,
  };
}

/**
 * Encodes the compositor ops (implemented by LayerCompositor, compositor.ts).
 * When absent or not ready, captures and composites are skipped and every
 * layer renders as replace (the pre-compositor behaviour).
 */
export interface FrameCompositor {
  /** Size the layer stack for this frame; false → skip compositor ops this frame. */
  prepare(stackLayers: number): boolean;
  encodeCapture(encoder: GPUCommandEncoder, op: CaptureLayerOp): void;
  encodeComposite(encoder: GPUCommandEncoder, op: CompositeOp, profile?: PassProfiler): void;
}

/** What the executor needs to run a scaled island (implemented by NodeScaleIslands). */
export interface FrameIslands {
  encodeEnter(encoder: GPUCommandEncoder, scale: number, profile?: PassProfiler): boolean;
  encodeExit(encoder: GPUCommandEncoder, scale: number, writes: readonly IslandRole[], profile?: PassProfiler): void;
  bindGroup(scale: number): GPUBindGroup | null;
  size(scale: number): [number, number] | null;
}

export interface FrameExecResources {
  textures: Record<FrameTexture, GPUTexture>;
  computeBindGroup: GPUBindGroup;
  simRing: GraphSimRingBindings | null;
  scaledW: number;
  scaledH: number;
  /** Absent → opt-in nodes run at full size. */
  islands?: FrameIslands | null;
  /** Absent → layers render as replace (no compositing). */
  compositor?: FrameCompositor | null;
}

export interface FrameExecHooks {
  /** Per-slot uniform patch (zoom_params → uniformBuf bytes 32-47). */
  beforeSlot?: (encoder: GPUCommandEncoder, slot: ShaderSlot) => void;
  /** timestampWrites for the `index`-th of `count` compute passes, if profiled. */
  timestampWrites?: (
    op: ComputeOp,
    index: number,
    count: number,
    /** Scale the pass actually ran at (1 when its island could not be prepared). */
    effectiveScale: number,
  ) => GPUComputePassTimestampWrites | undefined;
  /** Stamps for island resample passes. */
  profileResample?: PassProfiler;
  /** Stamps for compositor mask / feather / blend passes. */
  profileComposite?: PassProfiler;
  /** Direct present (#1512): run this op with another pipeline / bind group (the swapchain variant). */
  computeOverride?: (op: ComputeOp) => { pipeline: GPUComputePipeline; bindGroup: GPUBindGroup } | null;
}

export interface FrameExecResult {
  wallStart: number;
  wallParallel: number;
  wallChained: number;
}

/** Encode a compiled plan into `encoder`. The only place slot / graph passes are encoded. */
export function executeFramePlan(
  encoder: GPUCommandEncoder,
  plan: FramePlan,
  res: FrameExecResources,
  hooks: FrameExecHooks = {},
): FrameExecResult {
  const wallStart = performance.now();
  const wall = { parallel: 0, chained: 0 };
  let segmentMode: SlotTimingMode | null = null;
  let segmentStart = 0;
  const closeSegment = () => {
    if (segmentMode) wall[segmentMode] += performance.now() - segmentStart;
    segmentMode = null;
  };
  let computeIndex = 0;
  let activeIsland: number | null = null;
  const compositor = plan.stackLayers > 0 && res.compositor?.prepare(plan.stackLayers) ? res.compositor : null;

  for (const op of plan.ops) {
    switch (op.kind) {
      case 'slotStart':
        closeSegment();
        segmentMode = op.mode;
        segmentStart = performance.now();
        hooks.beforeSlot?.(encoder, op.slot);
        break;
      case 'copy':
        encoder.copyTextureToTexture(
          { texture: res.textures[op.from] },
          { texture: res.textures[op.to] },
          [res.scaledW, res.scaledH, 1],
        );
        break;
      case 'simBarrier': {
        const ring = res.simRing;
        if (ring) encoder.copyBufferToBuffer(ring.stateBuffer, 0, ring.indexBuffer, 0, ring.byteSize);
        break;
      }
      case 'islandEnter':
        activeIsland = res.islands?.encodeEnter(encoder, op.scale, hooks.profileResample) ? op.scale : null;
        break;
      case 'islandExit':
        if (activeIsland === op.scale) res.islands?.encodeExit(encoder, op.scale, op.writes, hooks.profileResample);
        activeIsland = null;
        break;
      case 'captureLayer':
        compositor?.encodeCapture(encoder, op);
        break;
      case 'composite':
        compositor?.encodeComposite(encoder, op, hooks.profileComposite);
        break;
      case 'compute': {
        if (op.dispatch === 'simHashBuild') {
          const ring = res.simRing;
          const hash = ring?.hash;
          if (!ring || !hash) break;
          const stamps = hooks.timestampWrites?.(op, computeIndex, plan.computeCount, 1);
          computeIndex++;
          // Heads back to empty (the links need no reset: a dead agent is never reached), then scatter.
          encoder.copyBufferToBuffer(hash.emptyBuffer, 0, hash.buffer, 0, hash.headBytes);
          const buildPass = encoder.beginComputePass(stamps ? { label: op.label, timestampWrites: stamps } : { label: op.label });
          buildPass.setPipeline(op.pipeline);
          buildPass.setBindGroup(0, hash.buildBindGroup);
          buildPass.dispatchWorkgroups(Math.ceil(ring.stateCount / Math.max(1, op.workgroup.x)), 1, 1);
          buildPass.end();
          break;
        }
        const island = op.scale < 1 && activeIsland === op.scale ? res.islands ?? null : null;
        const bindGroup = island?.bindGroup(op.scale) ?? null;
        const size = island?.size(op.scale) ?? null;
        const scaled = !!(bindGroup && size);
        const timestampWrites = hooks.timestampWrites?.(op, computeIndex, plan.computeCount, scaled ? op.scale : 1);
        computeIndex++;
        const pass = encoder.beginComputePass(
          timestampWrites ? { label: op.label, timestampWrites } : { label: op.label },
        );
        const override = scaled ? null : hooks.computeOverride?.(op) ?? null;
        pass.setPipeline(override?.pipeline ?? op.pipeline);
        pass.setBindGroup(0, override?.bindGroup ?? (scaled && bindGroup ? bindGroup : res.computeBindGroup));
        const ring = res.simRing;
        if (op.bindSimRing && ring) {
          pass.setBindGroup(1, op.bindSimHash && ring.hash ? ring.hash.bindGroup : ring.bindGroup);
        }
        if (op.dispatch === 'simState' && ring) {
          pass.dispatchWorkgroups(Math.ceil(ring.stateCount / Math.max(1, op.workgroup.x)), 1, 1);
        } else {
          const [w, h] = scaled && size ? size : [res.scaledW, res.scaledH];
          pass.dispatchWorkgroups(Math.ceil(w / op.workgroup.x), Math.ceil(h / op.workgroup.y), 1);
        }
        pass.end();
        break;
      }
      default:
        break;
    }
  }
  closeSegment();
  return { wallStart, wallParallel: wall.parallel, wallChained: wall.chained };
}
