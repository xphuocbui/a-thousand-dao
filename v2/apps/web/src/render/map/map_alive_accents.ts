/**
 * Pooled living-map accent layers ported from v1 `alive_layer.gd` (`RC07-P2-04`, `RC607-P3-02`, `RC607-P3-03`):
 * - Settlement chimney smoke puffs (`assets/data/ui_hud.json` `greybox.alive.smoke` + `place_symbols.px`)
 * - Transient concentric sumi-e ink + golden-jade ripples on player travel arrival and season settle
 * - Screen-constant world-state landmark rings for active/completed Great Projects (`WorldRingKind = "great_project"`)
 *
 * Strictly zero React imports, zero raw `#hex`, zero `!` assertions; every GPU resource is owned by
 * `ResourceScope`.
 */

import * as THREE from "three";
import type { MapPlacePin } from "@ttd/bridge-types";
import type { ResourceScope } from "../resource_scope.js";
import { fetchWithTimeout } from "./map_binary_data.js";
import { MAP_WORLD_SCALE, tileToWorld } from "./map_camera.js";
import { createUnitQuadGeometry } from "./map_geometry.js";
import { MAP_RENDER_ORDER } from "./map_layers.js";
import { hasVisibleProject } from "./map_palettes.js";

const UI_HUD_CONFIG_URL = "/assets/data/ui_hud.json";
const MAX_SMOKE_SOURCES = 96;
const MAX_PUFFS_PER_SOURCE = 7;
const MAX_SMOKE_PUFFS = MAX_SMOKE_SOURCES * MAX_PUFFS_PER_SOURCE;

const RIPPLE_CAPACITY = 8;
const RIPPLE_TRAVEL_DUR_S = 0.85;
const RIPPLE_SEASON_DUR_S = 0.92;

const MAX_WORLD_RINGS = 32;
/** Matches `map_place_marks.ts:204` (`projectReveal = 6.6`) so hollow gold rings never float over blank fit-zoom land (`W21-04-07`). */
export const WORLD_RING_MIN_PX_PER_TILE = 6.6;

/** True only when Great Project landmark icons are revealed (`pxPerTile >= 6.6`) and at least one ring exists. */
export function shouldShowWorldRings(pxPerTile: number, ringCount: number): boolean {
  return ringCount > 0 && pxPerTile >= WORLD_RING_MIN_PX_PER_TILE;
}

export interface SmokeAccentConfig {
  readonly kinds: ReadonlySet<string>;
  readonly puffs: number;
  readonly periodS: number;
  readonly rise: number;
  readonly size: number;
  readonly drift: number;
  readonly alpha: number;
  readonly fromPx: number;
  readonly fullPx: number;
  readonly symbolPx: Readonly<Record<string, number>>;
}

/** Exact fallback defaults mirroring `assets/data/ui_hud.json` (`greybox.alive.smoke` & `place_symbols.px`, `RC607-P3-02`). */
export const DEFAULT_SMOKE_CONFIG: SmokeAccentConfig = {
  kinds: new Set(["city", "town", "sect_hall", "village", "great_seat", "minor_seat"]),
  puffs: 7,
  periodS: 6.0,
  rise: 0.8,
  size: 0.13,
  drift: 0.4,
  alpha: 0.55,
  fromPx: 14.0,
  fullPx: 18.0,
  symbolPx: {
    great_seat: 74,
    minor_seat: 58,
    city: 64,
    town: 46,
    sect_hall: 50,
    village: 32,
  },
};

let cachedSmokeConfigPromise: Promise<SmokeAccentConfig> | null = null;

