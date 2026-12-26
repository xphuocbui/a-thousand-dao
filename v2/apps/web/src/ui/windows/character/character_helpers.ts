/**
 * Shared warm-parchment helpers, verified v1 painted icon maps, v1 ladder curve
 * math (from `cultivation_realms.json`), and localized formatters for the Character Window.
 *
 * Strictly zero raw `#hex` literals — references CSS custom properties from `rosewood.css`.
 */

import type { CSSProperties } from "react";
import type { CharacterView } from "@ttd/bridge-types";
import { trUiText } from "../../../l10n/ui_text.js";
import type { UiLang } from "../../components/panel_styles.js";
import { getWindowL10n, navigateToWindow } from "../../components/window_runtime.js";
import { resolveTieIcon } from "../../components/asset_resolvers.js";

export type CharacterTabId = "overview" | "biography" | "combat" | "equipment" | "fate" | "interact";

/** Normalizes a character route section token (including v1 `"fight"` -> `"combat"` alias). */
export function resolveCharacterTab(section: string | undefined): CharacterTabId | null {
  if (section === undefined) return null;
  const norm = section.trim().toLowerCase();
  if (norm === "fight") return "combat";
  return norm === "overview" || norm === "biography" || norm === "combat" || norm === "equipment" || norm === "fate" || norm === "interact"
    ? norm
    : null;
}

export interface CharacterTabSpec {
  readonly id: CharacterTabId;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly icon: string;
}

/** Canonical v1 Character tab strip (`interact` is hidden on the player's own sheet). */
export const CHARACTER_TABS: readonly CharacterTabSpec[] = [
  { id: "overview", en: "Overview", vi: "Tổng quan", zh: "总览", icon: "/assets/icons/ui/win_character.png" },
  { id: "biography", en: "Biography", vi: "Tiểu sử", zh: "生平", icon: "/assets/icons/ui/badge_biography_scroll.png" },
  { id: "combat", en: "Combat", vi: "Chiến đấu", zh: "斗法", icon: "/assets/icons/ui/badge_combat_jian.png" },
  { id: "equipment", en: "Equipment", vi: "Trang bị", zh: "装备", icon: "/assets/icons/ui/win_inventory.png" },
  { id: "fate", en: "Fate & life", vi: "Mệnh & thọ", zh: "命数与寿元", icon: "/assets/icons/ui/badge_star_dao.png" },
  { id: "interact", en: "Interact", vi: "Tương tác", zh: "交互", icon: "/assets/icons/ui/bubble_people.png" },
];

export interface TalentSpec {
  readonly key: string;
  readonly viLabel: string;
  readonly enLabel: string;
  readonly zhLabel: string;
  readonly glossEn: string;
  readonly icon: string;
}

/** The 6 Thiên Phú tiles in v1's exact 2×3 column order. */
export const TALENT_SPECS: readonly TalentSpec[] = [
  { key: "ngo_tinh", viLabel: "Ngộ tính", enLabel: "Ngộ tính", zhLabel: "悟性", glossEn: "Comprehension", icon: "/assets/icons/ui/tp_ngo_tinh.png" },
  { key: "can_cot", viLabel: "Căn cốt", enLabel: "Căn cốt", zhLabel: "根骨", glossEn: "Physique", icon: "/assets/icons/ui/tp_can_cot.png" },
  { key: "than_hon", viLabel: "Thần hồn", enLabel: "Thần hồn", zhLabel: "神魂", glossEn: "Soul Strength", icon: "/assets/icons/ui/tp_than_hon.png" },
  { key: "khi_van", viLabel: "Khí vận", enLabel: "Khí vận", zhLabel: "气运", glossEn: "Fortune", icon: "/assets/icons/ui/tp_khi_van.png" },
  { key: "dao_tam", viLabel: "Đạo tâm", enLabel: "Đạo tâm", zhLabel: "道心", glossEn: "Dao Heart", icon: "/assets/icons/ui/tp_dao_tam.png" },
  { key: "mi_luc", viLabel: "Mị lực", enLabel: "Mị lực", zhLabel: "魅力", glossEn: "Presence", icon: "/assets/icons/ui/tp_mi_luc.png" },
];

export interface ElementRootSpec {
  readonly key: string;
  readonly label: string;
  readonly zhLabel: string;
  readonly enHint: string;
  readonly barColorVar: string;
  readonly icon: string;
}

