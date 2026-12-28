/**
 * Consignment escrow panel with real painted item preview, reserve clamp `[fee, 10*v_app]`,
 * live `OverCapReserveWarning`, natal-bond & forbidden-legacy `-40` standing warnings,
 * and Cancel-first in-place confirmation (`RC08-P1-35`, Wave 25b parity).
 *
 * Uses CSS custom properties from `rosewood.css` and Rosewood hover tooltips.
 */

import { useEffect, useRef, useState } from "react";
import type { ItemCardDto } from "@ttd/bridge-types";
import {
  PILL_BADGE_STYLE,
  dispatchWindowCommand,
  formatLt,
  resolveItemIcon,
  uiText,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { isConsignForbiddenLegacy } from "../market/market_parity_helpers.js";
import { AUCTION_DISABLED_CONTROL_STYLE, AUCTION_SOCKET_STYLE } from "./auction_helpers.js";
import { computeConsignBounds, resolveConsignAppraisedValue } from "./auction_logic.js";

export { computeConsignBounds, resolveConsignAppraisedValue };

export interface AuctionConsignBarProps {
  readonly consignableItems: readonly ItemCardDto[];
  readonly activeConsignItem: string;
  readonly onChangeConsignItem: (itemId: string) => void;
  readonly reserveDraft: string;
  readonly onChangeReserveDraft: (raw: string) => void;
  readonly activeAuctionId: string;
  readonly activeSessionStatus: string | null;
  readonly isAtAuctionHouse?: boolean;
  readonly busyCmd: boolean;
  readonly lang: UiLang;
  readonly onRunAction: (fn: () => Promise<WindowCommandResult>) => Promise<void>;
}

/** True when an item can be consigned based on Rust SSOT `ItemCardDto.consign_eligible`. */
export function isAuctionItemConsignable(it: ItemCardDto): boolean {
  if (it.bound || it.equipped || it.reserved || it.consigned || it.is_natal) return false;
  return Boolean(it.consign_eligible);
}

/** Evaluates whether consignment is permitted for the given session status and colocation state. */
export function canSubmitAuctionConsign(
  activeSessionStatus: string | null,
  isAtAuctionHouse: boolean,
): boolean {
  return isAtAuctionHouse && activeSessionStatus !== null && activeSessionStatus.toLowerCase() === "announced";
}

/** Renders the consignment selector with NPC-cap warning, natal/forbidden warnings & Cancel-first confirm. */
export function AuctionConsignBar({
  consignableItems,
  activeConsignItem,
  onChangeConsignItem,
  reserveDraft,
  onChangeReserveDraft,
  activeAuctionId,
  activeSessionStatus,
  isAtAuctionHouse = false,
  busyCmd,
  lang,
  onRunAction,
}: AuctionConsignBarProps) {
  const [confirmArmed, setConfirmArmed] = useState(false);
  const cancelBtnRef = useRef<HTMLButtonElement | null>(null);

  useEffect(() => {
    setConfirmArmed(false);
  }, [activeConsignItem, activeAuctionId]);

  useEffect(() => {
    if (confirmArmed) {
      cancelBtnRef.current?.focus();
    }
  }, [confirmArmed]);

  const chosenItem = consignableItems.find((it) => it.id === activeConsignItem) ?? null;
  const { escrowPreviewLt, maxReserveLt, clampedReserve, npcCapLt, overNpcCap } = computeConsignBounds(
    chosenItem,
    reserveDraft,
  );
  const sessionAnnounced = activeSessionStatus !== null && activeSessionStatus.toLowerCase() === "announced";
  const canConsign = canSubmitAuctionConsign(activeSessionStatus, isAtAuctionHouse);
  const hasNatalWarning = chosenItem !== null && chosenItem.is_natal === true;
  const hasForbiddenWarning = chosenItem !== null && isConsignForbiddenLegacy(chosenItem);
  const consignDisabled = busyCmd || !canConsign || activeAuctionId.length === 0 || activeConsignItem.length === 0;

  return (
    <section
      className="ttd-v1-inset"
      style={{ padding: "8px 10px", display: "flex", flexDirection: "column", gap: 6 }}
      data-testid="auction-consign-bar"
    >
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap" }}>
        <strong
          style={{
            fontFamily: "var(--ttd-font-heading)",
            fontSize: "var(--ttd-text-small)",
            letterSpacing: "0.05em",
            textTransform: "uppercase",
            color: "var(--ttd-ink-gilt)",
          }}
        >
          {uiText(lang, "Consign Item (2% Escrow)", "Ký Gửi Vật Phẩm (Cọc 2%)", "寄售物品（2%托管）")}
        </strong>
        {!sessionAnnounced && (
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-sepia)" }} data-testid="auction-consign-closed-note">
            {uiText(lang, "Open only while session is announced.", "Chỉ nhận ký gửi khi phiên đang công bố.", "仅在预告阶段开放寄售。")}
          </span>
        )}
        {sessionAnnounced && !isAtAuctionHouse && (
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-sepia)" }} data-testid="auction-consign-remote-note">
            {uiText(lang, "Travel to this auction house venue to consign items.", "Hãy tới hội trường đấu giá này để ký gửi vật phẩm.", "请前往该拍卖会场馆后再寄售物品。")}
          </span>
        )}
      </div>

      <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", gap: 8 }}>
        <div style={{ ...AUCTION_SOCKET_STYLE, width: 38, height: 38 }}>
          <img
            src={resolveItemIcon(
              (() => {
                if (chosenItem === null) return "artifact_nhan";
                const tid = (chosenItem.template_id ?? "").trim();
                if (tid.length > 0 && !/^(?:i\d+|lot_)/i.test(tid)) return tid;
                return /^(?:i\d+|lot_)/i.test(chosenItem.id.trim()) ? chosenItem.name : chosenItem.id;
              })(),
              chosenItem?.kind ?? "artifact",
              chosenItem?.element,
              chosenItem?.rarity,
            )}
            alt={chosenItem?.name ?? ""}
            width={32}
            height={32}
            style={{ objectFit: "contain", opacity: chosenItem === null ? 0.5 : 1 }}
          />
        </div>
        <select
          className="ttd-input"
          value={activeConsignItem}
          style={{ flex: "none", width: 260, maxWidth: "100%" }}
          data-testid="auction-consign-select"
          onChange={(ev) => {
            const nextId = ev.target.value;
            onChangeConsignItem(nextId);
            const nextItem = consignableItems.find((it) => it.id === nextId) ?? null;
            const nextBase = resolveConsignAppraisedValue(nextItem);
            onChangeReserveDraft(String(nextBase > 0 ? Math.max(1, Math.floor(nextBase)) : 100));
            setConfirmArmed(false);
          }}
        >
          {consignableItems.length === 0 ? (
            <option value="">{uiText(lang, "No consignable items", "Không có vật phẩm đủ điều kiện ký gửi", "暂无可寄售物品")}</option>
          ) : (
            consignableItems.map((it) => (
              <option key={it.id} value={it.id}>
                {it.name} ({formatLt(resolveConsignAppraisedValue(it) || it.value_lt, lang)})
              </option>
            ))
          )}
        </select>
        <label style={{ display: "flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-compact)" }}>
          <span style={{ color: "var(--ttd-ink-sepia)" }}>{uiText(lang, "Reserve:", "Giá sàn:", "起拍价：")}</span>
          <input
            type="number"
            min={escrowPreviewLt}
            max={maxReserveLt}
            value={reserveDraft}
            className="ttd-input"
            style={{ flex: "none", width: 92 }}
            data-testid="auction-consign-reserve"
            onChange={(ev) => {
              onChangeReserveDraft(ev.target.value);
              setConfirmArmed(false);
            }}
            onBlur={() => onChangeReserveDraft(String(clampedReserve))}
          />
        </label>
        <span
          style={{ ...PILL_BADGE_STYLE, backgroundColor: "var(--ttd-parchment-base)", color: "var(--ttd-ink-dark)" }}
          data-testid="auction-escrow-preview"
        >
          {uiText(lang, "2% Escrow:", "Cọc 2%:", "托管 2%:")} {formatLt(escrowPreviewLt, lang)}
        </span>
        {!confirmArmed && (
          <button
            type="button"
            className="ttd-wood-btn"
            disabled={consignDisabled}
            style={consignDisabled ? AUCTION_DISABLED_CONTROL_STYLE : undefined}
            data-testid="btn-auction-consign"
            onClick={() => {
              onChangeReserveDraft(String(clampedReserve));
              setConfirmArmed(true);
            }}
          >
            {uiText(lang, "Consign", "Ký gửi", "寄售")}
          </button>
        )}
      </div>

      {overNpcCap && (
        <div
          data-testid="auction-consign-over-cap-warning"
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
          {uiText(
            lang,
            `Reserve (${formatLt(clampedReserve, lang)}) exceeds maximum NPC bidding cap (${formatLt(npcCapLt, lang)}) — likely unsold.`,
            `Giá sàn (${formatLt(clampedReserve, lang)}) vượt trần đấu giá NPC (${formatLt(npcCapLt, lang)}) — rất dễ ế hàng.`,
            `起拍价（${formatLt(clampedReserve, lang)}）高于NPC竞价上限（${formatLt(npcCapLt, lang)}）——大概率流拍。`,
          )}
        </div>
      )}

      {hasNatalWarning && (
        <div data-testid="auction-consign-natal-warning" style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-delta-neg)" }}>
          {uiText(lang, "Breaks Natal Treasure bond immediately at consignment!", "Phá vỡ liên kết Bản Mệnh Pháp Bảo ngay khi ký gửi!", "寄售将立即斩断本命法宝契约！")}
        </div>
      )}

      {hasForbiddenWarning && (
        <div data-testid="auction-consign-forbidden-warning" style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-delta-neg)" }}>
          {uiText(lang, "Sect forbidden legacy — arms −40 standing penalty!", "Truyền thừa cấm tông môn — phạt −40 danh vọng!", "宗门禁传之物——将触发 −40 声望惩罚！")}
        </div>
      )}

      {confirmArmed && chosenItem !== null && (
        <div
          data-testid="auction-consign-confirm"
          style={{
            display: "flex",
            flexDirection: "column",
            gap: 6,
            padding: "8px 10px",
            borderRadius: 2,
            border: "2px solid var(--ttd-delta-warn)",
            backgroundColor: "var(--ttd-parchment-well)",
            fontSize: "var(--ttd-text-xs)",
            color: "var(--ttd-ink-dark)",
          }}
        >
          <strong style={{ color: "var(--ttd-delta-warn)" }}>
            {uiText(lang, "Confirm Consignment", "Xác Nhận Ký Gửi", "确认寄售")}
          </strong>
          <div>
            {uiText(
              lang,
              `Escrows ${formatLt(escrowPreviewLt, lang)} (2% deposit) for ${chosenItem.name} at reserve ${formatLt(clampedReserve, lang)}. Credited toward 10% house fee if sold; forfeited if unsold.`,
              `Giữ cọc ${formatLt(escrowPreviewLt, lang)} (2%) cho ${chosenItem.name} ở giá sàn ${formatLt(clampedReserve, lang)}. Khấu trừ vào phí sàn 10% nếu bán; mất cọc nếu ế.`,
              `托管 ${formatLt(escrowPreviewLt, lang)}（2%）寄售 ${chosenItem.name}，起拍价 ${formatLt(clampedReserve, lang)}。成交抵扣10%佣金，流拍不退。`,
            )}
          </div>
          <div style={{ display: "flex", gap: 6, flexWrap: "wrap" }}>
            <button
              ref={cancelBtnRef}
              type="button"
              className="ttd-wood-btn"
              data-testid="btn-auction-consign-cancel"
              onClick={() => setConfirmArmed(false)}
            >
              {uiText(lang, "Cancel", "Hủy", "取消")}
            </button>
            <button
              type="button"
              className="ttd-wood-btn"
              disabled={busyCmd}
              style={{ borderColor: "var(--ttd-brass-bright)", color: "var(--ttd-gold-tab)", fontWeight: 700 }}
              data-testid="btn-auction-consign-confirm"
              onClick={() => {
                setConfirmArmed(false);
                void onRunAction(() =>
                  dispatchWindowCommand({
                    kind: "auction_consign",
                    auction_id: activeAuctionId,
                    item_id: activeConsignItem,
                    reserve_lt: clampedReserve,
                  }),
                );
              }}
            >
              {uiText(lang, "Confirm Consign", "Xác Nhận Ký Gửi", "确认寄售")}
            </button>
          </div>
        </div>
      )}
    </section>
  );
}
