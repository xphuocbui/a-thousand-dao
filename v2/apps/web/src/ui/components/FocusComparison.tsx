/**
 * Reusable Song-Ming side-by-side comparison component with combat delta badges.
 *
 * Supports both general metric comparisons and v1-parity item combat comparisons
 * (`ATK`, `DEF`, `Δ Power`, `before → after`, `matched_art_count`, colourblind
 * `▲`/`▼`/`=` direction badges) using zero raw hex/rgb/hsl tokens.
 */

import type { CSSProperties } from "react";
import { resolveItemIcon, useDocumentColorblind } from "./asset_resolvers.js";
import { ItemCardCompareStrip } from "./item_card_sections.js";
import type { ItemCombatCompare } from "./item_card_model.js";
import {
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  formatNum,
  uiText,
  type UiLang,
} from "./panel_styles.js";

export interface ComparisonMetricRow {
  readonly key: string;
  readonly label: string;
  readonly leftValue: number | string;
  readonly rightValue: number | string;
  readonly unit?: string;
  readonly higherIsBetter?: boolean;
}

export interface ComparisonSubject {
  readonly id: string;
  readonly title: string;
  readonly subtitle?: string;
  readonly badge?: string;
  readonly showIcon?: boolean;
  /** @deprecated Prefer `showIcon`. Kept temporarily for backwards compatibility. */
  readonly showPlaceholderArt?: boolean;
  readonly iconUrl?: string;
  readonly kind?: string;
  readonly element?: string;
  readonly rarity?: number;
}

export interface FocusComparisonProps {
  readonly title?: string;
  readonly left: ComparisonSubject;
  readonly right: ComparisonSubject;
  readonly metrics: readonly ComparisonMetricRow[];
  readonly combatCompare?: ItemCombatCompare | null;
  readonly lang?: UiLang;
  readonly colorblind?: boolean;
  readonly selectedSide?: "left" | "right" | null;
  readonly onSelectSide?: (side: "left" | "right") => void;
  readonly onConfirm?: (id: string) => void;
  readonly onCancel?: () => void;
  readonly confirmLabel?: string;
  readonly testId?: string;
}

function deltaInfo(row: ComparisonMetricRow, lang: UiLang): {
  readonly text: string;
  readonly colorVar: string;
} {
  if (typeof row.leftValue !== "number" || typeof row.rightValue !== "number") {
    if (row.leftValue === row.rightValue) {
      return { text: "=", colorVar: "var(--ttd-surface-muted)" };
    }
    return { text: "≠", colorVar: "var(--ttd-amber-wood)" };
  }
  const diff = row.rightValue - row.leftValue;
  if (Math.abs(diff) < 1e-6) {
    return { text: "=", colorVar: "var(--ttd-surface-muted)" };
  }
  const better = row.higherIsBetter === false ? diff < 0 : diff > 0;
  const arrow = diff > 0 ? "▲ +" : "▼ -";
  const unit = row.unit ?? "";
  return {
    text: `${arrow}${formatNum(Math.abs(diff), 2, lang)}${unit}`,
    colorVar: better ? "var(--ttd-delta-pos)" : "var(--ttd-delta-neg)",
  };
}

function formatCellValue(value: number | string, lang: UiLang, unit?: string): string {
  if (typeof value === "number") {
    return `${formatNum(value, 2, lang)}${unit ?? ""}`;
  }
  return value;
}

