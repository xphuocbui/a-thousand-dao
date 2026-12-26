import * as THREE from "three";
import type { ResourceScope } from "./resource_scope.js";
import { WebGLHost, type ManagedScene, type RenderStats } from "./webgl_host.js";

/** Matches Dao Do v5 node count (Blueprint §2.4 & Spike S3 8k-instance target). */
export const SPIKE_INSTANCE_COUNT = 8066;

const STATE_TEX_WIDTH = 128;
const STATE_TEX_HEIGHT = 64;

const VERTEX_SHADER = /* glsl */ `
  attribute float aSeed;
  attribute vec2 aStateUv;
  uniform float uTime;
  uniform sampler2D uStateTex;
  varying vec2 vUv;
  varying vec3 vTint;
  varying float vPulse;

  void main() {
    vUv = uv;
    vec4 state = texture2D(uStateTex, aStateUv);
    float pulse = 0.65 + 0.35 * sin(uTime * 1.4 + aSeed * 18.8495559 + state.r * 6.2831853);
    vPulse = pulse;
    vTint = state.rgb;

    vec3 scaled = position * (0.75 + 0.45 * pulse * state.a);
    vec4 worldPos = modelMatrix * instanceMatrix * vec4(scaled, 1.0);
    gl_Position = projectionMatrix * viewMatrix * worldPos;
  }
`;

const FRAGMENT_SHADER = /* glsl */ `
  uniform float uTime;
  varying vec2 vUv;
  varying vec3 vTint;
  varying float vPulse;

  void main() {
    vec2 centered = vUv - 0.5;
    float dist = length(centered);
    if (dist > 0.5) {
      discard;
    }
    float ring = smoothstep(0.16, 0.32, dist) - smoothstep(0.36, 0.49, dist);
    float core = 1.0 - smoothstep(0.0, 0.26, dist);
    float shimmer = 0.85 + 0.15 * sin(uTime * 2.0 + dist * 16.0);
    vec3 color = vTint * (core * 1.2 + ring * 0.9) * vPulse * shimmer;
    color += vec3(0.91, 0.85, 0.71) * core * 0.35;
    gl_FragColor = vec4(color, clamp(core + ring * 0.85, 0.0, 1.0));
  }
`;

export interface SpikeRenderStats extends RenderStats {
  readonly instanceCount: number;
}

export interface SpikeControls {
  mount: () => SpikeRenderStats;
  unmount: () => SpikeRenderStats;
  renderNow: () => SpikeRenderStats;
  runCycles: (cycles: number) => {
    readonly cyclesCompleted: number;
    readonly afterMount: SpikeRenderStats;
    readonly afterUnmount: SpikeRenderStats;
    readonly peakGeometries: number;
    readonly peakTextures: number;
  };
}

declare global {
  interface Window {
    __ttdRenderStats?: () => SpikeRenderStats;
    __ttdSpikeControls?: SpikeControls;
  }
}

function buildStateTextureData(): Uint8Array {
  const data = new Uint8Array(STATE_TEX_WIDTH * STATE_TEX_HEIGHT * 4);
  const palette: ReadonlyArray<readonly [number, number, number]> = [
    [201, 162, 90],  // Brass
    [232, 217, 181], // Bone
    [132, 25, 27],   // Cinnabar
    [34, 176, 122],  // Jade
    [42, 80, 224],   // Water
    [255, 122, 26],  // Fire
  ];
  const total = STATE_TEX_WIDTH * STATE_TEX_HEIGHT;
  for (let i = 0; i < total; i += 1) {
    const swatch = palette[i % palette.length] ?? [201, 162, 90];
    const wave = 0.65 + 0.35 * Math.sin(i * 0.37);
    const offset = i * 4;
    data[offset] = Math.round(swatch[0] * wave);
    data[offset + 1] = Math.round(swatch[1] * wave);
    data[offset + 2] = Math.round(swatch[2] * wave);
    data[offset + 3] = 160 + (i % 96);
  }
  return data;
}

/** Minimal GLSL ShaderMaterial + 8,066-instance quad scene owned strictly by `ResourceScope`. */
export class SpikeScene implements ManagedScene {
  private material: THREE.ShaderMaterial | null = null;
  private renderTarget: THREE.WebGLRenderTarget | null = null;
  private mesh: THREE.InstancedMesh | null = null;
  private rtClearedOnce = false;

