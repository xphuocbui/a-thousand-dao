/**
 * Structured calculation breakdown table for `Breakdown` wire DTOs.
 *
 * Strictly uses Rosewood CSS custom properties (`src/theme/rosewood.css`).
 */

import type { CSSProperties } from "react";
import type { Breakdown, BreakdownOp } from "@ttd/bridge-types";
import type { L10nStore } from "../../l10n/index.js";

export interface BreakdownTableProps {
  readonly breakdown: Breakdown;
  readonly l10n?: L10nStore;
}

const WRAP_STYLE: CSSProperties = {
  marginTop: 8,
  paddingTop: 6,
  borderTop: "1px solid var(--ttd-gilt)",
};

const HEADER_STYLE: CSSProperties = {
  display: "flex",
  justifyContent: "space-between",
  fontSize: "var(--ttd-text-caption)",
  color: "var(--ttd-brass)",
  textTransform: "uppercase",
  letterSpacing: "0.04em",
  marginBottom: 4,
};

const TABLE_STYLE: CSSProperties = {
  width: "100%",
  borderCollapse: "collapse",
  fontSize: "var(--ttd-text-compact)",
  fontVariantNumeric: "tabular-nums",
};

const CELL_STYLE: CSSProperties = {
  padding: "2px 4px",
  borderBottom: "1px solid var(--ttd-tile-edge)",
  verticalAlign: "top",
};

const BADGE_STYLE: CSSProperties = {
  display: "inline-block",
  marginLeft: 4,
  padding: "0 4px",
  fontSize: "var(--ttd-text-xs)",
  borderRadius: 2,
  border: "1px solid var(--ttd-cinnabar-light)",
  color: "var(--ttd-cinnabar-light)",
  textTransform: "uppercase",
};

function labelForKey(l10n: L10nStore | undefined, key: string): string {
  if (l10n !== undefined) {
    const out = l10n.t(key);
    if (!out.startsWith("[MISSING:")) {
      return out;
    }
  }
  return key
    .replace(/[._:]/g, " ")
    .replace(/\b\w/g, (ch) => ch.toUpperCase());
}

function formatOpSymbol(op: BreakdownOp): string {
  switch (op.kind) {
    case "set":
      return "=";
    case "add":
      return "+";
    case "mul":
      return "×";
    case "clamp":
      return "↕";
  }
}

function localeTagFor(l10n: L10nStore | undefined): string {
  const code = l10n?.activeLocale();
  if (code === "vi") return "vi-VN";
  if (code === "zh_CN") return "zh-CN";
  return "en-US";
}

function formatNum(value: number, localeTag: string): string {
  if (!Number.isFinite(value)) {
    return "0";
  }
  return Math.abs(value) >= 100
    ? value.toLocaleString(localeTag, { maximumFractionDigits: 1 })
    : value.toLocaleString(localeTag, { maximumFractionDigits: 2 });
}

/** Renders ordered calculation steps with clamp/floor/ceil badges and running totals. */
export function BreakdownTable({ breakdown, l10n }: BreakdownTableProps) {
  const localeTag = localeTagFor(l10n);
  return (
    <div style={WRAP_STYLE} data-testid="breakdown-table">
      <div style={HEADER_STYLE}>
        <span>{labelForKey(l10n, breakdown.label_key)}</span>
        <span style={{ color: "var(--ttd-amber-wood)" }}>{formatNum(breakdown.total, localeTag)}</span>
      </div>
      <table style={TABLE_STYLE}>
        <tbody>
          {breakdown.steps.map((step, idx) => (
            <tr key={`${step.label_key}-${idx}`}>
              <td style={{ ...CELL_STYLE, width: 16, color: "var(--ttd-brass)" }}>
                {formatOpSymbol(step.op)}
              </td>
              <td style={CELL_STYLE}>
                <span>{labelForKey(l10n, step.label_key)}</span>
                {step.source_key !== null && (
                  <span style={{ marginLeft: 4, color: "var(--ttd-bone-muted)", fontSize: "var(--ttd-text-xs)" }}>
                    ({labelForKey(l10n, step.source_key)})
                  </span>
                )}
                {step.clamped_side !== null && (
                  <span style={BADGE_STYLE}>{step.clamped_side}</span>
                )}
                {step.bound_kind !== null && step.clamped_side === null && (
                  <span style={{ ...BADGE_STYLE, borderColor: "var(--ttd-brass)", color: "var(--ttd-brass)" }}>
                    {step.bound_kind}
                  </span>
                )}
              </td>
              <td style={{ ...CELL_STYLE, textAlign: "right", color: "var(--ttd-parchment)" }}>
                {step.pct !== null ? `${formatNum(step.pct, localeTag)}%` : formatNum(step.value, localeTag)}
              </td>
              <td style={{ ...CELL_STYLE, textAlign: "right", color: "var(--ttd-bone-muted)" }}>
                {step.after !== null ? `→ ${formatNum(step.after, localeTag)}` : ""}
              </td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}