/** Five classical Spirit Root (Linh Căn) bars in v1's exact vertical order. */
export const ELEMENT_ROOT_SPECS: readonly ElementRootSpec[] = [
  { key: "moc", label: "Mộc", zhLabel: "木", enHint: "wood", barColorVar: "var(--ttd-el-wood)", icon: "/assets/icons/symbols/elem_moc.png" },
  { key: "hoa", label: "Hỏa", zhLabel: "火", enHint: "fire", barColorVar: "var(--ttd-el-fire)", icon: "/assets/icons/symbols/elem_hoa.png" },
  { key: "tho", label: "Thổ", zhLabel: "土", enHint: "earth", barColorVar: "var(--ttd-el-earth)", icon: "/assets/icons/symbols/elem_tho.png" },
  { key: "kim", label: "Kim", zhLabel: "金", enHint: "metal", barColorVar: "var(--ttd-el-metal)", icon: "/assets/icons/symbols/elem_kim.png" },
  { key: "thuy", label: "Thủy", zhLabel: "水", enHint: "water", barColorVar: "var(--ttd-el-water)", icon: "/assets/icons/symbols/elem_thuy.png" },
];

export const VITAL_ICON_URLS: Readonly<Record<string, string>> = {
  health: "/assets/icons/ui/tp_can_cot.png",
  linh_luc: "/assets/icons/hud/res_cultivation.png",
  than_thuc: "/assets/icons/ui/tp_than_hon.png",
  vitality: "/assets/icons/hud/res_lifespan.png",
  dan_doc: "/assets/icons/ui/badge_lock_brass.png",
  tam_ma: "/assets/icons/ui/tp_dao_tam.png",
};

const REALM_ICON_URLS: readonly string[] = [
  "/assets/icons/symbols/realm_luyen_khi.png",
  "/assets/icons/symbols/realm_truc_co.png",
  "/assets/icons/symbols/realm_ket_dan.png",
  "/assets/icons/symbols/realm_nguyen_anh.png",
  "/assets/icons/symbols/realm_hoa_than.png",
];

/** Realm curve record read directly from `/assets/data/cultivation_realms.json`. */
export interface RealmLadderSpec {
  readonly id: string;
  readonly levels: readonly [number, number];
  readonly climb_total: number;
  readonly climb_growth: number;
  readonly base_rate: number;
}

let cachedRealmSpecs: readonly RealmLadderSpec[] | null = null;
let realmSpecsPromise: Promise<readonly RealmLadderSpec[]> | null = null;

/** Loads and caches the shipped cultivation realm ladder definitions once per session. */
export function loadRealmLadderSpecs(): Promise<readonly RealmLadderSpec[]> {
  if (cachedRealmSpecs !== null) return Promise.resolve(cachedRealmSpecs);
  if (realmSpecsPromise !== null) return realmSpecsPromise;
  realmSpecsPromise = fetch("/assets/data/cultivation_realms.json")
    .then(async (res) => {
      if (!res.ok) {
        realmSpecsPromise = null;
        return [];
      }
      const json = (await res.json()) as { realms?: unknown };
      if (!Array.isArray(json.realms)) {
        realmSpecsPromise = null;
        return [];
      }
      const parsed: RealmLadderSpec[] = [];
      for (const item of json.realms) {
        if (typeof item !== "object" || item === null) continue;
        const r = item as Record<string, unknown>;
        const lv = Array.isArray(r["levels"]) ? r["levels"] : [1, 10];
        parsed.push({
          id: typeof r["id"] === "string" ? r["id"] : "",
          levels: [Number(lv[0] ?? 1), Number(lv[1] ?? 10)],
          climb_total: Number(r["climb_total"] ?? 0),
          climb_growth: Number(r["climb_growth"] ?? 1),
          base_rate: Number(r["base_rate"] ?? 0),
        });
      }
      cachedRealmSpecs = parsed;
      return parsed;
    })
    .catch(() => {
      realmSpecsPromise = null;
      return [];
    });
  return realmSpecsPromise;
}

export function getCachedRealmLadderSpecs(): readonly RealmLadderSpec[] | null {
  return cachedRealmSpecs;
}

/**
 * Exact v1 `ladder.gd` `level_cost()` curve computed from shipped `cultivation_realms.json`.
 * Returns `null` when the realm specification is unavailable (never guesses constants).
 */
