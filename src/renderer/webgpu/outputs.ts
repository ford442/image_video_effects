/**
 * outputs.ts — stage outputs: one program, many canvases, one GPUDevice.
 *
 * The frame plan renders the program texture once (`blitReadTex`, the texture
 * the main canvas blit reads). Each attached output — a stage window's canvas,
 * transferred to whichever thread owns the device — gets its own
 * GPUCanvasContext configured on that same device and one small render pass
 * in the frame's single encoder (public/shaders/_output/corner_pin.wgsl):
 * corner pin, crop, edge blend, per-output colour and calibration test
 * patterns. An output with a warped mesh draws the surface as triangles
 * instead of the full-screen pass; the geometry is rebuilt only when its
 * config changes. No second device, no readback.
 *
 * Pacing: every output presents with the frame the main canvas presents. A
 * stage on a display with a different refresh rate still gets one new picture
 * per renderer frame (see docs/STAGE_OUTPUTS.md).
 */

import cornerPinWgsl from '../../../public/shaders/_output/corner_pin.wgsl?raw';
import {
  OUTPUT_UNIFORM_BYTES,
  OUTPUT_UNIFORM_FLOATS,
  outputInverse,
  packOutputUniform,
  sanitizeOutputConfig,
  type OutputConfig,
} from '../../output/outputConfig';
import { isFlatMesh, MESH_VERTEX_FLOATS, tessellate } from '../../output/meshWarp';
import {
  DEFAULT_PRESENT_QUALITY,
  ditherAmount,
  presentConstants,
  resolvePresentQuality,
  upscaleSharpness,
  type PresentQuality,
} from '../../services/presentQuality';

/** What a stage hands the renderer: a canvas whose control it no longer has. */
export interface OutputCanvas {
  width: number;
  height: number;
  getContext(contextId: 'webgpu'): GPUCanvasContext | null;
}

export interface OutputStatus {
  id: string;
  width: number;
  height: number;
  format: GPUTextureFormat;
  framesPresented: number;
  /** The corner pin could not be inverted (degenerate quad): the identity is shown. */
  singular: boolean;
  lastError?: string;
}

export interface AttachOutputResult {
  ok: boolean;
  format?: GPUTextureFormat;
  error?: string;
}

export interface OutputCaptureOptions {
  /** Capture size in pixels; default the output canvas's. Smaller is faster and plenty for goldens. */
  width?: number;
  height?: number;
}

/**
 * One output's warped picture, read back on demand (never on the frame path): tightly packed
 * RGBA8, row 0 at the top, exactly what the output's pass writes (opaque; sRGB-encoded in-shader).
 */
export type OutputCaptureResult =
  | { ok: true; id: string; width: number; height: number; format: 'rgba8unorm'; rgba: Uint8Array }
  | { ok: false; error: string };

/** A capture is a diagnostic, not a recording: bound its size. */
export const MAX_CAPTURE_DIM = 4096;

/** Hard cap: a show is a handful of projectors, not dozens of contexts. */
export const MAX_OUTPUTS = 8;
const MAX_OUTPUT_DIM = 8192;

/** A tessellated surface on the GPU, and the config it was built from. */
interface MeshBuffers {
  from: OutputConfig;
  vertices: GPUBuffer;
  indices: GPUBuffer;
  indexCount: number;
}

interface OutputEntry {
  id: string;
  canvas: OutputCanvas;
  context: GPUCanvasContext;
  format: GPUTextureFormat;
  config: OutputConfig;
  uniform: GPUBuffer;
  uniformData: Float32Array<ArrayBuffer>;
  dirty: boolean;
  bindGroup: GPUBindGroup | null;
  bindGroupTex: GPUTexture | null;
  /** Null while the output is a plain corner pin. */
  mesh: MeshBuffers | null;
  lastGenerative: boolean | null;
  framesPresented: number;
  singular: boolean;
  lastError?: string;
}

const clampDim = (v: number) => Math.max(1, Math.min(MAX_OUTPUT_DIM, Math.round(Number.isFinite(v) ? v : 1)));

export class OutputPresenter {
  private readonly outputs = new Map<string, OutputEntry>();
  private device: GPUDevice | null = null;
  /** Dither and upscale filter, shared with the main present. */
  private quality = resolvePresentQuality(DEFAULT_PRESENT_QUALITY, undefined);
  private layout: GPUBindGroupLayout | null = null;
  private module: GPUShaderModule | null = null;
  private readonly pipelines = new Map<GPUTextureFormat, GPURenderPipeline>();
  private readonly meshPipelines = new Map<GPUTextureFormat, GPURenderPipeline>();

