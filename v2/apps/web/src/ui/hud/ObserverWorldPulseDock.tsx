/**
 * v1 Observer Mode Right-Side World Pulse Dock (`V19` OB-03, OB-07, OB-08, Wave 25E Parity).
 *
 * - Correct v1 lens mappings: Living -> `sect_realms`, Wars -> `diplomatic`,
 *   Dramas -> `calamity`, Trade -> `trade_routes`
 * - `52x122` collapsed tab with `‹`/`›` chevrons + `CollapsedAlertPip` (`wars + climax`, `"9+"`)
 * - Vital tiles: living delta (`+N`/`-N`), climax sub-badge (`"{n} climax"`), auction count (`"{n} auc"`)
 * - 2-4 height-adaptive `Stories to Watch` cards with 40px portrait/icon medallions, subtitle & hot climax border
 * - `Live World Feed` with 34px medallions, click-row-to-pan camera (`onLocatePlace`) & Rosewood tooltips
 */

import { useEffect, useRef, useState, type CSSProperties } from "react";
import { PSEUDO_LOCALE, pseudoTransform } from "../../l10n/index.js";
import { FILIGREE_RULE_STYLE } from "../components/panel_styles.js";
import { arePulseRowsOverlapping, partitionPulseFeed } from "../overlays/hud_overlays_helpers.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../tooltip/use_tooltip_trigger.js";
import {
  ObserverPulseCollapsedTab,
  isClimaxStory,
  renderRippleBadge,
  resolveFeedMedallion,
  resolveRowDateLabel,
} from "./observer_pulse_helpers.js";
import { usePulseDockLayout } from "./observer_dock_hooks.js";
import { useObserverDock } from "./observer_dock_store.js";
import { OpeningFlashpointsSection, useFlashpointActions } from "./observer_flashpoints_section.js";
import {
  dismissOpeningFlashpoints,
  readOpeningFlashpoints,
  toObserverLang,
  useObserverDashboard,
} from "./observer_live_data.js";
import { coalesceFallCascadeRows, type PulseFeedRow } from "./world_feed_coalescer.js";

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
  border: "1px solid var(--ttd-brass-bright)",
  color: "var(--ttd-gold-tab)",
};

export interface ObserverWorldPulseDockProps {
  readonly dateLabel: string;
  readonly livingCount: number;
  readonly livingDelta?: number;
  readonly warCount: number;
  readonly dramaCount: number;
  readonly climaxCount?: number;
  readonly marketCount: number;
  readonly auctionCount?: number;
  readonly feed: readonly PulseFeedRow[];
  readonly locale?: string;
  readonly maxHeightExpr?: string;
  readonly initialCollapsed?: boolean;
  readonly onRequestMode?: (modeId: string) => void;
  readonly onOpenLegends?: () => void;
  readonly onOpenFeedRow?: (row: PulseFeedRow) => void;
  readonly onLocatePlace?: (placeId: string) => void;
}