export function computeLevelCostFromSpec(
  specs: readonly RealmLadderSpec[] | null,
  realmIndex: number,
  level: number,
): number | null {
  if (specs === null || specs.length === 0) return null;
  const spec = specs[Math.max(0, Math.min(specs.length - 1, Math.trunc(realmIndex)))];
  if (spec === undefined || !Number.isFinite(spec.climb_total) || spec.climb_total <= 0) {
    return null;
  }
  const m = Math.max(1, spec.levels[1] - spec.levels[0]);
  if (m <= 1) return spec.climb_total;
  const growth = spec.climb_growth;
  if (!Number.isFinite(growth) || growth <= 0 || Math.abs(growth - 1.0) < 1e-6) {
    return spec.climb_total / m;
  }
  const ratio = Math.pow(growth, 1.0 / (m - 1));
  if (Math.abs(ratio - 1.0) < 1e-6) {
    return spec.climb_total / m;
  }
  const c0 = (spec.climb_total * (ratio - 1.0)) / (Math.pow(ratio, m) - 1.0);
  const clampedDelta = Math.max(0, Math.min(m - 1, Math.trunc(level) - spec.levels[0]));
  return c0 * Math.pow(ratio, clampedDelta);
}

/** Locale-aware Character UI copy helper supporting `en`, `vi`, and `zh_CN`. */
export function trChar(lang: UiLang, en: string, vi: string, zh?: string): string {
  return trUiText(lang, en, vi, zh, getWindowL10n());
}

/** Returns the verified painted realm badge PNG for realm index `0..=4`. */
export function realmIconUrl(realmIndex: number): string {
  const idx = Math.max(0, Math.min(4, Math.trunc(realmIndex)));
  return REALM_ICON_URLS[idx] ?? "/assets/icons/symbols/realm_luyen_khi.png";
}

/** Formats cultivation realm name strictly in the active locale. */
export function formatCharRealm(realmIndex: number, lang: UiLang): string {
  const idx = Math.max(0, Math.min(4, Math.trunc(realmIndex)));
  if (lang === "vi") {
    return (["Luyện Khí", "Trúc Cơ", "Kết Đan", "Nguyên Anh", "Hóa Thần"] as const)[idx] ?? `Cảnh ${idx}`;
  }
  if (lang === "zh_CN") {
    return (["练气", "筑基", "结丹", "元婴", "化神"] as const)[idx] ?? `第${idx}境`;
  }
  return (["Qi Refining", "Foundation Establishment", "Golden Core", "Nascent Soul", "Deity Transformation"] as const)[idx] ?? `Realm ${idx}`;
}

/** Returns concise Early/Mid/Late/Peak stage text matching active locale. */
export function formatStageLabel(stage: number, lang: UiLang): string {
  const idx = Math.max(0, Math.min(3, Math.trunc(stage)));
  if (lang === "vi") {
    return (["Sơ kỳ", "Trung kỳ", "Hậu kỳ", "Viên mãn"] as const)[idx] ?? "Sơ kỳ";
  }
  if (lang === "zh_CN") {
    return (["初期", "中期", "后期", "大圆满"] as const)[idx] ?? "初期";
  }
  return (["Early", "Mid", "Late", "Peak"] as const)[idx] ?? "Early";
}

/** Clamps and formats T-1 combat rating cleanly so negative raw Elo offsets never confuse players. */
export function formatCombatRating(
  rating: number | null,
  lang: UiLang,
  maxDigits = 0,
): { readonly text: string; readonly clamped: boolean } {
  if (rating === null || !Number.isFinite(rating)) {
    return {
      text: trChar(lang, "Unrated", "Chưa xếp hạng", "未评级"),
      clamped: false,
    };
  }
  const clamped = rating < 0;
  const display = Math.max(0, rating);
  return {
    text: display.toLocaleString("en-US", { maximumFractionDigits: maxDigits }),
    clamped,
  };
}

/** Computes a v1-style quality grade label and color token for a 0-100 talent or root score. */
export function qualityGrade(value: number, lang: UiLang = "vi"): { readonly label: string; readonly colorVar: string } {
  if (lang === "zh_CN") {
    if (value >= 85) return { label: "极", colorVar: "var(--ttd-rarity-4)" };
    if (value >= 60) return { label: "上", colorVar: "var(--ttd-delta-pos)" };
    if (value >= 30) return { label: "中", colorVar: "var(--ttd-ink-muted)" };
    return { label: "下", colorVar: "var(--ttd-ink-muted)" };
  }
  if (lang === "en") {
    if (value >= 85) return { label: "Apex", colorVar: "var(--ttd-rarity-4)" };
    if (value >= 60) return { label: "High", colorVar: "var(--ttd-delta-pos)" };
    if (value >= 30) return { label: "Mid", colorVar: "var(--ttd-ink-muted)" };
    return { label: "Low", colorVar: "var(--ttd-ink-muted)" };
  }
  if (value >= 85) return { label: "Cực", colorVar: "var(--ttd-rarity-4)" };
  if (value >= 60) return { label: "Thượng", colorVar: "var(--ttd-delta-pos)" };
  if (value >= 30) return { label: "Trung", colorVar: "var(--ttd-ink-muted)" };
  return { label: "Hạ", colorVar: "var(--ttd-ink-muted)" };
}

