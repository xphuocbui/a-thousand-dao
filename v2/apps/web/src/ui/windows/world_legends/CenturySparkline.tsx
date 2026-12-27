/**
 * Interactive v1 `CENTURY DENSITY` histogram sparkline for World Legends (`V18` RL-L07).
 *
 * Strictly CSS custom properties (`0` raw `#hex`), clickable century filtering,
 * warm paper recessed card matching `world_legends_window.gd:74-184,1112-1131`.
 */

import { useState } from "react";
import { uiText, type UiLang } from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import type { CenturyBucket } from "./world_legends_helpers.js";

export interface CenturySparklineProps {
  readonly buckets: readonly CenturyBucket[];
  readonly selectedCentury: number | null;
  readonly onSelectCentury: (centuryStart: number | null) => void;
  readonly lang: UiLang;
}

/** Clickable `54px` century-density bar chart rendered on warm paper. */
export function CenturySparkline({
  buckets,
  selectedCentury,
  onSelectCentury,
  lang,
}: CenturySparklineProps) {
  const [hoveredCentury, setHoveredCentury] = useState<number | null>(null);
  const maxCount = Math.max(1, ...buckets.map((b) => b.count));

  return (
    <section
      className="ttd-parchment-window"
      data-testid="legends-century-sparkline"
      style={{
        backgroundColor: "var(--ttd-parchment-card)",
        border: "1px solid var(--ttd-sepia-line)",
        borderRadius: 2,
        padding: "5px 8px 4px",
        display: "flex",
        flexDirection: "column",
        gap: 4,
        flexShrink: 0,
      }}
    >
      <div
        style={{
          display: "flex",
          alignItems: "center",
          justifyContent: "space-between",
          gap: 8,
          fontSize: "var(--ttd-text-xs)",
        }}
      >
        <strong
          style={{
            color: "var(--ttd-ink-gilt)",
            letterSpacing: "0.06em",
            textTransform: "uppercase",
          }}
        >
          {uiText(lang, "CENTURY DENSITY", "MẬT ĐỘ THẾ KỶ", "世纪密录")}
        </strong>
        {selectedCentury !== null ? (
          <button
            type="button"
            className="ttd-tooltip-link"
            data-testid="btn-legends-clear-century"
            onClick={() => onSelectCentury(null)}
            style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-link)" }}
          >
            {uiText(
              lang,
              `Filtered: Y${selectedCentury}–Y${selectedCentury + 99} (Clear)`,
              `Đang lọc: Y${selectedCentury}–Y${selectedCentury + 99} (Xóa)`,
              `已筛选：Y${selectedCentury}–Y${selectedCentury + 99}（清除）`,
            )}
          </button>
        ) : (
          <span style={{ color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
            {uiText(
              lang,
              "Click a century bar to filter",
              "Nhấp vào cột thế kỷ để lọc",
              "点击世纪柱状条进行筛选",
            )}
          </span>
        )}
      </div>

      <div
        role="group"
        aria-label={uiText(lang, "Century density chart", "Biểu đồ mật độ thế kỷ", "世纪密度图")}
        style={{
          display: "flex",
          alignItems: "flex-end",
          gap: 3,
          height: 54,
          padding: "4px 4px 2px",
          backgroundColor: "var(--ttd-parchment-base)",
          border: "1px solid var(--ttd-parchment-border)",
          borderRadius: 2,
        }}
      >
        {buckets.map((bucket) => {
          const isSelected = selectedCentury === bucket.centuryStart;
          const isHovered = hoveredCentury === bucket.centuryStart;
          const barPct = bucket.count > 0 ? Math.max(16, Math.round((bucket.count / maxCount) * 100)) : 8;
          const barBg =
            bucket.count === 0
              ? "var(--ttd-parchment-border)"
              : isHovered
                ? "var(--ttd-cinnabar)"
                : isSelected
                  ? "var(--ttd-ink-gilt)"
                  : "var(--ttd-sepia-line)";
          const barTip = createTooltipTriggerProps<HTMLButtonElement>({
            entityKey: `ui:legends:century:${bucket.centuryStart}`,
            inlineFallback: buildInlineTooltip(
              `ui:legends:century:${bucket.centuryStart}`,
              `${bucket.label}–Y${bucket.centuryStart + 99}`,
              uiText(
                lang,
                `${bucket.count} recorded chronicle entry(s). Click to filter.`,
                `${bucket.count} mục sử liệu được ghi nhận. Nhấn để lọc.`,
                `共记录 ${bucket.count} 条史志。点击筛选。`,
              ),
            ),
          });
          return (
            <button
              key={bucket.centuryStart}
              type="button"
              data-testid={`legends-century-bar-${bucket.centuryStart}`}
              aria-pressed={isSelected}
              onMouseEnter={(ev) => {
                setHoveredCentury(bucket.centuryStart);
                barTip.onMouseEnter(ev);
              }}
              onMouseLeave={(ev) => {
                setHoveredCentury((cur) => (cur === bucket.centuryStart ? null : cur));
                barTip.onMouseLeave(ev);
              }}
              onFocus={barTip.onFocus}
              onBlur={barTip.onBlur}
              onKeyDown={barTip.onKeyDown}
              aria-describedby={barTip["aria-describedby"]}
              onClick={() => onSelectCentury(isSelected ? null : bucket.centuryStart)}
              style={{
                flex: 1,
                minWidth: 10,
                height: "100%",
                padding: 0,
                border: isSelected ? "1px solid var(--ttd-brass-bright)" : "1px solid transparent",
                borderRadius: 2,
                backgroundColor: "transparent",
                display: "flex",
                alignItems: "flex-end",
                cursor: "pointer",
              }}
            >
              <span
                style={{
                  display: "block",
                  width: "100%",
                  height: `${barPct}%`,
                  backgroundColor: barBg,
                  borderRadius: "2px 2px 0 0",
                }}
              />
            </button>
          );
        })}
      </div>

      <div
        style={{
          display: "flex",
          justifyContent: "space-between",
          fontSize: "var(--ttd-text-xs)",
          color: "var(--ttd-ink-muted)",
          fontVariantNumeric: "tabular-nums",
        }}
      >
        <span>{buckets[0]?.label ?? "Y0"}</span>
        {buckets.length >= 4 && <span>{buckets[Math.floor(buckets.length / 2)]?.label}</span>}
        <span>{buckets[buckets.length - 1]?.label ?? "Y1200"}</span>
      </div>
    </section>
  );
}