function parseSmokeConfigFromUiHud(raw: unknown): SmokeAccentConfig {
  if (typeof raw !== "object" || raw === null) return DEFAULT_SMOKE_CONFIG;
  const gb = (raw as { readonly greybox?: Record<string, unknown> }).greybox;
  if (typeof gb !== "object" || gb === null) return DEFAULT_SMOKE_CONFIG;
  const alive = gb["alive"] as { readonly smoke?: Record<string, unknown> } | undefined;
  const smoke = alive?.smoke;
  const placeSymbols = gb["place_symbols"] as { readonly px?: Record<string, unknown> } | undefined;
  const rawKinds = Array.isArray(smoke?.["kinds"])
    ? smoke["kinds"].filter((k): k is string => typeof k === "string" && k !== "market")
    : Array.from(DEFAULT_SMOKE_CONFIG.kinds);
  const num = (val: unknown, fb: number): number =>
    typeof val === "number" && Number.isFinite(val) && val > 0 ? val : fb;
  const fromPx = num(smoke?.["from_px"], DEFAULT_SMOKE_CONFIG.fromPx);
  const symbolPx: Record<string, number> = { ...DEFAULT_SMOKE_CONFIG.symbolPx };
  if (typeof placeSymbols?.px === "object" && placeSymbols.px !== null) {
    for (const [k, v] of Object.entries(placeSymbols.px)) {
      if (typeof v === "number" && Number.isFinite(v) && v > 0) symbolPx[k] = v;
    }
  }
  return {
    kinds: new Set(rawKinds),
    puffs: Math.max(1, Math.min(MAX_PUFFS_PER_SOURCE, Math.round(num(smoke?.["puffs"], DEFAULT_SMOKE_CONFIG.puffs)))),
    periodS: num(smoke?.["period_s"], DEFAULT_SMOKE_CONFIG.periodS),
    rise: num(smoke?.["rise"], DEFAULT_SMOKE_CONFIG.rise),
    size: num(smoke?.["size"], DEFAULT_SMOKE_CONFIG.size),
    drift: num(smoke?.["drift"], DEFAULT_SMOKE_CONFIG.drift),
    alpha: Math.min(1, num(smoke?.["alpha"], DEFAULT_SMOKE_CONFIG.alpha)),
    fromPx,
    fullPx: fromPx + 4.0,
    symbolPx,
  };
}

function loadSmokeConfig(): Promise<SmokeAccentConfig> {
  if (typeof fetch !== "function") return Promise.resolve(DEFAULT_SMOKE_CONFIG);
  cachedSmokeConfigPromise ??= fetchWithTimeout(UI_HUD_CONFIG_URL)
    .then(async (res) => {
      if (!res.ok) {
        cachedSmokeConfigPromise = null;
        return DEFAULT_SMOKE_CONFIG;
      }
      return parseSmokeConfigFromUiHud(await res.json());
    })
    .catch(() => {
      cachedSmokeConfigPromise = null;
      return DEFAULT_SMOKE_CONFIG;
    });
  return cachedSmokeConfigPromise;
}

function smokeTierRank(kind: string): number {
  switch (kind) {
    case "great_seat": return 0;
    case "city": return 1;
    case "minor_seat": return 2;
    case "sect_hall": return 3;
    case "town": return 4;
    case "village": return 5;
    default: return 6;
  }
}

export const SMOKE_VERT = /* glsl */ `
  attribute vec4 aMeta; // x=phase, y=puffIdx, z=sidePx, w=anchorOffsetY
  uniform float uTime;
  uniform float uReducedMotion;
  uniform float uPxPerTile;
  uniform float uWorldScale;
  uniform float uPeriodS;
  uniform float uPuffCount;
  uniform float uRise;
  uniform float uSize;
  uniform float uDrift;
  varying vec2 vUv;
  varying float vFade;
  void main() {
    vUv = uv;
    float t = uReducedMotion > 0.5 ? 0.25 : uTime / max(uPeriodS, 0.5);
    float f = fract(t + aMeta.y / max(uPuffCount, 1.0) + aMeta.x);
    float side = aMeta.z;
    float driftX = side * uDrift * f * f + sin(f * 6.0 + aMeta.x * 10.0) * side * 0.03;
    float riseY = side * (uRise * f + aMeta.w);
    float radiusPx = side * uSize * (0.35 + 0.65 * f);
    float pxToWorld = uWorldScale / max(uPxPerTile, 0.25);
    vec2 local = position.xy * (radiusPx * 2.2) + vec2(driftX, riseY);
    vFade = sin(f * 3.14159265) * (1.0 - f * 0.4);
    gl_Position = projectionMatrix * modelViewMatrix * instanceMatrix * vec4(local * pxToWorld, 0.0, 1.0);
  }
`;