/** Looks up a live stat total from `CharacterView.stats` by key. */
export function findStatTotal(data: CharacterView, key: string): number | null {
  const row = data.stats.find((s) => s.key === key);
  return row !== undefined && Number.isFinite(row.total) ? row.total : null;
}

/** Opens the Fight screen directly on its Formation/Diagram Editor tab without triggering a duel. */
export function openFormationBoard(): void {
  navigateToWindow("fight", "", "formation");
}

/** Resolves a verified painted gear/equipment icon URL from slot and item name. */
export function resolveGearIconUrl(slot: string, itemName: string | null): string {
  const hay = `${slot} ${itemName ?? ""}`.toLowerCase();
  if (hay.includes("kiem") || hay.includes("sword") || hay.includes("blade")) {
    return "/assets/icons/items/artifact_phi_kiem.png";
  }
  if (hay.includes("robe") || hay.includes("bao") || hay.includes("giap") || hay.includes("armor")) {
    return "/assets/icons/items/artifact_dao_bao.png";
  }
  if (hay.includes("ring") || hay.includes("nhan")) {
    return "/assets/icons/items/artifact_nhan.png";
  }
  if (hay.includes("jade") || hay.includes("ngoc") || hay.includes("pendant")) {
    return "/assets/icons/items/artifact_ngoc_boi.png";
  }
  if (hay.includes("bell") || hay.includes("chuong")) {
    return "/assets/icons/items/artifact_chuong.png";
  }
  if (hay.includes("diagram") || hay.includes("formation")) {
    return "/assets/icons/items/diagram_manual.png";
  }
  return "/assets/icons/items/treasure_dao_an.png";
}

/** Resolves a verified painted Cong Phap manual icon from element tokens. */
export function resolveCongPhapIconUrl(elements: readonly string[]): string {
  const joined = elements.join(" ").toLowerCase();
  if (joined.includes("hoa") || joined.includes("fire") || joined.includes("hỏa")) {
    return "/assets/icons/items/cong_phap_hoa.png";
  }
  if (joined.includes("moc") || joined.includes("wood") || joined.includes("mộc")) {
    return "/assets/icons/items/cong_phap_moc.png";
  }
  if (joined.includes("thuy") || joined.includes("water") || joined.includes("thủy")) {
    return "/assets/icons/items/cong_phap_thuy.png";
  }
  if (joined.includes("tho") || joined.includes("earth") || joined.includes("thổ")) {
    return "/assets/icons/items/cong_phap_tho.png";
  }
  return "/assets/icons/items/cong_phap_kim.png";
}

/** Resolves a verified painted relationship tie icon URL via shared `resolveTieIcon` (`RC608-P2-27`). */
export function resolveTieIconUrl(relation: string): string {
  return resolveTieIcon(relation);
}

/** Shared dark-wood brass-rimmed icon socket matching v1 parchment panels. */
export function iconSocketStyle(size: number): CSSProperties {
  return {
    width: size,
    height: size,
    flexShrink: 0,
    borderRadius: 3,
    border: "1px solid var(--ttd-brass-line)",
    backgroundColor: "var(--ttd-lacquer-deep)",
    display: "inline-flex",
    alignItems: "center",
    justifyContent: "center",
    overflow: "hidden",
    boxShadow: "inset 0 1px 2px var(--ttd-shadow)",
  };
}

/** Compact warm parchment tile styling for 2-column Thiên Phú / Vitals grids. */
export const PARCHMENT_TILE_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "flex-start",
  gap: 5,
  padding: "4px 5px",
  borderRadius: 3,
  border: "1px solid var(--ttd-parchment-border)",
  backgroundColor: "var(--ttd-parchment-recess)",
  color: "var(--ttd-ink-dark)",
  minWidth: 0,
  boxShadow: "inset 0 1px 0 var(--ttd-parchment-light)",
};

/** Compact section header row with dark-ink gilt title. */
export const PARCHMENT_SUBHEAD_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  justifyContent: "space-between",
  gap: 6,
  paddingBottom: 3,
  borderBottom: "1px solid var(--ttd-parchment-border)",
  fontFamily: "var(--ttd-font-heading)",
  fontSize: "var(--ttd-text-small)",
  fontWeight: 700,
  letterSpacing: "0.04em",
  textTransform: "uppercase",
  color: "var(--ttd-ink-dark)",
};
