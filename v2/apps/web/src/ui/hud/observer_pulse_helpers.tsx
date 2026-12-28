/**
 * Extracted visual helpers & `52x122` collapsed tab with `CollapsedAlertPip`
 * for `ObserverWorldPulseDock.tsx` (keeps files <= 550 LOC).
 */

import { PSEUDO_LOCALE, pseudoTransform } from "../../l10n/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../tooltip/use_tooltip_trigger.js";
import { formatPulseEntryDateLabel, type PulseFeedRow } from "./world_feed_coalescer.js";

function obsText(locale: string, en: string, vi: string, zh: string): string {
  if (locale === PSEUDO_LOCALE) return pseudoTransform(en);
  if (locale === "vi") return vi;
  if (locale === "zh_CN") return zh;
  return en;
}

export function resolveRowDateLabel(row: PulseFeedRow, locale: string): string {
  if (row.dateLabel.trim().length > 0) return row.dateLabel;
  if (typeof row.year === "number" && Number.isFinite(row.year)) {
    return formatPulseEntryDateLabel(row.year, row.season ?? 0, locale);
  }
  return "";
}

export function resolveFeedMedallion(row: PulseFeedRow): string {
  switch (row.category) {
    case "wars": return "/assets/icons/ui/medallion_battle_clash.png";
    case "dramas": return "/assets/icons/ui/medallion_drama_climax.png";
    case "economy": return "/assets/icons/ui/medallion_trade_flow.png";
    case "divine": return "/assets/icons/ui/medallion_divine_decree.png";
    default: return "/assets/icons/ui/medallion_breakthrough.png";
  }
}

export function isClimaxStory(row: PulseFeedRow): boolean {
  const ev = (row.eventType ?? "").toLowerCase();
  return ev.includes("climax") || /\b(?:climax|war|cataclysm|shatter)\b|cao trào|高潮|大劫/i.test(row.headline);
}

export function renderRippleBadge(rippleCount: number, locale: string) {
  if (rippleCount <= 0) return null;
  const label = obsText(
    locale,
    `+${rippleCount} related fall ${rippleCount === 1 ? "ripple" : "ripples"}`,
    `+${rippleCount} dư chấn diệt vong liên quan`,
    `+${rippleCount} 条相关覆灭余波`,
  );
  return (
    <span
      data-testid="pulse-ripple-badge"
      title={label}
      aria-label={label}
      style={{
        display: "inline-flex",
        alignItems: "center",
        padding: "0 5px",
        height: 16,
        borderRadius: 999,
        backgroundColor: "var(--ttd-lacquer-elevated)",
        border: "1px solid var(--ttd-brass-bright)",
        color: "var(--ttd-gold-tab)",
        fontSize: "var(--ttd-text-xs)",
        fontWeight: 700,
        fontVariantNumeric: "tabular-nums",
        flexShrink: 0,
      }}
    >
      +{rippleCount}
    </span>
  );
}

export function ObserverPulseCollapsedTab({
  warCount,
  climaxCount,
  locale,
  onExpand,
}: {
  readonly warCount: number;
  readonly climaxCount: number;
  readonly locale: string;
  readonly onExpand: () => void;
}) {
  const alertPipCount = Math.max(0, warCount) + Math.max(0, climaxCount);
  const alertPipLabel = alertPipCount > 9 ? "9+" : String(alertPipCount);

  return (
    <button
      type="button"
      data-testid="observer-world-pulse-tab"
      onClick={onExpand}
      {...createTooltipTriggerProps<HTMLButtonElement>({
        entityKey: "ui:pulse:collapsed",
        inlineFallback: buildInlineTooltip(
          "ui:pulse:collapsed",
          obsText(locale, "World Pulse", "Nhịp đập Thiên Hạ", "天下脉动"),
          obsText(locale, `Expand World Pulse (${warCount} wars, ${climaxCount} climax arcs).`, `Mở rộng Nhịp đập Thiên Hạ (${warCount} chiến sự, ${climaxCount} cao trào).`, `展开天下脉动（${warCount} 战事，${climaxCount} 高潮）。`),
        ),
        placement: "bottom-left",
      })}
      style={{
        position: "relative",
        width: 52,
        height: 122,
        display: "flex",
        flexDirection: "column",
        alignItems: "center",
        justifyContent: "center",
        gap: 6,
        borderRadius: 3,
        backgroundColor: "var(--ttd-lacquer-bg)",
        border: "1.5px solid var(--ttd-brass-bright)",
        color: "var(--ttd-gold-text)",
        cursor: "pointer",
        pointerEvents: "auto",
      }}
    >
      {alertPipCount > 0 && (
        <span
          data-testid="pulse-collapsed-alert-pip"
          style={{
            position: "absolute",
            top: 4,
            right: 4,
            minWidth: 18,
            height: 16,
            padding: "0 4px",
            borderRadius: 999,
            backgroundColor: "var(--ttd-cinnabar)",
            border: "1px solid var(--ttd-brass-bright)",
            color: "var(--ttd-gold-tab)",
            fontSize: "var(--ttd-text-xs)",
            fontWeight: 700,
            display: "inline-flex",
            alignItems: "center",
            justifyContent: "center",
          }}
        >
          {alertPipLabel}
        </span>
      )}
      <span style={{ fontSize: "var(--ttd-text-caption)", fontWeight: 700 }}>‹</span>
      <img src="/assets/icons/ui/medallion_world_happenings.png" alt="" width={20} height={20} />
      <span style={{ writingMode: "vertical-rl", fontSize: "var(--ttd-text-caption)", fontWeight: 700 }}>
        {obsText(locale, "Pulse", "Thế sự", "世事")}
      </span>
    </button>
  );
}
