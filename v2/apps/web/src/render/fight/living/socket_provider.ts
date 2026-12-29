/**
 * Unified 11-socket contract & 4-iteration inverse-bend solvers for Living Fighters.
 *
 * Abstracts over `LivingFighterVisual`, `BossFighterVisual`, and D4 `PortraitCardVisual`
 * so all D1 body-attached living FX (`WardShellFx`, `FormationRingFx`, `FlyingWeaponFx`,
 * `RealmPresenceFx`) and v2 combat VFX anchor identically without branching.
 */

import type * as THREE from "three";
import { PORTRAIT_CARD_H, PORTRAIT_CARD_W, type PortraitCardVisual, type Vec2 } from "../fighter_visual.js";
import type { WeaponPieceEntry } from "./fighter_registry.js";

/** All 11 named sockets in the Living Fighters contract (Spec §4.4). */
export type LivingSocketName =
  | "ground"
  | "core"
  | "chest"
  | "head"
  | "hand"
  | "weapon_base"
  | "weapon_tip"
  | "back"
  | "above"
  | "outline"
  | "loose";

export const ALL_LIVING_SOCKETS: readonly LivingSocketName[] = [
  "ground",
  "core",
  "chest",
  "head",
  "hand",
  "weapon_base",
  "weapon_tip",
  "back",
  "above",
  "outline",
  "loose",
];

/** D6 VFX size multipliers (`chibi < painted < boss`). */
export const SCALE_CHIBI = 0.82;
export const SCALE_PAINTED = 1.00;
export const SCALE_BOSS = 1.35;

/** World-space bounding rectangle (`top > top - height`, matching Three.js +Y up). */
export interface WorldRect {
  readonly left: number;
  readonly top: number;
  readonly width: number;
  readonly height: number;
}

/** Parameters matching `living_fighter` shader UV bend. */
export interface LivingBendParams {
  readonly w: number;
  readonly h: number;
  readonly m: number;
  readonly toward: 1 | -1;
  readonly flipX: boolean;
  readonly lean: number;
  readonly hurt: number;
  readonly hpShare: number;
  readonly defeated: boolean;
  readonly defeatSettle?: number;
  readonly reducedMotion: boolean;
  readonly realTime: number;
}

/** Parameters matching `living_boss` shader UV bend. */
export interface BossBendParams {
  readonly w: number;
  readonly h: number;
  readonly toward: 1 | -1;
  readonly lean: number;
  readonly hurt: number;
  readonly reducedMotion: boolean;
  readonly realTime: number;
}

const SOCKET_FALLBACK_CHAIN: Readonly<Record<string, string>> = {
  weapon_tip: "hand",
  weapon_base: "hand",
  hand: "chest",
  core: "waist",
  waist: "chest",
  above: "head",
  head: "chest",
  back: "chest",
};

function clamp(v: number, lo: number, hi: number): number {
  return Math.min(hi, Math.max(lo, v));
}

function smoothstep(edge0: number, edge1: number, x: number): number {
  const t = clamp((x - edge0) / Math.max(edge1 - edge0, 1e-6), 0, 1);
  return t * t * (3 - 2 * t);
}

/** Forward UV bend identical to `living_fighter` fragment shader (top-down UV: `y=0` top, `y=1` bottom). */
export function bendLivingFighterUv(uv: Vec2, p: LivingBendParams): Vec2 {
  const picH = Math.max(p.h, 1);
  const foot = (picH - p.m) / picH;
  const bodySpan = Math.max((picH - 2 * p.m) / picH, 0.01);
  const up = clamp((foot - uv.y) / bodySpan, 0, 1.3);
  const hp = clamp(p.hpShare, 0, 1);
  const defAmount = p.defeated ? clamp(p.defeatSettle ?? 1, 0, 1) : 0;
  const woundSag = (1 - hp) * 0.018 + defAmount * 0.055;
  const breath = p.reducedMotion ? 0 : (1 + (1 - hp) * 0.55) * (1 - defAmount);
  const effT = p.reducedMotion ? 0 : p.realTime;
  const localToward = p.flipX ? -p.toward : p.toward;
  const x =
    uv.x -
    localToward * (0.10 * p.lean - 0.12 * p.hurt) * up * up -
    localToward * 0.004 * breath * Math.sin(effT * 0.95) * up * up;
  const denom = Math.max(1 - 0.035 * Math.max(p.lean, 0) - 0.03 * p.hurt - woundSag, 0.75);
  const y =
    foot -
    (foot - uv.y) / denom +
    0.0035 * breath * Math.sin(effT * 1.9) * smoothstep(0.25, 0.75, up);
  return { x, y };
}

/**
 * 4-iteration inverse-bend solver mapping an unpadded picture-space point (`picPoint`)
 * to rendered normalized top-down quad UV (`0..1`), including Side-B `flipX` mirroring.
 */