/** `340px` full-height World Pulse Dock with painted banner, v1 lens KPI tiles, medallions & tooltips. */
export function ObserverWorldPulseDock({
  dateLabel,
  livingCount,
  livingDelta = 0,
  warCount,
  dramaCount,
  climaxCount = 0,
  marketCount,
  auctionCount = 0,
  feed,
  locale = "en",
  maxHeightExpr = "calc(100vh - 104px)",
  initialCollapsed = false,
  onRequestMode,
  onOpenLegends,
  onOpenFeedRow,
  onLocatePlace,
}: ObserverWorldPulseDockProps) {
  const lang = toObserverLang(locale);
  const [collapsed, setCollapsed] = useState(initialCollapsed);
  const [keepOpenBesideGod, setKeepOpenBesideGod] = useState(false);
  const [, setDismissTick] = useState(0);
  const rootRef = useRef<HTMLDivElement | null>(null);
  const { shiftPx, foldForGodDrawer } = usePulseDockLayout(rootRef);
  const { followedPid } = useObserverDock();
  const dashboard = useObserverDashboard();
  const flashpointActions = useFlashpointActions(lang, dashboard, onLocatePlace);
  const [filter, setFilter] = useState<"all" | PulseFeedRow["category"]>("all");
  const [storiesCap, setStoriesCap] = useState<number>(() => {
    if (typeof window === "undefined") return 2;
    return window.innerHeight >= 1000 ? 4 : window.innerHeight >= 860 ? 3 : 2;
  });

  useEffect(() => {
    if (typeof window === "undefined") return undefined;
    const onResize = (): void => {
      setStoriesCap(window.innerHeight >= 1000 ? 4 : window.innerHeight >= 860 ? 3 : 2);
    };
    window.addEventListener("resize", onResize);
    return () => window.removeEventListener("resize", onResize);
  }, []);

  useEffect(() => {
    if (!foldForGodDrawer) setKeepOpenBesideGod(false);
  }, [foldForGodDrawer]);

  if (collapsed || (foldForGodDrawer && !keepOpenBesideGod)) {
    return (
      <div ref={rootRef} style={{ marginTop: -shiftPx, display: "flex", justifyContent: "flex-end" }}>
        <ObserverPulseCollapsedTab
          warCount={warCount}
          climaxCount={climaxCount}
          locale={locale}
          onExpand={() => { setCollapsed(false); setKeepOpenBesideGod(true); }}
        />
      </div>
    );
  }

  const flashpoints = readOpeningFlashpoints(dashboard);
  const watchedIds = new Set((dashboard?.watched ?? []).map((w) => w.target_id));

  const { stories, rows } = partitionPulseFeed(coalesceFallCascadeRows(feed), filter, storiesCap);
  const numLoc = locale === "vi" ? "vi-VN" : locale === "zh_CN" ? "zh-CN" : "en-US";

  const vitalTiles = [
    {
      id: "sect_realms",
      label: obsText(locale, "Living", "Sinh linh", "生灵"),
      val: livingCount,
      icon: "/assets/icons/ui/prov_pop.png",
      subBadge: livingDelta !== 0 ? `${livingDelta > 0 ? "+" : ""}${livingDelta}` : null,
      subColor: livingDelta > 0 ? "var(--ttd-delta-pos)" : "var(--ttd-cinnabar-light)",
      hot: false,
      tip: obsText(locale, "Living cultivators across the continent. Click to switch to Sect Realms lens.", "Số tu sĩ còn sống trên đại lục. Nhấp để mở ống kính Cương Vực.", "大陆在世修士总数。点击切换至宗门疆域视图。"),
    },
    {
      id: "diplomatic",
      label: obsText(locale, "Wars", "Chiến sự", "战事"),
      val: warCount,
      icon: "/assets/icons/ui/badge_war_banner.png",
      subBadge: null,
      subColor: "var(--ttd-cinnabar-light)",
      hot: warCount > 0,
      tip: obsText(locale, "Active sect wars. Click to switch to Diplomatic & War lens.", "Chiến tranh tông môn đang diễn ra. Nhấp để mở ống kính Chiến Tranh.", "进行中的宗门战事。点击切换至外交与战事视图。"),
    },
    {
      id: "calamity",
      label: obsText(locale, "Dramas", "Biến cố", "事变"),
      val: dramaCount,
      icon: "/assets/icons/ui/medallion_drama_climax.png",
      subBadge: climaxCount > 0 ? obsText(locale, `${climaxCount} climax`, `${climaxCount} cao trào`, `${climaxCount} 高潮`) : null,
      subColor: "var(--ttd-cinnabar-light)",
      hot: climaxCount > 0,
      tip: obsText(locale, "Active emergent dramas & calamities. Click to switch to Live Dramas lens.", "Biến cố đang bùng phát. Nhấp để mở ống kính Biến Cố & Thiên Tai.", "进行中的动态事变与天劫。点击切换至风云剧变视图。"),
    },
    {
      id: "trade_routes",
      label: obsText(locale, "Trade", "Thương mậu", "商贸"),
      val: marketCount,
      icon: "/assets/icons/ui/medallion_trade_flow.png",
      subBadge: auctionCount > 0 ? obsText(locale, `${auctionCount} auc`, `${auctionCount} đấu giá`, `${auctionCount} 拍卖`) : null,
      subColor: "var(--ttd-gold-tab)",
      hot: false,
      tip: obsText(locale, "Active regional markets & auctions. Click to switch to Trade Routes lens.", "Phường thị và đại đấu giá. Nhấp để mở ống kính Thương Lộ.", "活跃坊市与拍卖行。点击切换至商贸路线视图。"),
    },
  ] as const;

  return (
    <div ref={rootRef} style={{ marginTop: -shiftPx, display: "flex", flexDirection: "column", minHeight: 0 }}>
    <aside
      data-testid="observer-world-pulse-dock"
      style={{
        width: 340,
        boxSizing: "border-box",
        maxHeight: shiftPx === 0 ? maxHeightExpr : `calc(${maxHeightExpr} + ${shiftPx}px)`,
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
            ›
          </button>
        </div>
      </div>

      {/* Compact 2x2 48px Carved KPI Tiles with v1 lens mappings & Rosewood tooltips */}
      <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 5, flexShrink: 0 }}>
        {vitalTiles.map((tile) => (
          <button
            key={tile.id}
            type="button"
            data-testid={`pulse-vital-${tile.id}`}
            onClick={() => onRequestMode?.(tile.id)}
            {...createTooltipTriggerProps<HTMLButtonElement>({
              entityKey: `ui:pulse:vital:${tile.id}`,
              inlineFallback: buildInlineTooltip(`ui:pulse:vital:${tile.id}`, tile.label, tile.tip),
              placement: "bottom-left",
            })}
            style={{
              height: 48,
              display: "flex",
              alignItems: "center",
              gap: 7,
              padding: "4px 8px",
              borderRadius: 2,
              backgroundColor: "var(--ttd-lacquer-bg)",
              border: `1px solid ${tile.hot ? "var(--ttd-cinnabar)" : "var(--ttd-brass-line)"}`,
              color: "var(--ttd-gold-text)",
              cursor: "pointer",
              textAlign: "left",
            }}
          >
            <img src={tile.icon} alt="" width={20} height={20} style={{ flexShrink: 0 }} />
            <div style={{ minWidth: 0, flex: 1 }}>
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)", lineHeight: 1.15 }}>{tile.label}</div>
              <div style={{ display: "flex", alignItems: "baseline", gap: 4 }}>
                <span style={{ fontSize: "var(--ttd-text-small)", fontWeight: 700, color: "var(--ttd-gold-tab)", fontVariantNumeric: "tabular-nums" }}>
                  {tile.val.toLocaleString(numLoc)}
                </span>
                {tile.subBadge !== null && (
                  <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: tile.subColor, fontVariantNumeric: "tabular-nums" }}>
                    {tile.subBadge}
                  </span>
                )}
              </div>
            </div>
          </button>
        ))}
      </div>

      {/* On Turn 1 the curated flashpoints stand in for the stories, and share one scroll with the feed. */}
      <div style={flashpoints.length > 0 ? { flex: 1, minHeight: 0, overflowY: "auto", display: "flex", flexDirection: "column", gap: 7 } : { display: "contents" }}>
      {flashpoints.length > 0 ? (
        <OpeningFlashpointsSection
          flashpoints={flashpoints}
          lang={lang}
          watchedIds={watchedIds}
          followedPid={followedPid}
          {...flashpointActions}
          onDismiss={() => { dismissOpeningFlashpoints(); setDismissTick((n) => n + 1); }}
        />
      ) : (
      /* Stories to Watch Section Header + [Legends] button */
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
          stories.map((st) => {
            const hot = isClimaxStory(st);
            return (
              <div
                key={`story-${st.id}`}
                data-climax={hot ? "true" : "false"}
                {...createTooltipTriggerProps<HTMLDivElement>({
                  entityKey: `ui:pulse:story:${st.id}`,
                  inlineFallback: buildInlineTooltip(`ui:pulse:story:${st.id}`, st.headline, resolveRowDateLabel(st, locale)),
                  placement: "bottom-left",
                })}
                style={{
                  display: "flex",
                  alignItems: "center",
                  gap: 6,
                  padding: "4px 6px",
                  borderRadius: 2,
                  backgroundColor: "var(--ttd-lacquer-header)",
                  border: `1px solid ${hot ? "var(--ttd-cinnabar)" : "var(--ttd-brass-line)"}`,
                  fontSize: "var(--ttd-text-xs)",
                }}
              >
                <img
                  src={resolveFeedMedallion(st)}
                  alt=""
                  width={40}
                  height={40}
                  style={{ flexShrink: 0, borderRadius: 2, border: "1px solid var(--ttd-brass-line)", backgroundColor: "var(--ttd-lacquer-deep)" }}
                />
                <div style={{ flex: 1, minWidth: 0 }}>
                  <div style={{ fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{st.headline}</div>
                  <div style={{ display: "flex", alignItems: "center", gap: 4, color: "var(--ttd-bone-muted)" }}>
                    <span>{resolveRowDateLabel(st, locale)}</span>
                    {renderRippleBadge(st.rippleCount ?? 0, locale)}
                  </div>
                </div>
                <div style={{ display: "flex", flexDirection: "column", gap: 2, flexShrink: 0 }}>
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
            );
          })
        ) : (
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)", fontStyle: "italic" }}>
            {obsText(locale, "Awaiting major continental drama highlights.", "Đang chờ biến cố đại lục mới.", "静待天下风云新变。")}
          </div>
        )}
      </div>
      )}

      <hr style={{ ...FILIGREE_RULE_STYLE, flexShrink: 0 }} />

      {/* Feed Filter Pills (Title-cased matching v1) */}
      <div data-testid="observer-world-pulse-filters" style={{ display: "flex", gap: 3, flexWrap: "wrap", flexShrink: 0 }}>
        {(["all", "wars", "dramas", "economy", "cast", "divine"] as const).map((fid) => {
          const flabel =
            fid === "all"
              ? obsText(locale, "All", "Tất cả", "全部")
              : fid === "wars"
                ? obsText(locale, "Wars", "Chiến sự", "战事")
                : fid === "dramas"
                  ? obsText(locale, "Dramas", "Biến cố", "事变")
                  : fid === "economy"
                    ? obsText(locale, "Economy", "Kinh tế", "经济")
                    : fid === "cast"
                      ? obsText(locale, "Cast", "Nhân vật", "群像")
                      : obsText(locale, "Divine", "Thiên Đạo", "天道");
          return (
            <button key={fid} type="button" onClick={() => setFilter(fid)} style={filter === fid ? BTN_ACTIVE_STYLE : BTN_STYLE}>
              {flabel}
            </button>
          );
        })}
      </div>

      {/* Full-Height Live World Feed with 34px medallions + click-row-to-pan + [Open] */}
      <div
        data-testid="observer-world-pulse-feed"
        style={{
          ...(flashpoints.length > 0 ? { flexShrink: 0 } : { flex: 1, minHeight: 120, overflowY: "auto" }),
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
              {...createTooltipTriggerProps<HTMLDivElement>({
                entityKey: `ui:pulse:row:${row.id}`,
                inlineFallback: buildInlineTooltip(
                  `ui:pulse:row:${row.id}`,
                  row.headline,
                  row.placeId
                    ? obsText(locale, "Click row to pan camera to location, or Open to inspect.", "Nhấp dòng để đưa camera tới địa điểm, hoặc Mở để xem chi tiết.", "点击条目跳转镜头至事发地，或点查看详情。")
                    : resolveRowDateLabel(row, locale),
                ),
                placement: "bottom-left",
              })}
              style={{
                display: "flex",
                alignItems: "center",
                gap: 6,
                padding: "5px 7px",
                borderRadius: 2,
                backgroundColor: "var(--ttd-lacquer-bg)",
                border: "1px solid var(--ttd-brass-line)",
                fontSize: "var(--ttd-text-caption)",
              }}
            >
              <button
                type="button"
                data-testid={`pulse-row-pan-${row.id}`}
                onClick={() => {
                  if (row.placeId && onLocatePlace !== undefined) onLocatePlace(row.placeId);
                  else if (onOpenFeedRow !== undefined) onOpenFeedRow(row);
                }}
                style={{
                  flex: 1,
                  minWidth: 0,
                  display: "flex",
                  alignItems: "center",
                  gap: 6,
                  padding: 0,
                  border: "none",
                  background: "transparent",
                  color: "inherit",
                  textAlign: "left",
                  cursor: "pointer",
                }}
              >
                <img src={resolveFeedMedallion(row)} alt="" width={34} height={34} style={{ flexShrink: 0, borderRadius: 2 }} />
                <div style={{ flex: 1, minWidth: 0 }}>
                  <div style={{ fontWeight: 600, lineHeight: 1.25 }}>{row.headline}</div>
                  <div style={{ display: "flex", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                    <span>{resolveRowDateLabel(row, locale)}</span>
                    {renderRippleBadge(row.rippleCount ?? 0, locale)}
                  </div>
                </div>
              </button>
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
      </div>
    </aside>
    </div>
  );
}
