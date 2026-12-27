/**
 * Pavilion showcase lots + pinned right-hand SELECTED pane, Great Markets network,
 * and Auction Schedule + Consign side pane (`V12` `MKT-04`).
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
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
import {
  MARKET_LIST_ROW_STYLE,
  formatMarketItemKind,
  formatPriceDelta,
  isShowcaseLotBuyableHere,
  marketIconSocketStyle,
  marketRarityInkVar,
  sortMarketAuctions,
  trMarket,
} from "./market_helpers.js";
import { ListingSectionHeader } from "./MarketListPane.js";

type MarketLang = UiLang;
type MarketSpread = EconomyDetailView["spreads"][number];

export interface MarketPavilionTabProps {
  readonly data: MarketView;
  readonly spreads: readonly MarketSpread[];
  readonly busyCmd: boolean;
  readonly isAtMarketHere: boolean;
  readonly isExactPlace?: boolean;
  readonly playerLocationId?: string | null;
  readonly claimBoxCount?: number;
  readonly lang: MarketLang;
  readonly onRunAction: (fn: () => Promise<WindowCommandResult>) => Promise<boolean>;
  readonly onSelectMarket: (marketId: string) => void;
}

/** 2-pane Pavilion showcase lots + pinned SELECTED pane + Great Markets network switcher. */
export function MarketPavilionTab({
  data,
  spreads,
  busyCmd,
  isAtMarketHere,
  isExactPlace,
  playerLocationId = null,
  claimBoxCount,
  lang,
  onRunAction,
  onSelectMarket,
}: MarketPavilionTabProps) {
  const [selectedLotId, setSelectedLotId] = useState<string | null>(null);
  const canClaimHere = isExactPlace ?? isAtMarketHere;
  const claimDisabled = busyCmd || !canClaimHere || (claimBoxCount !== undefined && claimBoxCount <= 0);
  const remoteClaimHint = !canClaimHere
    ? trMarket(
        lang,
        "Travel to this market venue to collect your Claim Box.",
        "Hãy tới đúng địa điểm phường thị này để nhận Hòm Lưu Giữ.",
        "请前往此坊市所在地后再领取拍品箱。",
      )
    : undefined;
  const activeLot =
    data.showcase_lots.find((l) => l.item_id === selectedLotId) ?? data.showcase_lots[0] ?? null;
  const activeLotBuyable =
    activeLot !== null && isShowcaseLotBuyableHere(activeLot, playerLocationId, isAtMarketHere);
  const activeLotHost = activeLot?.place_name?.trim() || activeLot?.place_id?.trim() || "";

  return (
    <div
      className="ttd-v1-ground"
      style={{ display: "flex", flexDirection: "column", gap: 8, padding: 6, borderRadius: 2, border: "1px solid var(--ttd-sepia-line)" }}
      data-testid="market-pavilion-tab"
    >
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
              disabled={claimDisabled}
              title={remoteClaimHint}
              data-testid="btn-market-collect-claim-box"
              onClick={() => void onRunAction(() => dispatchWindowCommand({ kind: "collect_claim_box", auction_id: null }))}
            >
              {claimBoxCount !== undefined
                ? trMarket(lang, `Collect Claim Box (${claimBoxCount})`, `Nhận Hòm (${claimBoxCount})`, `领取拍品 (${claimBoxCount})`)
                : trMarket(lang, "Collect Claim Box", "Nhận Hòm Lưu Giữ", "领取拍品")}
            </button>
          </div>
          {data.showcase_lots.length === 0 ? (
            <div style={{ fontSize: "var(--ttd-text-small)", fontStyle: "italic", color: "var(--ttd-ink-muted)", padding: "10px 4px" }}>
              {trMarket(
                lang,
                "No Pavilion showcase lots stocked this season.",
                "Mùa này Bảo Các chưa có hàng trưng bày.",
                "本季宝阁暂无陈列珍品。",
              )}
            </div>
          ) : (
            <div style={{ display: "flex", flexDirection: "column", gap: 5, maxHeight: "calc(100vh - 340px)", overflowY: "auto" }}>
              {data.showcase_lots.map((lot) => {
                const hostBuyable = isShowcaseLotBuyableHere(lot, playerLocationId, isAtMarketHere);
                const hostLabel = lot.place_name?.trim() || lot.place_id?.trim() || "";
                const selected = activeLot?.item_id === lot.item_id;
                const rarity = Math.max(0, Math.min(5, Math.trunc(lot.grade)));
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
                    <button
                      type="button"
                      className={busyCmd || !hostBuyable || data.player_balance_lt < lot.price_lt ? "ttd-btn ttd-parchment-disabled" : "ttd-btn ttd-btn-compact ttd-btn-commit"}
                      data-testid={`btn-showcase-buy-${lot.item_id}`}
                      disabled={busyCmd || !hostBuyable || data.player_balance_lt < lot.price_lt}
                      title={
                        !hostBuyable
                          ? trMarket(
                              lang,
                              `Travel to ${hostLabel || "the host town"} to buy this showcase lot.`,
                              `Hãy tới ${hostLabel || "trấn trưng bày"} để mua vật phẩm Bảo Các này.`,
                              `请前往${hostLabel || "所在城镇"}购买此宝阁珍品。`,
                            )
                          : undefined
                      }
                      onClick={(ev) => {
                        ev.stopPropagation();
                        void onRunAction(() =>
                          dispatchWindowCommand({
                            kind: "market_buy_showcase",
                            market_id: data.market_id,
                            item_id: lot.item_id,
                          }),
                        );
                      }}
                    >
                      {formatLt(lot.price_lt)}
                    </button>
                  </div>
                );
              })}
            </div>
          )}
        </section>

        {/* Pinned Pavilion SELECTED pane */}
        <aside className="ttd-v1-inset" style={{ display: "flex", flexDirection: "column", padding: "10px 12px", gap: 8, borderColor: "var(--ttd-sepia-line)" }} data-testid="market-pavilion-selected">
          <div style={{ display: "flex", flexDirection: "column", gap: 3 }}>
            <div style={{ display: "flex", alignItems: "center", gap: 6, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-body)", fontWeight: 700, letterSpacing: "0.05em", color: "var(--ttd-ink-gilt)" }}>
              <img src="/assets/icons/ui/badge_combat_jian.png" alt="" width={18} height={18} style={{ objectFit: "contain" }} />
              {trMarket(lang, "SELECTED", "ĐANG CHỌN", "当前选中")}
            </div>
            <hr aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, opacity: 0.9 }} />
          </div>
          {activeLot === null ? (
            <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
              {trMarket(lang, "Select a Pavilion showcase lot to inspect pricing and venue terms.", "Chọn vật phẩm Bảo Các để xem giá và điều kiện.", "选择宝阁珍品查看详情。")}
            </div>
          ) : (
            <>
              <div style={{ display: "flex", gap: 10, alignItems: "flex-start" }}>
                <span style={marketIconSocketStyle(58, Math.max(0, Math.min(5, Math.trunc(activeLot.grade))), false)}>
                  <img
                    src={resolveItemIcon(/^(?:i\d+|lot_)/i.test(activeLot.item_id.trim()) ? activeLot.name : activeLot.item_id, activeLot.kind)}
                    alt=""
                    width={52}
                    height={52}
                    style={{ objectFit: "contain" }}
                  />
                </span>
                <div style={{ flex: 1, minWidth: 0 }}>
                  <div style={{ fontSize: "var(--ttd-text-large)", fontWeight: 700, color: marketRarityInkVar(activeLot.grade) }}>
                    {activeLot.name}
                  </div>
                  <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }}>
                    {formatMarketItemKind(activeLot.kind, lang)} · T{activeLot.grade}
                  </div>
                  {activeLotHost.length > 0 && (
                    <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                      {trMarket(lang, "Venue:", "Tại:", "地点：")} {activeLotHost}
                    </div>
                  )}
                </div>
              </div>
              <div style={{ fontSize: "var(--ttd-text-body)", fontWeight: 700, color: "var(--ttd-ink-dark)", fontVariantNumeric: "tabular-nums" }}>
                {trMarket(lang, "Asking Price:", "Giá bán:", "售价：")} {formatLt(activeLot.price_lt)}
              </div>
              <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-delta-warn)", fontWeight: 600 }}>
                {trMarket(
                  lang,
                  "Pavilion markup (~1.80× appraisal) vs instant pawn (0.55×).",
                  "Giá Bảo Các (~1.80× định giá) so với cầm đồ nhanh (0.55×).",
                  "宝阁标价（约1.80×估价），典当仅按0.55×回收。",
                )}
              </div>
              <button
                type="button"
                className={busyCmd || !activeLotBuyable || data.player_balance_lt < activeLot.price_lt ? "ttd-btn ttd-parchment-disabled" : "ttd-btn ttd-btn-commit"}
                disabled={busyCmd || !activeLotBuyable || data.player_balance_lt < activeLot.price_lt}
                style={{ width: "100%", minHeight: 36, fontWeight: 700 }}
                onClick={() =>
                  void onRunAction(() =>
                    dispatchWindowCommand({
                      kind: "market_buy_showcase",
                      market_id: data.market_id,
                      item_id: activeLot.item_id,
                    }),
                  )
                }
              >
                {trMarket(lang, `Purchase (${formatLt(activeLot.price_lt)})`, `Mua (${formatLt(activeLot.price_lt)})`, `购买 (${formatLt(activeLot.price_lt)})`)}
              </button>
            </>
          )}
        </aside>
      </div>

      {/* Great Markets Network */}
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
                  border: current
                    ? "2px solid var(--ttd-brass-bright)"
                    : "1px solid var(--ttd-parchment-border)",
                  backgroundColor: current ? "var(--ttd-tab-active-bg)" : "var(--ttd-row-paper)",
                  color: current ? "var(--ttd-gold-tab)" : "var(--ttd-ink-dark)",
                  fontFamily: "inherit",
                  textAlign: "left",
                  cursor: "pointer",
                }}
              >
                <img src="/assets/map/symbols/market.png" alt="" width={22} height={22} style={{ borderRadius: 2, objectFit: "contain", flexShrink: 0 }} />
                <div style={{ flex: 1, minWidth: 0 }}>
                  <div style={{ fontSize: "var(--ttd-text-small)", fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                    {sp.label}
                  </div>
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
  readonly busyCmd: boolean;
  readonly isAtMarketHere: boolean;
  readonly isExactPlace?: boolean;
  readonly playerLocationId?: string | null;
  readonly claimBoxCount?: number;
  readonly lang: MarketLang;
  readonly onRunAction: (fn: () => Promise<WindowCommandResult>) => Promise<boolean>;
}

/** 2-pane Auction Schedule + Consign side callout matching v1 `market_window.gd:2870-3520`. */
export function MarketAuctionsTab({
  data,
  busyCmd,
  isAtMarketHere,
  isExactPlace,
  playerLocationId = null,
  claimBoxCount,
  lang,
  onRunAction,
}: MarketAuctionsTabProps) {
  const canClaimHere = isExactPlace ?? isAtMarketHere;
  const claimDisabled = busyCmd || !canClaimHere || (claimBoxCount !== undefined && claimBoxCount <= 0);
  const remoteClaimHint = !canClaimHere
    ? trMarket(
        lang,
        "Travel to this market venue to collect your Claim Box.",
        "Hãy tới đúng địa điểm phường thị này để nhận Hòm Lưu Giữ.",
        "请前往此坊市所在地后再领取拍品箱。",
      )
    : undefined;
  const sortedAuctions = sortMarketAuctions(data.auctions);
  const openCount = sortedAuctions.filter((a) => a.status.toLowerCase() === "open").length;

  return (
    <div
      className="ttd-v1-ground"
      style={{ display: "grid", gridTemplateColumns: "minmax(0, 1fr) 350px", gap: 8, padding: 6, borderRadius: 2, border: "1px solid var(--ttd-sepia-line)", alignItems: "start" }}
    >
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
            disabled={claimDisabled}
            title={remoteClaimHint}
            data-testid="btn-market-auctions-claim-box"
            onClick={() => void onRunAction(() => dispatchWindowCommand({ kind: "collect_claim_box", auction_id: null }))}
          >
            {claimBoxCount !== undefined
              ? trMarket(lang, `Claim Box (${claimBoxCount})`, `Nhận Hòm (${claimBoxCount})`, `领取箱 (${claimBoxCount})`)
              : trMarket(lang, "Claim Box", "Nhận Hòm", "领取箱")}
          </button>
        </div>

        <div style={{ display: "flex", flexDirection: "column", gap: 5, minHeight: 320, maxHeight: "calc(100vh - 340px)", overflowY: "auto" }}>
          {sortedAuctions.slice(0, 18).map((auc) => {
            const isOpen = auc.status.toLowerCase() === "open";
            const atVenue = playerLocationId !== null && playerLocationId === auc.place_id;
            const canEnter = isOpen && atVenue;
            return (
              <div
                key={auc.auction_id}
                style={{
                  ...MARKET_LIST_ROW_STYLE,
                  minHeight: 60,
                  cursor: "default",
                }}
              >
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
                  </div>
                </div>
                <button
                  type="button"
                  className="ttd-wood-btn"
                  onClick={() => navigateToWindow("auction", auc.auction_id)}
                >
                  {trMarket(lang, "View", "Xem", "查看")}
                </button>
                <button
                  type="button"
                  className={busyCmd || !canEnter ? "ttd-btn ttd-parchment-disabled" : "ttd-btn-gold"}
                  disabled={busyCmd || !canEnter}
                  title={
                    !isOpen
                      ? trMarket(lang, "Auction is not open for entry yet.", "Phiên đấu giá chưa mở cửa.", "拍卖尚未开场。")
                      : !atVenue
                        ? trMarket(lang, `Travel to ${auc.place_name} to enter.`, `Hãy tới ${auc.place_name} để vào phiên.`, `请前往${auc.place_name}入场。`)
                        : undefined
                  }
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
              </div>
            );
          })}
          {data.auctions.length > 18 && (
            <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-muted)", textAlign: "center", paddingTop: 2 }}>
              {trMarket(
                lang,
                `+${data.auctions.length - 18} more in Auction House`,
                `+${data.auctions.length - 18} phiên khác tại Đấu Giá Hành`,
                `其余 ${data.auctions.length - 18} 场请见拍卖行`,
              )}
            </div>
          )}
        </div>
      </section>

      {/* Right-hand Consign & Auction House callout */}
      <aside className="ttd-v1-inset" style={{ display: "flex", flexDirection: "column", padding: "10px 12px", gap: 8, borderColor: "var(--ttd-sepia-line)" }} data-testid="market-auctions-consign-pane">
        <div style={{ display: "flex", flexDirection: "column", gap: 3 }}>
          <div style={{ display: "flex", alignItems: "center", gap: 6, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-body)", fontWeight: 700, letterSpacing: "0.05em", color: "var(--ttd-ink-gilt)" }}>
            <img src="/assets/icons/ui/medallion_auction_bell.png" alt="" width={18} height={18} style={{ objectFit: "contain" }} />
            {trMarket(lang, "CONSIGN LOT", "KÝ GỬI ĐẤU GIÁ", "寄售拍品")}
          </div>
          <hr aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, opacity: 0.9 }} />
        </div>
        <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)", lineHeight: 1.4 }}>
          {trMarket(
            lang,
            `${openCount} open auction(s) across ${data.auctions.length} scheduled sessions. Open the full Auction House hall to preview catalog lots, place live bids, or consign eligible artifacts.`,
            `${openCount} phiên đang mở trong tổng số ${data.auctions.length} phiên đấu giá. Mở Đấu Giá Hành để xem danh mục lô, trả giá trực tiếp hoặc ký gửi bảo vật.`,
            `当前共 ${data.auctions.length} 场排期（${openCount} 场进行中）。打开拍卖行大厅可浏览拍品目录、参与竞价或寄售法宝。`,
          )}
        </div>
        <button
          type="button"
          className="ttd-wood-btn"
          style={{ width: "100%", minHeight: 36, fontSize: "var(--ttd-text-small)" }}
          onClick={() => navigateToWindow("auction")}
        >
          <img src="/assets/icons/ui/medallion_auction_bell.png" alt="" width={15} height={15} style={{ objectFit: "contain" }} />
          {trMarket(lang, "Consign at Auction House ›", "Ký gửi tại Đấu Giá Hành ›", "前往拍卖行寄售 ›")}
        </button>
      </aside>
    </div>
  );
}