/** Side-by-side stat/item/focus comparison view with real combat deltas and colourblind badges. */
export function FocusComparison({
  title,
  left,
  right,
  metrics,
  combatCompare = null,
  lang = "en",
  colorblind,
  selectedSide = null,
  onSelectSide,
  onConfirm,
  onCancel,
  confirmLabel,
  testId = "focus-comparison",
}: FocusComparisonProps) {
  const docCb = useDocumentColorblind();
  const useCb = colorblind ?? docCb;

  const headerCardStyle = (side: "left" | "right"): CSSProperties => ({
    flex: 1,
    minWidth: 0,
    display: "flex",
    alignItems: "center",
    gap: 8,
    padding: "6px 8px",
    borderRadius: 3,
    border: `1.5px solid ${selectedSide === side ? "var(--ttd-amber-wood)" : "var(--ttd-surface-border)"}`,
    backgroundColor: selectedSide === side ? "var(--ttd-parchment-dim)" : "var(--ttd-surface-recess)",
    cursor: onSelectSide !== undefined ? "pointer" : "default",
    textAlign: "left",
    color: "var(--ttd-surface-ink)",
    fontFamily: "var(--ttd-font-body)",
  });

  const socketStyle: CSSProperties = {
    width: 38,
    height: 38,
    flexShrink: 0,
    borderRadius: 3,
    border: "1px solid var(--ttd-brass-line)",
    backgroundColor: "var(--ttd-lacquer-deep)",
    display: "inline-flex",
    alignItems: "center",
    justifyContent: "center",
    overflow: "hidden",
  };

  const renderHeaderCard = (subject: ComparisonSubject, side: "left" | "right") => {
    const showIcon =
      subject.showIcon === true ||
      subject.showPlaceholderArt === true ||
      subject.iconUrl !== undefined ||
      subject.kind !== undefined;
    const resolvedIcon =
      subject.iconUrl ??
      resolveItemIcon(subject.id, subject.kind ?? subject.title, subject.element, subject.rarity);

    const inner = (
      <>
        {showIcon && (
          <span style={socketStyle}>
            <img
              src={resolvedIcon}
              alt={subject.title}
              width={32}
              height={32}
              style={{ width: 32, height: 32, objectFit: "contain", display: "block" }}
            />
          </span>
        )}
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ display: "flex", alignItems: "center", gap: 5, flexWrap: "wrap" }}>
            <strong
              style={{
                color: "var(--ttd-surface-heading)",
                fontSize: "var(--ttd-text-small)",
                overflow: "hidden",
                textOverflow: "ellipsis",
                whiteSpace: "nowrap",
              }}
            >
              {subject.title}
            </strong>
            {subject.badge !== undefined && (
              <span style={PILL_BADGE_STYLE}>{subject.badge}</span>
            )}
          </div>
          {subject.subtitle !== undefined && (
            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-surface-muted)" }}>
              {subject.subtitle}
            </div>
          )}
        </div>
      </>
    );

    if (onSelectSide !== undefined) {
      return (
        <button
          type="button"
          aria-pressed={selectedSide === side}
          style={headerCardStyle(side)}
          data-testid={`${testId}-side-${side}`}
          onClick={() => onSelectSide(side)}
        >
          {inner}
        </button>
      );
    }

    return (
      <div style={headerCardStyle(side)} data-testid={`${testId}-side-${side}`}>
        {inner}
      </div>
    );
  };

  const chosenId = selectedSide === "left" ? left.id : selectedSide === "right" ? right.id : null;

  return (
    <section style={SECTION_STYLE} data-testid={testId}>
      {title !== undefined && (
        <div style={SECTION_TITLE_STYLE}>
          <span>{title}</span>
          <span style={SUBTLE_LABEL_STYLE}>{metrics.length}</span>
        </div>
      )}

      {combatCompare !== null && (
        <ItemCardCompareStrip compare={combatCompare} lang={lang} compact colorblind={useCb} />
      )}

      <div style={{ display: "flex", gap: 8, alignItems: "stretch" }}>
        {renderHeaderCard(left, "left")}
        {renderHeaderCard(right, "right")}
      </div>

      {metrics.length > 0 && (
        <div
          style={{
            border: "1px solid var(--ttd-surface-divider)",
            borderRadius: 3,
            backgroundColor: "var(--ttd-surface-recess)",
            overflow: "hidden",
            fontVariantNumeric: "tabular-nums",
          }}
        >
          {metrics.map((row, idx) => {
            const delta = deltaInfo(row, lang);
            return (
              <div
                key={row.key}
                data-testid={`${testId}-row-${row.key}`}
                style={{
                  display: "grid",
                  gridTemplateColumns: "minmax(0, 1.2fr) minmax(0, 0.8fr) minmax(0, 0.8fr) minmax(0, 0.9fr)",
                  gap: 6,
                  padding: "4px 8px",
                  fontSize: "var(--ttd-text-compact)",
                  borderTop: idx === 0 ? "none" : "1px solid var(--ttd-surface-divider)",
                  alignItems: "center",
                }}
              >
                <span style={{ color: "var(--ttd-surface-muted)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                  {row.label}
                </span>
                <span style={{ textAlign: "right", color: "var(--ttd-surface-ink)" }}>
                  {formatCellValue(row.leftValue, lang, row.unit)}
                </span>
                <span style={{ textAlign: "right", color: "var(--ttd-surface-ink)" }}>
                  {formatCellValue(row.rightValue, lang, row.unit)}
                </span>
                <span style={{ textAlign: "right", fontWeight: 700, color: delta.colorVar }}>
                  {delta.text}
                </span>
              </div>
            );
          })}
        </div>
      )}

      {(onConfirm !== undefined || onCancel !== undefined) && (
        <div style={{ display: "flex", justifyContent: "flex-end", gap: 6 }}>
          {onCancel !== undefined && (
            <button type="button" className="ttd-btn ttd-btn-compact" onClick={onCancel}>
              {uiText(lang, "Cancel", "Hủy", "取消")}
            </button>
          )}
          {onConfirm !== undefined && (
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              disabled={chosenId === null}
              onClick={() => {
                if (chosenId !== null) onConfirm(chosenId);
              }}
            >
              {confirmLabel ?? uiText(lang, "Confirm", "Xác nhận", "确认")}
            </button>
          )}
        </div>
      )}
    </section>
  );
}
