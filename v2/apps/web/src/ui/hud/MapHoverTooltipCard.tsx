/**
 * Multi-line Song-Ming Rosewood hover tooltip card anchored above the bottom-right
 * End Turn dock (`V04` F12). Preserves `data-testid="map-hover-label"` while upgrading
 * the single-line pill into a framed title + province subtitle card.
 *
 * Strictly uses Rosewood CSS custom properties (ZERO raw `#hex`, ZERO `three`).
 */

import type { CSSProperties } from "react";

export interface MapHoverTooltipCardProps {
  readonly hoverLabel: string;
  readonly locale?: string;
}

const CARD_STYLE: CSSProperties = {
  position: "absolute",
  bottom: "calc(100% + 6px)",
  right: 0,
  minWidth: 164,
  maxWidth: 300,
  padding: "6px 9px",
  borderRadius: 4,
  backgroundColor: "var(--ttd-lacquer-translucent)",
  border: "1.5px solid var(--ttd-brass-bright)",
  boxShadow: "inset 0 0 0 1px var(--ttd-kit-inset-brass-soft), 0 8px 20px var(--ttd-shadow)",
  color: "var(--ttd-gold-text)",
  fontFamily: "var(--ttd-font-body)",
  display: "flex",
  flexDirection: "column",
  gap: 2,
  pointerEvents: "none",
};

const TITLE_STYLE: CSSProperties = {
  fontSize: "var(--ttd-text-compact)",
  fontWeight: 700,
  color: "var(--ttd-gold-tab)",
  overflow: "hidden",
  textOverflow: "ellipsis",
  whiteSpace: "nowrap",
};

const SUB_STYLE: CSSProperties = {
  fontSize: "var(--ttd-text-xs)",
  color: "var(--ttd-bone-muted)",
  overflow: "hidden",
  textOverflow: "ellipsis",
  whiteSpace: "nowrap",
};

const HINT_STYLE: CSSProperties = {
  marginTop: 2,
  paddingTop: 2,
  borderTop: "1px solid var(--ttd-rail-divider)",
  fontSize: "var(--ttd-text-xs)",
  color: "var(--ttd-outliner-collapse-fg)",
  whiteSpace: "nowrap",
};

export interface ParsedHoverLabel {
  readonly primary: string;
  readonly secondary: string | null;
}

/** Splits `"Place (Province)"` hover strings into structured primary + secondary lines. */
export function parseHoverLabel(raw: string): ParsedHoverLabel {
  const trimmed = raw.trim();
  const match = /^(.*?)\s*\(([^()]+)\)$/.exec(trimmed);
  if (match !== null && match[1] !== undefined && match[2] !== undefined) {
    const primary = match[1].trim();
    const secondary = match[2].trim();
    if (primary.length > 0 && secondary.length > 0) {
      return { primary, secondary };
    }
  }
  return { primary: trimmed, secondary: null };
}

/** Framed Rosewood hover readout rendered above the bottom-right turn dock. */
export function MapHoverTooltipCard({ hoverLabel, locale = "en" }: MapHoverTooltipCardProps) {
  if (hoverLabel.trim().length === 0) {
    return null;
  }
  const parsed = parseHoverLabel(hoverLabel);
  const hint =
    locale === "vi"
      ? "Nhấp để xem · Nhấp phải thao tác"
      : locale === "zh_CN"
        ? "左键查看 · 右键快捷操作"
        : "Click to inspect · Right-click actions";

  return (
    <div style={CARD_STYLE} data-testid="map-hover-label" role="status" aria-live="off">
      <div style={TITLE_STYLE}>{parsed.primary}</div>
      {parsed.secondary !== null && <div style={SUB_STYLE}>{parsed.secondary}</div>}
      <div style={HINT_STYLE}>{hint}</div>
    </div>
  );
}