export const SMOKE_FRAG = /* glsl */ `
  uniform float uOpacity;
  varying vec2 vUv;
  varying float vFade;
  void main() {
    float d = length(vUv - 0.5) * 2.0;
    if (d > 1.0 || uOpacity <= 0.004) discard;
    float fill = 1.0 - smoothstep(0.58, 0.92, d);
    float rim = (smoothstep(0.64, 0.84, d) - smoothstep(0.84, 1.0, d)) * 0.22;
    vec3 col = mix(vec3(0.922, 0.906, 0.871), vec3(0.420, 0.384, 0.345), rim);
    float a = max(fill, rim) * vFade * uOpacity;
    if (a <= 0.004) discard;
    gl_FragColor = vec4(col, clamp(a, 0.0, 0.55));
  }
`;

export const RING_VERT = /* glsl */ `
  attribute vec4 aRing; // x=phase, y=periodS, z=intensity, w=kind(0=great_project,3=ripple)
  attribute vec3 aColor;
  uniform float uPxPerTile;
  uniform float uWorldScale;
  varying vec2 vUv;
  varying vec4 vRing;
  varying vec3 vColor;
  void main() {
    vUv = uv;
    vRing = aRing;
    vColor = aColor;
    float baseR = clamp(uPxPerTile * 2.2, 14.0, 34.0);
    float sizePx = aRing.w > 2.5 ? 160.0 : baseR * 3.4 * max(aRing.z, 0.5);
    float pxToWorld = uWorldScale / max(uPxPerTile, 0.25);
    gl_Position = projectionMatrix * modelViewMatrix * instanceMatrix * vec4(position.xy * sizePx * pxToWorld, 0.0, 1.0);
  }
`;

export const RING_FRAG = /* glsl */ `
  uniform float uTime;
  uniform float uReducedMotion;
  varying vec2 vUv;
  varying vec4 vRing;
  varying vec3 vColor;
  void main() {
    float r = length(vUv - 0.5) * 2.0;
    float aa = max(fwidth(r), 0.015);
    if (r > 1.0) discard;
    float a = 0.0;
    vec3 col = vColor;
    if (vRing.w > 2.5) {
      // GPU-driven transient arrival/season ripple: aRing.x = startTime, aRing.y = duration, aRing.z = 1 for season.
      float rawT = (uTime - vRing.x) / max(vRing.y, 0.05);
      if (rawT < 0.0 || rawT >= 1.0) discard;
      float t = clamp(rawT, 0.0, 1.0);
      float isSeason = step(0.5, vRing.z);
      float e1 = 1.0 - pow(max(1.0 - t, 1e-6), 3.0);
      float r1 = mix(mix(0.11, 0.16, isSeason), mix(0.68, 0.92, isSeason), e1);
      float ring1 = 1.0 - smoothstep(0.0, aa * 2.4, abs(r - r1));
      float a1 = ring1 * (1.0 - t) * (1.0 - t) * mix(0.60, 0.54, isSeason);
      float t2 = clamp((t - 0.12) / 0.88, 0.0, 1.0);
      float e2 = 1.0 - pow(max(1.0 - t2, 1e-6), 2.8);
      float r2 = mix(mix(0.08, 0.12, isSeason), mix(0.57, 0.77, isSeason), e2);
      float ring2 = 1.0 - smoothstep(0.0, aa * 2.0, abs(r - r2));
      float a2 = t2 > 0.0 ? ring2 * sin(t2 * 3.14159265) * (1.0 - t2 * 0.45) * 0.74 : 0.0;
      a = max(a1, a2);
      col = a2 >= a1 ? vColor : vec3(0.14, 0.10, 0.07);
    } else if (uReducedMotion > 0.5) {
      float ringA = (1.0 - smoothstep(0.0, aa * 2.2, abs(r - 0.58))) * 0.74;
      float ringB = (1.0 - smoothstep(0.0, aa * 1.6, abs(r - 0.42))) * 0.42;
      a = max(ringA, ringB);
    } else {
      for (int w = 0; w < 2; w++) {
        float f = fract(uTime / max(vRing.y, 0.5) + vRing.x + float(w) * 0.5);
        float e = 1.0 - pow(max(1.0 - f, 1e-6), 2.2);
        float rr = mix(0.32, 0.88, e);
        float wa = sin(f * 3.14159265) * (1.0 - f * 0.35) * 0.65;
        a = max(a, (1.0 - smoothstep(0.0, aa * 2.2, abs(r - rr))) * wa);
      }
    }
    if (a <= 0.01) discard;
    gl_FragColor = vec4(col, clamp(a, 0.0, 0.85));
  }
`;

