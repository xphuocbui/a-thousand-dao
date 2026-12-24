/**
 * Marker layer group for the 705-province map:
 * - Suppresses cluttered province/place dots (v1 `01_map.png` has neither)
 * - Keeps living traveler cluster rings (visible only when Travelers filter is active)
 * - Replaces the flat green beacon disc with v1 `map_bubble.gd` screen-constant
 *   38 px circular-cropped player portrait medallion (ink + brass + cinnabar double bezel
 *   + brass pointer triangle) and 32 px `bubble_abode.png` medallion rendered ON TOP of seat art.
 *
 * Every GPU buffer/material/texture/mesh is strictly registered on `ResourceScope`.
 */

import * as THREE from "three";
import type { MapPlacePin, MapProvinceCell, MapTravelerCluster } from "@ttd/bridge-types";
import type { ResourceScope } from "../resource_scope.js";
import { loadImageElement, type MapStaticData } from "./map_assets.js";
import { MAP_WORLD_SCALE, tileToWorld } from "./map_camera.js";
import { createMarkerQuadGeometry } from "./map_geometry.js";
import type { MapLensId } from "./map_palettes.js";
import { MARKER_FRAG, MARKER_VERT } from "./map_shaders.js";

const MAX_TRAVELER_INSTANCES = 512;
const ABODE_ICON_URL = "/assets/icons/ui/bubble_abode.png";
const PLAYER_MEDALLION_PX = 38;
const ABODE_MEDALLION_PX = 32;
const MEDALLION_CANVAS_PX = 128;

const BUBBLE_VERT = /* glsl */ `
  uniform float uPxPerTile;
  uniform float uWorldScale;
  uniform float uSizePx;
  uniform vec2 uOffsetPx;
  varying vec2 vUv;
  void main() {
    vUv = uv;
    float s = (uSizePx / max(uPxPerTile, 0.25)) * uWorldScale;
    vec2 o = (uOffsetPx / max(uPxPerTile, 0.25)) * uWorldScale;
    vec3 p = vec3(position.x * s + o.x, position.y * s + o.y, 0.0);
    gl_Position = projectionMatrix * modelViewMatrix * vec4(p, 1.0);
  }
`;

const BUBBLE_FRAG = /* glsl */ `
  uniform sampler2D uTex;
  varying vec2 vUv;
  void main() {
    vec4 tex = texture2D(uTex, vUv);
    if (tex.a <= 0.02) discard;
    gl_FragColor = tex;
    #include <colorspace_fragment>
  }
`;

