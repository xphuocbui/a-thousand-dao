/**
 * Dynamic Era metadata & tooltip formatter for `ObserverClockBar` (`OC11`,
 * matching `src/ui/hud/observer_clock_bar.gd:826-858,1010-1047` and
 * `assets/data/dynamic_ages.json` + `assets/data/observer_mode.json`).
 */

import type { ObserverDashboardView, WorldLegendsView } from "@ttd/bridge-types";
import { uiText, type UiLang } from "../components/panel_styles.js";

export interface DynamicEraDisplayInfo {
  readonly eraId: string;
  readonly label: string;
  readonly startYear: number | null;
  readonly yearsActive: number | null;
  readonly summary: string;
  readonly modifierLines: readonly string[];
  readonly tooltipBody: string;
}

interface EraArchetypeMeta {
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly modifiers: Readonly<Record<string, number>>;
}

const ERA_ARCHETYPE_CATALOG: Readonly<Record<string, EraArchetypeMeta>> = {
  great_compact: {
    en: "Great Compact",
    vi: "Đại Ước Kỷ",
    zh: "大契纪元",
    modifiers: { war_mult: 0.9, peace_mult: 1.1, trade_mult: 1.05 },
  },
  warring_sects: {
    en: "Age of Warring Sects",
    vi: "Chiến Tông Kỷ",
    zh: "宗战纪元",
    modifiers: { war_mult: 1.15, weariness_mult: 0.8, trade_mult: 0.85, crisis_mult: 1.1, arc_martial_mult: 1.2 },
  },
  immortal_ascendance: {
    en: "Immortal Ascendance",
    vi: "Đăng Tiên Kỷ",
    zh: "登仙盛世",
    modifiers: { bt_mult: 1.2, qi_mult: 1.15, cult_mult: 1.15, secret_realm_mult: 1.2 },
  },
  golden_trade: {
    en: "Golden Trade Era",
    vi: "Hoàng Kim Thương Kỷ",
    zh: "黄金商纪",
    modifiers: { war_mult: 0.85, trade_mult: 1.2, crisis_mult: 0.9, peace_mult: 1.1, auction_mult: 1.2 },
  },
  demon_tide: {
    en: "Demon Tide",
    vi: "Ma Triều Kỷ",
    zh: "魔潮纪元",
    modifiers: { war_mult: 1.15, trade_mult: 0.85, qi_mult: 0.9, crisis_mult: 1.2, hazard_mult: 1.2 },
  },
  waning_qi: {
    en: "Age of Waning Qi",
    vi: "Mạt Pháp Linh Suy",
    zh: "灵气枯竭纪",
    modifiers: { war_mult: 1.05, trade_mult: 0.85, bt_mult: 0.82, qi_mult: 0.8, cult_mult: 0.85, ruin_pilgrimage_mult: 1.2 },
  },
  era_wild_age: { en: "The Wild Age", vi: "Hoang Kỷ", zh: "荒纪", modifiers: {} },
  era_first_gates: { en: "Age of First Gates", vi: "Khai Môn Kỷ", zh: "开门纪", modifiers: {} },
  era_seven_seats: { en: "Age of Seven Seats", vi: "Thất Tọa Kỷ", zh: "七座纪", modifiers: {} },
  era_north_star_compact: { en: "North Star Compact", vi: "Bắc Thần Kỷ", zh: "北辰纪", modifiers: {} },
  era_broken_halberds: { en: "War of Broken Halberds", vi: "Chiết Kích Chi Chiến", zh: "折戟之战", modifiers: {} },
  era_vein_wars: { en: "Age of Vein Wars", vi: "Tranh Mạch Kỷ", zh: "争脉纪", modifiers: {} },
};

const MODIFIER_LABELS: Readonly<Record<string, readonly [string, string, string]>> = {
  war_mult: ["Sect wars", "Chiến sự tông môn", "宗门战事"],
  weariness_mult: ["War weariness", "Mệt mỏi chiến tranh", "厌战度"],
  trade_mult: ["Trade flow", "Giao thương", "商贸流量"],
  bt_mult: ["Breakthrough pace", "Tốc độ đột phá", "破境机率"],
  qi_mult: ["Ambient Spirit Qi", "Linh khí thiên địa", "天地灵气"],
  crisis_mult: ["Crisis frequency", "Tần suất đại kiếp", "危机频次"],
  cult_mult: ["Cultivation speed", "Tốc độ tu luyện", "修炼效率"],
  peace_mult: ["Peace treaties", "Hòa ước", "和平倾向"],
  arc_martial_mult: ["Martial dramas", "Biến cố võ đấu", "斗法事变"],
  secret_realm_mult: ["Secret domains", "Bí cảnh xuất thế", "秘境现世"],
  auction_mult: ["Grand auctions", "Đại đấu giá", "盛大拍卖"],
  hazard_mult: ["Frontier hazards", "Hiểm họa biên cương", "边疆险境"],
  ruin_pilgrimage_mult: ["Ruin delves", "Thám hiểm di tích", "遗迹探秘"],
};

