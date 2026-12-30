/**
 * Pure display, Math.floor HUD parity, dynamic window title, Quick Heal safety,
 * responsive ResizeObserver container-width, and Observer/NPC tab/footer helpers
 * for the Character Window (`T-031`, `T-081`).
 *
 * Strictly zero raw `#hex`/`rgb`/`hsl`, zero `as any`, pure LF.
 */

import { useEffect, useState, type RefObject } from "react";
import type { CharacterView } from "@ttd/bridge-types";
import type { UiLang } from "../../components/index.js";
import {
  CHARACTER_TABS,
  findStatTotal,
  resolveCharacterTab,
  trChar,
  type CharacterTabId,
  type CharacterTabSpec,
} from "./character_helpers.js";
import { resolveCharLayoutMode, type CharLayoutMode } from "./character_styles.js";

/** Pill toxicity (`dan_doc`) level above which Quick Heal warns and requires confirmation (`T-031`). */
export const HIGH_DAN_DOC_WARN_THRESHOLD = 60;

/** Floors a finite non-negative value to match `TopHudBar` (`hud_format.ts`) integer display (`T-031`). */
export function floorDisplayInt(value: number): number {
  if (!Number.isFinite(value)) return 0;
  return Math.max(0, Math.floor(value));
}

export interface FlooredLifespanMetrics {
  readonly ageFloor: number;
  readonly maxFloor: number;
  readonly remainingYears: number;
  readonly remainingPct: number;
  readonly usedPct: number;
}

/**
 * Computes unified `Math.floor` lifespan metrics matching `TopHudBar` (`formatLifespanLeft`
 * and `TopHudBar.tsx` `lifespanDetail`) so HUD and Character sheet never disagree by 1 year.
 */
export function computeFlooredLifespanMetrics(
  age: number,
  lifespanMax: number,
): FlooredLifespanMetrics {
  const safeMax = Number.isFinite(lifespanMax) && lifespanMax > 0 ? lifespanMax : 0;
  const safeAge = Number.isFinite(age) && age > 0 ? age : 0;
  const ageFloor = Math.floor(safeAge);
  const maxFloor = Math.floor(safeMax);
  const rawLeft = Math.max(0, safeMax - safeAge);
  const remainingYears = Math.floor(rawLeft);
  const remainingPct =
    safeMax > 0 ? Math.max(0, Math.min(100, Math.floor((rawLeft / safeMax) * 100))) : 100;
  const usedPct =
    safeMax > 0 ? Math.max(0, Math.min(100, (safeAge / safeMax) * 100)) : 0;
  return { ageFloor, maxFloor, remainingYears, remainingPct, usedPct };
}

/**
 * Computes unified `Math.floor` cultivation percentage matching `TopHudBar` (`formatCultivationHud`).
 * Never rounds `99.6%` up to `100%` before `tu_vi >= layerReq`.
 */
export function computeFlooredCultivationPct(tuVi: number, layerReq: number | null): number {
  if (layerReq === null || !Number.isFinite(layerReq)) return 0;
  if (layerReq <= 0) return 100;
  const safeTuVi = Number.isFinite(tuVi) ? tuVi : 0;
  return Math.max(0, Math.min(100, Math.floor((safeTuVi / layerReq) * 100)));
}

/** Formats dynamic `'Character — <Name>'` window title across EN/VI/ZH (`T-031`). */
export function formatCharacterWindowTitle(
  name: string | null | undefined,
  lang: UiLang,
): string | null {
  const clean = (name ?? "").trim();
  if (clean.length === 0) return null;
  return trChar(lang, `Character — ${clean}`, `Nhân vật — ${clean}`, `人物 — ${clean}`);
}

/** Returns visible Character tabs, omitting `interact` on player sheets and in Observer mode (`T-081`). */
export function resolveCharacterVisibleTabs(
  isPlayer: boolean,
  observerMode: boolean,
): readonly CharacterTabSpec[] {
  return isPlayer || observerMode
    ? CHARACTER_TABS.filter((t) => t.id !== "interact")
    : CHARACTER_TABS;
}

/** Resolves initial/default Character tab honoring Observer separation (`T-081`). */
export function resolveDefaultCharacterTab(
  isPlayer: boolean,
  observerMode: boolean,
  requestedSection?: string,
): CharacterTabId {
  const requested = resolveCharacterTab(requestedSection);
  const hideInteract = isPlayer || observerMode;
  if (requested !== null) {
    return hideInteract && requested === "interact" ? "overview" : requested;
  }
  return hideInteract ? "overview" : "interact";
}

export interface CharacterFooterQuickLink {
  readonly id: "inventory" | "dao_do" | "rankings" | "companions";
  readonly label: string;
  readonly icon: string;
  readonly target: string;
  readonly testId?: string;
}