  get count(): number {
    return this.outputs.size;
  }

  has(id: string): boolean {
    return this.outputs.has(id);
  }

  /**
   * Configure `canvas` on `device` and start presenting the program to it. An
   * existing output with the same id is replaced (a stage re-sends a fresh canvas
   * after a backend switch or device-loss recovery).
   */
  attach(
    device: GPUDevice,
    id: string,
    canvas: OutputCanvas,
    size: { width: number; height: number },
    config: unknown,
    format: GPUTextureFormat,
  ): AttachOutputResult {
    if (!this.outputs.has(id) && this.outputs.size >= MAX_OUTPUTS) {
      return { ok: false, error: `at most ${MAX_OUTPUTS} outputs` };
    }
    this.bindDevice(device);
    // The replaced output goes first: a re-sent canvas may share its context.
    this.detach(id);
    let context: GPUCanvasContext | null = null;
    try {
      context = canvas.getContext('webgpu');
    } catch (e) {
      return { ok: false, error: e instanceof Error ? e.message : String(e) };
    }
    if (!context) return { ok: false, error: 'output canvas has no webgpu context' };
    canvas.width = clampDim(size.width);
    canvas.height = clampDim(size.height);
    try {
      // A stage is SDR sRGB (projectors, LED processors); the operator's HDR / P3
      // negotiation stays on the main canvas.
      context.configure({ device, format, alphaMode: 'opaque', usage: GPUTextureUsage.RENDER_ATTACHMENT });
    } catch (e) {
      return { ok: false, error: e instanceof Error ? e.message : String(e) };
    }
    const uniform = device.createBuffer({
      label: `output:${id}`,
      size: OUTPUT_UNIFORM_BYTES,
      usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST,
    });
    this.outputs.set(id, {
      id,
      canvas,
      context,
      format,
      config: sanitizeOutputConfig(config),
      uniform,
      uniformData: new Float32Array(OUTPUT_UNIFORM_FLOATS),
      dirty: true,
      bindGroup: null,
      bindGroupTex: null,
      mesh: null,
      lastGenerative: null,
      framesPresented: 0,
      singular: false,
    });
    return { ok: true, format };
  }

  detach(id: string): void {
    const entry = this.outputs.get(id);
    if (!entry) return;
    this.outputs.delete(id);
    try {
      entry.context.unconfigure();
    } catch {
      /* a canvas whose window closed may already be gone */
    }
    entry.uniform.destroy?.();
    this.dropMesh(entry);
  }

  setConfig(id: string, config: unknown): void {
    const entry = this.outputs.get(id);
    if (!entry) return;
    entry.config = sanitizeOutputConfig(config);
    entry.dirty = true;
  }

  /** Dither / upscale of every output, attached now or later; the next frame uses it. */
  setPresentQuality(quality: PresentQuality): void {
    // The filter is compiled into the pipelines, the dither is in each output's uniform.
    if (quality.upscale !== this.quality.upscale) {
      this.pipelines.clear();
      this.meshPipelines.clear();
    }
    this.quality = { ...quality };
    for (const entry of this.outputs.values()) entry.dirty = true;
  }

  setSize(id: string, width: number, height: number): void {
    const entry = this.outputs.get(id);
    if (!entry) return;
    const w = clampDim(width);
    const h = clampDim(height);
    if (entry.canvas.width === w && entry.canvas.height === h) return;
    entry.canvas.width = w;
    entry.canvas.height = h;
    entry.dirty = true;
  }

  /**
   * One render pass per output, reading `programTex` (the frame's final picture).
   * Called inside the frame's encoder, after the main present.
   */
  encode(encoder: GPUCommandEncoder, programTex: GPUTexture, generative: boolean): void {
    const device = this.device;
    if (!device || this.outputs.size === 0) return;
    for (const entry of this.outputs.values()) {
      let target: GPUTexture;
      try {
        target = entry.context.getCurrentTexture();
      } catch (e) {
        entry.lastError = e instanceof Error ? e.message : String(e);
        continue;
      }
      const mesh = this.meshFor(device, entry);
      const pipeline = this.pipelineFor(device, entry.format, mesh !== null);
      if (!pipeline || !this.layout) continue;
      if (entry.dirty || entry.lastGenerative !== generative) {
        packOutputUniform(entry.config, {
          generative,
          width: entry.canvas.width,
          height: entry.canvas.height,
          dither: ditherAmount(this.quality),
        }, entry.uniformData);
        entry.singular = !outputInverse(entry.config).valid;
        device.queue.writeBuffer(entry.uniform, 0, entry.uniformData);
        entry.dirty = false;
        entry.lastGenerative = generative;
      }
      if (!entry.bindGroup || entry.bindGroupTex !== programTex) {
        entry.bindGroup = device.createBindGroup({
          label: `outputBG:${entry.id}`,
          layout: this.layout,
          entries: [
            { binding: 0, resource: programTex.createView() },
            { binding: 1, resource: { buffer: entry.uniform } },
          ],
        });
        entry.bindGroupTex = programTex;
      }
      const pass = encoder.beginRenderPass({
        label: `output:${entry.id}`,
        colorAttachments: [{
          view: target.createView(),
          loadOp: 'clear',
          storeOp: 'store',
          clearValue: { r: 0, g: 0, b: 0, a: 1 },
        }],
      });
      this.draw(pass, pipeline, entry.bindGroup, mesh);
      pass.end();
      entry.framesPresented++;
      delete entry.lastError;
    }
  }

