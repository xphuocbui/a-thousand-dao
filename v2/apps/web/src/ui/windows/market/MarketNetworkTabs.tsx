/**
 * Pavilion showcase lots + pinned right-hand SELECTED pane, Great Markets network,
 * ClaimBoxInset inspection, and Auction Schedule + in-place Consign Lot pane (`V12` `MKT-04`).
 *
 * Strictly zero raw `#hex` literals and zero unwrapped disabled button tooltips.
 */

import { useState } from "react";
import type { EconomyDetailView, MarketView } from "@ttd/bridge-types";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import {
  InlineSymbol,
  SpiritStoneAmount,
  dispatchWindowCommand,
  formatLt,
  formatSeason,
  humanizeSlug,
  navigateToWindow,
  resolveItemIcon,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  MARKET_LIST_ROW_STYLE,
  buildListingItemCard,
  formatMarketItemKind,
  formatPriceDelta,
  isShowcaseLotBuyableHere,
  marketIconSocketStyle,
  marketRarityInkVar,
  resolveV1MarketGroup,
  sortMarketAuctions,
  trMarket,
  type ExtendedMarketItemDto,
} from "./market_helpers.js";
import {
  buildCollectClaimBoxCommand,
  computeEquippedComparison,
  type ExtendedMarketView,
  type MarketClaimBoxItemDto,
} from "./market_parity_helpers.js";
import { MarketClaimBoxInset } from "./MarketClaimBoxInset.js";
import { MarketConsignPane } from "./MarketConsignPane.js";
import { MarketItemDossier } from "./MarketItemDossier.js";
import { ListingSectionHeader } from "./MarketListPane.js";

type MarketLang = UiLang;
type MarketSpread = EconomyDetailView["spreads"][number];

export interface MarketPavilionTabProps {
  readonly data: MarketView;
  readonly spreads: readonly MarketSpread[];
  readonly equippedItems?: readonly ExtendedMarketItemDto[];
  readonly carryWeight?: number;
  readonly cargoCap?: number;
  readonly busyCmd: boolean;
  readonly isAtMarketHere: boolean;
  readonly isExactPlace?: boolean;
  readonly playerLocationId?: string | null;
  readonly claimBoxCount?: number;
  readonly lang: MarketLang;
  readonly onRunAction: (fn: () => Promise<WindowCommandResult>) => Promise<boolean>;
  readonly onSelectMarket: (marketId: string) => void;
}