export type WorldRingKind = "great_project";

interface RippleSlot {
  active: boolean;
  tileX: number;
  tileY: number;
  startTime: number;
  duration: number;
  isSeason: boolean;
}

/** Owns pooled chimney smoke, travel/season ripples, and world-state landmark rings. */
export class MapAliveAccents {
  private readonly dummy = new THREE.Object3D();
  private readonly smokeMesh: THREE.InstancedMesh;
  private readonly smokeMat: THREE.ShaderMaterial;
  private readonly smokeMeta = new THREE.InstancedBufferAttribute(new Float32Array(MAX_SMOKE_PUFFS * 4), 4);
  private readonly ringMesh: THREE.InstancedMesh;
  private readonly ringMat: THREE.ShaderMaterial;
  private readonly ringData = new THREE.InstancedBufferAttribute(new Float32Array(MAX_WORLD_RINGS * 4), 4);
  private readonly ringCols = new THREE.InstancedBufferAttribute(new Float32Array(MAX_WORLD_RINGS * 3), 3);
  private readonly rippleMesh: THREE.InstancedMesh;
  private readonly rippleMat: THREE.ShaderMaterial;
  private readonly rippleData = new THREE.InstancedBufferAttribute(new Float32Array(RIPPLE_CAPACITY * 4), 4);
  private readonly rippleCols = new THREE.InstancedBufferAttribute(new Float32Array(RIPPLE_CAPACITY * 3), 3);
  private readonly ripples: RippleSlot[] = Array.from({ length: RIPPLE_CAPACITY }, () => ({
    active: false, tileX: 0, tileY: 0, startTime: 0, duration: RIPPLE_TRAVEL_DUR_S, isSeason: false,
  }));
  private rippleCursor = 0;
  private ripplesDirty = false;
  private readonly onAssetReady: (() => void) | undefined;
  private smokeConfig: SmokeAccentConfig = DEFAULT_SMOKE_CONFIG;
  private lastPlaces: readonly MapPlacePin[] = [];
  private reducedMotion = false;
  private disposed = false;
  private lastTime = 0;
  private lastPlayerTile: readonly [number, number] | null = null;
  private lastSeason: number | null = null;

