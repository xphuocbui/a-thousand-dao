/**
 * Reusable Song-Ming warm-parchment item card backed by live `ItemCardDto` payloads.
 *
 * Renders real painted item artwork (`resolveItemIcon`), `rarity_ribbon_mask.png`
 * kit ornament, controlled/overflow/equipped/bound badges, set tag, stat lines,
 * colourblind-aware element icon, and hover hook into the shared `TooltipChain` portal.
 */

import type { CSSProperties, MouseEvent, ReactNode } from "react";
import type { ItemCardDto, TooltipView } from "@ttd/bridge-types";
import {
  RARITY_RIBBON_URL,
  resolveElementIcon,
  resolveItemIcon,
  useDocumentColorblind,
} from "./asset_resolvers.js";
import {
  formatLt,
  formatNum,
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
  readonly colorblind?: boolean;
}

function buildItemTooltip(item: ItemCardDto, lang: UiLang): TooltipView {
  const statLines =
    item.stat_labels.length > 0
      ? item.stat_labels.join(" · ")
      : uiText(lang, "No bonus lines", "Không có dòng chỉ số", "无附加词条");
  const setLabel = uiText(lang, "Set", "Bộ", "套装");
  const setTag =
    item.set_id !== null ? ` · ${setLabel}: [[${item.set_id}|${humanizeSlug(item.set_id)}]]` : "";
  return {
    key: `item:${item.id}`,
    title: item.name,
    subtitle: `${rarityLabel(item.rarity, lang)} · ${humanizeSlug(item.kind)} · G${item.grade}`,
    body_markup: `${statLines}${setTag}`,
    breakdown: null,
    wiki_slug: `item/${item.template_id ?? item.id}`,
  };
}

/** Song-Ming warm-parchment item card with real painted icon and rarity ribbon. */
export function ItemCardView({
  item,
  lang = "en",
  actions,
  testId,
  colorblind,
}: ItemCardViewProps) {
  const borderVar = rarityColorVar(item.rarity);
  const docColorblind = useDocumentColorblind();
  const useCb = colorblind ?? docColorblind;
  const iconUrl = resolveItemIcon(
    item.template_id ?? item.id,
    item.kind,
    item.element,
    item.rarity,
  );
  const elementIconUrl =
    item.element !== null ? resolveElementIcon(item.element, useCb) : null;

  const cardStyle: CSSProperties = {
    position: "relative",
    display: "flex",
    flexDirection: "column",
    gap: 6,
    padding: "8px 9px",
    border: `1.5px solid ${borderVar}`,
    borderRadius: 4,
    backgroundColor: "var(--ttd-surface-card)",
    color: "var(--ttd-surface-ink)",
    fontSize: "var(--ttd-text-compact)",
    boxShadow: "inset 0 1px 0 var(--ttd-parchment-dim)",
  };

  const socketStyle: CSSProperties = {
    position: "relative",
    width: 44,
    height: 44,
    flexShrink: 0,
    borderRadius: 4,
    border: `1.5px solid ${borderVar}`,
    backgroundColor: "var(--ttd-lacquer-deep)",
    display: "inline-flex",
    alignItems: "center",
    justifyContent: "center",
    overflow: "hidden",
    boxShadow: "inset 0 1px 3px var(--ttd-shadow)",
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
      className="ttd-item-card"
      style={cardStyle}
      data-testid={testId ?? `item-card-${item.id}`}
      data-rarity={item.rarity}
      data-controlled={item.controlled ? "true" : "false"}
      data-overflow={item.overflow ? "true" : "false"}
      onMouseEnter={handleMouseEnter}
      onMouseLeave={leaveWindowTooltip}
    >
      <div style={{ display: "flex", alignItems: "flex-start", gap: 8 }}>
        <div style={socketStyle}>
          <img
            src={iconUrl}
            alt={item.name}
            width={38}
            height={38}
            style={{ width: 38, height: 38, objectFit: "contain", display: "block" }}
          />
          {elementIconUrl !== null && (
            <img
              src={elementIconUrl}
              alt=""
              aria-hidden="true"
              width={14}
              height={14}
              style={{
                position: "absolute",
                right: 1,
                bottom: 1,
                width: 14,
                height: 14,
                objectFit: "contain",
              }}
            />
          )}
        </div>

        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6 }}>
            <strong
              style={{
                color: borderVar,
                fontSize: "var(--ttd-text-small)",
                overflow: "hidden",
                textOverflow: "ellipsis",
                whiteSpace: "nowrap",
              }}
            >
              {item.name}
            </strong>
            <span
              className="ttd-rarity-ribbon"
              style={{
                borderColor: borderVar,
                borderLeftWidth: 3,
                color: "var(--ttd-gold-text)",
                fontSize: "var(--ttd-text-xs)",
                backgroundColor: borderVar,
                backgroundImage: `linear-gradient(90deg, var(--ttd-ribbon-scrim-start), var(--ttd-ribbon-scrim-end)), url("${RARITY_RIBBON_URL}")`,
              }}
            >
              {rarityLabel(item.rarity, lang)}
            </span>
          </div>
          <div
            style={{
              display: "flex",
              alignItems: "center",
              justifyContent: "space-between",
              gap: 6,
              marginTop: 2,
              fontSize: "var(--ttd-text-xs)",
              color: "var(--ttd-surface-muted)",
            }}
          >
            <span style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
              {humanizeSlug(item.kind)} · G{item.grade}
              {item.qty > 1 ? ` ×${formatNum(item.qty, 1, lang)}` : ""}
              {item.element !== null ? ` · ${humanizeSlug(item.element)}` : ""}
            </span>
            <span
              style={{
                display: "inline-flex",
                alignItems: "center",
                gap: 3,
                color: "var(--ttd-surface-accent)",
                fontWeight: 700,
                fontVariantNumeric: "tabular-nums",
                whiteSpace: "nowrap",
              }}
            >
              <img
                src="/assets/icons/hud/res_linh_thach.png"
                alt=""
                aria-hidden="true"
                width={12}
                height={12}
                style={{ objectFit: "contain" }}
              />
              {formatLt(item.value_lt, lang)}
            </span>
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
            ? uiText(lang, "Controlled", "Khống chế", "已御使")
            : uiText(lang, "Uncontrolled", "Chưa khống chế", "未御使")}
        </span>
        {item.overflow && (
          <span
            style={{
              ...PILL_BADGE_STYLE,
              borderColor: "var(--ttd-cinnabar-light)",
              color: "var(--ttd-cinnabar-light)",
            }}
          >
            {uiText(lang, "Overflow", "Vượt trần", "超载")}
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
            {uiText(lang, "Equipped", "Đang dùng", "已装备")}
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
            {uiText(lang, "Bound", "Bản mệnh", "本命绑定")}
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
            {uiText(lang, "Set", "Bộ", "套装")}: {humanizeSlug(item.set_id)}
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
            borderTop: "1px solid var(--ttd-surface-divider)",
            color: "var(--ttd-surface-ink)",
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
