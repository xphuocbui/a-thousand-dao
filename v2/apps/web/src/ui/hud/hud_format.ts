/**
 * Pure formatting helpers for the Song-Ming Rosewood HUD matching v1 `hud_readouts.gd`.
 */

import type { CharacterView } from "@ttd/bridge-types";
import { PSEUDO_LOCALE, pseudoTransform } from "../../l10n/index.js";

export interface RealmCurveSpec {
  readonly id: string;
  readonly name: string;
  readonly stage_names: readonly string[];
  readonly levels: readonly [number, number];
  readonly climb_total: number;
  readonly climb_growth?: number;
  readonly base_rate: number;
}

export interface TurnFocusOption {
  readonly id: string;
  readonly labelEn: string;
  readonly labelVi: string;
  readonly labelZh: string;
}

/** Parameterless HUD focus verbs matching v1 `turn_controller.gd` (excludes target-requiring verbs). */
export const TURN_FOCUS_OPTIONS: readonly TurnFocusOption[] = [
  { id: "cultivate", labelEn: "Cultivate", labelVi: "Tu luyện", labelZh: "修炼" },
  { id: "closed_door", labelEn: "Closed-Door", labelVi: "Bế quan", labelZh: "闭关" },
  { id: "explore", labelEn: "Explore", labelVi: "Thám hiểm", labelZh: "探索" },
  { id: "mission", labelEn: "Mission", labelVi: "Nhiệm vụ", labelZh: "历练" },
];

const SEASON_FULL_EN = ["Spring", "Summer", "Autumn", "Winter"] as const;
const SEASON_FULL_VI = ["Xuân", "Hạ", "Thu", "Đông"] as const;
const SEASON_FULL_ZH = ["春", "夏", "秋", "冬"] as const;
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
  "Deity Transformation",
] as const;
const REALM_VI = [
  "Luyện Khí",
  "Trúc Cơ",
  "Kết Đan",
  "Nguyên Anh",
  "Hóa Thần",
] as const;
const REALM_ZH = [
  "炼气",
  "筑基",
  "结丹",
  "元婴",
  "化神",
] as const;
const STAGE_EN = ["Early", "Mid", "Late", "Peak"] as const;
const STAGE_VI = ["Sơ kỳ", "Trung kỳ", "Hậu kỳ", "Đại viên mãn"] as const;
const STAGE_ZH = ["初期", "中期", "后期", "大圆满"] as const;

/** Formats calendar readout cleanly like v1: `"Spring, year 1200"` / `"Xuân, năm 1200"` / `"1200年 · 春"`. */
export function formatDateLong(year: number, season: number, locale: string): string {
  const idx = ((Math.trunc(season) % 4) + 4) % 4;
  if (locale === PSEUDO_LOCALE) {
    return pseudoTransform(`${SEASON_FULL_EN[idx] ?? "Spring"}, year ${year}`);
  }
  if (locale === "vi") {
    return `${SEASON_FULL_VI[idx] ?? "Xuân"}, năm ${year}`;
  }
  if (locale === "zh_CN") {
    return `${year}年 · ${SEASON_FULL_ZH[idx] ?? "春"}`;
  }
  return `${SEASON_FULL_EN[idx] ?? "Spring"}, year ${year}`;
}

const CAST_P1_PORTRAIT_RE = /(\/assets\/portraits\/cast\/[^/]+)__p1\.webp$/i;

/** Strips packaged-desktop excluded `__p1.webp` stage suffix to the guaranteed shipped base cast `.webp` (`IC-W16-M4-03`). */
export function normalizeCastPortraitUrl(url: string | null): string | null {
  if (url === null) return null;
  return CAST_P1_PORTRAIT_RE.test(url) ? url.replace(CAST_P1_PORTRAIT_RE, "$1.webp") : url;
}

/** Returns true when `url` points at a packaged-desktop excluded cast `__p1.webp` asset (`IC-W16-M4-03`). */
export function isCastP1PortraitUrl(url: string | null): boolean {
  return url !== null && CAST_P1_PORTRAIT_RE.test(url);
}