  constructor(scope: ResourceScope, scene: THREE.Scene, onAssetReady?: () => void) {
    this.onAssetReady = onAssetReady;
    scope.onDispose(() => { this.disposed = true; });
    const flat = { transparent: true, depthTest: false, depthWrite: false } as const;
    const smokeGeom = createUnitQuadGeometry(scope);
    smokeGeom.setAttribute("aMeta", this.smokeMeta);
    this.smokeMat = scope.createShaderMaterial({
      ...flat, vertexShader: SMOKE_VERT, fragmentShader: SMOKE_FRAG,
      uniforms: {
        uTime: { value: 0 },
        uReducedMotion: { value: 0 },
        uPxPerTile: { value: 1.55 },
        uWorldScale: { value: MAP_WORLD_SCALE },
        uOpacity: { value: 0 },
        uPeriodS: { value: this.smokeConfig.periodS },
        uPuffCount: { value: this.smokeConfig.puffs },
        uRise: { value: this.smokeConfig.rise },
        uSize: { value: this.smokeConfig.size },
        uDrift: { value: this.smokeConfig.drift },
      },
    });
    this.smokeMesh = scope.own(new THREE.InstancedMesh(smokeGeom, this.smokeMat, MAX_SMOKE_PUFFS));
    this.smokeMesh.count = 0;
    this.smokeMesh.frustumCulled = false;
    this.smokeMesh.renderOrder = MAP_RENDER_ORDER.symbols + 0.5;
    scene.add(this.smokeMesh);
    void loadSmokeConfig().then((cfg) => {
      if (this.disposed) return;
      this.smokeConfig = cfg;
      this.setUniform(this.smokeMat, "uPeriodS", cfg.periodS);
      this.setUniform(this.smokeMat, "uPuffCount", cfg.puffs);
      this.setUniform(this.smokeMat, "uRise", cfg.rise);
      this.setUniform(this.smokeMat, "uSize", cfg.size);
      this.setUniform(this.smokeMat, "uDrift", cfg.drift);
      if (this.lastPlaces.length > 0) this.rebuildSmokeInstances(this.lastPlaces);
      this.onAssetReady?.();
    });

    const ringGeom = createUnitQuadGeometry(scope);
    ringGeom.setAttribute("aRing", this.ringData);
    ringGeom.setAttribute("aColor", this.ringCols);
    this.ringMat = scope.createShaderMaterial({
      ...flat, vertexShader: RING_VERT, fragmentShader: RING_FRAG,
      uniforms: { uTime: { value: 0 }, uReducedMotion: { value: 0 }, uPxPerTile: { value: 1.55 }, uWorldScale: { value: MAP_WORLD_SCALE } },
    });
    this.ringMesh = scope.own(new THREE.InstancedMesh(ringGeom, this.ringMat, MAX_WORLD_RINGS));
    this.ringMesh.count = 0;
    this.ringMesh.frustumCulled = false;
    this.ringMesh.renderOrder = MAP_RENDER_ORDER.diamonds + 0.5;
    scene.add(this.ringMesh);

    const rippleGeom = createUnitQuadGeometry(scope);
    rippleGeom.setAttribute("aRing", this.rippleData);
    rippleGeom.setAttribute("aColor", this.rippleCols);
    this.rippleMat = this.ringMat;
    this.rippleData.setUsage(THREE.DynamicDrawUsage);
    this.rippleMesh = scope.own(new THREE.InstancedMesh(rippleGeom, this.rippleMat, RIPPLE_CAPACITY));
    this.rippleMesh.count = 0;
    this.rippleMesh.frustumCulled = false;
    this.rippleMesh.renderOrder = MAP_RENDER_ORDER.symbols + 0.6;
    scene.add(this.rippleMesh);
  }

  setReducedMotion(flag: boolean): void {
    this.reducedMotion = flag;
    this.setUniform(this.smokeMat, "uReducedMotion", flag ? 1 : 0);
    this.setUniform(this.ringMat, "uReducedMotion", flag ? 1 : 0);
    if (flag) {
      this.lastTime = 0;
      for (const r of this.ripples) r.active = false;
      this.rippleMesh.count = 0;
      this.rippleMesh.visible = false;
    }
  }

