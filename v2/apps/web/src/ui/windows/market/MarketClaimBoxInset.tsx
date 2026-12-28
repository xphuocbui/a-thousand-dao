/**
 * Market `ClaimBoxInset` inspection panel matching v1 `market_window.gd:1445-1565`.
 *
 * Shows cargo headroom (`free / used / cap`), per-item icon/name/weight/rarity tooltip,
 * individual `Collect` button, `Collect All Fitting`, and clickable `Open Inventory` link
 * whenever cargo is full.
 *
 * Strictly zero raw `#hex` literals and zero unwrapped disabled button tooltips.
 */

import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { navigateToWindow, resolveItemIcon, type UiLang } from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { marketIconSocketStyle, marketRarityInkVar, trMarket } from "./market_helpers.js";
import { computeClaimBoxFitting, type MarketClaimBoxItemDto } from "./market_parity_helpers.js";

export interface MarketClaimBoxInsetProps {
  readonly placeName: string;
  readonly claimBoxCount: number;
  readonly claimBoxItems?: readonly MarketClaimBoxItemDto[];
  readonly carryWeight: number;
  readonly cargoCap: number;
  readonly canClaimHere: boolean;
  readonly busy: boolean;
  readonly lang: UiLang;
  readonly onCollectAllFitting: (fittingIds: readonly string[]) => void;
  readonly onCollectSingle?: (item: MarketClaimBoxItemDto) => void;
  readonly onClose?: () => void;
}

