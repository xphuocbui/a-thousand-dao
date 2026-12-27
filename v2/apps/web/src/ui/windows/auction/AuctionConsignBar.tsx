/**
 * Consignment escrow panel with real painted item preview, reserve clamp `[fee, 10*v_app]`,
 * and `status === "announced"` gate for Grand Auction House (`RC08-P1-35`).
 * Uses carved wood button chrome (zero cinnabar red buttons).
 */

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
import { AUCTION_SOCKET_STYLE, ESCROW_FEE_RATE } from "./auction_helpers.js";
import { resolveConsignAppraisedValue } from "./auction_logic.js";

export { resolveConsignAppraisedValue };

/** Computes consignment escrow preview and `[fee, 10 * v_app]` reserve bounds (`RC16-8C-P1-01`). */
export function computeConsignBounds(
  item: Pick<ItemCardDto, "value_lt" | "appraised_lt"> | null | undefined,
  rawReserve: string,
): {
  readonly appraisedBase: number;
  readonly escrowPreviewLt: number;
  readonly maxReserveLt: number;
  readonly clampedReserve: number;
} {
  const parsedReserve = Math.floor(Number(rawReserve));
  const safeParsed = Number.isFinite(parsedReserve) ? parsedReserve : 100;
  const itemAppraised = resolveConsignAppraisedValue(item);
  const appraisedBase = itemAppraised > 0 ? itemAppraised : Math.max(100, safeParsed);
  const escrowPreviewLt = Math.max(1, Math.floor(appraisedBase * ESCROW_FEE_RATE));
  const maxReserveLt = Math.max(escrowPreviewLt, Math.floor(appraisedBase * 10));
  const clampedReserve = Math.max(escrowPreviewLt, Math.min(maxReserveLt, safeParsed));
  return { appraisedBase, escrowPreviewLt, maxReserveLt, clampedReserve };
}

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

/** Renders the consignment selector with painted item preview, reserve clamping, and 2% escrow fee. */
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
  const { escrowPreviewLt, maxReserveLt, clampedReserve } = computeConsignBounds(chosenItem, reserveDraft);
  const sessionAnnounced = activeSessionStatus !== null && activeSessionStatus.toLowerCase() === "announced";
  const canConsign = canSubmitAuctionConsign(activeSessionStatus, isAtAuctionHouse);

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
            {uiText(
              lang,
              "Open only while session is announced.",
              "Chỉ nhận ký gửi khi phiên đang công bố.",
              "仅在预告阶段开放寄售。",
            )}
          </span>
        )}
        {sessionAnnounced && !isAtAuctionHouse && (
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-sepia)" }} data-testid="auction-consign-remote-note">
            {uiText(
              lang,
              "Travel to this auction house venue to consign items.",
              "Hãy tới hội trường đấu giá này để ký gửi vật phẩm.",
              "请前往该拍卖会场馆后再寄售物品。",
            )}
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
          <span style={{ color: "var(--ttd-ink-sepia)" }}>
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
        <span
          style={{
            ...PILL_BADGE_STYLE,
            backgroundColor: "var(--ttd-parchment-base)",
            color: "var(--ttd-ink-dark)",
          }}
          data-testid="auction-escrow-preview"
        >
          {uiText(lang, "2% Escrow:", "Cọc 2%:", "托管 2%:")} {formatLt(escrowPreviewLt, lang)}
        </span>
        <button
          type="button"
          className="ttd-wood-btn"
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
