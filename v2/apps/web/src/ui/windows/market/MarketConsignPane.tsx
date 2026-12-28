/**
 * In-place Consign Lot pane embedded in Market `Auctions` tab matching v1 `market_window.gd:3373-3558`.
 *
 * Includes candidate selector, appraisal value, Reserve stepper, live `OverCapReserveWarning`,
 * 2% deposit escrow terms, natal-bond & forbidden-legacy `-40` standing warnings, and
 * Cancel-first confirmation panel.
 *
 * Strictly zero raw `#hex` literals and zero unwrapped disabled button tooltips.
 */

import { useEffect, useMemo, useRef, useState } from "react";
import type { AuctionSummaryDto } from "@ttd/bridge-types";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import {
  SpiritStoneAmount,
  dispatchWindowCommand,
  formatLt,
  navigateToWindow,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { trMarket, type ExtendedMarketItemDto } from "./market_helpers.js";
import { computeConsignNpcCap, isConsignForbiddenLegacy } from "./market_parity_helpers.js";

export interface MarketConsignPaneProps {
  readonly auctions: readonly AuctionSummaryDto[];
  readonly inventoryItems: readonly ExtendedMarketItemDto[];
  readonly playerBalanceLt: number;
  readonly playerLocationId: string | null;
  readonly isAtMarketHere: boolean;
  readonly consignUsed?: number;
  readonly consignMax?: number;
  readonly busy: boolean;
  readonly lang: UiLang;
  readonly onRunAction: (fn: () => Promise<WindowCommandResult>) => Promise<boolean>;
}

/** In-place Market Consign Lot pane with Reserve stepper, OverCap warning & Cancel-first confirm. */
export function MarketConsignPane({
  auctions,
  inventoryItems,
  playerBalanceLt,
  playerLocationId,
  isAtMarketHere,
  consignUsed = 0,
  consignMax = 2,
  busy,
  lang,
  onRunAction,
}: MarketConsignPaneProps) {
  const announcedAuction = useMemo(() => {
    const localAnn = auctions.find(
      (a) => a.status.toLowerCase() === "announced" && (playerLocationId === null || a.place_id === playerLocationId),
    );
    return localAnn ?? auctions.find((a) => a.status.toLowerCase() === "announced") ?? null;
  }, [auctions, playerLocationId]);

  const candidates = useMemo(
    () =>
      inventoryItems.filter(
        (it) =>
          !it.bound &&
          !it.equipped &&
          !it.reserved &&
          !it.consigned &&
          !it.lost &&
          !it.planted &&
          Boolean(it.consign_eligible || it.is_non_fungible),
      ),
    [inventoryItems],
  );

  const [selectedId, setSelectedId] = useState<string>("");
  const [reserveAmt, setReserveAmt] = useState<number>(100);
  const [confirmArmed, setConfirmArmed] = useState(false);
  const cancelBtnRef = useRef<HTMLButtonElement | null>(null);

  const picked = candidates.find((c) => c.id === selectedId) ?? candidates[0] ?? null;
  const capInfo = useMemo(
    () => (picked !== null ? computeConsignNpcCap(picked) : null),
    [picked],
  );

  useEffect(() => {
    if (picked !== null && capInfo !== null) {
      setReserveAmt(capInfo.defaultReserveLt);
      setConfirmArmed(false);
    }
  }, [picked?.id]);

  useEffect(() => {
    if (confirmArmed) {
      cancelBtnRef.current?.focus();
    }
  }, [confirmArmed]);

  const clampedReserve =
    capInfo !== null ? Math.max(capInfo.minReserveLt, Math.min(capInfo.maxReserveLt, Math.round(reserveAmt))) : 0;
  const overCap = capInfo !== null && clampedReserve > capInfo.npcCapLt;
  const hasNatalWarning = picked !== null && Boolean(picked.is_natal);
  const hasForbiddenWarning = picked !== null && isConsignForbiddenLegacy(picked);
  const stepSize = capInfo !== null ? Math.max(1, Math.floor(capInfo.appraisedLt * 0.05)) : 10;

  const consignWhy = (() => {
    if (announcedAuction === null) {
      return trMarket(lang, "No announced auction accepting consignments right now.", "Hiện chưa có phiên công bố nào nhận ký gửi.", "当前暂无预告中的拍卖会可寄售。");
    }
    if (!isAtMarketHere || (playerLocationId !== null && announcedAuction.place_id !== playerLocationId)) {
      return trMarket(lang, `Travel to ${announcedAuction.place_name} to consign.`, `Hãy tới ${announcedAuction.place_name} để ký gửi.`, `请前往${announcedAuction.place_name}寄售。`);
    }
    if (picked === null || capInfo === null) {
      return trMarket(lang, "No eligible Tier-2 treasures in inventory to consign.", "Chưa có bảo vật Bậc 2 đủ điều kiện ký gửi.", "背包中暂无可寄售的二阶珍宝。");
    }
    if (consignUsed >= consignMax) {
      return trMarket(lang, `Consignment limit reached (${consignUsed}/${consignMax}).`, `Đã đạt giới hạn ký gửi (${consignUsed}/${consignMax}).`, `已达寄售上限 (${consignUsed}/${consignMax})。`);
    }
    if (capInfo.depositLt > playerBalanceLt) {
      return trMarket(lang, `Need ${formatLt(capInfo.depositLt, lang)} for 2% deposit.`, `Cần ${formatLt(capInfo.depositLt, lang)} cho tiền cọc 2%.`, `需 ${formatLt(capInfo.depositLt, lang)} 支付2%托管费。`);
    }
    return undefined;
  })();

  const consignDisabled = busy || consignWhy !== undefined;
  const consignTip = createTooltipTriggerProps<HTMLSpanElement>({
    entityKey: "ui:market:consign_commit",
    disabled: consignWhy === undefined,
    placement: "top-left",
    inlineFallback:
      consignWhy !== undefined
        ? buildInlineTooltip("ui:market:consign_commit", trMarket(lang, "Consign Lot", "Ký gửi lô", "寄售拍品"), consignWhy)
        : undefined,
  });

  return (
    <aside
      className="ttd-v1-inset"
      style={{ display: "flex", flexDirection: "column", padding: "10px 12px", gap: 8, borderColor: "var(--ttd-sepia-line)" }}
      data-testid="market-auctions-consign-pane"
    >
      <div style={{ display: "flex", flexDirection: "column", gap: 3 }}>
        <div
          style={{
            display: "flex",
            alignItems: "center",
            justifyContent: "space-between",
            gap: 6,
            fontFamily: "var(--ttd-font-heading)",
            fontSize: "var(--ttd-text-body)",
            fontWeight: 700,
            letterSpacing: "0.05em",
            color: "var(--ttd-ink-gilt)",
          }}
        >
          <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
            <img src="/assets/icons/ui/badge_star_dao.png" alt="" width={18} height={18} style={{ objectFit: "contain" }} />
            {trMarket(lang, `CONSIGN LOT (${consignUsed}/${consignMax})`, `KÝ GỬI LÔ (${consignUsed}/${consignMax})`, `寄售拍品 (${consignUsed}/${consignMax})`)}
          </span>
        </div>
        <hr aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, opacity: 0.9 }} />
      </div>

      {announcedAuction === null ? (
        <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-delta-warn)", lineHeight: 1.4 }}>
          {trMarket(
            lang,
            "Consignment closed (cutoff T−1) or no announced auction accepting lots here.",
            "Đã đóng nhận ký gửi (hạn chót T−1) hoặc chưa có phiên công bố tại đây.",
            "寄售已截止（开拍前1季），或此处暂无预告中的拍卖会。",
          )}
        </div>
      ) : candidates.length === 0 || picked === null || capInfo === null ? (
        <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
          {trMarket(
            lang,
            "No eligible Tier-2 treasures in inventory to consign.",
            "Không có bảo vật Bậc 2 đủ điều kiện ký gửi trong túi.",
            "行囊中暂无可寄售的二阶珍宝。",
          )}
        </div>
      ) : (
        <>
          <div style={{ display: "flex", flexDirection: "column", gap: 4, maxHeight: 140, overflowY: "auto" }} data-testid="market-consign-candidates">
            {candidates.map((cand) => {
              const sel = cand.id === picked.id;
              const vApp = computeConsignNpcCap(cand).appraisedLt;
              return (
                <button
                  key={cand.id}
                  type="button"
                  className="ttd-wood-btn"
                  aria-pressed={sel}
                  data-testid={`market-consign-cand-${cand.id}`}
                  onClick={() => {
                    setSelectedId(cand.id);
                    setConfirmArmed(false);
                  }}
                  style={{
                    justifyContent: "space-between",
                    width: "100%",
                    minHeight: 32,
                    borderColor: sel ? "var(--ttd-brass-bright)" : "var(--ttd-brass-dim)",
                    backgroundColor: sel ? "var(--ttd-lacquer-hover)" : "var(--ttd-lacquer-bg)",
                  }}
                >
                  <span style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{cand.name}</span>
                  <span style={{ fontVariantNumeric: "tabular-nums" }}>{formatLt(vApp, lang)}</span>
                </button>
              );
            })}
          </div>

          <div style={{ fontSize: "var(--ttd-text-small)", display: "flex", alignItems: "center", gap: 5, fontVariantNumeric: "tabular-nums" }}>
            <strong>{trMarket(lang, "Appraisal:", "Thẩm định:", "估价：")}</strong>
            <SpiritStoneAmount amount={capInfo.appraisedLt} size={14} style={{ fontWeight: 700 }} />
            {picked.qty > 1 && (
              <span style={{ color: "var(--ttd-ink-gilt)" }}>
                · {trMarket(lang, "Stack split: consigns qty 1", "Tách lô: ký gửi 1 món", "拆分寄售：每次1件")}
              </span>
            )}
          </div>

          {/* Reserve Stepper */}
          <div style={{ display: "flex", alignItems: "center", gap: 5, flexWrap: "wrap" }}>
            <span style={{ fontSize: "var(--ttd-text-small)", fontWeight: 600, color: "var(--ttd-ink-dark)" }}>
              {trMarket(lang, "Reserve:", "Giá sàn:", "起拍价：")}
            </span>
            <button
              type="button"
              className="ttd-wood-btn"
              style={{ minWidth: 32, minHeight: 32 }}
              onClick={() => setReserveAmt((v) => Math.max(capInfo.minReserveLt, v - stepSize))}
              aria-label="Decrease reserve"
            >
              −
            </button>
            <input
              type="number"
              min={capInfo.minReserveLt}
              max={capInfo.maxReserveLt}
              value={clampedReserve}
              data-testid="market-consign-reserve-input"
              className="ttd-input"
              style={{ width: 100, height: 32, textAlign: "center", fontWeight: 700 }}
              onChange={(ev) => {
                setReserveAmt(Math.floor(Number(ev.target.value) || capInfo.minReserveLt));
                setConfirmArmed(false);
              }}
            />
            <button
              type="button"
              className="ttd-wood-btn"
              style={{ minWidth: 32, minHeight: 32 }}
              onClick={() => setReserveAmt((v) => Math.min(capInfo.maxReserveLt, v + stepSize))}
              aria-label="Increase reserve"
            >
              +
            </button>
          </div>

          {overCap && (
            <div
              data-testid="market-consign-over-cap-warning"
              style={{
                padding: "5px 8px",
                borderRadius: 2,
                border: "1px solid var(--ttd-delta-warn)",
                backgroundColor: "var(--ttd-parchment-well)",
                fontSize: "var(--ttd-text-xs)",
                fontWeight: 700,
                color: "var(--ttd-delta-warn)",
              }}
            >
              {trMarket(
                lang,
                `Above maximum NPC bidding cap (${formatLt(capInfo.npcCapLt, lang)}) — likely unsold.`,
                `Vượt trần đấu giá NPC (${formatLt(capInfo.npcCapLt, lang)}) — rất dễ ế hàng.`,
                `高于NPC竞价上限（${formatLt(capInfo.npcCapLt, lang)}）——大概率流拍。`,
              )}
            </div>
          )}

          <div
            data-testid="market-consign-deposit-terms"
            style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)", lineHeight: 1.35 }}
          >
            {trMarket(
              lang,
              `Deposit (2%): ${formatLt(capInfo.depositLt, lang)} escrowed now — credited toward 10% house fee if sold, forfeited if unsold.`,
              `Cọc (2%): giữ ${formatLt(capInfo.depositLt, lang)} ngay — trừ vào phí sàn 10% nếu bán được, mất cọc nếu ế.`,
              `托管费（2%）：立扣 ${formatLt(capInfo.depositLt, lang)}——成交抵扣10%佣金，流拍不退。`,
            )}
          </div>

          {hasNatalWarning && (
            <div data-testid="market-consign-natal-warning" style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-delta-neg)" }}>
              {trMarket(lang, "Breaks Natal Treasure bond immediately at consignment!", "Phá vỡ liên kết Bản Mệnh Pháp Bảo ngay khi ký gửi!", "寄售将立即斩断本命法宝契约！")}
            </div>
          )}
          {hasForbiddenWarning && (
            <div data-testid="market-consign-forbidden-warning" style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-delta-neg)" }}>
              {trMarket(lang, "Sect forbidden legacy — arms −40 standing penalty!", "Truyền thừa cấm tông môn — phạt −40 danh vọng!", "宗门禁传之物——将触发 −40 声望惩罚！")}
            </div>
          )}

          {confirmArmed ? (
            <div
              data-testid="market-consign-confirm"
              style={{
                display: "flex",
                flexDirection: "column",
                gap: 6,
                padding: "8px 9px",
                borderRadius: 2,
                border: "2px solid var(--ttd-delta-warn)",
                backgroundColor: "var(--ttd-parchment-well)",
                fontSize: "var(--ttd-text-xs)",
                color: "var(--ttd-ink-dark)",
              }}
            >
              <strong style={{ color: "var(--ttd-delta-warn)" }}>
                {trMarket(lang, "Confirm Consignment", "Xác nhận ký gửi", "确认寄售")}
              </strong>
              <div>
                {trMarket(
                  lang,
                  `Escrows ${formatLt(capInfo.depositLt, lang)} (2% deposit) for ${picked.name} at reserve ${formatLt(clampedReserve, lang)}.`,
                  `Giữ cọc ${formatLt(capInfo.depositLt, lang)} (2%) cho ${picked.name} với giá sàn ${formatLt(clampedReserve, lang)}.`,
                  `托管 ${formatLt(capInfo.depositLt, lang)}（2%）寄售 ${picked.name}，起拍价 ${formatLt(clampedReserve, lang)}。`,
                )}
              </div>
              <div style={{ display: "flex", gap: 6, flexWrap: "wrap" }}>
                <button
                  ref={cancelBtnRef}
                  type="button"
                  className="ttd-wood-btn"
                  data-testid="btn-market-consign-cancel"
                  onClick={() => setConfirmArmed(false)}
                >
                  {trMarket(lang, "Cancel", "Hủy", "取消")}
                </button>
                <button
                  type="button"
                  className="ttd-btn-gold"
                  disabled={busy}
                  data-testid="btn-market-consign-confirm"
                  onClick={() => {
                    setConfirmArmed(false);
                    void onRunAction(() =>
                      dispatchWindowCommand({
                        kind: "auction_consign",
                        auction_id: announcedAuction.auction_id,
                        item_id: picked.id,
                        reserve_lt: clampedReserve,
                      }),
                    );
                  }}
                >
                  {trMarket(lang, "Confirm Consign", "Xác nhận ký gửi", "确认寄售")}
                </button>
              </div>
            </div>
          ) : (
            <span {...consignTip} style={{ display: "flex", width: "100%" }}>
              <button
                type="button"
                className={consignDisabled ? "ttd-btn ttd-parchment-disabled" : "ttd-btn-gold"}
                disabled={consignDisabled}
                data-testid="btn-market-consign-arm"
                style={{ width: "100%", minHeight: 36, fontWeight: 700 }}
                onClick={() => setConfirmArmed(true)}
              >
                {trMarket(
                  lang,
                  `Consign Lot (Deposit ${formatLt(capInfo.depositLt, lang)})`,
                  `Ký gửi (Cọc ${formatLt(capInfo.depositLt, lang)})`,
                  `寄售拍品 (托管 ${formatLt(capInfo.depositLt, lang)})`,
                )}
              </button>
            </span>
          )}
        </>
      )}

      <button
        type="button"
        className="ttd-wood-btn"
        style={{ width: "100%", minHeight: 32, fontSize: "var(--ttd-text-small)" }}
        onClick={() => navigateToWindow("auction")}
      >
        <img src="/assets/icons/ui/medallion_auction_bell.png" alt="" width={15} height={15} style={{ objectFit: "contain" }} />
        {trMarket(lang, "Open Auction House ›", "Mở Đấu Giá Hành ›", "前往拍卖行 ›")}
      </button>
    </aside>
  );
}
