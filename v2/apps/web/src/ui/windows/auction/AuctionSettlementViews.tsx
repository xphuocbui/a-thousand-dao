/**
 * Auction Lot Settled interstitial (`AuctionLotSettledCard`) and Final Settlement Summary
 * (`AuctionFinalSummaryCard`) matching v1 `auction_house.gd:1966-2315`.
 *
 * Uses CSS custom properties from `rosewood.css` and Rosewood hover tooltips.
 */

import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { formatLt, uiText, type UiLang } from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { AUCTION_LT_URL, AUCTION_SEAL_URL, AUCTION_SOCKET_STYLE, resolveAuctionLotIcon } from "./auction_helpers.js";
import {
  resolveAuctionBidderDisplay,
  type AuctionFinalSettlementSummary,
  type AuctionSettlementRow,
} from "./auction_logic.js";

const JADE_SEAL_URL = "/assets/ui/ornaments/seal_jade.png";

export interface AuctionLotSettledCardProps {
  readonly row: AuctionSettlementRow;
  readonly totalLots: number;
  readonly hasMorePending: boolean;
  readonly placeName: string;
  readonly playerId: string | null;
  readonly sealedScreen: boolean;
  readonly stoneMode: "plain" | "graded";
  readonly lang: UiLang;
  readonly onAdvance: () => void;
}