  /**
   * Read back what output `id` shows: the same pass the frame runs for it (corner pin, colour,
   * patterns) over the same program texture, drawn once into an off-screen RGBA8 target at the
   * requested size and copied to a mappable buffer. The swapchain is not touched and the frame
   * loop does not wait; the caller awaits the GPU. On demand only (screenshots, warp goldens).
   */
  async capture(
    id: string,
    programTex: GPUTexture,
    generative: boolean,
    options: OutputCaptureOptions = {},
  ): Promise<OutputCaptureResult> {
    const device = this.device;
    const entry = this.outputs.get(id);
    if (!device || !entry || !this.layout) return { ok: false, error: `output "${id}" is not attached` };
    const dim = (v: number | undefined, fallback: number) =>
      Math.max(1, Math.min(MAX_CAPTURE_DIM, Math.round(Number.isFinite(v) ? (v as number) : fallback)));
    const width = dim(options.width, entry.canvas.width);
    const height = dim(options.height, entry.canvas.height);
    const format: GPUTextureFormat = 'rgba8unorm';
    const mesh = this.meshFor(device, entry);
    const pipeline = this.pipelineFor(device, format, mesh !== null);
    if (!pipeline) return { ok: false, error: 'output pipeline is not ready' };

    const bytesPerRow = Math.ceil((width * 4) / 256) * 256;
    let target: GPUTexture | null = null;
    let uniform: GPUBuffer | null = null;
    let readback: GPUBuffer | null = null;
    try {
      target = device.createTexture({
        label: `outputCapture:${id}`,
        size: [width, height],
        format,
        usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.COPY_SRC,
      });
      uniform = device.createBuffer({
        label: `outputCaptureUniform:${id}`,
        size: OUTPUT_UNIFORM_BYTES,
        usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST,
      });
      // The pass reads the output's own size for pattern line widths: draw it at the capture size.
      device.queue.writeBuffer(uniform, 0, packOutputUniform(entry.config, { generative, width, height, dither: ditherAmount(this.quality) }));
      const bindGroup = device.createBindGroup({
        label: `outputCaptureBG:${id}`,
        layout: this.layout,
        entries: [
          { binding: 0, resource: programTex.createView() },
          { binding: 1, resource: { buffer: uniform } },
        ],
      });
      readback = device.createBuffer({
        label: `outputCaptureReadback:${id}`,
        size: bytesPerRow * height,
        usage: GPUBufferUsage.COPY_DST | GPUBufferUsage.MAP_READ,
      });
      const encoder = device.createCommandEncoder({ label: `outputCapture:${id}` });
      const pass = encoder.beginRenderPass({
        label: `outputCapture:${id}`,
        colorAttachments: [{
          view: target.createView(),
          loadOp: 'clear',
          storeOp: 'store',
          clearValue: { r: 0, g: 0, b: 0, a: 1 },
        }],
      });
      this.draw(pass, pipeline, bindGroup, mesh);
      pass.end();
      encoder.copyTextureToBuffer({ texture: target }, { buffer: readback, bytesPerRow }, [width, height]);
      device.queue.submit([encoder.finish()]);
      await readback.mapAsync(GPUMapMode.READ);
      const mapped = new Uint8Array(readback.getMappedRange());
      const rgba = new Uint8Array(width * height * 4);
      for (let y = 0; y < height; y++) {
        rgba.set(mapped.subarray(y * bytesPerRow, y * bytesPerRow + width * 4), y * width * 4);
      }
      readback.unmap();
      return { ok: true, id, width, height, format, rgba };
    } catch (e) {
      return { ok: false, error: e instanceof Error ? e.message : String(e) };
    } finally {
      target?.destroy?.();
      uniform?.destroy?.();
      readback?.destroy?.();
    }
  }