/** 2-pane Pavilion showcase lots + pinned SELECTED pane + ClaimBoxInset + Great Markets network. */
export function MarketPavilionTab({
  data,
  spreads,
  equippedItems = [],
  carryWeight = 0,
  cargoCap = 30,
  busyCmd,
  isAtMarketHere,
  isExactPlace,
  playerLocationId = null,
  claimBoxCount = 0,
  lang,
  onRunAction,
  onSelectMarket,
}: MarketPavilionTabProps) {
  const [selectedLotId, setSelectedLotId] = useState<string | null>(null);
  const [claimOpen, setClaimOpen] = useState(claimBoxCount > 0);
  const extData = data as ExtendedMarketView;
  const claimItems: readonly MarketClaimBoxItemDto[] = extData.claim_box_items ?? [];
  const canClaimHere = isExactPlace ?? isAtMarketHere;
  const activeLot =
    data.showcase_lots.find((l) => l.item_id === selectedLotId) ?? data.showcase_lots[0] ?? null;
  const activeLotBuyable =
    activeLot !== null && isShowcaseLotBuyableHere(activeLot, playerLocationId, isAtMarketHere);
  const activeLotHost = activeLot?.place_name?.trim() || activeLot?.place_id?.trim() || "";
  const activeLotCard =
    activeLot !== null
      ? buildListingItemCard({
          id: `show:${activeLot.item_id}`,
          source: "showcase",
          name: activeLot.name,
          kind: activeLot.kind,
          v1Group: resolveV1MarketGroup(activeLot.kind),
          category: activeLot.kind === "cong_phap" || activeLot.kind === "manual" ? "art" : "gear",
          grade: activeLot.grade,
          rarity: Math.max(0, Math.min(5, Math.trunc(activeLot.grade))),
          priceLt: activeLot.price_lt,
          stock: 1,
          itemId: activeLot.item_id,
          placeName: activeLot.place_name ?? null,
        })
      : null;

  return (
    <div
      className="ttd-v1-ground"
      style={{ display: "flex", flexDirection: "column", gap: 8, padding: 6, borderRadius: 2, border: "1px solid var(--ttd-sepia-line)" }}
      data-testid="market-pavilion-tab"
    >
      {(claimOpen || claimBoxCount > 0) && (
        <MarketClaimBoxInset
          placeName={data.name}
          claimBoxCount={claimBoxCount}
          claimBoxItems={claimItems}
          carryWeight={carryWeight}
          cargoCap={cargoCap}
          canClaimHere={canClaimHere}
          busy={busyCmd}
          lang={lang}
          onCollectAllFitting={(fittingIds) =>
            void onRunAction(() => dispatchWindowCommand(buildCollectClaimBoxCommand(null, fittingIds)))
          }
          onCollectSingle={(item) => {
            const cid = item.id ?? item.item_id ?? "";
            if (cid.length > 0) {
              void onRunAction(() => dispatchWindowCommand(buildCollectClaimBoxCommand(item.auction_id ?? null, [cid])));
            }
          }}
          {...(claimBoxCount === 0 ? { onClose: () => setClaimOpen(false) } : {})}
        />
      )}

      <div style={{ display: "grid", gridTemplateColumns: "minmax(0, 1fr) 350px", gap: 8, alignItems: "start" }}>
        <section className="ttd-v1-inset" style={{ display: "flex", flexDirection: "column", padding: "8px 10px", gap: 6 }}>
          <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 8 }}>
            <div style={{ flex: 1 }}>
              <ListingSectionHeader
                icon="/assets/icons/ui/win_provinces.png"
                label={trMarket(lang, "PAVILION SHOWCASE LOTS", "VẬT PHẨM BẢO CÁC", "宝阁珍品")}
                count={data.showcase_lots.length}
              />
            </div>
            <button
              type="button"
              className="ttd-wood-btn"
              data-testid="btn-market-collect-claim-box"
              onClick={() => setClaimOpen((v) => !v)}
            >
              {trMarket(lang, `Claim Box (${claimBoxCount})`, `Hòm Lưu (${claimBoxCount})`, `拍品箱 (${claimBoxCount})`)}
            </button>
          </div>
          {data.showcase_lots.length === 0 ? (
            <div style={{ fontSize: "var(--ttd-text-small)", fontStyle: "italic", color: "var(--ttd-ink-muted)", padding: "10px 4px" }}>
              {trMarket(lang, "No Pavilion showcase lots stocked this season.", "Mùa này Bảo Các chưa có hàng trưng bày.", "本季宝阁暂无陈列珍品。")}
            </div>
          ) : (
            <div style={{ display: "flex", flexDirection: "column", gap: 5, maxHeight: "calc(100vh - 340px)", overflowY: "auto" }}>
              {data.showcase_lots.map((lot) => {
                const hostBuyable = isShowcaseLotBuyableHere(lot, playerLocationId, isAtMarketHere);
                const hostLabel = lot.place_name?.trim() || lot.place_id?.trim() || "";
                const selected = activeLot?.item_id === lot.item_id;
                const rarity = Math.max(0, Math.min(5, Math.trunc(lot.grade)));
                const buyBtnDisabled = busyCmd || !hostBuyable || data.player_balance_lt < lot.price_lt || carryWeight + 1 > cargoCap;
                const buyReason = !hostBuyable
                  ? trMarket(lang, `Travel to ${hostLabel || "the host town"} to buy this showcase lot.`, `Hãy tới ${hostLabel || "trấn trưng bày"} để mua vật phẩm Bảo Các này.`, `请前往${hostLabel || "所在城镇"}购买此宝阁珍品。`)
                  : carryWeight + 1 > cargoCap
                    ? trMarket(lang, "Cargo full — free space in Inventory first.", "Hành lý đầy — hãy dọn bớt chỗ trong Túi Đồ trước.", "负重已满——请先腾出背包空间。")
                    : undefined;
                const lotBtnTip = createTooltipTriggerProps<HTMLSpanElement>({
                  entityKey: `ui:market:pav_buy:${lot.item_id}`,
                  disabled: buyReason === undefined,
                  placement: "top-left",
                  inlineFallback: buyReason !== undefined ? buildInlineTooltip(`ui:market:pav_buy:${lot.item_id}`, lot.name, buyReason) : undefined,
                });
                return (
                  <div
                    key={lot.item_id}
                    onClick={() => setSelectedLotId(lot.item_id)}
                    style={{
                      ...MARKET_LIST_ROW_STYLE,
                      border: selected ? "2px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-parchment-border)",
                      backgroundColor: selected ? "var(--ttd-row-paper-sel)" : "var(--ttd-row-paper)",
                    }}
                  >
                    <span style={marketIconSocketStyle(54, rarity, false)}>
                      <img
                        src={resolveItemIcon(/^(?:i\d+|lot_)/i.test(lot.item_id.trim()) ? lot.name : lot.item_id, lot.kind)}
                        alt=""
                        width={48}
                        height={48}
                        style={{ objectFit: "contain" }}
                      />
                    </span>
                    <div style={{ flex: 1, minWidth: 0 }}>
                      <div style={{ fontWeight: 700, fontSize: "var(--ttd-text-body)", color: marketRarityInkVar(rarity), overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                        {lot.name}
                      </div>
                      <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }}>
                        {formatMarketItemKind(lot.kind, lang)} · T{lot.grade}
                        {hostLabel.length > 0 ? ` · ${hostLabel}` : ""}
                      </div>
                    </div>
                    <span {...lotBtnTip} style={{ display: "inline-flex" }}>
                      <button
                        type="button"
                        className={buyBtnDisabled ? "ttd-btn ttd-parchment-disabled" : "ttd-btn ttd-btn-compact ttd-btn-commit"}
                        data-testid={`btn-showcase-buy-${lot.item_id}`}
                        disabled={buyBtnDisabled}
                        onClick={(ev) => {
                          ev.stopPropagation();
                          void onRunAction(() =>
                            dispatchWindowCommand({ kind: "market_buy_showcase", market_id: data.market_id, item_id: lot.item_id }),
                          );
                        }}
                      >
                        {formatLt(lot.price_lt)}
                      </button>
                    </span>
                  </div>
                );
              })}
            </div>
          )}
        </section>

        <aside className="ttd-v1-inset" style={{ display: "flex", flexDirection: "column", padding: "10px 12px", gap: 8, borderColor: "var(--ttd-sepia-line)" }} data-testid="market-pavilion-selected">
          <div style={{ display: "flex", flexDirection: "column", gap: 3 }}>
            <div style={{ display: "flex", alignItems: "center", gap: 6, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-body)", fontWeight: 700, letterSpacing: "0.05em", color: "var(--ttd-ink-gilt)" }}>
              <img src="/assets/icons/ui/badge_combat_jian.png" alt="" width={18} height={18} style={{ objectFit: "contain" }} />
              {trMarket(lang, "SELECTED", "ĐANG CHỌN", "当前选中")}
            </div>
            <hr aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, opacity: 0.9 }} />
          </div>
          {activeLot === null || activeLotCard === null ? (
            <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
              {trMarket(lang, "Select a Pavilion showcase lot to inspect pricing and venue terms.", "Chọn vật phẩm Bảo Các để xem giá và điều kiện.", "选择宝阁珍品查看详情。")}
            </div>
          ) : (
            <>
              <div style={{ fontSize: "var(--ttd-text-body)", fontWeight: 700, color: "var(--ttd-ink-dark)", fontVariantNumeric: "tabular-nums" }}>
                {trMarket(lang, "Asking Price:", "Giá bán:", "售价：")} {formatLt(activeLot.price_lt)}
              </div>
              {activeLotHost.length > 0 && (
                <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                  {trMarket(lang, "Venue:", "Tại:", "地点：")} {activeLotHost}
                </div>
              )}
              <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-delta-warn)", fontWeight: 600 }}>
                {trMarket(lang, "Pavilion markup (~1.80× appraisal) vs instant pawn (0.55×).", "Giá Bảo Các (~1.80× định giá) so với cầm đồ nhanh (0.55×).", "宝阁标价（约1.80×估价），典当仅按0.55×回收。")}
              </div>
              <button
                type="button"
                className={busyCmd || !activeLotBuyable || data.player_balance_lt < activeLot.price_lt || carryWeight + 1 > cargoCap ? "ttd-btn ttd-parchment-disabled" : "ttd-btn ttd-btn-commit"}
                disabled={busyCmd || !activeLotBuyable || data.player_balance_lt < activeLot.price_lt || carryWeight + 1 > cargoCap}
                style={{ width: "100%", minHeight: 36, fontWeight: 700 }}
                onClick={() =>
                  void onRunAction(() =>
                    dispatchWindowCommand({ kind: "market_buy_showcase", market_id: data.market_id, item_id: activeLot.item_id }),
                  )
                }
              >
                {trMarket(lang, `Purchase (${formatLt(activeLot.price_lt)})`, `Mua (${formatLt(activeLot.price_lt)})`, `购买 (${formatLt(activeLot.price_lt)})`)}
              </button>
              <MarketItemDossier
                itemCard={activeLotCard}
                comparison={computeEquippedComparison(activeLotCard, equippedItems)}
                lang={lang}
              />
            </>
          )}
        </aside>
      </div>

      <section className="ttd-v1-inset" style={{ display: "flex", flexDirection: "column", padding: "8px 10px", gap: 6 }}>
        <ListingSectionHeader
          icon="/assets/map/symbols/market.png"
          label={trMarket(lang, "GREAT MARKETS NETWORK", "MẠNG LƯỚI ĐẠI PHƯỜNG THỊ", "大坊市网络")}
          count={spreads.length}
        />
        <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 6 }}>
          {spreads.map((sp) => {
            const delta = formatPriceDelta(sp.price_index);
            const current = sp.market_id === data.market_id;
            return (
              <button
                key={sp.market_id}
                type="button"
                onClick={() => onSelectMarket(sp.market_id)}
                style={{
                  display: "flex",
                  alignItems: "center",
                  gap: 8,
                  padding: "6px 8px",
                  borderRadius: 2,
                  border: current ? "2px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-parchment-border)",
                  backgroundColor: current ? "var(--ttd-tab-active-bg)" : "var(--ttd-row-paper)",
                  color: current ? "var(--ttd-gold-tab)" : "var(--ttd-ink-dark)",
                  fontFamily: "inherit",
                  textAlign: "left",
                  cursor: "pointer",
                }}
              >
                <img src="/assets/map/symbols/market.png" alt="" width={22} height={22} style={{ borderRadius: 2, objectFit: "contain", flexShrink: 0 }} />
                <div style={{ flex: 1, minWidth: 0 }}>
                  <div style={{ fontSize: "var(--ttd-text-small)", fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{sp.label}</div>
                  <div style={{ fontSize: "var(--ttd-text-xs)", opacity: 0.85, display: "flex", alignItems: "center", gap: 4 }}>
                    <span>{trMarket(lang, "Pool", "Quỹ", "公池")}:</span>
                    <SpiritStoneAmount amount={Math.round(sp.pool_balance_lt)} size={14} />
                  </div>
                </div>
                <span style={{ display: "inline-flex", alignItems: "center", gap: 2, fontSize: "var(--ttd-text-small)", fontWeight: 700, color: current ? "var(--ttd-gold-tab)" : delta.colorVar }}>
                  {delta.trendKind === "up" && <InlineSymbol id="trend_up" size={14} />}
                  {delta.trendKind === "down" && <InlineSymbol id="trend_down" size={14} />}
                  {delta.pctLabel}
                </span>
              </button>
            );
          })}
        </div>
      </section>
    </div>
  );
}

