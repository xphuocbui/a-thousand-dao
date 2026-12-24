/**
 * Shared GLSL vertex shaders and contract for all 17 ported Fight P4a WebGL shaders.
 *
 * Godot CanvasItem uses top-left UV (y=0 top, y=1 bottom), while Three.js PlaneGeometry
 * uses bottom-left UV (y=0 bottom, y=1 top). `FIGHT_QUAD_VERT` flips Y once so every
 * ported fragment shader preserves exact Godot orientation without per-shader coordinate churn.
 */

/** Shared descriptor for one ported fight GLSL shader program. */
export interface FightShaderDef {
  readonly name: string;
  readonly vertexShader: string;
  readonly fragmentShader: string;
  readonly additive: boolean;
  readonly transparent: boolean;
}

/** Standard quad vertex shader matching Godot CanvasItem UV orientation (`y=0` top). */
export const FIGHT_QUAD_VERT = /* glsl */ `
  varying vec2 vUv;
  void main() {
    vUv = vec2(uv.x, 1.0 - uv.y);
    gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
  }
`;

/** Instanced quad vertex shader for pooled props, chains, sparks, and motes. */
export const FIGHT_INSTANCED_VERT = /* glsl */ `
  attribute vec4 aColor;
  attribute float aPhase;
  attribute float aUseTex;
  varying vec2 vUv;
  varying vec4 vColor;
  varying float vPhase;
  varying float vUseTex;
  void main() {
    vUv = vec2(uv.x, 1.0 - uv.y);
    vColor = aColor;
    vPhase = aPhase;
    vUseTex = aUseTex;
    gl_Position = projectionMatrix * modelViewMatrix * instanceMatrix * vec4(position, 1.0);
  }
`;

/** Soft radial particle / textured prop quad shader for pooled `InstancedMesh` layers. */
export const FIGHT_INSTANCED_PARTICLE_FRAG = /* glsl */ `
  uniform sampler2D uTexture;
  uniform float uHasTexture;
  uniform float uTime;
  varying vec2 vUv;
  varying vec4 vColor;
  varying float vPhase;
  varying float vUseTex;

  void main() {
    vec2 centered = (vUv - vec2(0.5)) * 2.0;
    float r = length(centered);
    float edge = 1.0 - smoothstep(0.68, 0.99, r);
    vec4 tex = texture2D(uTexture, vec2(vUv.x, 1.0 - vUv.y));
    float texMix = clamp(uHasTexture * vUseTex, 0.0, 1.0);
    float pulse = 0.85 + 0.15 * sin(uTime * 3.1 + vPhase * 6.2831853);
    vec3 orbCol = mix(vColor.rgb, vec3(1.0, 0.96, 0.86), pow(max(1.0 - r, 0.0), 2.4) * 0.55);
    float orbA = pow(max(1.0 - r, 0.0), 1.65) * edge;
    vec3 col = mix(orbCol, tex.rgb * vColor.rgb * 1.18, texMix) * pulse;
    float alpha = mix(orbA, tex.a * edge, texMix) * vColor.a;
    if (alpha < 0.005) discard;
    gl_FragColor = vec4(col, alpha);
  }
`;