  status(): OutputStatus[] {
    return [...this.outputs.values()].map((e) => ({
      id: e.id,
      width: e.canvas.width,
      height: e.canvas.height,
      format: e.format,
      framesPresented: e.framesPresented,
      singular: e.singular,
      ...(e.lastError ? { lastError: e.lastError } : {}),
    }));
  }

  /** Unconfigure every output (renderer teardown). The stages re-attach to the next backend. */
  releaseAll(): void {
    for (const id of [...this.outputs.keys()]) this.detach(id);
    this.pipelines.clear();
    this.meshPipelines.clear();
    this.layout = null;
    this.module = null;
    this.device = null;
  }

  private bindDevice(device: GPUDevice): void {
    if (this.device === device) return;
    // A different device: everything built for the old one is useless.
    for (const id of [...this.outputs.keys()]) this.detach(id);
    this.pipelines.clear();
    this.meshPipelines.clear();
    this.device = device;
    this.layout = device.createBindGroupLayout({
      label: 'outputBGL',
      entries: [
        { binding: 0, visibility: GPUShaderStage.FRAGMENT, texture: { sampleType: 'unfilterable-float' } },
        { binding: 1, visibility: GPUShaderStage.FRAGMENT, buffer: { type: 'uniform', minBindingSize: OUTPUT_UNIFORM_BYTES } },
      ],
    });
    this.module = device.createShaderModule({ label: 'outputCornerPin', code: cornerPinWgsl });
  }

  private dropMesh(entry: OutputEntry): void {
    entry.mesh?.vertices.destroy?.();
    entry.mesh?.indices.destroy?.();
    entry.mesh = null;
  }

  /** The entry's geometry for its current config; null for a plain corner pin (flat mesh). */
  private meshFor(device: GPUDevice, entry: OutputEntry): MeshBuffers | null {
    const { mesh, corners } = entry.config;
    if (!mesh || isFlatMesh(mesh)) {
      if (entry.mesh) this.dropMesh(entry);
      return null;
    }
    if (entry.mesh?.from === entry.config) return entry.mesh;
    const geometry = tessellate(corners, mesh);
    this.dropMesh(entry);
    const buffer = (label: string, data: Float32Array<ArrayBuffer> | Uint16Array<ArrayBuffer>, usage: number) => {
      const b = device.createBuffer({ label, size: data.byteLength, usage: usage | GPUBufferUsage.COPY_DST });
      device.queue.writeBuffer(b, 0, data);
      return b;
    };
    entry.mesh = {
      from: entry.config,
      vertices: buffer(`outputMeshVertices:${entry.id}`, geometry.vertices, GPUBufferUsage.VERTEX),
      indices: buffer(`outputMeshIndices:${entry.id}`, geometry.indices, GPUBufferUsage.INDEX),
      indexCount: geometry.indices.length,
    };
    return entry.mesh;
  }

  private draw(pass: GPURenderPassEncoder, pipeline: GPURenderPipeline, bindGroup: GPUBindGroup, mesh: MeshBuffers | null): void {
    pass.setPipeline(pipeline);
    pass.setBindGroup(0, bindGroup);
    if (!mesh) {
      pass.draw(3);
      return;
    }
    pass.setVertexBuffer(0, mesh.vertices);
    pass.setIndexBuffer(mesh.indices, 'uint16');
    pass.drawIndexed(mesh.indexCount);
  }

  private pipelineFor(device: GPUDevice, format: GPUTextureFormat, warped: boolean): GPURenderPipeline | null {
    const cache = warped ? this.meshPipelines : this.pipelines;
    const cached = cache.get(format);
    if (cached) return cached;
    if (!this.layout || !this.module) return null;
    const pipeline = device.createRenderPipeline({
      label: `output${warped ? 'Mesh' : ''}Pipeline:${format}`,
      layout: device.createPipelineLayout({ bindGroupLayouts: [this.layout] }),
      vertex: warped
        ? {
          module: this.module,
          entryPoint: 'vs_mesh',
          buffers: [{
            arrayStride: MESH_VERTEX_FLOATS * 4,
            attributes: [
              { shaderLocation: 0, offset: 0, format: 'float32x3' },
              { shaderLocation: 1, offset: 12, format: 'float32x2' },
            ],
          }],
        }
        : { module: this.module, entryPoint: 'vs' },
      fragment: {
        module: this.module,
        entryPoint: warped ? 'fs_mesh' : 'fs',
        constants: presentConstants(upscaleSharpness(this.quality)),
        targets: [{ format }],
      },
      primitive: { topology: 'triangle-list' },
    });
    cache.set(format, pipeline);
    return pipeline;
  }
}
