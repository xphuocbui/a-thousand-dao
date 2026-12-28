/**
 * v1 Observer Mode Right-Side World Pulse Dock (`V19` OB-03, OB-07, OB-08).
 *
 * `340px` wide docked beside the labeled observer right rail, stretching full
 * vertical height, with `62px` `observer_chronicle_header.png` banner + scrim,
 * compact 2x2 `48px` tiles (`Living`, `Wars`, `Dramas`, `Trade`), `Stories to Watch`
 * header with `[Legends]`, and `Live World Feed` rows with per-row `[Open]` buttons.
 */

import { useState, type CSSProperties } from "react";
import { PSEUDO_LOCALE, pseudoTransform } from "../../l10n/index.js";
import { FILIGREE_RULE_STYLE } from "../components/panel_styles.js";
import { arePulseRowsOverlapping, partitionPulseFeed } from "../overlays/hud_overlays_helpers.js";
import {
  coalesceFallCascadeRows,
  formatPulseEntryDateLabel,
  type PulseFeedRow,
} from "./world_feed_coalescer.js";

export { arePulseRowsOverlapping, partitionPulseFeed };
export type { PulseFeedRow };

function obsText(locale: string, en: string, vi: string, zh: string): string {
  if (locale === PSEUDO_LOCALE) return pseudoTransform(en);
  if (locale === "vi") return vi;
  if (locale === "zh_CN") return zh;
  return en;
}

const BTN_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  gap: 4,
  height: 22,
  padding: "0 6px",
  borderRadius: 2,
  backgroundColor: "var(--ttd-lacquer-elevated)",
  border: "1px solid var(--ttd-brass-line)",
  color: "var(--ttd-gold-text)",
  fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-xs)",
  fontWeight: 600,
  cursor: "pointer",
  whiteSpace: "nowrap",
};

const BTN_ACTIVE_STYLE: CSSProperties = {
  ...BTN_STYLE,
  backgroundColor: "var(--ttd-tab-active-bg)",
  borderColor: "var(--ttd-brass-bright)",
  color: "var(--ttd-gold-tab)",
};

function resolveRowDateLabel(row: PulseFeedRow, locale: string): string {
  if (row.dateLabel.trim().length > 0) return row.dateLabel;
  if (typeof row.year === "number" && Number.isFinite(row.year)) {
    return formatPulseEntryDateLabel(row.year, row.season ?? 0, locale);
  }
  return "";
}