/**
 * Returns Character footer quick links, pruning player-only links (`inventory`, `dao_do`,
 * `companions`) from NPC sheets and Observer mode (`T-081`).
 */
export function resolveCharacterFooterQuickLinks(
  isPlayer: boolean,
  observerMode: boolean,
  lang: UiLang,
): readonly CharacterFooterQuickLink[] {
  const all: readonly CharacterFooterQuickLink[] = [
    { id: "inventory", label: trChar(lang, "Inventory", "Hành trang", "行囊"), icon: "/assets/icons/ui/win_inventory.png", target: "inventory" },
    { id: "dao_do", label: lang === "zh_CN" ? "道图" : "Đạo Đồ", icon: "/assets/icons/ui/win_dao_do.png", target: "dao_do", testId: "btn-character-dao-do" },
    { id: "rankings", label: trChar(lang, "Rankings", "Bảng xếp hạng", "榜单"), icon: "/assets/icons/ui/win_rankings.png", target: "rankings" },
    { id: "companions", label: trChar(lang, "Companions", "Linh thú", "灵兽"), icon: "/assets/icons/ui/win_beasts.png", target: "beasts" },
  ];
  if (isPlayer && !observerMode) return all;
  return all.filter((ql) => ql.id === "rankings");
}

export type QuickHealPillKind = "hp" | "detox" | "heart_demon";

function foldQuickHealText(raw: string): string {
  return raw
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .replace(/[đĐ]/g, "d")
    .toLowerCase();
}

/** Classifies a Quick Heal pill into HP recovery, `dan_doc` detox, or `tam_ma` calm (`T-031`). */
export function classifyQuickHealPillKind(pill: {
  readonly item_id: string;
  readonly name: string;
  readonly template_id?: string | null;
  readonly stat_labels?: readonly string[];
}): QuickHealPillKind {
  const hay = foldQuickHealText(
    `${pill.template_id ?? ""} ${pill.item_id} ${pill.name} ${(pill.stat_labels ?? []).join(" ")}`,
  );
  if (
    hay.includes("thanh_doc") ||
    hay.includes("thanh doc") ||
    hay.includes("tuyet_lien") ||
    hay.includes("tuyet lien") ||
    hay.includes("cleanse") ||
    hay.includes("detox")
  ) {
    return "detox";
  }
  if (
    hay.includes("tinh_tam") ||
    hay.includes("tinh tam") ||
    hay.includes("kien_tam") ||
    hay.includes("kien tam") ||
    hay.includes("duong_hon") ||
    hay.includes("duong hon")
  ) {
    return "heart_demon";
  }
  return "hp";
}

/** Returns whether the active character sheet permits player mutations (`RC-W5B3A-02`). */
export function canMutatePlayerCharacter(
  data: Pick<CharacterView, "is_player" | "alive">,
  observerMode = false,
): boolean {
  return data.is_player && data.alive && !observerMode;
}

export interface QuickHealSafetyResult {
  readonly pillKind: QuickHealPillKind;
  readonly blockedFullHp: boolean;
  readonly blockedUnavailable: boolean;
  readonly highDanDocWarning: boolean;
  readonly requiresConfirm: boolean;
  readonly guardCode: "ok" | "full_hp" | "high_dan_doc" | "dead" | "observer_mode";
}

/** Checks whether the character is immune to pill toxicity (`dan_doc_no_penalty`). */
export function hasDanDocImmunity(data: Pick<CharacterView, "traits" | "stats">): boolean {
  return (
    data.traits.some((tr) => tr.id.toLowerCase().includes("dan_doc_no_penalty")) ||
    data.stats.some((st) => st.key.toLowerCase() === "dan_doc_no_penalty" && st.total > 0)
  );
}

/**
 * Evaluates Quick Heal safety guards (`T-031`):
 * - Blocks HP-healing pills when the character is already at full HP.
 * - Warns and requires confirmation for non-detox pills when `dan_doc >= HIGH_DAN_DOC_WARN_THRESHOLD`
 *   (unless immune via `dan_doc_no_penalty`).
 */