/** Returns the real v1 painted season icon path for season `0..=3`. */
export function seasonIconUrl(season: number): string {
  const idx = ((Math.trunc(season) % 4) + 4) % 4;
  return SEASON_ICONS[idx] ?? "/assets/icons/hud/season_spring.png";
}

/** Formats Spirit Stone purse balance in `"plain"` or Oracle Formula F5 `"graded"` denominations (`RC16-8A-P1-04`). */
export function formatStoneCount(
  amount: number,
  locale: string,
  formatMode: string = "plain",
): string {
  if (!Number.isFinite(amount)) {
    return "0";
  }
  const whole = Math.floor(amount);
  if (formatMode === "graded") {
    const sign = whole < 0 ? "-" : "";
    const mag = Math.abs(whole);
    const units =
      locale === "vi"
        ? (["Hạ", "Trung", "Thượng", "Cực"] as const)
        : locale === "zh_CN"
          ? (["下品", "中品", "上品", "极品"] as const)
          : (["Lower", "Mid", "High", "Supreme"] as const);
    const sep = locale === "zh_CN" ? "" : " ";
    const supreme = Math.floor(mag / 1_000_000);
    const high = Math.floor((mag % 1_000_000) / 10_000);
    const mid = Math.floor((mag % 10_000) / 100);
    const lower = mag % 100;
    const parts: string[] = [];
    if (supreme > 0) parts.push(`${supreme}${sep}${units[3]}`);
    if (high > 0) parts.push(`${high}${sep}${units[2]}`);
    if (mid > 0) parts.push(`${mid}${sep}${units[1]}`);
    if (lower > 0 || parts.length === 0) parts.push(`${lower}${sep}${units[0]}`);
    const out = `${sign}${parts.join(" ")}`;
    return locale === PSEUDO_LOCALE ? pseudoTransform(out) : out;
  }
  const tag = locale === "vi" ? "vi-VN" : locale === "zh_CN" ? "zh-CN" : "en-US";
  return whole.toLocaleString(tag);
}

export type LifespanSeverity = "normal" | "warn" | "urgent";

/** Formats remaining lifespan matching v1 HUD readout (`"104y left"`) with two-tier severity. */
export function formatLifespanLeft(
  age: number,
  lifespanMax: number,
  locale: string,
): { readonly text: string; readonly warning: boolean; readonly severity: LifespanSeverity } {
  const safeMax = Number.isFinite(lifespanMax) && lifespanMax > 0 ? lifespanMax : 0;
  const safeAge = Number.isFinite(age) ? age : 0;
  const rawLeft = safeMax - safeAge;
  const left = Math.max(0, Math.floor(rawLeft));
  const frac = safeMax > 0 ? rawLeft / safeMax : 0;
  const severity: LifespanSeverity =
    safeMax <= 0 || rawLeft <= 0 || frac <= 0.03 || rawLeft <= 5
      ? "urgent"
      : frac <= 0.1
        ? "warn"
        : "normal";
  const text =
    locale === PSEUDO_LOCALE
      ? pseudoTransform(`${left}y left`)
      : locale === "vi"
        ? `Còn ${left}n`
        : locale === "zh_CN"
          ? `剩余 ${left} 年`
          : `${left}y left`;
  return {
    text,
    warning: severity !== "normal",
    severity,
  };
}

function findStatValue(player: CharacterView, statKey: string): number | null {
  const row = player.stats.find((s) => s.key === statKey);
  if (row === undefined || !Number.isFinite(row.total)) {
    return null;
  }
  return row.total;
}

