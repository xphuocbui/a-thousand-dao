/**
 * Upgraded v1-parity Arbitrage & Auctions tabs for World Economy (`economy_window.gd:3142-3640`):
 * - `EconomyArbitrageTab`: separates `ExecutableArbitrageSection` (unit buy/sell, tariff %,
 *   travel seasons, net profit/season, `Wallet-capped`, `Travel to Origin` CTA) from
 *   `HypotheticalRoutesSection` (`Wallet Blocked`, `Cargo Full`, `Low Pool`).
 * - `EconomyAuctionsTab`: rich cards with 3-pillar Travel ETA / Admission / Window feasibility
 *   pills, `Silk Screen · Anonymous` badge, featured lots, `Watch / Watching Auction` toggle,
 *   and `Attend Auction` / `Travel to Venue` CTAs.
 */

import { useState } from "react";
import type { AuctionDetailView, EconomyDetailView } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import {
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  dispatchWindowCommand,
  formatLt,
  formatNum,
  formatSeason,
  formatUserCommandError,
  humanizeSlug,
  navigateToWindow,
  uiText,
  useWindowQuery,
  type UiLang,
} from "../../components/index.js";
import type { AggregatedGoodQuote } from "./economy_helpers.js";
import {
  WORLD_START_YEAR,
  computeRealizedArbitrageRoutes,
  evaluateAuctionFeasibility,
  splitServerArbitrageRoutes,
  useEconomyMetadata,
  type RealizedArbitrageRoute,
} from "./economy_catalog_meta.js";
import { QueryErrorNotice } from "../../components/QueryErrorNotice.js";

const EMPTY_AGG_MAP: ReadonlyMap<string, AggregatedGoodQuote> = new Map();

export interface EconomyArbitrageTabProps {
  readonly data: EconomyDetailView;
  readonly aggregatedByGoodId?: ReadonlyMap<string, AggregatedGoodQuote>;
  readonly cargoFreeWt?: number;
  readonly lang: UiLang;
  readonly onTravelOrigin?: (marketId: string, label: string) => void;
}