  mount(scope: ResourceScope, scene: THREE.Scene, camera: THREE.PerspectiveCamera): void {
    camera.position.set(0, 0, 14);
    camera.lookAt(0, 0, 0);

    const geometry = scope.createBufferGeometry();
    const half = 0.085;
    const positions = new Float32Array([
      -half, -half, 0,
      half, -half, 0,
      half, half, 0,
      -half, half, 0,
    ]);
    const uvs = new Float32Array([0, 0, 1, 0, 1, 1, 0, 1]);
    const indices = new Uint16Array([0, 1, 2, 0, 2, 3]);

    geometry.setAttribute("position", new THREE.BufferAttribute(positions, 3));
    geometry.setAttribute("uv", new THREE.BufferAttribute(uvs, 2));
    geometry.setIndex(new THREE.BufferAttribute(indices, 1));

    const seeds = new Float32Array(SPIKE_INSTANCE_COUNT);
    const stateUvs = new Float32Array(SPIKE_INSTANCE_COUNT * 2);
    const dummy = new THREE.Object3D();
    const goldenAngle = 2.399963229728653;

    const stateData = buildStateTextureData();
    const stateTex = scope.createDataTexture(
      stateData,
      STATE_TEX_WIDTH,
      STATE_TEX_HEIGHT,
      THREE.RGBAFormat,
      THREE.UnsignedByteType,
    );
    stateTex.magFilter = THREE.NearestFilter;
    stateTex.minFilter = THREE.NearestFilter;
    stateTex.needsUpdate = true;

    const material = scope.createShaderMaterial({
      vertexShader: VERTEX_SHADER,
      fragmentShader: FRAGMENT_SHADER,
      transparent: true,
      depthWrite: false,
      blending: THREE.AdditiveBlending,
      uniforms: {
        uTime: { value: 0 },
        uStateTex: { value: stateTex },
      },
    });
    this.material = material;

    // Exercise WebGLRenderTarget allocation + deterministic teardown inside ResourceScope.
    this.renderTarget = scope.createRenderTarget(64, 64);
    this.rtClearedOnce = false;

    const mesh = scope.own(new THREE.InstancedMesh(geometry, material, SPIKE_INSTANCE_COUNT));
    for (let i = 0; i < SPIKE_INSTANCE_COUNT; i += 1) {
      const t = i / SPIKE_INSTANCE_COUNT;
      const radius = 0.28 + Math.sqrt(t) * 6.8;
      const angle = i * goldenAngle;
      const x = Math.cos(angle) * radius * 1.45;
      const y = Math.sin(angle) * radius * 0.88;
      const z = (t - 0.5) * 1.8;
      dummy.position.set(x, y, z);
      dummy.scale.setScalar(0.65 + (i % 7) * 0.14);
      dummy.updateMatrix();
      mesh.setMatrixAt(i, dummy.matrix);

      seeds[i] = (i * 0.61803398875) % 1;
      const texIndex = i % (STATE_TEX_WIDTH * STATE_TEX_HEIGHT);
      const tx = texIndex % STATE_TEX_WIDTH;
      const ty = Math.floor(texIndex / STATE_TEX_WIDTH);
      stateUvs[i * 2] = (tx + 0.5) / STATE_TEX_WIDTH;
      stateUvs[i * 2 + 1] = (ty + 0.5) / STATE_TEX_HEIGHT;
    }

    geometry.setAttribute("aSeed", new THREE.InstancedBufferAttribute(seeds, 1));
    geometry.setAttribute("aStateUv", new THREE.InstancedBufferAttribute(stateUvs, 2));
    mesh.instanceMatrix.needsUpdate = true;

    this.mesh = mesh;
    scene.add(mesh);
  }

  update(_dtSeconds: number, elapsedSeconds: number): void {
    if (this.material !== null) {
      const uTime = this.material.uniforms["uTime"];
      if (uTime !== undefined) {
        uTime.value = elapsedSeconds;
      }
    }
    if (this.mesh !== null) {
      this.mesh.rotation.z = elapsedSeconds * 0.06;
    }
  }

  frame(
    renderer: THREE.WebGLRenderer,
    scene: THREE.Scene,
    camera: THREE.PerspectiveCamera,
  ): void {
    // Allocate the offscreen WebGLRenderTarget backing texture on GPU once per mount
    // so Spike S3 verifies render-target texture cleanup returns renderer.info.memory.textures === 0.
    if (!this.rtClearedOnce && this.renderTarget !== null) {
      const prevTarget = renderer.getRenderTarget();
      renderer.setRenderTarget(this.renderTarget);
      renderer.clear();
      renderer.setRenderTarget(prevTarget);
      this.rtClearedOnce = true;
    }
    renderer.render(scene, camera);
  }

  dispose(): void {
    this.material = null;
    this.renderTarget = null;
    this.mesh = null;
    this.rtClearedOnce = false;
  }
}

export interface SpikeHostHandle {
  getStats: () => SpikeRenderStats;
  controls: SpikeControls;
  dispose: () => void;
}

/** Attaches a persistent `WebGLHost` + `SpikeScene` and installs `window.__ttdRenderStats()`. */
export function mountSpikeHost(container: HTMLElement): SpikeHostHandle {
  const rect = container.getBoundingClientRect();
  const host = new WebGLHost(
    Math.max(1, Math.round(rect.width)),
    Math.max(1, Math.round(rect.height)),
  );
  host.attach(container);
  host.mountScene(new SpikeScene());
  host.startLoop();

  const getStats = (): SpikeRenderStats => ({
    ...host.stats(),
    instanceCount: SPIKE_INSTANCE_COUNT,
  });

  const controls: SpikeControls = {
    mount: () => {
      host.mountScene(new SpikeScene());
      return getStats();
    },
    unmount: () => {
      host.unmountScene();
      return getStats();
    },
    renderNow: () => {
      host.renderOnce(1 / 60);
      return getStats();
    },
    runCycles: (cycles: number) => {
      host.stopLoop();
      let peakGeometries = 0;
      let peakTextures = 0;
      let afterMount = getStats();
      let afterUnmount = getStats();

      for (let i = 0; i < cycles; i += 1) {
        host.mountScene(new SpikeScene());
        host.renderOnce(1 / 60);
        afterMount = getStats();
        peakGeometries = Math.max(peakGeometries, afterMount.geometries);
        peakTextures = Math.max(peakTextures, afterMount.textures);

        host.unmountScene();
        afterUnmount = getStats();
      }

      return {
        cyclesCompleted: cycles,
        afterMount,
        afterUnmount,
        peakGeometries,
        peakTextures,
      };
    },
  };

  window.__ttdRenderStats = getStats;
  window.__ttdSpikeControls = controls;

  return {
    getStats,
    controls,
    dispose: () => {
      delete window.__ttdRenderStats;
      delete window.__ttdSpikeControls;
      host.dispose();
    },
  };
}
