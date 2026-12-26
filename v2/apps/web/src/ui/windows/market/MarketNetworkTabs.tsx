/**
 * Pavilion showcase lots, Great Markets network cards, and Auction Schedule tab
 * extracted from `market/route.tsx` to keep every window module <= 600 LOC.
 */

import type { EconomyDetailView, MarketView } from "@ttd/bridge-types";
import { PANEL_CARD_STYLE } from "../../components/panel_styles.js";
import {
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
  formatMarketItemKind,
  formatPriceDelta,
  isShowcaseLotBuyableHere,
  marketIconSocketStyle,
  trMarket,
} from "./market_helpers.js";

type MarketLang = UiLang;
type MarketSpread = EconomyDetailView["spreads"][number];

export interface MarketPavilionTabProps {
  readonly data: MarketView;
  readonly spreads: readonly MarketSpread[];
  readonly busyCmd: boolean;
  readonly isAtMarketHere: boolean;
  readonly playerLocationId?: string | null;
  readonly claimBoxCount?: number;
  readonly lang: MarketLang;
  readonly onRunAction: (fn: () => Promise<WindowCommandResult>) => Promise<boolean>;
  readonly onSelectMarket: (marketId: string) => void;
}

/** Curated Pavilion showcase lots + Claim Box + Great Markets network switcher. */
export function MarketPavilionTab({
  data,
  spreads,
  busyCmd,
  isAtMarketHere,
  playerLocationId = null,
  claimBoxCount,
  lang,
  onRunAction,
  onSelectMarket,
}: MarketPavilionTabProps) {
  const claimDisabled = busyCmd || !isAtMarketHere || (claimBoxCount !== undefined && claimBoxCount <= 0);
  const remoteClaimHint = !isAtMarketHere
    ? trMarket(
        lang,
        "Travel to this market to collect your Claim Box.",
        "Hãy tới phường thị này để nhận Hòm Lưu Giữ.",
        "请前往此坊市后再领取拍品箱。",
      )
    : undefined;
  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 7 }} data-testid="market-pavilion-tab">
      <section style={{ ...PANEL_CARD_STYLE, gap: 5 }}>
        <div
          style={{
            display: "flex",
            justifyContent: "space-between",
            alignItems: "center",
            borderBottom: "1px solid var(--ttd-sepia-line)",
            paddingBottom: 3,
          }}
        >
          <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)" }}>
            {trMarket(lang, "PAVILION SHOWCASE LOTS", "VẬT PHẨM BẢO CÁC", "宝阁珍品")} ({data.showcase_lots.length})
          </strong>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact ttd-btn-active"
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
          <div style={{ fontSize: "var(--ttd-text-compact)", fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
            {trMarket(
              lang,
              "No Pavilion showcase lots stocked this season.",
              "Mùa này Bảo Các chưa có hàng trưng bày.",
              "本季宝阁暂无陈列珍品。",
            )}
          </div>
        ) : (
          <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 5 }}>
            {data.showcase_lots.map((lot) => {
              const hostBuyable = isShowcaseLotBuyableHere(lot, playerLocationId, isAtMarketHere);
              const hostLabel = lot.place_name?.trim() || lot.place_id?.trim() || "";
              return (
                <div
                  key={lot.item_id}
                  style={{
                    display: "flex",
                    alignItems: "center",
                    gap: 7,
                    padding: "5px 6px",
                    borderRadius: 3,
                    border: "1px solid var(--ttd-parchment-border)",
                    backgroundColor: "var(--ttd-parchment-light)",
                    fontSize: "var(--ttd-text-xs)",
                  }}
                >
                  <span style={marketIconSocketStyle(30)}>
                    <img
                      src={resolveItemIcon(lot.item_id, lot.kind)}
                      alt=""
                      width={26}
                      height={26}
                      style={{ objectFit: "contain" }}
                    />
                  </span>
                  <div style={{ flex: 1, minWidth: 0 }}>
                    <div style={{ fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                      {lot.name}
                    </div>
                    <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                      {formatMarketItemKind(lot.kind, lang)} · T{lot.grade}
                      {hostLabel.length > 0 ? ` · ${hostLabel}` : ""}
                    </div>
                  </div>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact ttd-btn-commit"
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
                    onClick={() =>
                      void onRunAction(() =>
                        dispatchWindowCommand({
                          kind: "market_buy_showcase",
                          market_id: data.market_id,
                          item_id: lot.item_id,
                        }),
                      )
                    }
                  >
                    {formatLt(lot.price_lt)}
                  </button>
                </div>
              );
            })}
          </div>
        )}
      </section>

      <section style={{ ...PANEL_CARD_STYLE, gap: 6 }}>
        <div
          style={{
            borderBottom: "1px solid var(--ttd-sepia-line)",
            paddingBottom: 3,
            fontFamily: "var(--ttd-font-heading)",
            fontSize: "var(--ttd-text-small)",
            fontWeight: 700,
          }}
        >
          {trMarket(lang, "GREAT MARKETS NETWORK", "MẠNG LƯỚI ĐẠI PHƯỜNG THỊ", "大坊市网络")} ({spreads.length})
        </div>
        <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 5 }}>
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
                  gap: 6,
                  padding: "6px 7px",
                  borderRadius: 3,
                  border: current
                    ? "1.5px solid var(--ttd-brass-bright)"
                    : "1px solid var(--ttd-parchment-border)",
                  backgroundColor: current ? "var(--ttd-tab-active-bg)" : "var(--ttd-parchment-recess)",
                  color: current ? "var(--ttd-gold-tab)" : "var(--ttd-ink-dark)",
                  fontFamily: "inherit",
                  textAlign: "left",
                  cursor: "pointer",
                }}
              >
                <img
                  src="/assets/map/symbols/market.png"
                  alt=""
                  width={22}
                  height={22}
                  style={{ borderRadius: 2, objectFit: "contain", flexShrink: 0 }}
                />
                <div style={{ flex: 1, minWidth: 0 }}>
                  <div
                    style={{
                      fontSize: "var(--ttd-text-compact)",
                      fontWeight: 700,
                      overflow: "hidden",
                      textOverflow: "ellipsis",
                      whiteSpace: "nowrap",
                    }}
                  >
                    {sp.label}
                  </div>
                  <div style={{ fontSize: "var(--ttd-text-xs)", opacity: 0.8 }}>
                    {trMarket(lang, "Pool", "Quỹ", "公池")}: {formatLt(sp.pool_balance_lt)}
                  </div>
                </div>
                <span
                  style={{
                    fontSize: "var(--ttd-text-xs)",
                    fontWeight: 700,
                    color: current ? "var(--ttd-gold-tab)" : delta.colorVar,
                  }}
                >
                  {delta.label}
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
  readonly playerLocationId?: string | null;
  readonly claimBoxCount?: number;
  readonly lang: MarketLang;
  readonly onRunAction: (fn: () => Promise<WindowCommandResult>) => Promise<boolean>;
}

