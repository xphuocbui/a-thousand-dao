/**
 * Shared Song-Ming Rosewood + Warm Parchment semantic style helpers and formatters.
 *
 * Strictly references custom properties defined in `src/theme/rosewood.css` —
 * zero raw `#hex` literals anywhere in `src/ui/components/` or `src/ui/windows/`.
 *
 * Context-aware `--ttd-surface-*` tokens ensure every ledger window inside
 * `.ttd-parchment-window` inherits warm cream parchment + dark espresso ink,
 * while dark celestial/lacquer overlays (Dao Do, Fight, Game Menu) keep high-contrast
 * dark lacquer surfaces. Explicit `PANEL_*_STYLE` helpers always use the warm
 * parchment palette directly for Wave 6 window overhauls.
 */

import type { CSSProperties } from "react";
import { trUiText } from "../../l10n/index.js";

export type UiLang = "en" | "vi" | "zh_CN";

const REALM_NAMES_EN = [
  "Qi Refining",
  "Foundation Establishment",
  "Golden Core",
  "Nascent Soul",
  "Spirit Severing",
] as const;

const REALM_NAMES_VI = [
  "Luyện Khí",
  "Trúc Cơ",
  "Kết Đan",
  "Nguyên Anh",
  "Hóa Thần",
] as const;

const SEASON_NAMES_EN = ["Spring", "Summer", "Autumn", "Winter"] as const;
const SEASON_NAMES_VI = ["Xuân", "Hạ", "Thu", "Đông"] as const;

/** Picks English, Vietnamese, or Simplified Chinese UI copy strictly from the active locale. */
export function uiText(lang: UiLang, en: string, vi: string, zh?: string): string {
  return trUiText(lang, en, vi, zh);
}

/** Formats a numeric Linh Thach balance cleanly with tabular digits. */
export function formatLt(value: number): string {
  if (!Number.isFinite(value)) {
    return "0 LT";
  }
  const abs = Math.abs(value);
  if (abs >= 1_000_000) {
    return `${(value / 1_000_000).toFixed(2)}M LT`;
  }
  if (abs >= 10_000) {
    return `${(value / 1_000).toFixed(1)}K LT`;
  }
  return `${value.toLocaleString("en-US", { maximumFractionDigits: abs >= 100 ? 0 : 1 })} LT`;
}

/** Formats a compact numeric figure without currency suffix. */
export function formatNum(value: number, maxDigits = 1): string {
  if (!Number.isFinite(value)) {
    return "0";
  }
  return value.toLocaleString("en-US", { maximumFractionDigits: maxDigits });
}

/** Formats a cultivation realm index (`0..=4`) using localized names. */
export function formatRealm(realmIndex: number, lang: UiLang = "en"): string {
  const idx = Math.max(0, Math.min(4, Math.trunc(realmIndex)));
  return lang === "vi" ? (REALM_NAMES_VI[idx] ?? `Cảnh ${idx}`) : (REALM_NAMES_EN[idx] ?? `Realm ${idx}`);
}

/** Formats a seasonal index (`0..=3`) using localized labels. */
export function formatSeason(season: number, lang: UiLang = "en"): string {
  const idx = ((Math.trunc(season) % 4) + 4) % 4;
  return lang === "vi" ? (SEASON_NAMES_VI[idx] ?? "Xuân") : (SEASON_NAMES_EN[idx] ?? "Spring");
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

/** Maps item rarity tier (`0..=5`) onto semantic color CSS variables. */
export function rarityColorVar(rarity: number): string {
  if (rarity >= 5) return "var(--ttd-cinnabar-light)";
  if (rarity >= 4) return "var(--ttd-amber-wood)";
  if (rarity >= 3) return "var(--ttd-brass)";
  if (rarity >= 2) return "var(--ttd-player-wood)";
  if (rarity >= 1) return "var(--ttd-jade)";
  return "var(--ttd-bone-muted)";
}

/** Maps item rarity tier (`0..=5`) onto localized tier labels. */
export function rarityLabel(rarity: number, lang: UiLang = "en"): string {
  if (lang === "vi") {
    const names = ["Phàm", "Linh", "Huyền", "Địa", "Thiên", "Tiên"];
    return names[Math.max(0, Math.min(5, Math.trunc(rarity)))] ?? "Phàm";
  }
  const names = ["Mortal", "Spirit", "Mystic", "Earth", "Heaven", "Immortal"];
  return names[Math.max(0, Math.min(5, Math.trunc(rarity)))] ?? "Mortal";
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
 * Context-Aware Shared Styles (Parchment inside side panels, Lacquer outside)
 * ========================================================================= */

export const SECTION_STYLE: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  gap: 8,
  padding: "8px 10px",
  border: "1px solid var(--ttd-surface-border)",
  borderRadius: 4,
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
  borderRadius: 3,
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
  borderRadius: 3,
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
  borderRadius: 3,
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
 * Explicit Warm Parchment Panel Helpers (Wave 6 Window Standard)
 * ========================================================================= */

export const PANEL_SECTION_STYLE: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  gap: 8,
  padding: "8px 10px",
  border: "1px solid var(--ttd-sepia-line)",
  borderRadius: 4,
  backgroundColor: "var(--ttd-parchment-card)",
  color: "var(--ttd-ink-dark)",
};

export const PANEL_CARD_STYLE: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  gap: 6,
  padding: "8px 10px",
  border: "1px solid var(--ttd-parchment-border)",
  borderRadius: 3,
  backgroundColor: "var(--ttd-parchment-light)",
  color: "var(--ttd-ink-dark)",
};

export const PANEL_KPI_STYLE: CSSProperties = {
  padding: "5px 8px",
  border: "1px solid var(--ttd-parchment-border)",
  borderRadius: 3,
  backgroundColor: "var(--ttd-parchment-recess)",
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
  padding: "5px 10px",
  borderRadius: 3,
  border: "1px solid var(--ttd-sepia-line)",
  backgroundColor: "var(--ttd-parchment-tab)",
  color: "var(--ttd-ink-dark)",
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
  borderRadius: 3,
  border: "1px solid var(--ttd-sepia-line)",
  backgroundColor: "var(--ttd-parchment-tab)",
  color: "var(--ttd-ink-dark)",
  fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-compact)",
  fontWeight: 600,
  cursor: "pointer",
  whiteSpace: "nowrap",
};

export const PANEL_TAB_ACTIVE_STYLE: CSSProperties = {
  ...PANEL_TAB_STYLE,
  borderColor: "var(--ttd-brass-bright)",
  backgroundColor: "var(--ttd-tab-active-bg)",
  color: "var(--ttd-tab-active-fg)",
};