  /** Clears cached player tile, season, and active ripples on New Game / world reset (`RC7A-P3-08`). */
  resetWorldEffects(): void {
    this.lastPlayerTile = null;
    this.lastSeason = null;
    for (const r of this.ripples) r.active = false;
    this.rippleMesh.count = 0;
    this.rippleMesh.visible = false;
  }

  /** True while at least one arrival/season ripple is animating (used by idle throttling). */
  hasActiveRipples(): boolean {
    return this.ripples.some((r) => r.active);
  }

  /** Returns active ripple count (used by regression tests). */
  getActiveRippleCount(): number {
    return this.ripples.filter((r) => r.active).length;
  }

  /** Syncs chimney smoke, Great Project rings, and auto-triggers travel/season ripples on change. */
  syncWorldState(places: readonly MapPlacePin[], playerTile: readonly [number, number] | null, season: number): void {
    if (playerTile !== null && this.lastPlayerTile !== null && (playerTile[0] !== this.lastPlayerTile[0] || playerTile[1] !== this.lastPlayerTile[1])) {
      this.triggerRipple(playerTile[0] + 0.5, playerTile[1] + 0.5, false);
    }
    if (this.lastSeason !== null && season !== this.lastSeason && playerTile !== null) {
      this.triggerRipple(playerTile[0] + 0.5, playerTile[1] + 0.5, true);
    }
    this.lastPlayerTile = playerTile !== null ? [playerTile[0], playerTile[1]] : null;
    this.lastSeason = season;
    this.lastPlaces = places;
    this.rebuildSmokeInstances(places);

    let ringRow = 0;
    for (let i = 0; i < places.length; i += 1) {
      const p = places[i];
      if (p === undefined || ringRow >= MAX_WORLD_RINGS) continue;
      if (hasVisibleProject(p)) {
        this.writeRing(ringRow, p.tile[0] + 0.5, p.tile[1] + 0.5, "great_project", (p.id * 0.37) % 1);
        ringRow += 1;
      }
    }
    this.ringMesh.count = ringRow;
    this.ringMesh.instanceMatrix.needsUpdate = true;
    this.ringData.needsUpdate = true;
    this.ringCols.needsUpdate = true;
  }

  private rebuildSmokeInstances(places: readonly MapPlacePin[]): void {
    const cfg = this.smokeConfig;
    const smokePlaces = places
      .filter((p) => cfg.kinds.has(p.kind))
      .sort((a, b) => smokeTierRank(a.kind) - smokeTierRank(b.kind) || a.id - b.id)
      .slice(0, MAX_SMOKE_SOURCES);
    let puffRow = 0;
    for (let i = 0; i < smokePlaces.length; i += 1) {
      const p = smokePlaces[i];
      if (p === undefined || puffRow + cfg.puffs > MAX_SMOKE_PUFFS) break;
      const [wx, wy] = tileToWorld(p.tile[0] + 0.5, p.tile[1] + 0.5);
      const sidePx = cfg.symbolPx[p.kind] ?? 46;
      const phase = ((p.id * 0.61803398875) % 1 + 1) % 1;
      this.dummy.position.set(wx, wy, 0);
      this.dummy.scale.setScalar(1);
      this.dummy.rotation.set(0, 0, 0);
      this.dummy.updateMatrix();
      for (let k = 0; k < cfg.puffs; k += 1) {
        this.smokeMesh.setMatrixAt(puffRow, this.dummy.matrix);
        this.smokeMeta.setXYZW(puffRow, phase, k, sidePx, p.kind === "great_seat" ? 0.58 : 0.45);
        puffRow += 1;
      }
    }
    this.smokeMesh.count = puffRow;
    this.smokeMesh.instanceMatrix.needsUpdate = true;
    this.smokeMeta.needsUpdate = true;
  }