export function evaluateQuickHealSafety(
  pill: {
    readonly item_id: string;
    readonly name: string;
    readonly template_id?: string | null;
    readonly stat_labels?: readonly string[];
  },
  ctx: {
    readonly hpCur: number | null;
    readonly hpMax: number | null;
    readonly hpRatio: number | null;
    readonly danDoc: number;
    readonly danDocImmune: boolean;
    readonly alive?: boolean;
    readonly observerMode?: boolean;
  },
): QuickHealSafetyResult {
  const pillKind = classifyQuickHealPillKind(pill);
  if (ctx.alive === false) {
    return {
      pillKind,
      blockedFullHp: false,
      blockedUnavailable: true,
      highDanDocWarning: false,
      requiresConfirm: false,
      guardCode: "dead",
    };
  }
  if (ctx.observerMode === true) {
    return {
      pillKind,
      blockedFullHp: false,
      blockedUnavailable: true,
      highDanDocWarning: false,
      requiresConfirm: false,
      guardCode: "observer_mode",
    };
  }
  const fullByValues =
    ctx.hpMax !== null &&
    ctx.hpMax > 0 &&
    ctx.hpCur !== null &&
    ctx.hpCur >= ctx.hpMax - 0.5;
  const fullByRatio =
    ctx.hpMax === null &&
    ctx.hpCur === null &&
    ctx.hpRatio !== null &&
    Number.isFinite(ctx.hpRatio) &&
    ctx.hpRatio >= 0.999;
  const isFullHp = fullByValues || fullByRatio;
  const blockedFullHp = pillKind === "hp" && isFullHp;
  const highDanDocWarning =
    pillKind !== "detox" &&
    !ctx.danDocImmune &&
    Number.isFinite(ctx.danDoc) &&
    ctx.danDoc >= HIGH_DAN_DOC_WARN_THRESHOLD;

  if (blockedFullHp) {
    return {
      pillKind,
      blockedFullHp: true,
      blockedUnavailable: false,
      highDanDocWarning,
      requiresConfirm: false,
      guardCode: "full_hp",
    };
  }
  if (highDanDocWarning) {
    return {
      pillKind,
      blockedFullHp: false,
      blockedUnavailable: false,
      highDanDocWarning: true,
      requiresConfirm: true,
      guardCode: "high_dan_doc",
    };
  }
  return {
    pillKind,
    blockedFullHp: false,
    blockedUnavailable: false,
    highDanDocWarning: false,
    requiresConfirm: false,
    guardCode: "ok",
  };
}

/** Resolves live HP current/max/ratio cleanly from `CharacterView` fields or `stats`. */
export function resolveLiveHpVitals(data: CharacterView): {
  readonly hpCur: number | null;
  readonly hpMax: number | null;
  readonly hpRatio: number | null;
} {
  const hpMax =
    (typeof data.hp_max === "number" && Number.isFinite(data.hp_max) && data.hp_max > 0 ? data.hp_max : null) ??
    findStatTotal(data, "khi_huyet_max") ??
    findStatTotal(data, "hp_max");
  const hpRatio =
    typeof data.hp_ratio === "number" && Number.isFinite(data.hp_ratio)
      ? Math.max(0, Math.min(1, data.hp_ratio))
      : null;
  const hpCur =
    (typeof data.hp_cur === "number" && Number.isFinite(data.hp_cur) ? data.hp_cur : null) ??
    findStatTotal(data, "hp_cur") ??
    findStatTotal(data, "khi_huyet_cur") ??
    (hpMax !== null && hpRatio !== null ? Math.max(0, Math.floor(hpMax * hpRatio)) : null);
  return { hpCur, hpMax, hpRatio };
}

/**
 * Resolves Character layout density from measured container width (`ResizeObserver`) with
 * viewport fallback before first measurement (`T-031`).
 */
export function resolveCharContainerLayoutMode(
  containerWidth: number,
  viewportWidth: number,
  viewportHeight: number,
): CharLayoutMode {
  if (containerWidth > 0) {
    if (containerWidth < 900) return "compact";
    if (viewportHeight < 920) return "mid";
    return "full";
  }
  return resolveCharLayoutMode(viewportWidth, viewportHeight);
}

/**
 * Observes a container element's CSS width via `ResizeObserver` (`T-031`).
 * Returns `0` during SSR / before mount so callers keep full-width SSR defaults cleanly.
 */
export function useContainerWidth<T extends HTMLElement>(ref: RefObject<T | null>): number {
  const [width, setWidth] = useState(0);

  useEffect(() => {
    const el = ref.current;
    if (el === null) return undefined;
    const measure = (next: number): void => {
      if (Number.isFinite(next) && next > 0) {
        const rounded = Math.round(next);
        setWidth((prev) => (prev === rounded ? prev : rounded));
      }
    };
    measure(el.getBoundingClientRect().width);
    if (typeof ResizeObserver === "undefined") return undefined;
    const observer = new ResizeObserver((entries) => {
      const rectW = entries[0]?.contentRect.width ?? el.getBoundingClientRect().width;
      measure(rectW);
    });
    observer.observe(el);
    return () => observer.disconnect();
  }, [ref]);

  return width;
}