function formatEraModifiers(modifiers: Readonly<Record<string, number>>, lang: UiLang): string[] {
  const lines: string[] = [];
  for (const [key, mult] of Object.entries(modifiers)) {
    const pct = Math.round((mult - 1.0) * 100);
    if (pct === 0) continue;
    const spec = MODIFIER_LABELS[key];
    const name = spec !== undefined ? uiText(lang, spec[0], spec[1], spec[2]) : key.replace(/_/g, " ");
    const sign = pct > 0 ? "+" : "";
    lines.push(`${name}: ${sign}${pct}%`);
  }
  return lines;
}

/**
 * Resolves the active Dynamic Era from `WorldLegendsView` (authoritative timeline)
 * and `ObserverDashboardView.active_era_id` — NEVER falls back to `storyteller_preset`.
 */
export function resolveActiveDynamicEra(
  observerData: ObserverDashboardView | null,
  legendsData: WorldLegendsView | null,
  currentYear: number | null,
  lang: UiLang,
): DynamicEraDisplayInfo {
  const ongoingLegendEra =
    legendsData?.eras.find((e) => e.end_year === null) ??
    legendsData?.eras[legendsData.eras.length - 1] ??
    null;

  const rawEraId =
    ongoingLegendEra?.era_id?.trim() ||
    observerData?.active_era_id?.trim() ||
    "great_compact";
  const normKey = rawEraId.toLowerCase();
  const meta = ERA_ARCHETYPE_CATALOG[normKey];

  const dtoName = observerData?.active_era_name?.trim() ?? "";
  const label =
    dtoName.length > 0
      ? dtoName
      : ongoingLegendEra !== null && ongoingLegendEra.name.trim().length > 0
        ? ongoingLegendEra.name.trim()
        : meta !== undefined
          ? uiText(lang, meta.en, meta.vi, meta.zh)
          : rawEraId
              .replace(/^era_/, "")
              .split("_")
              .filter((p) => p.length > 0)
              .map((p) => p.charAt(0).toUpperCase() + p.slice(1))
              .join(" ");

  const startYear = observerData?.active_era_start_year ?? ongoingLegendEra?.start_year ?? null;
  const yearNow = currentYear ?? observerData?.year ?? legendsData?.year ?? null;
  const yearsActive =
    typeof observerData?.active_era_years_active === "number"
      ? Math.max(0, Math.round(observerData.active_era_years_active))
      : startYear !== null && yearNow !== null
        ? Math.max(0, Math.round(yearNow - startYear))
        : null;

  const summary = ongoingLegendEra?.summary?.trim() ?? "";
  const dtoModifiers = observerData?.active_era_modifiers ?? null;
  const modifierLines =
    Array.isArray(dtoModifiers) && dtoModifiers.length > 0
      ? dtoModifiers.map((m) => {
          const spec = MODIFIER_LABELS[m.key];
          const name = spec !== undefined ? uiText(lang, spec[0], spec[1], spec[2]) : m.key.replace(/_/g, " ");
          return `${name}: ${m.label}`;
        })
      : meta !== undefined
        ? formatEraModifiers(meta.modifiers, lang)
        : [];

  const parts: string[] = [];
  if (startYear !== null && yearsActive !== null) {
    parts.push(
      uiText(
        lang,
        `Active since Year ${startYear} (${yearsActive} yr active)`,
        `Bắt đầu từ Năm ${startYear} (${yearsActive} năm)`,
        `始于第 ${startYear} 年（已历 ${yearsActive} 年）`,
      ),
    );
  }
  if (summary.length > 0) parts.push(summary);
  if (modifierLines.length > 0) {
    parts.push(modifierLines.join(" · "));
  }
  parts.push(
    uiText(
      lang,
      "Click to open World Legends → Chronicle Ledger.",
      "Nhấp để mở Sử Ký Thế Giới → Biên Niên Sổ.",
      "点击打开世间传说 → 纪年名录。",
    ),
  );

  return {
    eraId: rawEraId,
    label,
    startYear,
    yearsActive,
    summary,
    modifierLines,
    tooltipBody: parts.join("\n"),
  };
}