function drawMedallionCanvas(
  kind: "player" | "abode",
  img: HTMLImageElement | null,
): HTMLCanvasElement {
  const c = document.createElement("canvas");
  c.width = MEDALLION_CANVAS_PX;
  c.height = MEDALLION_CANVAS_PX;
  const ctx = c.getContext("2d");
  if (ctx === null) return c;
  const half = MEDALLION_CANVAS_PX * 0.5;
  const r = half - 14;

  // Drop shadow matching map_bubble.gd.
  ctx.fillStyle = "rgba(13, 8, 5, 0.55)";
  ctx.beginPath();
  ctx.arc(half, half + 4, r + 3, 0, Math.PI * 2);
  ctx.fill();

  // Crisp downward brass pointer triangle toward the place anchor.
  ctx.fillStyle = "rgb(22, 13, 8)";
  ctx.beginPath();
  ctx.moveTo(half, half + r + 11);
  ctx.lineTo(half - 13, half + r - 5);
  ctx.lineTo(half + 13, half + r - 5);
  ctx.closePath();
  ctx.fill();
  ctx.fillStyle = "rgb(201, 162, 90)";
  ctx.beginPath();
  ctx.moveTo(half, half + r + 7);
  ctx.lineTo(half - 9, half + r - 6);
  ctx.lineTo(half + 9, half + r - 6);
  ctx.closePath();
  ctx.fill();

  // Outer ink rim & brass bezel.
  ctx.fillStyle = "rgb(22, 13, 8)";
  ctx.beginPath();
  ctx.arc(half, half, r, 0, Math.PI * 2);
  ctx.fill();
  ctx.fillStyle = "rgb(201, 162, 90)";
  ctx.beginPath();
  ctx.arc(half, half, r - 3.5, 0, Math.PI * 2);
  ctx.fill();

  if (kind === "player") {
    // Crimson + gilded brass double bezel around circular-cropped portrait.
    ctx.fillStyle = "rgb(132, 25, 27)";
    ctx.beginPath();
    ctx.arc(half, half, r - 8.5, 0, Math.PI * 2);
    ctx.fill();
    ctx.fillStyle = "rgb(226, 194, 117)";
    ctx.beginPath();
    ctx.arc(half, half, r - 13.5, 0, Math.PI * 2);
    ctx.fill();
    const innerR = r - 17;
    ctx.fillStyle = "rgb(42, 26, 18)";
    ctx.beginPath();
    ctx.arc(half, half, innerR, 0, Math.PI * 2);
    ctx.fill();

    ctx.save();
    ctx.beginPath();
    ctx.arc(half, half, innerR - 0.5, 0, Math.PI * 2);
    ctx.clip();
    if (img !== null && img.naturalWidth > 0 && img.naturalHeight > 0) {
      const side = Math.min(img.naturalWidth, img.naturalHeight);
      const sx = (img.naturalWidth - side) * 0.5;
      const sy = (img.naturalHeight - side) * 0.22;
      ctx.drawImage(img, sx, sy, side, side, half - innerR, half - innerR, innerR * 2, innerR * 2);
    } else {
      ctx.fillStyle = "rgb(232, 217, 181)";
      ctx.beginPath();
      ctx.arc(half, half - 10, 14, 0, Math.PI * 2);
      ctx.fill();
      ctx.fillRect(half - 20, half + 7, 40, 22);
    }
    ctx.restore();
    return c;
  }

  // Abode medallion: dark rosewood backing + painted bubble_abode.png.
  const innerR = r - 8;
  ctx.fillStyle = "rgb(42, 26, 18)";
  ctx.beginPath();
  ctx.arc(half, half, innerR, 0, Math.PI * 2);
  ctx.fill();
  ctx.save();
  ctx.beginPath();
  ctx.arc(half, half, innerR, 0, Math.PI * 2);
  ctx.clip();
  if (img !== null && img.naturalWidth > 0) {
    ctx.drawImage(img, half - innerR, half - innerR, innerR * 2, innerR * 2);
  }
  ctx.restore();
  return c;
}

interface BubbleQuad {
  readonly mesh: THREE.Mesh;
  readonly mat: THREE.ShaderMaterial;
  readonly tex: THREE.Texture;
}

function makeBubbleQuad(
  scope: ResourceScope,
  scene: THREE.Scene,
  geom: THREE.BufferGeometry,
  sizePx: number,
  offsetPx: readonly [number, number],
  z: number,
  canvas: HTMLCanvasElement,
): BubbleQuad {
  const tex = scope.createTexture();
  tex.image = canvas;
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.minFilter = THREE.LinearFilter;
  tex.magFilter = THREE.LinearFilter;
  tex.needsUpdate = true;

  const mat = scope.createShaderMaterial({
    vertexShader: BUBBLE_VERT,
    fragmentShader: BUBBLE_FRAG,
    transparent: true,
    depthWrite: false,
    uniforms: {
      uTex: { value: tex },
      uPxPerTile: { value: 1.55 },
      uWorldScale: { value: MAP_WORLD_SCALE },
      uSizePx: { value: sizePx },
      uOffsetPx: { value: new THREE.Vector2(offsetPx[0], offsetPx[1]) },
    },
  });
  const mesh = new THREE.Mesh(geom, mat);
  mesh.position.z = z;
  mesh.renderOrder = 10;
  mesh.frustumCulled = false;
  mesh.visible = false;
  scene.add(mesh);
  return { mesh, mat, tex };
}