/** Lot Settled interstitial showing outcome, hammer, 10% house fee breakdown, net payout & delivery. */
export function AuctionLotSettledCard({
  row,
  totalLots,
  hasMorePending,
  placeName,
  playerId,
  sealedScreen,
  stoneMode,
  lang,
  onAdvance,
}: AuctionLotSettledCardProps) {
  const sold = row.status === "sold";
  const winnerDisp = resolveAuctionBidderDisplay({
    bidderId: row.winnerId,
    bidderName: row.winnerName,
    playerId,
    sealedScreen,
    lang,
  });
  const outcomeText = !sold
    ? uiText(lang, "Unsold — Reserve not met", "Chưa bán được — Không đạt giá sàn", "流拍——未达起拍价")
    : row.isWinner
      ? uiText(lang, "Won by You", "Bạn đã trúng đấu giá", "由你竞得")
      : uiText(lang, `Sold to ${winnerDisp}`, `Đã bán cho ${winnerDisp}`, `由 ${winnerDisp} 竞得`);

  const feeTip = createTooltipTriggerProps<HTMLSpanElement>({
    entityKey: `ui:auction:fee_bd:${row.lotId}`,
    placement: "bottom-left",
    inlineFallback: buildInlineTooltip(
      `ui:auction:fee_bd:${row.lotId}`,
      uiText(lang, "Effective House Fee (10%)", "Phí Sàn Đấu Giá (10%)", "拍卖行佣金 (10%)"),
      `${uiText(lang, "Hammer Price", "Giá chốt búa", "落槌价")}: ${formatLt(row.hammerLt, lang, stoneMode)} × 10% = ${formatLt(row.feeEffLt, lang, stoneMode)}`,
    ),
  });

  return (
    <section
      className="ttd-v1-inset"
      data-testid="auction-lot-settled-card"
      style={{ padding: "10px 12px", display: "flex", flexDirection: "column", gap: 8 }}
    >
      <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
        <img src={sold ? JADE_SEAL_URL : AUCTION_SEAL_URL} alt="" width={18} height={18} style={{ objectFit: "contain" }} />
        <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-body)", color: "var(--ttd-ink-gilt)" }}>
          {uiText(
            lang,
            `Lot #${row.lotIndex + 1} Settlement — ${row.name}`,
            `Tất Toán Lô #${row.lotIndex + 1} — ${row.name}`,
            `第 ${row.lotIndex + 1} 件结算——${row.name}`,
          )}
        </strong>
        <span aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, flex: 1, width: "auto" }} />
      </div>

      <div style={{ display: "flex", gap: 10, alignItems: "center", flexWrap: "wrap" }}>
        <span style={{ ...AUCTION_SOCKET_STYLE, width: 56, height: 56 }}>
          <img
            src={resolveAuctionLotIcon({ item_id: row.itemId, name: row.name, category: row.category })}
            alt={row.name}
            width={48}
            height={48}
            style={{ objectFit: "contain" }}
          />
        </span>
        <div style={{ flex: 1, minWidth: 180, display: "flex", flexDirection: "column", gap: 3, fontSize: "var(--ttd-text-small)", fontVariantNumeric: "tabular-nums" }}>
          <strong style={{ color: "var(--ttd-ink-dark)", fontSize: "var(--ttd-text-body)" }}>
            {uiText(lang, "Outcome:", "Kết quả:", "结果：")} {outcomeText}
          </strong>
          <div>
            {uiText(lang, "Hammer Price:", "Giá chốt búa:", "落槌价：")}{" "}
            <strong>{sold ? formatLt(row.hammerLt, lang, stoneMode) : "—"}</strong>
          </div>
          <div>
            <span
              {...feeTip}
              tabIndex={0}
              data-testid="auction-settled-fee-breakdown"
              style={{ color: "var(--ttd-delta-neg)", fontWeight: 700, textDecoration: "underline", cursor: "help" }}
            >
              {uiText(lang, "Effective House Fee (10%):", "Phí sàn thực tế (10%):", "实际佣金 (10%)：")}{" "}
              {formatLt(row.feeEffLt, lang, stoneMode)} ({uiText(lang, "Breakdown", "Chi tiết", "明细")})
            </span>
          </div>
        </div>
      </div>

      {row.isConsignor && (
        <div style={{ display: "flex", flexDirection: "column", gap: 3, fontSize: "var(--ttd-text-small)", fontVariantNumeric: "tabular-nums" }}>
          <div>
            <strong>{uiText(lang, "Seller Net Payout:", "Thực nhận người gửi:", "寄售实得：")}</strong>{" "}
            {formatLt(row.sellerNetLt, lang, stoneMode)}
          </div>
          <div style={{ color: sold ? "var(--ttd-delta-pos)" : "var(--ttd-delta-warn)", fontWeight: 600 }}>
            {sold
              ? uiText(
                  lang,
                  `Escrow deposit (${formatLt(row.listingFeeLt, lang, stoneMode)}) released and credited toward house fee.`,
                  `Tiền cọc (${formatLt(row.listingFeeLt, lang, stoneMode)}) đã giải tỏa và khấu trừ vào phí sàn.`,
                  `托管费（${formatLt(row.listingFeeLt, lang, stoneMode)}）已释放并抵扣佣金。`,
                )
              : uiText(
                  lang,
                  `Escrow deposit (${formatLt(row.listingFeeLt, lang, stoneMode)}) forfeited — unsold item returned.`,
                  `Mất cọc ký gửi (${formatLt(row.listingFeeLt, lang, stoneMode)}) — vật phẩm ế được hoàn trả.`,
                  `托管费（${formatLt(row.listingFeeLt, lang, stoneMode)}）已没收——流拍物品退回。`,
                )}
          </div>
        </div>
      )}

      {row.isWinner && sold && (
        <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)" }}>
          {uiText(lang, "Paid from purse:", "Đã thanh toán từ túi:", "自灵石袋扣除：")}{" "}
          <strong>{formatLt(row.hammerLt, lang, stoneMode)}</strong>
        </div>
      )}

      {row.delivery === "claim_box" && (
        <div data-testid="auction-settled-delivery-notice" style={{ fontSize: "var(--ttd-text-small)", fontWeight: 600, color: "var(--ttd-delta-warn)" }}>
          {uiText(
            lang,
            `Routed to ${placeName || "Venue"} Claim Box (safe, never decays).`,
            `Đã chuyển vào Hòm Lưu Giữ tại ${placeName || "hội trường"} (an toàn, không hao hụt).`,
            `已送入${placeName || "本处"}拍品箱（安全暂存，永不腐坏）。`,
          )}
        </div>
      )}
      {row.delivery === "inventory" && (
        <div data-testid="auction-settled-delivery-notice" style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-delta-pos)", fontWeight: 600 }}>
          {uiText(lang, "Delivery: Added directly to your Inventory.", "Giao hàng: Đã chuyển thẳng vào Túi Đồ.", "交付：已直接收入你的背包。")}
        </div>
      )}
      {row.delivery === "purse" && (
        <div data-testid="auction-settled-delivery-notice" style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-delta-pos)", fontWeight: 600 }}>
          {uiText(lang, "Delivery: Net proceeds credited to your purse.", "Giao hàng: Tiền thu ròng đã cộng vào túi linh thạch.", "交付：净收益已汇入灵石袋。")}
        </div>
      )}

      <div style={{ display: "flex", justifyContent: "center", paddingTop: 2 }}>
        <button
          type="button"
          className="ttd-btn-gold"
          data-testid="btn-auction-settled-advance"
          style={{ minHeight: 34 }}
          onClick={onAdvance}
        >
          {hasMorePending
            ? uiText(
                lang,
                `Next Lot (${Math.min(row.lotIndex + 2, totalLots)}/${totalLots})`,
                `Lô Tiếp Theo (${Math.min(row.lotIndex + 2, totalLots)}/${totalLots})`,
                `下一件拍品 (${Math.min(row.lotIndex + 2, totalLots)}/${totalLots})`,
              )
            : uiText(lang, "View Final Summary", "Xem Tổng Kết Phiên", "查看最终结算汇总")}
        </button>
      </div>
    </section>
  );
}

