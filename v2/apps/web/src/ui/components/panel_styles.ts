/**
 * Shared Song-Ming Rosewood + Warm Parchment semantic style helpers and formatters.
 *
 * Strictly references custom properties defined in `src/theme/rosewood.css` and
 * `src/theme/panel_v1_clone.css` — zero raw `#hex` literals anywhere in `src/ui/`.
 *
 * Uses v1 `illustrated.gd` `2px` woodcut corners, corrected `PAPER` (`--ttd-parchment-card`)
 * lighter than `GROUND` (`--ttd-parchment-base`), dark R-3 mahogany tab styling, and
 * filigree brass rule helpers.
 */

import type { CSSProperties } from "react";
import { PSEUDO_LOCALE, getDefaultUiL10nStore, pseudoTransform, trUiText } from "../../l10n/index.js";
import { formatStoneCount } from "../hud/hud_format.js";
import { getCachedPersistedSettings } from "../settings/settings_helpers.js";

export type UiLang = "en" | "vi" | "zh_CN" | typeof PSEUDO_LOCALE;

const REALM_NAMES_EN = [
  "Qi Refining",
  "Foundation Establishment",
  "Golden Core",
  "Nascent Soul",
  "Deity Transformation",
] as const;

const REALM_NAMES_VI = [
  "Luyện Khí",
  "Trúc Cơ",
  "Kết Đan",
  "Nguyên Anh",
  "Hóa Thần",
] as const;

const REALM_NAMES_ZH = [
  "炼气",
  "筑基",
  "结丹",
  "元婴",
  "化神",
] as const;

const SEASON_NAMES_EN = ["Spring", "Summer", "Autumn", "Winter"] as const;
const SEASON_NAMES_VI = ["Xuân", "Hạ", "Thu", "Đông"] as const;
const SEASON_NAMES_ZH = ["春", "夏", "秋", "冬"] as const;

/** Picks English, Vietnamese, or Simplified Chinese UI copy strictly from the active locale. */
export function uiText(lang: UiLang, en: string, vi: string, zh?: string): string {
  return trUiText(lang, en, vi, zh);
}

function intlTagFor(lang?: UiLang): string {
  const code = lang ?? getDefaultUiL10nStore()?.activeLocale() ?? "en";
  if (code === "vi") return "vi-VN";
  if (code === "zh_CN") return "zh-CN";
  return "en-US";
}

/** Formats a numeric Linh Thach balance cleanly with locale-aware tabular digits, honoring `"graded"` format (`RC16-8A-P1-04`). */
export function formatLt(value: number, lang?: UiLang, formatMode?: string): string {
  const code = lang ?? getDefaultUiL10nStore()?.activeLocale() ?? "en";
  const unit = code === "zh_CN" ? "灵石" : "LT";
  if (!Number.isFinite(value)) {
    return `0 ${unit}`;
  }
  const activeMode = formatMode ?? getCachedPersistedSettings().spirit_stone_format ?? "plain";
  if (activeMode === "graded") {
    return formatStoneCount(value, code, "graded");
  }
  const abs = Math.abs(value);
  if (abs >= 1_000_000) {
    if (code === "zh_CN") return `${(value / 1_000_000).toFixed(2)}百万 ${unit}`;
    if (code === "vi") return `${(value / 1_000_000).toFixed(2)}Tr ${unit}`;
    return `${(value / 1_000_000).toFixed(2)}M ${unit}`;
  }
  if (abs >= 10_000) {
    if (code === "zh_CN") return `${(value / 10_000).toFixed(1)}万 ${unit}`;
    if (code === "vi") return `${(value / 1_000).toFixed(1)}N ${unit}`;
    return `${(value / 1_000).toFixed(1)}K ${unit}`;
  }
  return `${value.toLocaleString(intlTagFor(lang), { maximumFractionDigits: abs >= 100 ? 0 : 1 })} ${unit}`;
}

/** Formats a compact numeric figure without currency suffix using the active locale. */
export function formatNum(value: number, maxDigits = 1, lang?: UiLang): string {
  if (!Number.isFinite(value)) {
    return "0";
  }
  return value.toLocaleString(intlTagFor(lang), { maximumFractionDigits: maxDigits });
}

/** Formats a cultivation realm index (`0..=4`) using localized names. */
export function formatRealm(realmIndex: number, lang: UiLang = "en"): string {
  const idx = Math.max(0, Math.min(4, Math.trunc(realmIndex)));
  if (lang === "vi") return REALM_NAMES_VI[idx] ?? `Cảnh ${idx}`;
  if (lang === "zh_CN") return REALM_NAMES_ZH[idx] ?? `境界 ${idx}`;
  const en = REALM_NAMES_EN[idx] ?? `Realm ${idx}`;
  return lang === PSEUDO_LOCALE ? pseudoTransform(en) : en;
}

