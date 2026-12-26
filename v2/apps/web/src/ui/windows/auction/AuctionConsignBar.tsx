/**
 * Consignment escrow panel with real painted item preview, reserve clamp `[fee, 10*v_app]`,
 * and `status === "announced"` gate for Grand Auction House (`RC08-P1-35`).
 */

import type { ItemCardDto } from "@ttd/bridge-types";
import {
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  dispatchWindowCommand,
  formatLt,
  resolveItemIcon,
  uiText,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { AUCTION_SOCKET_STYLE, ESCROW_FEE_RATE } from "./auction_helpers.js";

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

/** True when an item can be consigned based on Rust SSOT `ItemCardDto.consign_eligible` (`IC-W14-M1-02`). */
export function isAuctionItemConsignable(it: ItemCardDto): boolean {
  if (it.bound || it.equipped || it.reserved || it.consigned || it.is_natal) return false;
  return Boolean(it.consign_eligible);
}

/** Evaluates whether consignment is permitted for the given session status and colocation state (`RC8C-P2-05`). */
export function canSubmitAuctionConsign(
  activeSessionStatus: string | null,
  isAtAuctionHouse: boolean,
): boolean {
  return isAtAuctionHouse && activeSessionStatus !== null && activeSessionStatus.toLowerCase() === "announced";
}

/** Renders the consignment selector with painted item preview, reserve clamping on blur/submit, and 2% escrow fee. */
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
  const chosenItem = consignableItems.find((it) => it.id === activeConsignItem) ?? null;
  const parsedReserve = Math.floor(Number(reserveDraft));
  const safeParsed = Number.isFinite(parsedReserve) ? parsedReserve : 100;
  const appraisedBase = chosenItem !== null && chosenItem.value_lt > 0 ? chosenItem.value_lt : Math.max(100, safeParsed);
  const escrowPreviewLt = Math.max(1, Math.floor(appraisedBase * ESCROW_FEE_RATE));
  const maxReserveLt = Math.max(escrowPreviewLt, Math.floor(appraisedBase * 10));
  const clampedReserve = Math.max(escrowPreviewLt, Math.min(maxReserveLt, safeParsed));
  const sessionAnnounced = activeSessionStatus !== null && activeSessionStatus.toLowerCase() === "announced";
  const canConsign = canSubmitAuctionConsign(activeSessionStatus, isAtAuctionHouse);

  return (
    <section style={SECTION_STYLE}>
      <h3 style={SECTION_TITLE_STYLE}>
        <span>{uiText(lang, "Consign Item (2% Escrow Preview)", "Ký Gửi Vật Phẩm (Xem trước cọc 2%)", "寄售物品（2%托管预估）")}</span>
      </h3>
      {!sessionAnnounced && (
        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }} data-testid="auction-consign-closed-note">
          {uiText(
            lang,
            "Consignment is only open while the auction session is announced.",
            "Chỉ nhận ký gửi khi phiên đấu giá đang ở trạng thái đã công bố.",
            "仅在拍卖场次处于预告阶段时开放寄售。",
          )}
        </div>
      )}
      {sessionAnnounced && !isAtAuctionHouse && (
        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }} data-testid="auction-consign-remote-note">
          {uiText(
            lang,
            "Travel to this auction house venue to consign items.",
            "Hãy tới hội trường đấu giá này để ký gửi vật phẩm.",
            "请前往该拍卖会场馆后再寄售物品。",
          )}
        </div>
      )}
      <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", gap: 8 }}>
        <div style={{ ...AUCTION_SOCKET_STYLE, width: 38, height: 38 }}>
          <img
            src={resolveItemIcon(
              chosenItem?.template_id ?? chosenItem?.id ?? "artifact_nhan",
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
            onChangeReserveDraft(String(nextItem !== null && nextItem.value_lt > 0 ? Math.max(1, Math.floor(nextItem.value_lt)) : 100));
          }}
        >
          {consignableItems.length === 0 ? (
            <option value="">{uiText(lang, "No consignable items", "Không có vật phẩm đủ điều kiện ký gửi", "暂无可寄售物品")}</option>
          ) : (
            consignableItems.map((it) => (
              <option key={it.id} value={it.id}>
                {it.name} ({formatLt(it.value_lt)})
              </option>
            ))
          )}
        </select>
        <label style={{ display: "flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-compact)" }}>
          <span style={{ color: "var(--ttd-surface-muted)" }}>
            {uiText(lang, "Reserve:", "Giá sàn:", "起拍价：")}
          </span>
          <input
            type="number"
            min={escrowPreviewLt}
            max={maxReserveLt}
            value={reserveDraft}
            className="ttd-input"
            style={{ flex: "none", width: 92 }}
            data-testid="auction-consign-reserve"
            onChange={(ev) => onChangeReserveDraft(ev.target.value)}
            onBlur={() => onChangeReserveDraft(String(clampedReserve))}
          />
        </label>
        <span style={PILL_BADGE_STYLE} data-testid="auction-escrow-preview">
          {uiText(lang, "2% Escrow:", "Cọc 2%:", "托管 2%:")} {formatLt(escrowPreviewLt)}
        </span>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact ttd-btn-commit"
          disabled={busyCmd || !canConsign || activeAuctionId.length === 0 || activeConsignItem.length === 0}
          data-testid="btn-auction-consign"
          onClick={() => {
            onChangeReserveDraft(String(clampedReserve));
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
          {uiText(lang, "Consign", "Ký gửi", "寄售")}
        </button>
      </div>
    </section>
  );
}