function renderRippleBadge(rippleCount: number, locale: string) {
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

export interface ObserverWorldPulseDockProps {
  readonly dateLabel: string;
  readonly livingCount: number;
  readonly warCount: number;
  readonly dramaCount: number;
  readonly marketCount: number;
  readonly feed: readonly PulseFeedRow[];
  readonly locale?: string;
  readonly maxHeightExpr?: string;
  readonly onRequestMode?: (modeId: string) => void;
  readonly onOpenLegends?: () => void;
  readonly onOpenFeedRow?: (row: PulseFeedRow) => void;
  readonly onLocatePlace?: (placeId: string) => void;
}

/** `340px` full-height World Pulse Dock with painted banner, compact KPI tiles, and `[Open]` feed rows. */
export function ObserverWorldPulseDock({
  dateLabel,
  livingCount,
  warCount,
  dramaCount,
  marketCount,
  feed,
  locale = "en",
  maxHeightExpr = "calc(100vh - 104px)",
  onRequestMode,
  onOpenLegends,
  onOpenFeedRow,
  onLocatePlace,
}: ObserverWorldPulseDockProps) {
  const [collapsed, setCollapsed] = useState(false);
  const [filter, setFilter] = useState<"all" | PulseFeedRow["category"]>("all");

  if (collapsed) {
    return (
      <button
        type="button"
        data-testid="observer-world-pulse-tab"
        onClick={() => setCollapsed(false)}
        style={{
          width: 44,
          height: 116,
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
        <img src="/assets/icons/ui/medallion_world_happenings.png" alt="" width={20} height={20} />
        <span style={{ writingMode: "vertical-rl", fontSize: "var(--ttd-text-caption)", fontWeight: 700 }}>
          {obsText(locale, "Pulse", "Thế sự", "世事")}
        </span>
      </button>
    );
  }

  const { stories, rows } = partitionPulseFeed(coalesceFallCascadeRows(feed), filter);

  return (
    <aside
      data-testid="observer-world-pulse-dock"
      style={{
        width: 340,
        maxHeight: maxHeightExpr,
        display: "flex",
        flexDirection: "column",
        gap: 7,
        padding: 8,
        borderRadius: 3,
        backgroundColor: "var(--ttd-lacquer-translucent)",
        border: "1.5px solid var(--ttd-brass-bright)",
        boxShadow: "0 10px 26px var(--ttd-shadow)",
        color: "var(--ttd-gold-text)",
        pointerEvents: "auto",
        overflow: "hidden",
      }}
    >
      {/* 62px Painted Banner Header + Scrim */}
      <div
        style={{
          position: "relative",
          height: 62,
          flexShrink: 0,
          borderRadius: 2,
          overflow: "hidden",
          border: "1px solid var(--ttd-brass-bright)",
          backgroundColor: "var(--ttd-lacquer-deep)",
        }}
      >
        <img
          src="/assets/art/ui_banners/observer_chronicle_header.png"
          alt=""
          aria-hidden="true"
          style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "50% 35%", display: "block" }}
        />
        <div
          style={{
            position: "absolute",
            inset: 0,
            display: "flex",
            alignItems: "center",
            gap: 8,
            padding: "6px 8px",
            background: "linear-gradient(180deg, var(--ttd-backdrop) 0%, var(--ttd-lacquer-translucent) 100%)",
          }}
        >
          <img src="/assets/icons/ui/medallion_world_happenings.png" alt="" width={24} height={24} />
          <div style={{ flex: 1, minWidth: 0 }}>
            <div style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-body)", fontWeight: 700, color: "var(--ttd-gold-tab)" }}>
              {obsText(locale, "World Pulse", "Nhịp đập Thiên Hạ", "天下脉动")}
            </div>
            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>{dateLabel}</div>
          </div>
          <button
            type="button"
            aria-label={obsText(locale, "Collapse World Pulse", "Thu gọn Nhịp đập Thiên Hạ", "收起天下脉动")}
            style={BTN_STYLE}
            onClick={() => setCollapsed(true)}
          >
            —
          </button>
        </div>
      </div>

      {/* Compact 2x2 48px Carved KPI Tiles (Living / Wars / Dramas / Trade) */}
      <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 5, flexShrink: 0 }}>
        {[
          { id: "diplomatic", label: obsText(locale, "Living", "Sinh linh", "生灵"), val: livingCount, icon: "/assets/icons/ui/prov_pop.png" },
          { id: "danger_beasts", label: obsText(locale, "Wars", "Chiến sự", "战事"), val: warCount, icon: "/assets/icons/ui/badge_war_banner.png" },
          { id: "great_projects", label: obsText(locale, "Dramas", "Biến cố", "事变"), val: dramaCount, icon: "/assets/icons/ui/medallion_drama_climax.png" },
          { id: "trade_routes", label: obsText(locale, "Trade", "Thương mậu", "商贸"), val: marketCount, icon: "/assets/icons/ui/medallion_trade_flow.png" },
        ].map((tile) => (
          <button
            key={tile.id}
            type="button"
            onClick={() => onRequestMode?.(tile.id)}
            style={{
              height: 48,
              display: "flex",
              alignItems: "center",
              gap: 7,
              padding: "4px 8px",
              borderRadius: 2,
              backgroundColor: "var(--ttd-lacquer-bg)",
              border: "1px solid var(--ttd-brass-line)",
              color: "var(--ttd-gold-text)",
              cursor: "pointer",
              textAlign: "left",
            }}
          >
            <img src={tile.icon} alt="" width={20} height={20} style={{ flexShrink: 0 }} />
            <div style={{ minWidth: 0 }}>
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)", lineHeight: 1.15 }}>{tile.label}</div>
              <div style={{ fontSize: "var(--ttd-text-small)", fontWeight: 700, color: "var(--ttd-gold-tab)", fontVariantNumeric: "tabular-nums" }}>
                {tile.val.toLocaleString(locale === "vi" ? "vi-VN" : locale === "zh_CN" ? "zh-CN" : "en-US")}
              </div>
            </div>
          </button>
        ))}
      </div>

      {/* Stories to Watch Section Header + [Legends] button */}
      <div style={{ display: "flex", flexDirection: "column", gap: 4, flexShrink: 0 }} data-testid="observer-stories-to-watch">
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6 }}>
          <strong style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-brass-bright)", letterSpacing: "0.05em", textTransform: "uppercase" }}>
            {obsText(locale, "Stories to Watch", "Biến Cố Đáng Chú Ý", "风云焦点")}
          </strong>
          {onOpenLegends !== undefined && (
            <button type="button" style={BTN_STYLE} onClick={onOpenLegends} data-testid="btn-world-pulse-legends">
              {obsText(locale, "Legends", "Sử ký", "史记")}
            </button>
          )}
        </div>
        {stories.length > 0 ? (
          stories.map((st) => (
            <div
              key={`story-${st.id}`}
              style={{
                display: "flex",
                alignItems: "center",
                justifyContent: "space-between",
                gap: 6,
                padding: "4px 7px",
                borderRadius: 2,
                backgroundColor: "var(--ttd-lacquer-header)",
                border: "1px solid var(--ttd-brass-line)",
                fontSize: "var(--ttd-text-xs)",
              }}
            >
              <span style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap", flex: 1 }}>{st.headline}</span>
              {renderRippleBadge(st.rippleCount ?? 0, locale)}
              <div style={{ display: "inline-flex", alignItems: "center", gap: 4, flexShrink: 0 }}>
                {st.placeId !== undefined && st.placeId.length > 0 && onLocatePlace !== undefined && (
                  <button
                    type="button"
                    style={BTN_STYLE}
                    data-testid={`btn-pulse-map-${st.id}`}
                    onClick={() => onLocatePlace(st.placeId!)}
                  >
                    {obsText(locale, "Map", "Bản đồ", "地图")}
                  </button>
                )}
                <button
                  type="button"
                  style={BTN_STYLE}
                  onClick={() => (onOpenFeedRow ? onOpenFeedRow(st) : onOpenLegends?.())}
                >
                  {obsText(locale, "Open", "Mở", "查看")}
                </button>
              </div>
            </div>
          ))
        ) : (
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)", fontStyle: "italic" }}>
            {obsText(locale, "Awaiting major continental drama highlights.", "Đang chờ biến cố đại lục mới.", "静待天下风云新变。")}
          </div>
        )}
      </div>

      <hr style={FILIGREE_RULE_STYLE} />

      {/* Feed Filter Pills */}
      <div data-testid="observer-world-pulse-filters" style={{ display: "flex", gap: 3, flexWrap: "wrap", flexShrink: 0 }}>
        {(["all", "wars", "dramas", "economy", "cast", "divine"] as const).map((fid) => {
          const flabel =
            fid === "all"
              ? obsText(locale, "all", "tất cả", "全部")
              : fid === "wars"
                ? obsText(locale, "wars", "chiến sự", "战事")
                : fid === "dramas"
                  ? obsText(locale, "dramas", "biến cố", "事变")
                  : fid === "economy"
                    ? obsText(locale, "economy", "kinh tế", "经济")
                    : fid === "cast"
                      ? obsText(locale, "cast", "nhân vật", "群像")
                      : obsText(locale, "divine", "thiên đạo", "天道");
          return (
            <button
              key={fid}
              type="button"
              onClick={() => setFilter(fid)}
              style={{ ...(filter === fid ? BTN_ACTIVE_STYLE : BTN_STYLE), textTransform: "capitalize" }}
            >
              {flabel}
            </button>
          );
        })}
      </div>

      {/* Full-Height Live World Feed with per-row [Open] */}
      <div
        data-testid="observer-world-pulse-feed"
        style={{
          flex: 1,
          minHeight: 120,
          overflowY: "auto",
          display: "flex",
          flexDirection: "column",
          gap: 4,
          paddingBottom: 2,
        }}
      >
        {rows.length === 0 ? (
          <div style={{ padding: "8px 6px", fontSize: "var(--ttd-text-caption)", color: "var(--ttd-bone-muted)", textAlign: "center" }}>
            {obsText(locale, "No notable world pulse entries for this filter yet.", "Chưa có tin thế sự nào phù hợp bộ lọc này.", "当前筛选下暂无天下脉动记录。")}
          </div>
        ) : (
          rows.map((row) => (
            <div
              key={row.id}
              style={{
                display: "flex",
                alignItems: "center",
                justifyContent: "space-between",
                gap: 6,
                padding: "5px 7px",
                borderRadius: 2,
                backgroundColor: "var(--ttd-lacquer-bg)",
                border: "1px solid var(--ttd-brass-line)",
                fontSize: "var(--ttd-text-caption)",
              }}
            >
              <div style={{ flex: 1, minWidth: 0 }}>
                <div style={{ fontWeight: 600, lineHeight: 1.25 }}>{row.headline}</div>
                <div style={{ display: "flex", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                  <span>{resolveRowDateLabel(row, locale)}</span>
                  {renderRippleBadge(row.rippleCount ?? 0, locale)}
                </div>
              </div>
              <div style={{ display: "inline-flex", alignItems: "center", gap: 4, flexShrink: 0 }}>
                {row.placeId !== undefined && row.placeId.length > 0 && onLocatePlace !== undefined && (
                  <button
                    type="button"
                    style={BTN_STYLE}
                    data-testid={`btn-pulse-map-${row.id}`}
                    onClick={() => onLocatePlace(row.placeId!)}
                  >
                    {obsText(locale, "Map", "Bản đồ", "地图")}
                  </button>
                )}
                <button
                  type="button"
                  style={BTN_STYLE}
                  onClick={() => (onOpenFeedRow ? onOpenFeedRow(row) : onOpenLegends?.())}
                >
                  {obsText(locale, "Open", "Mở", "查看")}
                </button>
              </div>
            </div>
          ))
        )}
      </div>
    </aside>
  );
}