/** Scheduled and live auction lots reachable from the regional market panel. */
export function MarketAuctionsTab({
  data,
  busyCmd,
  isAtMarketHere,
  playerLocationId = null,
  claimBoxCount,
  lang,
  onRunAction,
}: MarketAuctionsTabProps) {
  const claimDisabled = busyCmd || !isAtMarketHere || (claimBoxCount !== undefined && claimBoxCount <= 0);
  const remoteClaimHint = !isAtMarketHere
    ? trMarket(
        lang,
        "Travel to this market to collect your Claim Box.",
        "Hãy tới phường thị này để nhận Hòm Lưu Giữ.",
        "请前往此坊市后再领取拍品箱。",
      )
    : undefined;
  return (
    <section style={{ ...PANEL_CARD_STYLE, gap: 5 }}>
      <div
        style={{
          display: "flex",
          justifyContent: "space-between",
          alignItems: "center",
          borderBottom: "1px solid var(--ttd-sepia-line)",
          paddingBottom: 3,
        }}
      >
        <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)" }}>
          {trMarket(lang, "AUCTION SCHEDULE", "LỊCH ĐẤU GIÁ", "拍卖日程")} ({data.auctions.length})
        </strong>
        <div style={{ display: "flex", gap: 4 }}>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            disabled={claimDisabled}
            title={remoteClaimHint}
            data-testid="btn-market-auctions-claim-box"
            onClick={() => void onRunAction(() => dispatchWindowCommand({ kind: "collect_claim_box", auction_id: null }))}
          >
            {claimBoxCount !== undefined
              ? trMarket(lang, `Claim Box (${claimBoxCount})`, `Nhận Hòm (${claimBoxCount})`, `领取箱 (${claimBoxCount})`)
              : trMarket(lang, "Claim Box", "Nhận Hòm", "领取箱")}
          </button>
          <button type="button" className="ttd-btn ttd-btn-compact" onClick={() => navigateToWindow("auction")}>
            {trMarket(lang, "Auction House ›", "Đấu Giá Hành ›", "拍卖行 ›")}
          </button>
        </div>
      </div>
      <div style={{ display: "flex", flexDirection: "column", gap: 4, maxHeight: 330, overflowY: "auto" }}>
        {data.auctions.slice(0, 18).map((auc) => {
          const isOpen = auc.status.toLowerCase() === "open";
          const atVenue = playerLocationId !== null && playerLocationId === auc.place_id;
          const canEnter = isOpen && atVenue;
          return (
            <div
              key={auc.auction_id}
              style={{
                display: "flex",
                alignItems: "center",
                gap: 7,
                padding: "5px 7px",
                borderRadius: 3,
                border: "1px solid var(--ttd-parchment-border)",
                backgroundColor: "var(--ttd-parchment-recess)",
                fontSize: "var(--ttd-text-compact)",
              }}
            >
              <span style={marketIconSocketStyle(26)}>
                <img
                  src="/assets/icons/ui/medallion_auction_bell.png"
                  alt=""
                  width={20}
                  height={20}
                  style={{ objectFit: "contain" }}
                />
              </span>
              <div style={{ flex: 1, minWidth: 0 }}>
                <div style={{ fontWeight: 700, color: "var(--ttd-ink-dark)" }}>
                  {auc.place_name} {auc.is_great_seat ? "✦" : ""}
                </div>
                <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                  {humanizeSlug(auc.status)} · Y{Math.floor(auc.fire_season / 4)} {formatSeason(((auc.fire_season % 4) + 4) % 4, lang)} · {auc.lot_count}{" "}
                  {trMarket(lang, "lots", "lô", "批")}
                </div>
              </div>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                onClick={() => navigateToWindow("auction", auc.auction_id)}
              >
                {trMarket(lang, "View", "Xem", "查看")}
              </button>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact ttd-btn-active"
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
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", textAlign: "center", paddingTop: 2 }}>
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
  );
}