export interface AuctionFinalSummaryCardProps {
  readonly summary: AuctionFinalSettlementSummary;
  readonly placeName: string;
  readonly playerId: string | null;
  readonly sealedScreen: boolean;
  readonly stoneMode: "plain" | "graded";
  readonly lang: UiLang;
  readonly onFinish: () => void;
}

/** Final Settlement Summary with per-lot outcomes, aggregate totals row & `Finish Auction` exit. */
export function AuctionFinalSummaryCard({
  summary,
  placeName,
  playerId,
  sealedScreen,
  stoneMode,
  lang,
  onFinish,
}: AuctionFinalSummaryCardProps) {
  return (
    <section
      className="ttd-v1-inset"
      data-testid="auction-final-summary-card"
      style={{ padding: "10px 12px", display: "flex", flexDirection: "column", gap: 8 }}
    >
      <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
        <img src="/assets/icons/ui/win_news.png" alt="" width={18} height={18} style={{ objectFit: "contain" }} />
        <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-body)", color: "var(--ttd-ink-gilt)" }}>
          {uiText(
            lang,
            `FINAL SETTLEMENT SUMMARY (${summary.rows.length} LOTS)`,
            `TỔNG KẾT TẤT TOÁN (${summary.rows.length} LÔ)`,
            `最终结算汇总 (${summary.rows.length} 件)`,
          )}
        </strong>
        <span aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, flex: 1, width: "auto" }} />
      </div>

      <div style={{ display: "flex", flexDirection: "column", gap: 5, maxHeight: 260, overflowY: "auto" }}>
        {summary.rows.map((row) => {
          const sold = row.status === "sold";
          const sealUrl = sold && (row.isWinner || row.isConsignor) ? JADE_SEAL_URL : AUCTION_SEAL_URL;
          const winnerDisp = resolveAuctionBidderDisplay({
            bidderId: row.winnerId,
            bidderName: row.winnerName,
            playerId,
            sealedScreen,
            lang,
          });
          return (
            <div
              key={row.lotId}
              data-testid={`auction-summary-lot-${row.lotId}`}
              style={{
                display: "flex",
                alignItems: "center",
                gap: 8,
                padding: "6px 8px",
                borderRadius: 2,
                border: "1px solid var(--ttd-parchment-border)",
                backgroundColor: "var(--ttd-row-paper)",
                fontSize: "var(--ttd-text-small)",
                fontVariantNumeric: "tabular-nums",
              }}
            >
              <span style={{ ...AUCTION_SOCKET_STYLE, width: 38, height: 38 }}>
                <img
                  src={resolveAuctionLotIcon({ item_id: row.itemId, name: row.name, category: row.category })}
                  alt={row.name}
                  width={32}
                  height={32}
                  style={{ objectFit: "contain" }}
                />
              </span>
              <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 2 }}>
                <div style={{ display: "flex", alignItems: "center", gap: 5, flexWrap: "wrap" }}>
                  <img src={sealUrl} alt="" width={15} height={15} style={{ objectFit: "contain" }} />
                  <strong>
                    #{row.lotIndex + 1} · {row.name}
                  </strong>
                  <span style={{ color: "var(--ttd-ink-gilt)", fontWeight: 700, textTransform: "uppercase", fontSize: "var(--ttd-text-xs)" }}>
                    {row.outcome}
                  </span>
                </div>
                <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-sepia)" }}>
                  {sold
                    ? `${uiText(lang, "Hammer", "Chốt búa", "落槌")}: ${formatLt(row.hammerLt, lang, stoneMode)}${
                        row.isConsignor
                          ? ` · ${uiText(lang, "Fee", "Phí", "佣金")} ${formatLt(row.feeEffLt, lang, stoneMode)} · ${uiText(lang, "Net", "Thực nhận", "实得")} ${formatLt(row.sellerNetLt, lang, stoneMode)}`
                          : !row.isWinner
                            ? ` · ${uiText(lang, "Winner", "Người thắng", "竞得者")}: ${winnerDisp}`
                            : ""
                      }`
                    : `${uiText(lang, "Reserve", "Giá sàn", "起拍价")}: ${formatLt(row.reserveLt, lang, stoneMode)}`}
                </div>
                {row.delivery === "claim_box" && (row.isWinner || row.isConsignor) && (
                  <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-delta-warn)", fontWeight: 600 }}>
                    {uiText(lang, `Routed to ${placeName || "Venue"} Claim Box`, `Đã chuyển vào Hòm Lưu Giữ ${placeName || ""}`, `已送入${placeName || "本处"}拍品箱`)}
                  </div>
                )}
              </div>
            </div>
          );
        })}
      </div>

      <div
        data-testid="auction-final-summary-totals"
        style={{
          display: "flex",
          alignItems: "center",
          gap: 8,
          flexWrap: "wrap",
          padding: "7px 9px",
          borderRadius: 2,
          border: "1px solid var(--ttd-brass-dim)",
          backgroundColor: "var(--ttd-parchment-base)",
          fontSize: "var(--ttd-text-small)",
          fontWeight: 700,
          fontVariantNumeric: "tabular-nums",
        }}
      >
        <img src={AUCTION_LT_URL} alt="" width={15} height={15} style={{ objectFit: "contain" }} />
        <span>
          {uiText(lang, "Spent:", "Đã chi:", "已支出：")} {formatLt(summary.totalSpentLt, lang, stoneMode)}
        </span>
        <span>·</span>
        <span>
          {uiText(lang, "Net Proceeds:", "Thu ròng:", "净收益：")} {formatLt(summary.totalNetLt, lang, stoneMode)}
        </span>
        <span>·</span>
        <span>
          {uiText(lang, "House Fees:", "Phí sàn:", "佣金：")} {formatLt(summary.totalFeesLt, lang, stoneMode)}
        </span>
        <span>·</span>
        <span>
          {uiText(lang, "Escrow Forfeited:", "Cọc mất:", "没收托管：")} {formatLt(summary.totalForfeitedLt, lang, stoneMode)}
        </span>
      </div>

      {summary.claimBoxCount > 0 && (
        <div data-testid="auction-final-summary-claim-notice" style={{ fontSize: "var(--ttd-text-small)", fontWeight: 600, color: "var(--ttd-delta-warn)" }}>
          {uiText(
            lang,
            `${summary.claimBoxCount} lot(s) waiting in ${placeName || "this venue"}'s Claim Box.`,
            `${summary.claimBoxCount} lô hàng đang chờ nhận tại Hòm Lưu Giữ của ${placeName || "hội trường"}.`,
            `共有 ${summary.claimBoxCount} 件拍品暂存于${placeName || "本处"}拍品箱中等待领取。`,
          )}
        </div>
      )}

      <div style={{ display: "flex", justifyContent: "flex-end" }}>
        <button
          type="button"
          className="ttd-btn-gold"
          data-testid="btn-auction-finish"
          style={{ minHeight: 34 }}
          onClick={onFinish}
        >
          {uiText(lang, "Finish Auction", "Hoàn Tất Phiên Đấu Giá", "结束拍卖")}
        </button>
      </div>
    </section>
  );
}
