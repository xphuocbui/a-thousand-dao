/**
 * Consignment escrow panel with real painted item preview for Grand Auction House.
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
  readonly reserveLt: number;
  readonly onChangeReserveLt: (lt: number) => void;
  readonly activeAuctionId: string;
  readonly busyCmd: boolean;
  readonly lang: UiLang;
  readonly onRunAction: (fn: () => Promise<WindowCommandResult>) => Promise<void>;
}

/** Renders the consignment selector with painted item preview and live 2% escrow fee. */
export function AuctionConsignBar({
  consignableItems,
  activeConsignItem,
  onChangeConsignItem,
  reserveLt,
  onChangeReserveLt,
  activeAuctionId,
  busyCmd,
  lang,
  onRunAction,
}: AuctionConsignBarProps) {
  const escrowPreviewLt = Math.max(0, reserveLt * ESCROW_FEE_RATE);
  const chosenItem = consignableItems.find((it) => it.id === activeConsignItem) ?? null;

  return (
    <section style={SECTION_STYLE}>
      <h3 style={SECTION_TITLE_STYLE}>
        <span>{uiText(lang, "Consign Item (2% Escrow Preview)", "Ký Gửi Vật Phẩm (Xem trước cọc 2%)")}</span>
      </h3>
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
          onChange={(ev) => onChangeConsignItem(ev.target.value)}
        >
          {consignableItems.length === 0 ? (
            <option value="">{uiText(lang, "No unbound items", "Không có vật phẩm khả dụng")}</option>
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
            {uiText(lang, "Reserve:", "Giá sàn:")}
          </span>
          <input
            type="number"
            min={1}
            value={reserveLt}
            className="ttd-input"
            style={{ flex: "none", width: 92 }}
            data-testid="auction-consign-reserve"
            onChange={(ev) => onChangeReserveLt(Math.max(1, Number(ev.target.value) || 1))}
          />
        </label>
        <span style={PILL_BADGE_STYLE} data-testid="auction-escrow-preview">
          {uiText(lang, "2% Escrow:", "Cọc 2%:")} {formatLt(escrowPreviewLt)}
        </span>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact ttd-btn-commit"
          disabled={busyCmd || activeAuctionId.length === 0 || activeConsignItem.length === 0}
          data-testid="btn-auction-consign"
          onClick={() =>
            void onRunAction(() =>
              dispatchWindowCommand({
                kind: "auction_consign",
                auction_id: activeAuctionId,
                item_id: activeConsignItem,
                reserve_lt: reserveLt,
              }),
            )
          }
        >
          {uiText(lang, "Consign", "Ký gửi")}
        </button>
      </div>
    </section>
  );
}