export interface MarketAuctionsTabProps {
  readonly data: MarketView;
  readonly inventoryItems?: readonly ExtendedMarketItemDto[];
  readonly carryWeight?: number;
  readonly cargoCap?: number;
  readonly busyCmd: boolean;
  readonly isAtMarketHere: boolean;
  readonly isExactPlace?: boolean;
  readonly playerLocationId?: string | null;
  readonly claimBoxCount?: number;
  readonly lang: MarketLang;
  readonly onRunAction: (fn: () => Promise<WindowCommandResult>) => Promise<boolean>;
}

/** 2-pane Auction Schedule + ClaimBoxInset + full in-place Consign Lot pane (`market_window.gd:3373-3558`). */
export function MarketAuctionsTab({
  data,
  inventoryItems = [],
  carryWeight = 0,
  cargoCap = 30,
  busyCmd,
  isAtMarketHere,
  isExactPlace,
  playerLocationId = null,
  claimBoxCount = 0,
  lang,
  onRunAction,
}: MarketAuctionsTabProps) {
  const [claimOpen, setClaimOpen] = useState(claimBoxCount > 0);
  const extData = data as ExtendedMarketView;
  const claimItems: readonly MarketClaimBoxItemDto[] = extData.claim_box_items ?? [];
  const canClaimHere = isExactPlace ?? isAtMarketHere;
  const sortedAuctions = sortMarketAuctions(data.auctions);

  return (
    <div
      className="ttd-v1-ground"
      style={{ display: "flex", flexDirection: "column", gap: 8, padding: 6, borderRadius: 2, border: "1px solid var(--ttd-sepia-line)" }}
    >
      {(claimOpen || claimBoxCount > 0) && (
        <MarketClaimBoxInset
          placeName={data.name}
          claimBoxCount={claimBoxCount}
          claimBoxItems={claimItems}
          carryWeight={carryWeight}
          cargoCap={cargoCap}
          canClaimHere={canClaimHere}
          busy={busyCmd}
          lang={lang}
          onCollectAllFitting={(fittingIds) =>
            void onRunAction(() => dispatchWindowCommand(buildCollectClaimBoxCommand(null, fittingIds)))
          }
          onCollectSingle={(item) => {
            const cid = item.id ?? item.item_id ?? "";
            if (cid.length > 0) {
              void onRunAction(() => dispatchWindowCommand(buildCollectClaimBoxCommand(item.auction_id ?? null, [cid])));
            }
          }}
          {...(claimBoxCount === 0 ? { onClose: () => setClaimOpen(false) } : {})}
        />
      )}

      <div style={{ display: "grid", gridTemplateColumns: "minmax(0, 1fr) 350px", gap: 8, alignItems: "start" }}>
        <section className="ttd-v1-inset" style={{ display: "flex", flexDirection: "column", padding: "8px 10px", gap: 6 }}>
          <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 8 }}>
            <div style={{ flex: 1 }}>
              <ListingSectionHeader
                icon="/assets/icons/ui/medallion_auction_bell.png"
                label={trMarket(lang, "AUCTION SCHEDULE", "LỊCH ĐẤU GIÁ", "拍卖日程")}
                count={data.auctions.length}
              />
            </div>
            <button
              type="button"
              className="ttd-wood-btn"
              data-testid="btn-market-auctions-claim-box"
              onClick={() => setClaimOpen((v) => !v)}
            >
              {trMarket(lang, `Claim Box (${claimBoxCount})`, `Hòm Lưu (${claimBoxCount})`, `拍品箱 (${claimBoxCount})`)}
            </button>
          </div>

          <div style={{ display: "flex", flexDirection: "column", gap: 5, minHeight: 320, maxHeight: "calc(100vh - 340px)", overflowY: "auto" }}>
            {sortedAuctions.slice(0, 18).map((auc) => {
              const isOpen = auc.status.toLowerCase() === "open";
              const atVenue = playerLocationId !== null && playerLocationId === auc.place_id;
              const canEnter = isOpen && atVenue;
              const enterReason = !isOpen
                ? trMarket(lang, "Auction is not open for entry yet.", "Phiên đấu giá chưa mở cửa.", "拍卖尚未开场。")
                : !atVenue
                  ? trMarket(lang, `Travel to ${auc.place_name} to enter.`, `Hãy tới ${auc.place_name} để vào phiên.`, `请前往${auc.place_name}入场。`)
                  : undefined;
              const enterTip = createTooltipTriggerProps<HTMLSpanElement>({
                entityKey: `ui:market:auc_enter:${auc.auction_id}`,
                disabled: enterReason === undefined,
                placement: "top-left",
                inlineFallback: enterReason !== undefined ? buildInlineTooltip(`ui:market:auc_enter:${auc.auction_id}`, auc.place_name, enterReason) : undefined,
              });
              const rowTip = createTooltipTriggerProps<HTMLDivElement>({
                entityKey: `ui:market:auc_row:${auc.auction_id}`,
                placement: "right",
                inlineFallback: buildInlineTooltip(
                  `ui:market:auc_row:${auc.auction_id}`,
                  auc.place_name,
                  `${humanizeSlug(auc.status)} · Y${Math.floor(auc.fire_season / 4)} ${formatSeason(((auc.fire_season % 4) + 4) % 4, lang)} · ${auc.lot_count} ${trMarket(lang, "lots", "lô", "批")}${auc.is_great_seat ? " · Great Seat" : ""}`,
                ),
              });
              return (
                <div key={auc.auction_id} {...rowTip} style={{ ...MARKET_LIST_ROW_STYLE, minHeight: 60, cursor: "default" }}>
                  <span style={marketIconSocketStyle(44, auc.is_great_seat ? 4 : 2, false)}>
                    <img src="/assets/icons/ui/medallion_auction_bell.png" alt="" width={34} height={34} style={{ objectFit: "contain" }} />
                  </span>
                  <div style={{ flex: 1, minWidth: 0 }}>
                    <div style={{ fontWeight: 700, fontSize: "var(--ttd-text-body)", color: "var(--ttd-ink-dark)", display: "inline-flex", alignItems: "center", gap: 4 }}>
                      <span>{auc.place_name}</span>
                      {auc.is_great_seat ? <InlineSymbol id="spark_gem" size={14} /> : null}
                    </div>
                    <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }}>
                      {humanizeSlug(auc.status)} · Y{Math.floor(auc.fire_season / 4)} {formatSeason(((auc.fire_season % 4) + 4) % 4, lang)} · {auc.lot_count}{" "}
                      {trMarket(lang, "lots", "lô", "批")}
                      {typeof auc.route_eta_seasons === "number" && auc.route_eta_seasons > 0 ? ` · ETA ${auc.route_eta_seasons}s` : ""}
                      {auc.sealed_screen === true ? ` · ${trMarket(lang, "Silk Screen", "Màn Lụa", "纱幕")}` : ""}
                    </div>
                  </div>
                  <button type="button" className="ttd-wood-btn" onClick={() => navigateToWindow("auction", auc.auction_id)}>
                    {trMarket(lang, "View", "Xem", "查看")}
                  </button>
                  <span {...enterTip} style={{ display: "inline-flex" }}>
                    <button
                      type="button"
                      className={busyCmd || !canEnter ? "ttd-btn ttd-parchment-disabled" : "ttd-btn-gold"}
                      disabled={busyCmd || !canEnter}
                      data-testid={`btn-market-auction-enter-${auc.auction_id}`}
                      onClick={() =>
                        void onRunAction(() =>
                          dispatchWindowCommand({ kind: "auction_enter", auction_id: auc.auction_id }),
                        ).then((ok) => {
                          if (ok) navigateToWindow("auction", auc.auction_id);
                        })
                      }
                    >
                      {trMarket(lang, "Enter", "Vào", "进入")}
                    </button>
                  </span>
                </div>
              );
            })}
            {data.auctions.length > 18 && (
              <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-muted)", textAlign: "center", paddingTop: 2 }}>
                {trMarket(lang, `+${data.auctions.length - 18} more in Auction House`, `+${data.auctions.length - 18} phiên khác tại Đấu Giá Hành`, `其余 ${data.auctions.length - 18} 场请见拍卖行`)}
              </div>
            )}
          </div>
        </section>

        <MarketConsignPane
          auctions={sortedAuctions}
          inventoryItems={inventoryItems}
          playerBalanceLt={data.player_balance_lt}
          playerLocationId={playerLocationId}
          isAtMarketHere={isAtMarketHere}
          consignUsed={extData.consign_count ?? 0}
          consignMax={extData.consign_max_lots ?? 2}
          busy={busyCmd}
          lang={lang}
          onRunAction={onRunAction}
        />
      </div>
    </div>
  );
}