/** Realized net arbitrage ledger separating Executable vs Hypothetical routes with tariff/travel/wallet/cargo blockers. */
export function EconomyArbitrageTab({
  data,
  aggregatedByGoodId = EMPTY_AGG_MAP,
  cargoFreeWt = 30,
  lang,
  onTravelOrigin,
}: EconomyArbitrageTabProps) {
  const meta = useEconomyMetadata();
  const { executable, hypothetical } = Array.isArray(data.arbitrage_routes)
    ? splitServerArbitrageRoutes(data.arbitrage_routes)
    : computeRealizedArbitrageRoutes({
        spreads: data.spreads,
        aggregatedByGoodId,
        playerBalanceLt: data.player_balance,
        cargoFreeWt,
        meta,
      });

  const renderRouteCard = (rt: RealizedArbitrageRoute) => (
    <article
      key={rt.id}
      data-testid={`economy-arb-route-${rt.goodId}`}
      className="ttd-v1-inset"
      style={{
        padding: "7px 9px",
        display: "flex",
        flexDirection: "column",
        gap: 5,
        fontSize: "var(--ttd-text-xs)",
        fontVariantNumeric: "tabular-nums",
      }}
    >
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6, flexWrap: "wrap" }}>
        <div style={{ display: "inline-flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
          <strong style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)" }}>{rt.goodName}</strong>
          <span style={{ color: "var(--ttd-ink-muted)" }}>
            <button type="button" className="ttd-tooltip-link" onClick={() => navigateToWindow("market", rt.originMarketId, rt.goodId)}>
              {rt.originLabel}
            </button>{" "}
            →{" "}
            <button type="button" className="ttd-tooltip-link" onClick={() => navigateToWindow("market", rt.destMarketId, rt.goodId)}>
              {rt.destLabel}
            </button>
          </span>
          {rt.walletCapped && (
            <span data-testid="arb-wallet-capped-badge" style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-brass-bright)", color: "var(--ttd-ink-gilt)" }}>
              {uiText(lang, "Wallet-capped", "Giới hạn túi tiền", "受限于余额")}
            </span>
          )}
          {rt.blocker === "wallet_blocked" && (
            <span data-testid="arb-blocker-wallet" style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-cinnabar-light)", color: "var(--ttd-cinnabar-light)" }}>
              {uiText(lang, "Wallet Blocked", "Thiếu linh thạch", "灵石不足")}
            </span>
          )}
          {rt.blocker === "cargo_full" && (
            <span data-testid="arb-blocker-cargo" style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-cinnabar-light)", color: "var(--ttd-cinnabar-light)" }}>
              {uiText(lang, "Cargo Full", "Đầy hành trang", "负重已满")}
            </span>
          )}
          {rt.blocker === "low_pool" && (
            <span data-testid="arb-blocker-pool" style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-delta-warn)", color: "var(--ttd-delta-warn)" }}>
              {uiText(lang, "Low Pool", "Quỹ chợ cạn", "坊市公池不足")}
            </span>
          )}
          {rt.blocker !== null && rt.blocker !== "wallet_blocked" && rt.blocker !== "cargo_full" && rt.blocker !== "low_pool" && (
            <span data-testid="arb-blocker-access" style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-cinnabar-light)", color: "var(--ttd-cinnabar-light)" }}>
              {humanizeSlug(rt.blocker)}
            </span>
          )}
        </div>
        <strong style={{ color: rt.blocker === null ? "var(--ttd-jade)" : "var(--ttd-ink-muted)", fontSize: "var(--ttd-text-compact)" }}>
          +{formatLt(rt.netProfitPerSeasonLt, lang)}/{uiText(lang, "s", "m", "季")}
        </strong>
      </div>

      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap", color: "var(--ttd-ink-muted)" }}>
        <span>
          {uiText(lang, "Buy", "Mua", "买")} {formatLt(rt.buyUnitLt, lang)} → {uiText(lang, "Net Sell", "Bán ròng", "净卖")} {formatLt(rt.sellUnitLt, lang)} · {uiText(lang, "Tariff", "Thuế", "税")} {rt.tariffPct}% · {formatNum(rt.travelSeasons, rt.travelSeasons % 1 === 0 ? 0 : 1)} {uiText(lang, "seasons", "mùa", "季")} · ×{rt.maxQty} ({uiText(lang, "Total", "Tổng", "共")} +{formatLt(rt.totalNetProfitLt, lang)})
        </span>
        <button
          type="button"
          className="ttd-wood-btn"
          data-testid={`btn-arb-travel-${rt.originMarketId}`}
          onClick={() => {
            if (onTravelOrigin !== undefined) onTravelOrigin(rt.originMarketId, rt.originLabel);
            else navigateToWindow("market", rt.originMarketId, rt.goodId);
          }}
        >
          {uiText(lang, "Travel to Origin ›", "Tới điểm mua ›", "前往进货地 ›")}
        </button>
      </div>
    </article>
  );

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }} data-testid="economy-arbitrage-tab">
      <section style={SECTION_STYLE} data-testid="economy-arbitrage-executable">
        <h3 style={SECTION_TITLE_STYLE}>
          <span>{uiText(lang, `Executable Arbitrage Routes (${executable.length})`, `Tuyến Chênh Giá Khả Thi (${executable.length})`, `可执行套利路线 (${executable.length})`)}</span>
          <span style={PILL_BADGE_STYLE}>
            {uiText(lang, "Purse", "Túi", "私库")}: {formatLt(data.player_balance, lang)} · {uiText(lang, "Free Cargo", "Trống", "余重")}: {formatNum(cargoFreeWt, 0)} wt
          </span>
        </h3>
        {executable.length === 0 ? (
          <div style={NOTICE_STYLE}>
            {uiText(lang, "No immediately executable net-positive routes for your current purse and cargo capacity.", "Chưa có tuyến chênh giá khả thi ngay với túi linh thạch và sức chứa hiện tại.", "当前灵石余额与负重下暂无可立即执行的净盈利套利路线。")}
          </div>
        ) : (
          <div style={{ display: "flex", flexDirection: "column", gap: 5 }}>
            {executable.slice(0, 8).map(renderRouteCard)}
          </div>
        )}
      </section>

      <section style={SECTION_STYLE} data-testid="economy-arbitrage-hypothetical">
        <h3 style={SECTION_TITLE_STYLE}>
          <span>{uiText(lang, `Hypothetical / Blocked Routes (${hypothetical.length})`, `Tuyến Tiềm Năng / Bị Chặn (${hypothetical.length})`, `潜在/受阻路线 (${hypothetical.length})`)}</span>
        </h3>
        {hypothetical.length === 0 ? (
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
            {uiText(lang, "No blocked high-margin routes detected.", "Không có tuyến biên lợi nhuận cao bị chặn.", "暂无受阻高利润路线。")}
          </div>
        ) : (
          <div style={{ display: "flex", flexDirection: "column", gap: 5 }}>
            {hypothetical.slice(0, 6).map(renderRouteCard)}
          </div>
        )}
      </section>
    </div>
  );
}