/** Owns traveler cluster rings and screen-constant player/abode medallions inside `MapScene`. */
export class MapMarkerLayers {
  private readonly dummy = new THREE.Object3D();
  private readonly travelerMesh: THREE.InstancedMesh;
  private readonly travelerMat: THREE.ShaderMaterial;
  private readonly travelerColors: Float32Array;
  private readonly travelerScales: Float32Array;
  private readonly playerBubble: BubbleQuad;
  private readonly abodeBubble: BubbleQuad;
  private loadedPortraitUrl: string | null = null;
  private abodeIconLoaded = false;
  private disposed = false;

  constructor(scope: ResourceScope, scene: THREE.Scene, reducedMotion: boolean) {
    scope.onDispose(() => { this.disposed = true; });

    const built = createMarkerQuadGeometry(scope, 0.15, MAX_TRAVELER_INSTANCES);
    this.travelerMat = scope.createShaderMaterial({
      vertexShader: MARKER_VERT,
      fragmentShader: MARKER_FRAG,
      transparent: true,
      depthWrite: false,
      uniforms: {
        uTime: { value: 0 },
        uReducedMotion: { value: reducedMotion ? 1 : 0 },
        uPulseAmp: { value: 0.10 },
        uOpacity: { value: 0.90 },
        uRingOnly: { value: 1 },
      },
    });
    this.travelerMesh = scope.own(new THREE.InstancedMesh(built.geometry, this.travelerMat, MAX_TRAVELER_INSTANCES));
    this.travelerMesh.count = 0;
    this.travelerMesh.position.z = 0.08;
    scene.add(this.travelerMesh);
    this.travelerColors = built.colors;
    this.travelerScales = built.scales;

    const unitQuad = scope.createBufferGeometry();
    unitQuad.setAttribute(
      "position",
      new THREE.BufferAttribute(new Float32Array([-0.5, -0.5, 0, 0.5, -0.5, 0, 0.5, 0.5, 0, -0.5, 0.5, 0]), 3),
    );
    unitQuad.setAttribute("uv", new THREE.BufferAttribute(new Float32Array([0, 0, 1, 0, 1, 1, 0, 1]), 2));
    unitQuad.setIndex(new THREE.BufferAttribute(new Uint16Array([0, 1, 2, 0, 2, 3]), 1));

    // Player sits slightly up-left (38px), abode slightly up-right (32px), clearly ON TOP of seat art.
    this.playerBubble = makeBubbleQuad(
      scope, scene, unitQuad, PLAYER_MEDALLION_PX, [-22, 22], 0.16, drawMedallionCanvas("player", null),
    );
    this.abodeBubble = makeBubbleQuad(
      scope, scene, unitQuad, ABODE_MEDALLION_PX, [22, 18], 0.15, drawMedallionCanvas("abode", null),
    );

    void loadImageElement(ABODE_ICON_URL).then((img) => {
      if (this.disposed || img === null) return;
      this.abodeIconLoaded = true;
      this.abodeBubble.tex.image = drawMedallionCanvas("abode", img);
      this.abodeBubble.tex.needsUpdate = true;
    });
  }

  setTravelersVisible(visible: boolean): void {
    this.travelerMesh.visible = visible;
  }

  /** Keeps player & abode medallions constant screen size (38 px / 32 px) at every zoom. */
  setZoomOpacity(pxPerTile: number): void {
    const pPx = this.playerBubble.mat.uniforms["uPxPerTile"];
    const aPx = this.abodeBubble.mat.uniforms["uPxPerTile"];
    if (pPx !== undefined) pPx.value = pxPerTile;
    if (aPx !== undefined) aPx.value = pxPerTile;
  }

  setTime(animTime: number): void {
    const ut = this.travelerMat.uniforms["uTime"];
    if (ut !== undefined) ut.value = animTime;
    if (this.playerBubble.mesh.visible && this.loadedPortraitUrl === null) {
      this.trySyncPlayerPortrait();
    }
  }

  setReducedMotion(flag: boolean): void {
    const rm = this.travelerMat.uniforms["uReducedMotion"];
    if (rm !== undefined) rm.value = flag ? 1 : 0;
    if (flag) {
      const ut = this.travelerMat.uniforms["uTime"];
      if (ut !== undefined) ut.value = 0;
    }
  }