/** Formats a seasonal index (`0..=3`) using localized labels. */
export function formatSeason(season: number, lang: UiLang = "en"): string {
  const idx = ((Math.trunc(season) % 4) + 4) % 4;
  if (lang === "vi") return SEASON_NAMES_VI[idx] ?? "Xuân";
  if (lang === "zh_CN") return SEASON_NAMES_ZH[idx] ?? "春";
  const en = SEASON_NAMES_EN[idx] ?? "Spring";
  return lang === PSEUDO_LOCALE ? pseudoTransform(en) : en;
}

/** Turns a snake_case or dotted identifier into clean display text without mangling Unicode. */
export function humanizeSlug(raw: string): string {
  const trimmed = raw.trim();
  if (trimmed.length === 0) {
    return "";
  }
  if (
    /\s/.test(trimmed) ||
    /\P{ASCII}/u.test(trimmed) ||
    (/[A-Z]/.test(trimmed) && !trimmed.includes("_"))
  ) {
    return trimmed;
  }
  const normalized = trimmed.replace(/[._:/-]+/g, " ").trim();
  if (normalized.length === 0) {
    return "";
  }
  return normalized
    .split(/\s+/)
    .map((word) => word.charAt(0).toUpperCase() + word.slice(1))
    .join(" ");
}

/** Maps item rarity tier (`0..=5`) directly onto `--ttd-rarity-0..5` theme tokens (RC508-P2-16). */
export function rarityColorVar(rarity: number): string {
  const idx = Math.max(0, Math.min(5, Math.trunc(rarity)));
  return `var(--ttd-rarity-${idx})`;
}

/** Maps item rarity tier (`0..=5`) onto localized tier labels. */
export function rarityLabel(rarity: number, lang: UiLang = "en"): string {
  const idx = Math.max(0, Math.min(5, Math.trunc(rarity)));
  if (lang === "vi") {
    const names = ["Phàm", "Linh", "Huyền", "Địa", "Thiên", "Tiên"];
    return names[idx] ?? "Phàm";
  }
  if (lang === "zh_CN") {
    const names = ["凡", "灵", "玄", "地", "天", "仙"];
    return names[idx] ?? "凡";
  }
  const names = ["Mortal", "Spirit", "Mystic", "Earth", "Heaven", "Immortal"];
  const en = names[idx] ?? "Mortal";
  return lang === PSEUDO_LOCALE ? pseudoTransform(en) : en;
}

/** Maps diplomatic status onto semantic color CSS variables. */
export function diplomacyColorVar(status: string): string {
  switch (status.toLowerCase()) {
    case "war":
      return "var(--ttd-cinnabar-light)";
    case "rival":
      return "var(--ttd-foe-wood)";
    case "ally":
      return "var(--ttd-jade)";
    case "truce":
      return "var(--ttd-amber-wood)";
    default:
      return "var(--ttd-bone-muted)";
  }
}

/* =========================================================================
 * Context-Aware Shared Styles (2px woodcut corners, PAPER lighter than GROUND)
 * ========================================================================= */

export const FILIGREE_RULE_STYLE: CSSProperties = {
  display: "block",
  width: "100%",
  height: 10,
  backgroundImage: 'url("/assets/ui/ornaments/divider_brass_filigree.png")',
  backgroundRepeat: "no-repeat",
  backgroundPosition: "center",
  backgroundSize: "contain",
  border: 0,
  margin: 0,
  flexShrink: 0,
};

export const SECTION_STYLE: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  gap: 8,
  padding: "8px 10px",
  border: "1px solid var(--ttd-surface-border)",
  borderRadius: 2,
  backgroundColor: "var(--ttd-surface-card)",
  color: "var(--ttd-surface-ink)",
};

export const SECTION_TITLE_STYLE: CSSProperties = {
  margin: 0,
  fontFamily: "var(--ttd-font-heading)",
  fontSize: "var(--ttd-text-large)",
  fontWeight: 600,
  color: "var(--ttd-surface-heading)",
  letterSpacing: "0.02em",
  display: "flex",
  alignItems: "center",
  justifyContent: "space-between",
  gap: 8,
};

export const SUBTLE_LABEL_STYLE: CSSProperties = {
  fontSize: "var(--ttd-text-xs)",
  color: "var(--ttd-surface-muted)",
  textTransform: "uppercase",
  letterSpacing: "0.04em",
};

export const STAT_GRID_STYLE: CSSProperties = {
  display: "grid",
  gridTemplateColumns: "repeat(2, minmax(0, 1fr))",
  gap: 6,
  fontVariantNumeric: "tabular-nums",
};

export const KPI_BOX_STYLE: CSSProperties = {
  padding: "5px 8px",
  border: "1px solid var(--ttd-surface-divider)",
  borderRadius: 2,
  backgroundColor: "var(--ttd-surface-recess)",
  display: "flex",
  flexDirection: "column",
  gap: 2,
  minWidth: 0,
  color: "var(--ttd-surface-ink)",
};