export function solveLivingFighterPictureUv(picPoint: Vec2, p: LivingBendParams): Vec2 {
  const w = Math.max(p.w, 1);
  const h = Math.max(p.h, 1);
  const wantX = (picPoint.x + p.m) / w;
  const wantY = (picPoint.y + p.m) / h;
  let sx = wantX;
  let sy = wantY;
  for (let i = 0; i < 4; i += 1) {
    const b = bendLivingFighterUv({ x: sx, y: sy }, p);
    sx += wantX - b.x;
    sy += wantY - b.y;
  }
  if (p.flipX) sx = 1 - sx;
  return { x: sx, y: sy };
}

/** Forward UV bend identical to `living_boss` fragment shader (top-down UV). */
export function bendBossUv(uv: Vec2, p: BossBendParams): Vec2 {
  const up = clamp(0.75 - uv.y, 0, 0.75);
  const effT = p.reducedMotion ? 0 : p.realTime;
  const sway = p.reducedMotion ? 0 : 1;
  return {
    x: uv.x - p.toward * (0.14 * p.lean - 0.14 * p.hurt) * up,
    y: uv.y - 0.006 * sway * Math.sin(effT * 1.1) * up,
  };
}

/** 4-iteration inverse-bend solver for `BossFighterVisual` picture-space coordinates. */
export function solveBossPictureUv(picPoint: Vec2, p: BossBendParams): Vec2 {
  const w = Math.max(p.w, 1);
  const h = Math.max(p.h, 1);
  const wantX = picPoint.x / w;
  const wantY = picPoint.y / h;
  let sx = wantX;
  let sy = wantY;
  for (let i = 0; i < 4; i += 1) {
    const b = bendBossUv({ x: sx, y: sy }, p);
    sx += wantX - b.x;
    sy += wantY - b.y;
  }
  return { x: sx, y: sy };
}

/** Deterministic fallback chain (`weapon_tip -> hand -> chest`, etc.; max 8 hops). */
export function resolveSocketFallbackKey(
  socketName: string,
  hasSocket: (key: string) => boolean,
): string {
  const key = socketName.trim().toLowerCase();
  if (key === "ground" || key === "outline" || key === "loose") return key;
  if (hasSocket(key)) return key;
  let cur = key;
  let guard = 0;
  while (cur in SOCKET_FALLBACK_CHAIN && guard < 8) {
    const next = SOCKET_FALLBACK_CHAIN[cur];
    if (next === undefined) break;
    cur = next;
    if (hasSocket(cur)) return cur;
    guard += 1;
  }
  return cur;
}

/** Extended host contract implemented by `LivingFighterVisual` and `BossFighterVisual`. */
export interface LivingSocketHost {
  socketWorld(name: string): Vec2;
  hasSocket(name: string): boolean;
  bodyWorldRect(): WorldRect;
  outlineTexture(): THREE.Texture | null;
  looseTexture(): THREE.Texture | null;
  weaponTexture(): THREE.Texture | null;
  getWeaponMeta(): WeaponPieceEntry | null;
  setWeaponDetached?(detached: boolean): void;
  hasOpenHandTexture?(): boolean;
  isChibi(): boolean;
  isBoss(): boolean;
  getSideIndex(): 0 | 1;
  getToward(): 1 | -1;
  getTallPx(): number;
  getTallWorld(): number;
  getWorldPerPx(): number;
  getPictureScaleWorld(): number;
  getCameraDist?(): number | undefined;
  getHeadroomPx?(): number | undefined;
}

/** Unified socket provider consumed by all D1 living FX modules. */
export class FighterSocketProvider {
  private living: LivingSocketHost | null = null;
  private boss: LivingSocketHost | null = null;
  private fallback: PortraitCardVisual | null = null;
  private fallbackSide: 0 | 1 = 0;
  private fallbackChibi = false;
  private fallbackWorldPerPx = 1 / 60;
  private fallbackCameraDist: number | undefined;

  bindLiving(host: LivingSocketHost): void {
    this.living = host;
    this.boss = null;
    this.fallback = null;
  }

  bindBoss(host: LivingSocketHost): void {
    this.living = null;
    this.boss = host;
    this.fallback = null;
  }

  bindFallback(card: PortraitCardVisual, sideIndex: 0 | 1, chibi = false, worldPerPx = 1 / 60): void {
    this.living = null;
    this.boss = null;
    this.fallback = card;
    this.fallbackSide = sideIndex;
    this.fallbackChibi = chibi;
    this.fallbackWorldPerPx = worldPerPx;
  }

  setFallbackWorldPerPx(worldPerPx: number): void {
    if (Number.isFinite(worldPerPx) && worldPerPx > 0) {
      this.fallbackWorldPerPx = worldPerPx;
    }
  }

  setFallbackCameraDist(cameraDist: number | undefined): void {
    this.fallbackCameraDist =
      cameraDist !== undefined && Number.isFinite(cameraDist) && cameraDist > 0.5 ? cameraDist : undefined;
  }

  cameraDist(): number | undefined {
    const host = this.living ?? this.boss;
    return host?.getCameraDist?.() ?? this.fallbackCameraDist;
  }

  clear(): void {
    this.living = null;
    this.boss = null;
    this.fallback = null;
  }