export interface EconomyAuctionsTabProps {
  readonly playerLocationId?: string | null;
  readonly playerRealmIndex?: number;
  readonly currentYear?: number;
  readonly lang: UiLang;
}

/** Rich v1 Auction cards with 3-pillar Travel/Admission/Window pills, Silk Screen badge, featured lots, Watch toggle, and Attend/Travel CTAs. */
export function EconomyAuctionsTab({
  playerLocationId = null,
  playerRealmIndex = 0,
  currentYear = WORLD_START_YEAR,
  lang,
}: EconomyAuctionsTabProps) {
  const auctionQuery = useWindowQuery<AuctionDetailView & { readonly kind: "auction_detail" }>(
    "economy_auctions_live",
    { kind: "auction_detail", auction_id: null },
  );
  const [watchedLocal, setWatchedLocal] = useState<ReadonlySet<string>>(() => new Set());
  const [watchBusy, setWatchBusy] = useState<string | null>(null);
  const [statusNote, setStatusNote] = useState<string | null>(null);

  const auctions = auctionQuery.data?.auctions ?? [];
  const activeLots = auctionQuery.data?.lots ?? [];

  const handleToggleWatch = async (auctionId: string): Promise<void> => {
    setWatchBusy(auctionId);
    const res = await dispatchWindowCommand({
      kind: "auction_extra_op",
      op: "watch_auction",
      auction_id: auctionId,
      lot_id: null,
      bid_lt: null,
    });
    setWatchBusy(null);
    playUiCue(res.ok ? "button_click" : "refusal");
    if (res.ok) {
      setWatchedLocal((prev) => {
        const next = new Set(prev);
        if (next.has(auctionId)) next.delete(auctionId);
        else next.add(auctionId);
        return next;
      });
      setStatusNote(res.message);
    } else {
      setStatusNote(formatUserCommandError(res, lang));
    }
  };

  const handleTravelVenue = async (placeId: string, placeName: string): Promise<void> => {
    const res = await dispatchWindowCommand({
      kind: "run_turn_verb",
      verb: { kind: "travel" },
      count: 1,
      target_id: placeId,
    });
    playUiCue(res.ok ? "button_click" : "refusal");
    setStatusNote(
      res.ok
        ? uiText(lang, `Traveled to ${placeName}.`, `Đã tới ${placeName}.`, `已前往${placeName}。`)
        : formatUserCommandError(res, lang),
    );
  };

  return (
    <section style={SECTION_STYLE} data-testid="economy-auctions-tab">
      <h3 style={SECTION_TITLE_STYLE}>
        <span>{uiText(lang, `Active Auctions (${auctions.length})`, `Phiên Đấu Giá Đang Mở (${auctions.length})`, `当前拍卖会 (${auctions.length})`)}</span>
        <button type="button" className="ttd-wood-btn" onClick={() => navigateToWindow("auction", "")}>
          {uiText(lang, "Open Hall", "Mở Đấu Giá", "前往拍卖行")}
        </button>
      </h3>
      {statusNote !== null && <div style={NOTICE_STYLE} role="status">{statusNote}</div>}
      {auctionQuery.loading && auctionQuery.data === null && (
        <div style={NOTICE_STYLE} data-testid="economy-auctions-loading">
          {uiText(lang, "Loading active auctions...", "Đang tải phiên đấu giá...", "正在载入拍卖会...")}
        </div>
      )}
      <QueryErrorNotice query={auctionQuery} lang={lang} testId="economy-auctions-error" />
      {auctionQuery.data !== null && auctions.length === 0 ? (
        <div style={NOTICE_STYLE}>{uiText(lang, "No active auctions recorded in WorldDb.", "Hiện chưa có phiên đấu giá nào.", "暂无进行中的拍卖会。")}</div>
      ) : (
        <div style={{ display: "flex", flexDirection: "column", gap: 7 }}>
          {auctions.map((a) => {
            const feas = evaluateAuctionFeasibility(a, playerLocationId, playerRealmIndex, currentYear);
            const isWatched = watchedLocal.has(a.auction_id) || (auctionQuery.data?.active_auction_id === a.auction_id && auctionQuery.data?.session_watched === true);
            const featured = auctionQuery.data?.active_auction_id === a.auction_id ? activeLots.slice(0, 3) : [];
            const pill = (ok: boolean, label: string) => (
              <span
                style={{
                  ...PILL_BADGE_STYLE,
                  borderColor: ok ? "var(--ttd-jade)" : "var(--ttd-cinnabar-light)",
                  color: ok ? "var(--ttd-jade)" : "var(--ttd-cinnabar-light)",
                  fontWeight: 700,
                }}
              >
                {label}
              </span>
            );
            return (
              <article
                key={a.auction_id}
                data-testid={`economy-auction-card-${a.auction_id}`}
                className="ttd-v1-inset"
                style={{ padding: "8px 10px", display: "flex", flexDirection: "column", gap: 6, fontSize: "var(--ttd-text-xs)" }}
              >
                <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6, flexWrap: "wrap" }}>
                  <div style={{ display: "inline-flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
                    <img src="/assets/icons/ui/medallion_auction_bell.png" alt="" width={16} height={16} style={{ objectFit: "contain" }} />
                    <button type="button" className="ttd-tooltip-link" style={{ fontWeight: 700, fontSize: "var(--ttd-text-small)" }} onClick={() => navigateToWindow("auction", a.auction_id)}>
                      {a.place_name}
                    </button>
                    <span style={PILL_BADGE_STYLE}>{humanizeSlug(a.status)}</span>
                    {feas.isSilkScreen && (
                      <span
                        data-testid={`economy-auction-silk-screen-${a.auction_id}`}
                        style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-brass-bright)", backgroundColor: "var(--ttd-lacquer-header)", color: "var(--ttd-gold-tab)", fontWeight: 700 }}
                      >
                        {uiText(lang, "Silk Screen · Anonymous", "Mành Lụa · Ẩn Danh", "珠帘匿名")}
                      </span>
                    )}
                  </div>
                  <span style={{ color: "var(--ttd-ink-gilt)", fontWeight: 700, fontVariantNumeric: "tabular-nums" }}>
                    Y{a.year} {formatSeason(a.season, lang)} · {a.open_lots} {uiText(lang, "lots", "lô", "件")}
                  </span>
                </div>

                {/* 3-Pillar Feasibility Pills */}
                <div style={{ display: "flex", flexWrap: "wrap", gap: 5 }} data-testid={`economy-auction-feas-${a.auction_id}`}>
                  {pill(
                    feas.travelFeasible,
                    feas.isHere
                      ? uiText(lang, "Travel: Here", "Di chuyển: Tại đây", "行程：已在场")
                      : uiText(
                          lang,
                          `Travel ETA: ${formatNum(feas.travelSeasons, feas.travelSeasons % 1 === 0 ? 0 : 1)}s`,
                          `Di chuyển: ${formatNum(feas.travelSeasons, feas.travelSeasons % 1 === 0 ? 0 : 1)}m`,
                          `预计行程：${formatNum(feas.travelSeasons, feas.travelSeasons % 1 === 0 ? 0 : 1)}季`,
                        ),
                  )}
                  {pill(feas.admissionOk, feas.admissionOk ? uiText(lang, "Admission: Open", "Vào cửa: Đủ điều kiện", "入场：符合资格") : uiText(lang, "Admission: Foundation+", "Vào cửa: Trúc Cơ+", "入场：须筑基以上"))}
                  {pill(feas.windowOk, feas.windowOk ? uiText(lang, "Window: Active", "Cửa sổ: Đang mở", "窗口：开放中") : uiText(lang, "Window: Settled", "Cửa sổ: Đã kết thúc", "窗口：已结拍"))}
                </div>

                {/* Featured Lots */}
                {featured.length > 0 && (
                  <div style={{ display: "flex", flexWrap: "wrap", gap: 4, alignItems: "center" }} data-testid={`economy-auction-featured-${a.auction_id}`}>
                    <span style={{ color: "var(--ttd-ink-muted)", fontWeight: 600 }}>
                      {uiText(lang, "Featured Lots:", "Bảo vật nổi bật:", "精选拍品：")}
                    </span>
                    {featured.map((lot) => (
                      <span key={lot.lot_id} style={PILL_BADGE_STYLE}>
                        {lot.name} ({formatLt(Math.max(lot.current_bid_lt, lot.reserve_lt), lang)})
                      </span>
                    ))}
                  </div>
                )}

                <div style={{ display: "flex", justifyContent: "flex-end", gap: 6, flexWrap: "wrap" }}>
                  <button
                    type="button"
                    className={isWatched ? "ttd-v1-tab ttd-v1-tab-active" : "ttd-wood-btn"}
                    disabled={watchBusy === a.auction_id}
                    data-testid={`btn-economy-watch-auction-${a.auction_id}`}
                    onClick={() => void handleToggleWatch(a.auction_id)}
                  >
                    <img src="/assets/icons/ui/badge_watch_star.png" alt="" width={13} height={13} style={{ objectFit: "contain" }} />
                    {isWatched
                      ? uiText(lang, "Watching Auction", "Đang theo dõi", "已关注拍卖")
                      : uiText(lang, "Watch Auction", "Theo dõi phiên", "关注拍卖")}
                  </button>
                  {feas.isHere ? (
                    <button
                      type="button"
                      className="ttd-btn-gold"
                      data-testid={`btn-economy-attend-auction-${a.auction_id}`}
                      onClick={() => navigateToWindow("auction", a.auction_id)}
                    >
                      {uiText(lang, "Attend Auction ›", "Vào phòng đấu giá ›", "进入拍卖会 ›")}
                    </button>
                  ) : (
                    <button
                      type="button"
                      className="ttd-wood-btn"
                      data-testid={`btn-economy-travel-auction-${a.auction_id}`}
                      onClick={() => void handleTravelVenue(a.place_id, a.place_name)}
                    >
                      {uiText(lang, "Travel to Venue ›", "Tới địa điểm ›", "前往会场 ›")}
                    </button>
                  )}
                </div>
              </article>
            );
          })}
        </div>
      )}
    </section>
  );
}
