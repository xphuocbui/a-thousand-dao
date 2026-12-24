/**
 * Reusable Rosewood item card backed by live `ItemCardDto` wire payloads.
 *
 * Displays semantic tier/rarity styling, explicit `PlaceholderArt` frame,
 * controlled/overflow/equipped/bound badges, set tag, stat lines, and hover
 * hook into the shared `TooltipChain` portal.
 */

import type { CSSProperties, MouseEvent, ReactNode } from "react";
import type { ItemCardDto, TooltipView } from "@ttd/bridge-types";
import { PlaceholderArt } from "./PlaceholderArt.js";
import {
  formatLt,
  humanizeSlug,
  PILL_BADGE_STYLE,
  rarityColorVar,
  rarityLabel,
  uiText,
  type UiLang,
} from "./panel_styles.js";
import {
  hoverWindowTooltip,
  leaveWindowTooltip,
} from "./WindowTooltipPortal.js";

export interface ItemCardViewProps {
  readonly item: ItemCardDto;
  readonly lang?: UiLang;
  readonly actions?: ReactNode;
  readonly testId?: string;
}

function buildItemTooltip(item: ItemCardDto, lang: UiLang): TooltipView {
  const statLines = item.stat_labels.length > 0 ? item.stat_labels.join(" · ") : uiText(lang, "No bonus lines", "Không có dòng chỉ số");
  const setTag = item.set_id !== null ? ` · Set: [[${item.set_id}|${humanizeSlug(item.set_id)}]]` : "";
  return {
    key: `item:${item.id}`,
    title: item.name,
    subtitle: `${rarityLabel(item.rarity, lang)} · ${humanizeSlug(item.kind)} · G${item.grade}`,
    body_markup: `${statLines}${setTag}`,
    breakdown: null,
    wiki_slug: `item/${item.template_id ?? item.id}`,
  };
}

/** Clean Rosewood item card with semantic rarity tokens and tooltip hover. */
export function ItemCardView({
  item,
  lang = "en",
  actions,
  testId,
}: ItemCardViewProps) {
  const borderVar = rarityColorVar(item.rarity);

  const cardStyle: CSSProperties = {
    display: "flex",
    flexDirection: "column",
    gap: 6,
    padding: "8px 9px",
    border: `1px solid ${borderVar}`,
    borderRadius: 4,
    backgroundColor: "var(--ttd-rosewood-elevated)",
    fontSize: "var(--ttd-text-compact)",
  };

  const handleMouseEnter = (ev: MouseEvent<HTMLElement>): void => {
    const rect = ev.currentTarget.getBoundingClientRect();
    hoverWindowTooltip(
      `item:${item.id}`,
      rect.left,
      rect.top,
      buildItemTooltip(item, lang),
    );
  };

  return (
    <article
      style={cardStyle}
      data-testid={testId ?? `item-card-${item.id}`}
      data-rarity={item.rarity}
      data-controlled={item.controlled ? "true" : "false"}
      data-overflow={item.overflow ? "true" : "false"}
      onMouseEnter={handleMouseEnter}
      onMouseLeave={leaveWindowTooltip}
    >
      <div style={{ display: "flex", alignItems: "flex-start", gap: 8 }}>
        <PlaceholderArt
          width={42}
          height={42}
          label="ICON"
          title={`${item.name} (placeholder icon)`}
        />
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ display: "flex", alignItems: "baseline", justifyContent: "space-between", gap: 6 }}>
            <strong
              style={{
                color: borderVar,
                fontSize: "var(--ttd-text-small)",
                overflow: "hidden",
                textOverflow: "ellipsis",
                whiteSpace: "nowrap",
              }}
              title={item.name}
            >
              {item.name}
            </strong>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-amber-wood)", whiteSpace: "nowrap" }}>
              {formatLt(item.value_lt)}
            </span>
          </div>
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
            {rarityLabel(item.rarity, lang)} · {humanizeSlug(item.kind)} · G{item.grade}
            {item.qty > 1 ? ` ×${item.qty.toLocaleString("en-US", { maximumFractionDigits: 1 })}` : ""}
            {item.element !== null ? ` · ${humanizeSlug(item.element)}` : ""}
          </div>
        </div>
      </div>

      <div style={{ display: "flex", flexWrap: "wrap", gap: 4 }}>
        <span
          style={{
            ...PILL_BADGE_STYLE,
            borderColor: item.controlled ? "var(--ttd-jade)" : "var(--ttd-cinnabar-light)",
            color: item.controlled ? "var(--ttd-jade)" : "var(--ttd-cinnabar-light)",
          }}
        >
          {item.controlled
            ? uiText(lang, "Controlled", "Khống chế")
            : uiText(lang, "Uncontrolled", "Chưa khống chế")}
        </span>
        {item.overflow && (
          <span
            style={{
              ...PILL_BADGE_STYLE,
              borderColor: "var(--ttd-cinnabar-light)",
              color: "var(--ttd-cinnabar-light)",
            }}
          >
            {uiText(lang, "Overflow", "Vượt trần")}
          </span>
        )}
        {item.equipped && (
          <span
            style={{
              ...PILL_BADGE_STYLE,
              borderColor: "var(--ttd-amber-wood)",
              color: "var(--ttd-amber-wood)",
            }}
          >
            {uiText(lang, "Equipped", "Đang dùng")}
            {item.equipped_slot !== null ? `: ${humanizeSlug(item.equipped_slot)}` : ""}
          </span>
        )}
        {item.bound && (
          <span
            style={{
              ...PILL_BADGE_STYLE,
              borderColor: "var(--ttd-brass)",
              color: "var(--ttd-brass)",
            }}
          >
            {uiText(lang, "Bound", "Bản mệnh")}
          </span>
        )}
        {item.set_id !== null && (
          <span
            style={{
              ...PILL_BADGE_STYLE,
              borderColor: "var(--ttd-player-wood)",
              color: "var(--ttd-player-wood)",
            }}
          >
            {uiText(lang, "Set", "Bộ")}: {humanizeSlug(item.set_id)}
          </span>
        )}
      </div>

      {item.stat_labels.length > 0 && (
        <div
          style={{
            display: "flex",
            flexDirection: "column",
            gap: 2,
            paddingTop: 4,
            borderTop: "1px solid var(--ttd-tile-edge)",
            color: "var(--ttd-parchment)",
            fontSize: "var(--ttd-text-xs)",
            fontVariantNumeric: "tabular-nums",
          }}
        >
          {item.stat_labels.map((line, idx) => (
            <div key={`${item.id}-stat-${idx}`}>{line}</div>
          ))}
        </div>
      )}

      {actions !== undefined && (
        <div style={{ display: "flex", gap: 6, marginTop: 2 }}>{actions}</div>
      )}
    </article>
  );
}