  /** Returns the Three.js world-space coordinate of any of the 11 contract sockets. */
  at(socketName: string): Vec2 {
    const key = socketName.trim().toLowerCase();
    if (key === "outline" || key === "loose") {
      const r = this.bodyWorldRect();
      return { x: r.left + r.width * 0.5, y: r.top - r.height * 0.5 };
    }
    const host = this.living ?? this.boss;
    if (host !== null) return host.socketWorld(key);
    if (this.fallback !== null) return this.fallbackSocket(key);
    return { x: 0, y: 0 };
  }

  resolveSocketKey(socketName: string): string {
    return resolveSocketFallbackKey(socketName, (k) => this.hasExplicitSocket(k));
  }

  hasExplicitSocket(socketName: string): boolean {
    const key = socketName.trim().toLowerCase();
    const host = this.living ?? this.boss;
    return host !== null ? host.hasSocket(key) : false;
  }

  bodyWorldRect(): WorldRect {
    const host = this.living ?? this.boss;
    if (host !== null) return host.bodyWorldRect();
    if (this.fallback !== null) {
      const { pos, scale } = this.fallback.getBaseLayout();
      const w = PORTRAIT_CARD_W * scale;
      const h = PORTRAIT_CARD_H * scale;
      return { left: pos.x - w * 0.5, top: pos.y + h * 0.5, width: w, height: h };
    }
    return { left: 0, top: 0, width: 0, height: 0 };
  }

  outlineTexture(): THREE.Texture | null {
    return this.living?.outlineTexture() ?? null;
  }

  looseTexture(): THREE.Texture | null {
    return this.living?.looseTexture() ?? null;
  }

  weaponTexture(): THREE.Texture | null {
    return this.living?.weaponTexture() ?? null;
  }

  /** True when the bound figure has an empty-handed picture to show while its weapon flies. */
  hasOpenHandTexture(): boolean {
    return this.living?.hasOpenHandTexture?.() === true;
  }

  weaponMeta(): WeaponPieceEntry | null {
    return this.living?.getWeaponMeta() ?? null;
  }

  setWeaponDetached(detached: boolean): void {
    this.living?.setWeaponDetached?.(detached);
  }

  isLiving(): boolean {
    return this.living !== null || this.boss !== null;
  }

  isLivingMortal(): boolean {
    return this.living !== null;
  }

  isBoss(): boolean {
    return this.boss !== null;
  }

  isChibi(): boolean {
    if (this.living !== null) return this.living.isChibi();
    if (this.fallback !== null) return this.fallbackChibi;
    return false;
  }

  effectScale(): number {
    if (this.isBoss()) return SCALE_BOSS;
    if (this.isChibi()) return SCALE_CHIBI;
    return SCALE_PAINTED;
  }

  toward(): 1 | -1 {
    const host = this.living ?? this.boss;
    if (host !== null) return host.getToward();
    return this.fallbackSide === 0 ? 1 : -1;
  }

  sideIndex(): 0 | 1 {
    const host = this.living ?? this.boss;
    if (host !== null) return host.getSideIndex();
    return this.fallbackSide;
  }

  tallPx(): number {
    const host = this.living ?? this.boss;
    if (host !== null) return host.getTallPx();
    const r = this.bodyWorldRect();
    return Math.max(r.height / Math.max(this.fallbackWorldPerPx, 1e-4), 64);
  }

  /** Stage px from the ground line to the stage top, or `undefined` when unknown. */
  headroomPx(): number | undefined {
    return (this.living ?? this.boss)?.getHeadroomPx?.();
  }

  tallWorld(): number {
    const host = this.living ?? this.boss;
    if (host !== null) return host.getTallWorld();
    return Math.max(this.bodyWorldRect().height, 1.0);
  }

  worldPerPx(): number {
    const host = this.living ?? this.boss;
    if (host !== null) return host.getWorldPerPx();
    return this.fallbackWorldPerPx;
  }

  pictureScaleWorld(): number {
    const host = this.living ?? this.boss;
    if (host !== null) return host.getPictureScaleWorld();
    return this.fallbackWorldPerPx * 0.42;
  }

  private fallbackSocket(key: string): Vec2 {
    const r = this.bodyWorldRect();
    const dir = this.fallbackSide === 0 ? 1 : -1;
    const cx = r.left + r.width * 0.5;
    switch (key) {
      case "ground":
        return { x: cx, y: r.top - r.height };
      case "head":
        return { x: cx, y: r.top - r.height * 0.24 };
      case "above":
        return { x: cx, y: r.top - r.height * 0.04 };
      case "neck":
        return { x: cx, y: r.top - r.height * 0.34 };
      case "chest":
        return { x: cx, y: r.top - r.height * 0.48 };
      case "core":
      case "waist":
        return { x: cx, y: r.top - r.height * 0.62 };
      case "hand":
      case "weapon_base":
        return { x: cx + dir * r.width * 0.34, y: r.top - r.height * 0.50 };
      case "weapon_tip":
        return { x: cx + dir * r.width * 0.46, y: r.top - r.height * 0.36 };
      case "back":
        return { x: cx - dir * r.width * 0.32, y: r.top - r.height * 0.44 };
      default:
        return { x: cx, y: r.top - r.height * 0.48 };
    }
  }
}