/** Full Claim Box inspection panel with cargo headroom, per-item Collect, Collect All Fitting & Inventory link. */
export function MarketClaimBoxInset({
  placeName,
  claimBoxCount,
  claimBoxItems = [],
  carryWeight,
  cargoCap,
  canClaimHere,
  busy,
  lang,
  onCollectAllFitting,
  onCollectSingle,
  onClose,
}: MarketClaimBoxInsetProps) {
  const { freeWt, fittingIds } = computeClaimBoxFitting(claimBoxItems, carryWeight, cargoCap);
  const hasItemList = claimBoxItems.length > 0;
  const noFittingItems = hasItemList ? fittingIds.length === 0 : freeWt <= 0;
  const collectAllDisabled = busy || !canClaimHere || claimBoxCount <= 0 || noFittingItems;

  const collectAllReason = !canClaimHere
    ? trMarket(
        lang,
        `Travel to ${placeName || "this market"} to collect your Claim Box.`,
        `Hãy tới ${placeName || "phường thị này"} để nhận Hòm Lưu Giữ.`,
        `请前往${placeName || "此坊市"}领取拍品箱。`,
      )
    : claimBoxCount <= 0
      ? trMarket(lang, "Claim Box is empty.", "Hòm Lưu Giữ đang trống.", "拍品箱为空。")
      : noFittingItems
        ? trMarket(
            lang,
            "Cargo full — free space in Inventory first.",
            "Hành lý đầy — hãy dọn bớt chỗ trong Túi Đồ trước.",
            "行囊负重已满——请先在背包中腾出空间。",
          )
        : undefined;

  const collectAllTip = createTooltipTriggerProps<HTMLSpanElement>({
    entityKey: "ui:market:claim_box_all",
    disabled: collectAllReason === undefined,
    placement: "top-left",
    inlineFallback:
      collectAllReason !== undefined
        ? buildInlineTooltip(
            "ui:market:claim_box_all",
            trMarket(lang, "Collect All Fitting", "Nhận tất cả vừa chỗ", "领取全部可装入"),
            collectAllReason,
          )
        : undefined,
  });

  return (
    <section
      className="ttd-v1-inset"
      data-testid="market-claim-box-inset"
      style={{
        display: "flex",
        flexDirection: "column",
        gap: 7,
        padding: "8px 10px",
        borderColor: "var(--ttd-brass-bright)",
      }}
    >
      <div style={{ display: "flex", flexDirection: "column", gap: 3 }}>
        <div
          style={{
            display: "flex",
            alignItems: "center",
            justifyContent: "space-between",
            gap: 8,
            flexWrap: "wrap",
          }}
        >
          <div
            style={{
              display: "inline-flex",
              alignItems: "center",
              gap: 6,
              fontFamily: "var(--ttd-font-heading)",
              fontSize: "var(--ttd-text-body)",
              fontWeight: 700,
              letterSpacing: "0.04em",
              color: "var(--ttd-ink-gilt)",
            }}
          >
            <img src="/assets/icons/ui/badge_star_dao.png" alt="" width={18} height={18} style={{ objectFit: "contain" }} />
            {trMarket(
              lang,
              `PLACE CLAIM BOX — SAFE, NEVER DECAYS (${claimBoxCount})`,
              `HÒM LƯU GIỮ TẠI CHỖ — AN TOÀN, KHÔNG HAO HỤT (${claimBoxCount})`,
              `本地拍品箱——安全暂存，永不腐坏 (${claimBoxCount})`,
            )}
          </div>
          {onClose !== undefined && (
            <button type="button" className="ttd-wood-btn" style={{ minHeight: 28 }} onClick={onClose}>
              {trMarket(lang, "Close", "Đóng", "关闭")}
            </button>
          )}
        </div>
        <hr aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, opacity: 0.9 }} />
      </div>

      <div
        data-testid="market-claim-box-headroom"
        style={{
          display: "flex",
          alignItems: "center",
          justifyContent: "space-between",
          gap: 8,
          flexWrap: "wrap",
          fontSize: "var(--ttd-text-small)",
          fontVariantNumeric: "tabular-nums",
        }}
      >
        <span style={{ color: freeWt <= 0 ? "var(--ttd-delta-neg)" : "var(--ttd-ink-dark)", fontWeight: 600 }}>
          {trMarket(
            lang,
            `Cargo headroom: ${freeWt} wt free (${carryWeight}/${cargoCap} wt)`,
            `Chỗ trống hành lý: còn ${freeWt} wt (${carryWeight}/${cargoCap} wt)`,
            `负重余量：剩余 ${freeWt} 重（${carryWeight}/${cargoCap}）`,
          )}
        </span>

        <div style={{ display: "inline-flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
          <span {...collectAllTip} style={{ display: "inline-flex" }}>
            <button
              type="button"
              className={collectAllDisabled ? "ttd-btn ttd-parchment-disabled" : "ttd-btn-gold"}
              disabled={collectAllDisabled}
              data-testid="btn-market-collect-all-fitting"
              style={{ minHeight: 32 }}
              onClick={() => onCollectAllFitting(fittingIds)}
            >
              {trMarket(lang, "Collect All Fitting", "Nhận tất cả vừa chỗ", "领取全部可装入")}
            </button>
          </span>
          {(noFittingItems || freeWt <= 0) && (
            <button
              type="button"
              className="ttd-tooltip-link"
              data-testid="btn-market-claim-open-inventory"
              style={{ fontSize: "var(--ttd-text-small)", fontWeight: 700 }}
              onClick={() => navigateToWindow("inventory")}
            >
              {trMarket(lang, "Open Inventory ›", "Mở Túi Đồ ›", "打开背包 ›")}
            </button>
          )}
        </div>
      </div>

      {hasItemList ? (
        <div
          data-testid="market-claim-box-list"
          style={{ display: "flex", flexDirection: "column", gap: 5, maxHeight: 200, overflowY: "auto" }}
        >
          {claimBoxItems.map((it) => {
            const itemId = it.id ?? it.item_id ?? "";
            const rarity = Math.max(0, Math.min(5, Math.trunc(it.rarity ?? 1)));
            const wt = Math.max(0, Math.trunc(it.weight_unit ?? 1)) * Math.max(1, Math.trunc(it.qty ?? 1));
            const cargoShort = Math.max(0, wt - freeWt);
            const itemDisabled = busy || !canClaimHere || cargoShort > 0;
            const itemReason = !canClaimHere
              ? trMarket(lang, "Not at this settlement.", "Không ở tại địa điểm này.", "当前不在此城镇。")
              : cargoShort > 0
                ? trMarket(
                    lang,
                    `Cargo full — free ${cargoShort} wt first.`,
                    `Hành lý đầy — cần trống thêm ${cargoShort} wt.`,
                    `负重已满——需先腾出 ${cargoShort} 负重。`,
                  )
                : undefined;
            const rowTip = createTooltipTriggerProps<HTMLDivElement>({
              entityKey: `claim:${itemId}`,
              placement: "right",
              inlineFallback: buildInlineTooltip(
                `claim:${itemId}`,
                it.name,
                [
                  `${wt} wt`,
                  it.text?.trim() || "",
                  it.lore?.trim() || "",
                ]
                  .filter((s) => s.length > 0)
                  .join(" · "),
              ),
            });
            const btnTip = createTooltipTriggerProps<HTMLSpanElement>({
              entityKey: `ui:market:claim_item:${itemId}`,
              disabled: itemReason === undefined,
              placement: "top-left",
              inlineFallback:
                itemReason !== undefined
                  ? buildInlineTooltip(`ui:market:claim_item:${itemId}`, it.name, itemReason)
                  : undefined,
            });
            return (
              <div
                key={itemId}
                {...rowTip}
                data-testid={`market-claim-row-${itemId}`}
                style={{
                  display: "flex",
                  alignItems: "center",
                  gap: 8,
                  padding: "5px 8px",
                  borderRadius: 2,
                  border: "1px solid var(--ttd-parchment-border)",
                  backgroundColor: "var(--ttd-row-paper)",
                }}
              >
                <span style={marketIconSocketStyle(38, rarity, false)}>
                  <img
                    src={resolveItemIcon(it.template_id ?? it.name, it.kind ?? "artifact", it.element ?? null, rarity)}
                    alt=""
                    width={32}
                    height={32}
                    decoding="sync"
                    style={{ objectFit: "contain" }}
                  />
                </span>
                <div style={{ flex: 1, minWidth: 0 }}>
                  <div style={{ fontWeight: 700, color: marketRarityInkVar(rarity), fontSize: "var(--ttd-text-small)" }}>
                    {it.name}
                  </div>
                  <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)", fontVariantNumeric: "tabular-nums" }}>
                    {wt} wt{(it.qty ?? 1) > 1 ? ` · ×${it.qty}` : ""}
                  </div>
                </div>
                <span {...btnTip} style={{ display: "inline-flex" }}>
                  <button
                    type="button"
                    className={itemDisabled ? "ttd-btn ttd-parchment-disabled" : "ttd-wood-btn"}
                    disabled={itemDisabled}
                    data-testid={`btn-market-collect-item-${itemId}`}
                    style={{ minHeight: 30 }}
                    onClick={() => (onCollectSingle !== undefined ? onCollectSingle(it) : onCollectAllFitting([itemId]))}
                  >
                    {trMarket(lang, "Collect", "Nhận", "领取")}
                  </button>
                </span>
                {cargoShort > 0 && canClaimHere && (
                  <button
                    type="button"
                    className="ttd-tooltip-link"
                    data-testid={`btn-market-claim-inv-${itemId}`}
                    style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700 }}
                    onClick={() => navigateToWindow("inventory")}
                  >
                    {trMarket(lang, "Inventory", "Túi Đồ", "背包")}
                  </button>
                )}
              </div>
            );
          })}
        </div>
      ) : (
        <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-muted)" }}>
          {claimBoxCount > 0
            ? trMarket(
                lang,
                `${claimBoxCount} settled item(s) held safely in ${placeName || "this venue"}'s Claim Box. Use Collect All Fitting to move them into your satchel.`,
                `${claimBoxCount} vật phẩm đã tất toán đang giữ an toàn tại Hòm Lưu Giữ của ${placeName || "địa điểm này"}. Chọn Nhận tất cả vừa chỗ để chuyển về hành trang.`,
                `共有 ${claimBoxCount} 件已结算物品安全暂存于${placeName || "本处"}拍品箱中，点击「领取全部可装入」即可收入行囊。`,
              )
            : trMarket(lang, "No unclaimed items waiting here.", "Không có vật phẩm chờ nhận tại đây.", "此处暂无待领拍品。")}
        </div>
      )}
    </section>
  );
}
