/**
 * Reusable Song-Ming warm-parchment item card backed by live `ItemCardDto` payloads.
 *
 * Renders real painted item artwork (`resolveItemIcon`), `rarity_ribbon_mask_1x.png`
 * ornament weave, controlled/overflow/equipped/bound badges, set tag, stat lines,
 * colourblind-aware element icon, and hover hook into the shared `TooltipChain` portal.
 */

import type { CSSProperties, ReactNode } from "react";
import type { ItemCardDto, TooltipView } from "@ttd/bridge-types";
import {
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
import { useTooltipTrigger } from "../tooltip/use_tooltip_trigger.js";

export interface ItemCardViewProps {
  readonly item: ItemCardDto;
  readonly lang?: UiLang;
  readonly actions?: ReactNode;
  readonly testId?: string;
  readonly colorblind?: boolean;
}

const RARITY_RIBBON_MASK_1X_URL = 'url("/assets/ui/ornaments/rarity_ribbon_mask_1x.png")';

const ITEM_KIND_LABELS: Readonly<Record<string, readonly [string, string, string]>> = {
  cong_phap: ["Công Pháp", "Công Pháp", "功法"],
  manual: ["Manual", "Công Pháp", "功法"],
  phu_bao: ["Phù Bảo", "Phù Bảo", "符宝"],
  talisman: ["Talisman", "Phù Lục", "符箓"],
  artifact: ["Artifact", "Pháp Khí", "法器"],
  weapon: ["Weapon", "Vũ Khí", "法兵"],
  armor: ["Armor", "Hộ Giáp", "护甲"],
  robe: ["Robe", "Đạo Bào", "道袍"],
  accessory: ["Accessory", "Phụ Kiện", "饰品"],
  relic: ["Relic", "Cổ Bảo", "古宝"],
  pill: ["Pill", "Đan Dược", "丹药"],
  herb: ["Herb", "Linh Thảo", "灵草"],
  material: ["Material", "Tài Liệu", "材料"],
  treasure: ["Treasure", "Thiên Tài Địa Bảo", "天材地宝"],
};

const ELEMENT_LABELS: Readonly<Record<string, readonly [string, string, string]>> = {
  kim: ["Kim", "Kim", "金"],
  metal: ["Kim", "Kim", "金"],
  moc: ["Mộc", "Mộc", "木"],
  wood: ["Mộc", "Mộc", "木"],
  thuy: ["Thủy", "Thủy", "水"],
  water: ["Thủy", "Thủy", "水"],
  hoa: ["Hỏa", "Hỏa", "火"],
  fire: ["Hỏa", "Hỏa", "火"],
  tho: ["Thổ", "Thổ", "土"],
  earth: ["Thổ", "Thổ", "土"],
  bang: ["Băng", "Băng", "冰"],
  ice: ["Băng", "Băng", "冰"],
  phong: ["Phong", "Phong", "风"],
  wind: ["Phong", "Phong", "风"],
  quang: ["Quang", "Quang", "光"],
  light: ["Quang", "Quang", "光"],
  loi: ["Lôi", "Lôi", "雷"],
  lightning: ["Lôi", "Lôi", "雷"],
  am: ["Ám", "Ám", "暗"],
  dark: ["Ám", "Ám", "暗"],
  hon_don: ["Hỗn Độn", "Hỗn Độn", "混沌"],
  chaos: ["Hỗn Độn", "Hỗn Độn", "混沌"],
};

function formatItemKindLabel(kind: string, lang: UiLang): string {
  const entry = ITEM_KIND_LABELS[kind.trim().toLowerCase()];
  return entry !== undefined ? uiText(lang, entry[0], entry[1], entry[2]) : humanizeSlug(kind);
}

function formatElementLabel(element: string, lang: UiLang): string {
  const entry = ELEMENT_LABELS[element.trim().toLowerCase()];
  return entry !== undefined ? uiText(lang, entry[0], entry[1], entry[2]) : humanizeSlug(element);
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
    subtitle: `${rarityLabel(item.rarity, lang)} · ${formatItemKindLabel(item.kind, lang)} · G${item.grade}`,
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
  const templateKey = item.template_id?.trim() ?? "";
  const iconKey =
    templateKey.length > 0 && !/^(?:i\d+|lot_)/i.test(templateKey)
      ? templateKey
      : item.name || item.id;
  const iconUrl = resolveItemIcon(
    iconKey,
    item.kind,
    item.element,
    item.rarity,
  );
  const displayLt = item.value_lt > 0 ? item.value_lt : (item.appraised_lt ?? item.value_lt);
  const elementIconUrl =
    item.element !== null ? resolveElementIcon(item.element, useCb) : null;

  const cardStyle: CSSProperties = {
    position: "relative",
    display: "flex",
    flexDirection: "column",
    gap: 6,
    padding: "8px 9px",
    border: `1.5px solid ${borderVar}`,
    borderRadius: 2,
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
    borderRadius: 2,
    border: `1.5px solid ${borderVar}`,
    backgroundColor: "var(--ttd-lacquer-deep)",
    display: "inline-flex",
    alignItems: "center",
    justifyContent: "center",
    overflow: "hidden",
    boxShadow: "inset 0 1px 3px var(--ttd-shadow)",
  };

  const tooltipProps = useTooltipTrigger<HTMLElement>({
    entityKey: `item:${item.id}`,
    inlineFallback: buildItemTooltip(item, lang),
    placement: "top-left",
  });

  return (
    <article
      className="ttd-item-card"
      style={cardStyle}
      tabIndex={0}
      data-testid={testId ?? `item-card-${item.id}`}
      data-rarity={item.rarity}
      data-controlled={item.controlled ? "true" : "false"}
      data-overflow={item.overflow ? "true" : "false"}
      {...tooltipProps}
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
                backgroundImage: `linear-gradient(90deg, var(--ttd-ribbon-scrim-start), var(--ttd-ribbon-scrim-end)), ${RARITY_RIBBON_MASK_1X_URL}`,
                backgroundBlendMode: "multiply",
                backgroundSize: "100% 100%",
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
              {formatItemKindLabel(item.kind, lang)} · G{item.grade}
              {item.qty > 1 ? ` ×${formatNum(item.qty, 1, lang)}` : ""}
              {item.element !== null ? ` · ${formatElementLabel(item.element, lang)}` : ""}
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
              {formatLt(displayLt, lang)}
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
        {item.planted && (
          <span
            style={{
              ...PILL_BADGE_STYLE,
              borderColor: "var(--ttd-jade)",
              color: "var(--ttd-jade)",
            }}
            data-testid={`item-badge-planted-${item.id}`}
          >
            {uiText(lang, "Planted", "Đang trồng", "种植中")}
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