  /** Spawns a concentric ink + golden-jade ripple at tile coords (no-op under reduced motion). */
  triggerRipple(tileX: number, tileY: number, isSeason: boolean): void {
    if (this.reducedMotion) return;
    const slot = this.ripples[this.rippleCursor % RIPPLE_CAPACITY];
    this.rippleCursor = (this.rippleCursor + 1) % RIPPLE_CAPACITY;
    if (slot === undefined) return;
    slot.active = true;
    slot.tileX = tileX;
    slot.tileY = tileY;
    slot.startTime = this.lastTime;
    slot.duration = isSeason ? RIPPLE_SEASON_DUR_S : RIPPLE_TRAVEL_DUR_S;
    slot.isSeason = isSeason;
    this.ripplesDirty = true;
  }

  private syncRippleBuffers(): void {
    this.ripplesDirty = false;
    let activeRipples = 0;
    for (let i = 0; i < RIPPLE_CAPACITY; i += 1) {
      const r = this.ripples[i];
      if (r === undefined || !r.active) continue;
      const [wx, wy] = tileToWorld(r.tileX, r.tileY);
      this.dummy.position.set(wx, wy, 0);
      this.dummy.scale.setScalar(1);
      this.dummy.updateMatrix();
      this.rippleMesh.setMatrixAt(activeRipples, this.dummy.matrix);
      this.rippleData.setXYZW(activeRipples, r.startTime, r.duration, r.isSeason ? 1 : 0, 3);
      if (r.isSeason) this.rippleCols.setXYZ(activeRipples, 0.84, 0.68, 0.28);
      else this.rippleCols.setXYZ(activeRipples, 0.26, 0.56, 0.45);
      activeRipples += 1;
    }
    this.rippleMesh.count = activeRipples;
    this.rippleMesh.visible = activeRipples > 0;
    if (activeRipples > 0) {
      this.rippleMesh.instanceMatrix.needsUpdate = true;
      this.rippleData.needsUpdate = true;
      this.rippleCols.needsUpdate = true;
    }
  }

  update(animTime: number, pxPerTile: number): void {
    this.lastTime = animTime;
    const t = this.reducedMotion ? 0 : animTime;
    this.setUniform(this.smokeMat, "uTime", t);
    this.setUniform(this.smokeMat, "uPxPerTile", pxPerTile);
    const st = Math.min(1, Math.max(0, (pxPerTile - this.smokeConfig.fromPx) / Math.max(0.5, this.smokeConfig.fullPx - this.smokeConfig.fromPx)));
    const smokeAlpha = this.smokeConfig.alpha * st * st * (3 - 2 * st);
    this.setUniform(this.smokeMat, "uOpacity", smokeAlpha);
    this.smokeMesh.visible = smokeAlpha > 0.004 && this.smokeMesh.count > 0;

    this.setUniform(this.ringMat, "uTime", t);
    this.setUniform(this.ringMat, "uPxPerTile", pxPerTile);
    this.ringMesh.visible = shouldShowWorldRings(pxPerTile, this.ringMesh.count);

    for (let i = 0; i < RIPPLE_CAPACITY; i += 1) {
      const r = this.ripples[i];
      if (r !== undefined && r.active && (t - r.startTime >= r.duration || t < r.startTime)) {
        r.active = false;
        this.ripplesDirty = true;
      }
    }
    if (this.ripplesDirty) this.syncRippleBuffers();
  }

  private writeRing(row: number, tileX: number, tileY: number, _kind: WorldRingKind, phase: number): void {
    const [wx, wy] = tileToWorld(tileX, tileY);
    this.dummy.position.set(wx, wy, 0);
    this.dummy.scale.setScalar(1);
    this.dummy.updateMatrix();
    this.ringMesh.setMatrixAt(row, this.dummy.matrix);
    this.ringData.setXYZW(row, phase, 2.8, 1.0, 0);
    this.ringCols.setXYZ(row, 0.88, 0.69, 0.24);
  }

  private setUniform(mat: THREE.ShaderMaterial, name: string, value: number): void {
    const u = mat.uniforms[name];
    if (u !== undefined) u.value = value;
  }
}