/** Computes live cultivation progress percentage & label from backend `tu_vi_req`/`tu_vi_rate_season`. */
export function formatCultivationHud(
  player: CharacterView | null,
  realms: readonly RealmCurveSpec[],
  locale: string,
): {
  readonly label: string;
  /** Realm plus level (`Qi Refining L3` / `Luyện Khí tầng 3`) in Qi Refining, realm plus stage above it. */
  readonly rankText: string;
  readonly pct: number;
  readonly deltaText: string;
  /** `deltaText` with its unit (`+12.5%/season`). */
  readonly rateText: string;
} {
  if (player === null) {
    const label =
      locale === PSEUDO_LOCALE
        ? pseudoTransform("Awaiting world")
        : locale === "vi"
          ? "Chưa nhập thế giới"
          : locale === "zh_CN"
            ? "等待世界载入"
            : "Awaiting world";
    return { label, rankText: label, pct: 0, deltaText: "", rateText: "" };
  }
  const realmIdx = Math.max(0, Math.min(4, Math.trunc(player.realm_index)));
  const realmWord =
    locale === "vi"
      ? (REALM_VI[realmIdx] ?? player.realm_name)
      : locale === "zh_CN"
        ? (REALM_ZH[realmIdx] ?? player.realm_name)
        : (REALM_EN[realmIdx] ?? player.realm_name);
  const stageIdx = Math.max(0, Math.min(3, Math.trunc(player.stage)));
  const stageWord =
    locale === "vi"
      ? (STAGE_VI[stageIdx] ?? "Sơ kỳ")
      : locale === "zh_CN"
        ? (STAGE_ZH[stageIdx] ?? "初期")
        : (STAGE_EN[stageIdx] ?? "Early");

  const backendReq = findStatValue(player, "tu_vi_req");
  const backendRate = findStatValue(player, "tu_vi_rate_season");
  let req = backendReq;
  let rate = backendRate;
  if (req === null) {
    const spec = realms[Math.max(0, Math.min(realms.length - 1, realmIdx))];
    if (spec !== undefined && spec.climb_total > 0) {
      const m = Math.max(1, Math.trunc(spec.levels[1]) - Math.trunc(spec.levels[0]));
      const growth =
        spec.climb_growth !== undefined && Number.isFinite(spec.climb_growth) && spec.climb_growth > 0
          ? spec.climb_growth
          : 1;
      if (m <= 1) {
        req = spec.climb_total;
      } else if (growth <= 0 || Math.abs(growth - 1) <= 1e-6) {
        req = spec.climb_total / m;
      } else {
        const ratio = Math.pow(growth, 1 / (m - 1));
        const denom = Math.pow(ratio, m) - 1;
        if (Math.abs(ratio - 1) <= 1e-6 || Math.abs(denom) <= 1e-6) {
          req = spec.climb_total / m;
        } else {
          const subIdx = Math.max(0, Math.min(m - 1, Math.trunc(player.level) - Math.trunc(spec.levels[0])));
          const c0 = (spec.climb_total * (ratio - 1)) / denom;
          req = c0 * Math.pow(ratio, subIdx);
        }
      }
      if (rate === null) {
        rate = spec.base_rate;
      }
    }
  }

  let pct = 0;
  let deltaText = "";
  if (req !== null) {
    if (req <= 0) {
      pct = 100;
    } else {
      pct = Math.max(0, Math.min(100, Math.floor((player.tu_vi / req) * 100)));
      if (rate !== null && Number.isFinite(rate) && rate > 0 && pct < 100) {
        deltaText = `+${((rate / req) * 100).toFixed(1)}%`;
      }
    }
  }
  const rawLabel = `${realmWord} · ${stageWord} ${pct}%`;
  const level = Math.max(1, Math.trunc(player.level));
  // Qi Refining (Luyện Khí) is counted in levels (tầng); higher realms are counted in stages.
  const rawRank =
    realmIdx > 0
      ? `${realmWord} · ${stageWord}`
      : locale === "vi"
        ? `${realmWord} tầng ${level}`
        : locale === "zh_CN"
          ? `${realmWord}${level}层`
          : `${realmWord} L${level}`;
  const perSeason = locale === "vi" ? "/mùa" : locale === "zh_CN" ? "/季" : "/season";
  const isPseudo = locale === PSEUDO_LOCALE;
  return {
    label: isPseudo ? pseudoTransform(rawLabel) : rawLabel,
    rankText: isPseudo ? pseudoTransform(rawRank) : rawRank,
    pct,
    deltaText,
    rateText: deltaText.length > 0 ? `${deltaText}${perSeason}` : "",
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
      ...(typeof r["climb_growth"] === "number" && Number.isFinite(r["climb_growth"])
        ? { climb_growth: r["climb_growth"] }
        : {}),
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
  if (locale === PSEUDO_LOCALE) return pseudoTransform(found.labelEn);
  if (locale === "vi") return found.labelVi;
  if (locale === "zh_CN") return found.labelZh;
  return found.labelEn;
}