  /** Province dots intentionally suppressed for v1 `01_map.png` parity. */
  updateProvinces(_data: MapStaticData, _liveProvs: readonly MapProvinceCell[], _lens: MapLensId, _colorblind: boolean): void {}

  /** Place dots intentionally suppressed for v1 `01_map.png` parity. */
  updatePlaces(_places: readonly MapPlacePin[]): void {}

  updateTravelers(travelers: readonly MapTravelerCluster[]): void {
    const count = Math.min(travelers.length, MAX_TRAVELER_INSTANCES);
    for (let i = 0; i < count; i += 1) {
      const tr = travelers[i];
      if (tr === undefined) continue;
      const [wx, wy] = tileToWorld(tr.tile[0] + 0.5, tr.tile[1] + 0.5);
      this.dummy.position.set(wx, wy, 0);
      this.dummy.scale.setScalar(1);
      this.dummy.updateMatrix();
      this.travelerMesh.setMatrixAt(i, this.dummy.matrix);
      if (tr.has_watched) {
        this.travelerColors[i * 3] = 0.91;
        this.travelerColors[i * 3 + 1] = 0.54;
        this.travelerColors[i * 3 + 2] = 0.47;
        this.travelerScales[i] = 1.45;
      } else {
        this.travelerColors[i * 3] = 0.66;
        this.travelerColors[i * 3 + 1] = 0.82;
        this.travelerColors[i * 3 + 2] = 1.0;
        this.travelerScales[i] = 0.9 + Math.min(0.6, Math.log2(tr.count + 1) * 0.2);
      }
    }
    this.travelerMesh.count = count;
    this.travelerMesh.instanceMatrix.needsUpdate = true;
    const cAttr = this.travelerMesh.geometry.getAttribute("aColor");
    const sAttr = this.travelerMesh.geometry.getAttribute("aScale");
    if (cAttr instanceof THREE.BufferAttribute) cAttr.needsUpdate = true;
    if (sAttr instanceof THREE.BufferAttribute) sAttr.needsUpdate = true;
  }

  updateBeacons(
    playerTile: readonly [number, number] | null,
    abodeTile: readonly [number, number] | null,
  ): void {
    if (playerTile !== null) {
      const [wx, wy] = tileToWorld(playerTile[0] + 0.5, playerTile[1] + 0.5);
      this.playerBubble.mesh.position.set(wx, wy, 0.16);
      this.playerBubble.mesh.visible = true;
      this.trySyncPlayerPortrait();
    } else {
      this.playerBubble.mesh.visible = false;
    }

    if (abodeTile !== null) {
      const [wx, wy] = tileToWorld(abodeTile[0] + 0.5, abodeTile[1] + 0.5);
      const sameTile = playerTile !== null && playerTile[0] === abodeTile[0] && playerTile[1] === abodeTile[1];
      const off = this.abodeBubble.mat.uniforms["uOffsetPx"];
      if (off !== undefined && off.value instanceof THREE.Vector2) {
        off.value.set(sameTile ? 22 : 0, sameTile ? 18 : 20);
      }
      this.abodeBubble.mesh.position.set(wx, wy, 0.15);
      this.abodeBubble.mesh.visible = true;
    } else {
      this.abodeBubble.mesh.visible = false;
    }
    void this.abodeIconLoaded;
  }

  private trySyncPlayerPortrait(): void {
    if (typeof document === "undefined") return;
    const dockImg = document.querySelector('[data-testid="player-portrait-dock"] img');
    if (!(dockImg instanceof HTMLImageElement)) return;
    const src = dockImg.getAttribute("src") ?? "";
    if (!src.includes("/assets/portraits/") || src === this.loadedPortraitUrl) return;
    this.loadedPortraitUrl = src;
    void loadImageElement(src).then((img) => {
      if (this.disposed || img === null || this.loadedPortraitUrl !== src) return;
      this.playerBubble.tex.image = drawMedallionCanvas("player", img);
      this.playerBubble.tex.needsUpdate = true;
    });
  }
}
