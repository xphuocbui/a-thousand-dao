/**
 * Pure formatting helpers for the Song-Ming Rosewood HUD matching v1 `hud_readouts.gd`.
 */

import type { CharacterView } from "@ttd/bridge-types";

export interface RealmCurveSpec {
  readonly id: string;
  readonly name: string;
  readonly stage_names: readonly string[];
  readonly levels: readonly [number, number];
  readonly climb_total: number;
  readonly base_rate: number;
}

export interface TurnFocusOption {
  readonly id: string;
  readonly labelEn: string;
  readonly labelVi: string;
}

export const TURN_FOCUS_OPTIONS: readonly TurnFocusOption[] = [
  { id: "cultivate", labelEn: "Cultivate", labelVi: "Tu luyện" },
  { id: "closed_door", labelEn: "Closed-Door", labelVi: "Bế quan" },
  { id: "explore", labelEn: "Explore", labelVi: "Thám hiểm" },
  { id: "mission", labelEn: "Mission", labelVi: "Nhiệm vụ" },
  { id: "travel", labelEn: "Travel", labelVi: "Du hành" },
  { id: "draw_talisman", labelEn: "Talisman", labelVi: "Chế phù" },
  { id: "retreat_until_ripe", labelEn: "Retreat", labelVi: "Tĩnh tu" },
];

const SEASON_FULL_EN = ["Spring", "Summer", "Autumn", "Winter"] as const;
const SEASON_FULL_VI = ["Xuân", "Hạ", "Thu", "Đông"] as const;
const SEASON_ICONS = [
  "/assets/icons/hud/season_spring.png",
  "/assets/icons/hud/season_summer.png",
  "/assets/icons/hud/season_autumn.png",
  "/assets/icons/hud/season_winter.png",
] as const;

const REALM_EN = [
  "Qi Refining",
  "Foundation Establishment",
  "Golden Core",
  "Nascent Soul",
  "Spirit Severing",
] as const;
const REALM_VI = [
  "Luyện Khí",
  "Trúc Cơ",
  "Kết Đan",
  "Nguyên Anh",
  "Hóa Thần",
] as const;
const STAGE_EN = ["Early", "Mid", "Late", "Peak"] as const;
const STAGE_VI = ["Sơ kỳ", "Trung kỳ", "Hậu kỳ", "Đại viên mãn"] as const;

/** Formats calendar readout cleanly like v1: `"Spring, year 1200"` / `"Xuân, năm 1200"`. */
export function formatDateLong(year: number, season: number, locale: string): string {
  const idx = ((Math.trunc(season) % 4) + 4) % 4;
  if (locale === "vi") {
    return `${SEASON_FULL_VI[idx] ?? "Xuân"}, năm ${year}`;
  }
  return `${SEASON_FULL_EN[idx] ?? "Spring"}, year ${year}`;
}

/** Returns the real v1 painted season icon path for season `0..=3`. */
export function seasonIconUrl(season: number): string {
  const idx = ((Math.trunc(season) % 4) + 4) % 4;
  return SEASON_ICONS[idx] ?? "/assets/icons/hud/season_spring.png";
}

/** Formats Spirit Stone purse balance with thousands separators matching v1 HUD readout. */
export function formatStoneCount(amount: number, locale: string): string {
  if (!Number.isFinite(amount)) {
    return "0";
  }
  const whole = Math.floor(amount);
  return whole.toLocaleString(locale === "vi" ? "vi-VN" : "en-US");
}

/** Formats remaining lifespan matching v1 HUD readout (`"104y left"`). */
export function formatLifespanLeft(
  age: number,
  lifespanMax: number,
  locale: string,
): { readonly text: string; readonly warning: boolean } {
  const safeMax = Number.isFinite(lifespanMax) && lifespanMax > 0 ? lifespanMax : 0;
  const safeAge = Number.isFinite(age) ? age : 0;
  const left = Math.max(0, Math.floor(safeMax - safeAge));
  const warning = safeMax > 0 && (safeMax - safeAge) / safeMax <= 0.1;
  return {
    text: locale === "vi" ? `Còn ${left}n` : `${left}y left`,
    warning,
  };
}

/** Computes live cultivation progress percentage & label from `CharacterView` + data curve. */
export function formatCultivationHud(
  player: CharacterView | null,
  realms: readonly RealmCurveSpec[],
  locale: string,
): {
  readonly label: string;
  readonly pct: number;
  readonly deltaText: string;
} {
  if (player === null) {
    return {
      label: locale === "vi" ? "Chưa nhập thế giới" : "Awaiting world",
      pct: 0,
      deltaText: "",
    };
  }
  const realmIdx = Math.max(0, Math.min(4, Math.trunc(player.realm_index)));
  const realmWord =
    locale === "vi"
      ? (REALM_VI[realmIdx] ?? player.realm_name)
      : (REALM_EN[realmIdx] ?? player.realm_name);
  const stageIdx = Math.max(0, Math.min(3, Math.trunc(player.stage)));
  const stageWord =
    locale === "vi" ? (STAGE_VI[stageIdx] ?? "Sơ kỳ") : (STAGE_EN[stageIdx] ?? "Early");
  const spec = realms[Math.max(0, Math.min(realms.length - 1, Math.trunc(player.realm_index)))];
  let pct = 0;
  let deltaText = "";
  if (spec !== undefined && spec.climb_total > 0) {
    const levelSpan = Math.max(1, spec.levels[1] - spec.levels[0] + 1);
    const perLevel = spec.climb_total / levelSpan;
    if (perLevel > 0) {
      pct = Math.max(0, Math.min(100, Math.floor(((player.tu_vi % perLevel) / perLevel) * 100)));
      const estRate = spec.base_rate / perLevel;
      if (Number.isFinite(estRate) && estRate > 0) {
        deltaText = `+${(estRate * 100).toFixed(1)}%`;
      }
    }
  }
  return {
    label: `${realmWord} · ${stageWord} ${pct}%`,
    pct,
    deltaText,
  };
}

/** Parses `cultivation_realms.json` safely into `RealmCurveSpec[]`. */
export function parseRealmCurves(raw: unknown): readonly RealmCurveSpec[] {
  if (typeof raw !== "object" || raw === null) {
    return [];
  }
  const list = (raw as { realms?: unknown }).realms;
  if (!Array.isArray(list)) {
    return [];
  }
  const out: RealmCurveSpec[] = [];
  for (const item of list) {
    if (typeof item !== "object" || item === null) {
      continue;
    }
    const r = item as Record<string, unknown>;
    const lv = Array.isArray(r["levels"]) ? r["levels"] : [1, 10];
    out.push({
      id: typeof r["id"] === "string" ? r["id"] : "",
      name: typeof r["name"] === "string" ? r["name"] : "",
      stage_names: Array.isArray(r["stage_names"])
        ? r["stage_names"].filter((s): s is string => typeof s === "string")
        : [],
      levels: [Number(lv[0] ?? 1), Number(lv[1] ?? 10)],
      climb_total: Number(r["climb_total"] ?? 0),
      base_rate: Number(r["base_rate"] ?? 0),
    });
  }
  return out;
}

/** Resolves localized turn focus option display label. */
export function turnFocusLabel(focusId: string, locale: string): string {
  const found = TURN_FOCUS_OPTIONS.find((opt) => opt.id === focusId) ?? TURN_FOCUS_OPTIONS[0];
  if (found === undefined) {
    return "Cultivate";
  }
  return locale === "vi" ? found.labelVi : found.labelEn;
}