export const KPI_VALUE_STYLE: CSSProperties = {
  fontSize: "var(--ttd-text-small)",
  fontWeight: 600,
  color: "var(--ttd-surface-accent)",
  overflow: "hidden",
  textOverflow: "ellipsis",
  whiteSpace: "nowrap",
};

export const PILL_BADGE_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  padding: "1px 6px",
  borderRadius: 2,
  border: "1px solid var(--ttd-surface-border)",
  backgroundColor: "var(--ttd-surface-badge-bg)",
  fontSize: "var(--ttd-text-xs)",
  color: "var(--ttd-surface-badge-fg)",
  whiteSpace: "nowrap",
  lineHeight: 1.35,
};

export const FILTER_ROW_STYLE: CSSProperties = {
  display: "flex",
  flexWrap: "wrap",
  alignItems: "center",
  gap: 4,
};

export const LIST_STACK_STYLE: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  gap: 8,
};

export const NOTICE_STYLE: CSSProperties = {
  padding: "6px 8px",
  borderRadius: 2,
  border: "1px solid var(--ttd-surface-border)",
  backgroundColor: "var(--ttd-surface-recess)",
  fontSize: "var(--ttd-text-compact)",
  color: "var(--ttd-surface-ink)",
};

export const ERROR_NOTICE_STYLE: CSSProperties = {
  ...NOTICE_STYLE,
  borderColor: "var(--ttd-brass-bright)",
  backgroundColor: "var(--ttd-crimson-lacquer)",
  color: "var(--ttd-gold-text)",
};

export const TABLE_STYLE: CSSProperties = {
  width: "100%",
  borderCollapse: "collapse",
  fontSize: "var(--ttd-text-compact)",
  fontVariantNumeric: "tabular-nums",
};

export const TABLE_CELL_STYLE: CSSProperties = {
  padding: "4px 6px",
  borderBottom: "1px solid var(--ttd-surface-divider)",
  textAlign: "left",
  verticalAlign: "middle",
};

/* =========================================================================
 * Explicit Warm Matte Parchment Panel Helpers (v1 PAPER #e3d4ae vs GROUND #d9c9a3)
 * ========================================================================= */

export const PANEL_SECTION_STYLE: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  gap: 8,
  padding: "8px 10px",
  border: "1px solid var(--ttd-sepia-line)",
  borderRadius: 2,
  backgroundColor: "var(--ttd-parchment-card)",
  color: "var(--ttd-ink-dark)",
};

export const PANEL_CARD_STYLE: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  gap: 6,
  padding: "8px 10px",
  border: "1px solid var(--ttd-parchment-border)",
  borderRadius: 2,
  backgroundColor: "var(--ttd-parchment-card)",
  color: "var(--ttd-ink-dark)",
};

export const PANEL_KPI_STYLE: CSSProperties = {
  padding: "5px 8px",
  border: "1px solid var(--ttd-parchment-border)",
  borderRadius: 2,
  backgroundColor: "var(--ttd-parchment-base)",
  color: "var(--ttd-ink-dark)",
  display: "flex",
  flexDirection: "column",
  gap: 2,
  minWidth: 0,
};

export const PANEL_BUTTON_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  justifyContent: "center",
  gap: 6,
  padding: "4px 10px",
  borderRadius: 2,
  border: "1px solid var(--ttd-brass-line)",
  backgroundColor: "var(--ttd-lacquer-bg)",
  color: "var(--ttd-gold-text)",
  fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-compact)",
  fontWeight: 600,
  cursor: "pointer",
};

export const PANEL_BUTTON_ACTIVE_STYLE: CSSProperties = {
  ...PANEL_BUTTON_STYLE,
  borderColor: "var(--ttd-brass-bright)",
  backgroundColor: "var(--ttd-tab-active-bg)",
  color: "var(--ttd-tab-active-fg)",
};

export const PANEL_TAB_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  gap: 5,
  padding: "4px 10px",
  borderRadius: 2,
  border: "1px solid var(--ttd-brass-line)",
  backgroundColor: "var(--ttd-lacquer-header)",
  color: "var(--ttd-gold-text)",
  fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-compact)",
  fontWeight: 600,
  cursor: "pointer",
  whiteSpace: "nowrap",
};

export const PANEL_TAB_ACTIVE_STYLE: CSSProperties = {
  ...PANEL_TAB_STYLE,
  borderColor: "var(--ttd-brass-bright)",
  borderTopWidth: 2,
  borderBottomWidth: 2,
  borderTopColor: "var(--ttd-gold-underline)",
  borderBottomColor: "var(--ttd-gold-underline)",
  backgroundColor: "var(--ttd-tab-active-bg)",
  color: "var(--ttd-tab-active-fg)",
};
