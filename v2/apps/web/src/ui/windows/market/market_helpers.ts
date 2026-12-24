/**
 * Readable market title formatters, price-delta pills, and Rosewood card styles.
 *
 * Strictly zero raw `#hex` literals (uses CSS variables from `src/theme/rosewood.css`).
 */

import type { CSSProperties } from "react";
import type { UiLang } from "../../components/index.js";

/** Extracts the sect ID from a market ID such as `mk:s1` -> `s1`. */
export function extractMarketSectId(marketId: string): string | null {
  const m = /^mk:(s\d+)$/i.exec(marketId.trim());
  return m !== null ? (m[1] ?? null) : null;
}

/** Formats a readable market heading so raw internal IDs like `mk:s1` are never displayed. */
export function formatMarketTitle(
  rawName: string,
  marketId: string,
  resolvedSectName: string | null,
  lang: UiLang,
): string {
  const cleanName = rawName.trim();
  if (cleanName.length > 0 && !/^mk:/i.test(cleanName)) {
    return cleanName;
  }
  const suffix = lang === "vi" ? "Phường Thị" : "Market";
  if (resolvedSectName !== null && resolvedSectName.trim().length > 0) {
    return `${resolvedSectName.trim()} · ${suffix}`;
  }
  const sectMatch = /^mk:s(\d+)$/i.exec(marketId.trim());
  if (sectMatch !== null) {
    const num = sectMatch[1] ?? "1";
    return lang === "vi" ? `Phường Thị Tông ${num}` : `Great Seat #${num} Market`;
  }
  if (/^mk:default$/i.test(marketId.trim()) || marketId.trim().length === 0) {
    return lang === "vi" ? "Phường Thị Khu Vực" : "Regional Market";
  }
  return marketId
    .replace(/^mk:/i, "")
    .replace(/[_.-]+/g, " ")
    .replace(/\b\w/g, (ch) => ch.toUpperCase());
}

/** Formats a multiplier price index (`1.00` = baseline) into a delta pill descriptor. */
export function formatPriceDelta(priceIndex: number): {
  readonly label: string;
  readonly colorVar: string;
  readonly borderVar: string;
} {
  if (!Number.isFinite(priceIndex) || Math.abs(priceIndex - 1) < 0.005) {
    return {
      label: "● 0%",
      colorVar: "var(--ttd-bone-muted)",
      borderVar: "var(--ttd-gilt)",
    };
  }
  const pct = Math.round((priceIndex - 1) * 100);
  if (pct > 0) {
    return {
      label: `▲ +${pct}%`,
      colorVar: "var(--ttd-cinnabar-light)",
      borderVar: "var(--ttd-cinnabar-light)",
    };
  }
  return {
    label: `▼ ${pct}%`,
    colorVar: "var(--ttd-jade)",
    borderVar: "var(--ttd-jade)",
  };
}

export const MARKET_CARD_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  justifyContent: "space-between",
  gap: 8,
  padding: "6px 8px",
  border: "1px solid var(--ttd-tile-edge)",
  borderRadius: 4,
  backgroundColor: "var(--ttd-recess)",
  fontSize: "var(--ttd-text-compact)",
};

export const MARKET_ICON_BADGE_STYLE: CSSProperties = {
  width: 28,
  height: 28,
  borderRadius: 3,
  border: "1px solid var(--ttd-gilt)",
  backgroundColor: "var(--ttd-rosewood-elevated)",
  display: "flex",
  alignItems: "center",
  justifyContent: "center",
  flexShrink: 0,
  fontFamily: "var(--ttd-font-heading)",
  fontSize: 13,
  fontWeight: 700,
  color: "var(--ttd-brass)",
};
