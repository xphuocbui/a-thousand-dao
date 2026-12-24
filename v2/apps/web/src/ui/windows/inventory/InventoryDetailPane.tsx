/**
 * Selected item inspector pane pairing `ItemCardView`, side-by-side `FocusComparison`
 * against the currently equipped piece in the same slot, and live item action verbs.
 */

import type { ItemCardDto } from "@ttd/bridge-types";
import {
  FocusComparison,
  IllustratedFrame,
  ItemCardView,
  humanizeSlug,
  rarityLabel,
  resolveItemIcon,
  uiText,
  type UiLang,
} from "../../components/index.js";
import {
  buildItemComparisonRows,
  isManualItem,
  isTalismanItem,
} from "./inventory_helpers.js";

export type InventoryActionKind =
  | "equip"
  | "unequip"
  | "use"
  | "learn_manual"
  | "slot_talisman"
  | "pawn"
  | "discard_bound";

export interface InventoryDetailPaneProps {
  readonly item: ItemCardDto;
  readonly equippedComparison: ItemCardDto | null;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly canPawn: boolean;
  readonly onAction: (item: ItemCardDto, action: InventoryActionKind) => void;
  readonly onClose: () => void;
}

/** Framed warm-parchment item detail and slot-comparison inspector. */
export function InventoryDetailPane({
  item,
  equippedComparison,
  lang,
  busy,
  canPawn,
  onAction,
  onClose,
}: InventoryDetailPaneProps) {
  const iconUrl = resolveItemIcon(item.template_id ?? item.id, item.kind, item.element, item.rarity);
  const manual = isManualItem(item);
  const talisman = isTalismanItem(item);
  const equippable = item.kind.toLowerCase() === "artifact" || item.equipped;

  return (
    <IllustratedFrame
      compact
      title={item.name}
      subtitle={`${rarityLabel(item.rarity, lang)} · ${humanizeSlug(item.kind)} · G${item.grade}`}
      iconUrl={iconUrl}
      realmTone={Math.min(4, Math.max(0, item.rarity))}
      testId="inventory-detail-pane"
      headerAction={
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          onClick={onClose}
          style={{ fontSize: "var(--ttd-text-xs)" }}
        >
          {uiText(lang, "Close", "Đóng")}
        </button>
      }
    >
      <ItemCardView
        item={item}
        lang={lang}
        testId={`inventory-detail-card-${item.id}`}
        actions={
          <div style={{ display: "flex", flexWrap: "wrap", gap: 6, width: "100%" }}>
            {item.equipped ? (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={busy}
                onClick={() => onAction(item, "unequip")}
              >
                {uiText(lang, "Unequip", "Tháo xuống")}
              </button>
            ) : equippable ? (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact ttd-btn-commit"
                disabled={busy}
                onClick={() => onAction(item, "equip")}
              >
                {uiText(lang, "Equip", "Trang bị")}
              </button>
            ) : null}
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              disabled={busy}
              onClick={() => onAction(item, "use")}
            >
              {uiText(lang, "Use", "Sử dụng")}
            </button>
            {manual && (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={busy}
                data-testid={`btn-learn-manual-${item.id}`}
                onClick={() => onAction(item, "learn_manual")}
              >
                {uiText(lang, "Learn Manual", "Lĩnh ngộ")}
              </button>
            )}
            {talisman && (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={busy}
                data-testid={`btn-slot-talisman-${item.id}`}
                onClick={() => onAction(item, "slot_talisman")}
              >
                {uiText(lang, "Slot Talisman", "Cài phù")}
              </button>
            )}
            {!item.equipped && !item.bound && (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={busy || !canPawn}
                title={
                  !canPawn
                    ? uiText(lang, "Travel to a place with a market to pawn items.", "Hãy tới địa điểm có phường thị để cầm đồ.")
                    : undefined
                }
                data-testid={`btn-pawn-${item.id}`}
                onClick={() => onAction(item, "pawn")}
              >
                {uiText(lang, "Pawn", "Cầm đồ")}
              </button>
            )}
            {item.bound && (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={busy}
                onClick={() => onAction(item, "discard_bound")}
              >
                {uiText(lang, "Unbind / Discard", "Giải bản mệnh")}
              </button>
            )}
          </div>
        }
      />

      {equippedComparison !== null && (
        <FocusComparison
          title={uiText(lang, "Compare vs Equipped", "So Sánh Trang Bị")}
          lang={lang}
          testId="inventory-focus-comparison"
          left={{
            id: equippedComparison.id,
            title: equippedComparison.name,
            subtitle: `${uiText(lang, "Equipped", "Đang mặc")} · G${equippedComparison.grade}`,
            badge: rarityLabel(equippedComparison.rarity, lang),
            iconUrl: resolveItemIcon(
              equippedComparison.template_id ?? equippedComparison.id,
              equippedComparison.kind,
              equippedComparison.element,
              equippedComparison.rarity,
            ),
          }}
          right={{
            id: item.id,
            title: item.name,
            subtitle: `${uiText(lang, "Selected", "Đang chọn")} · G${item.grade}`,
            badge: rarityLabel(item.rarity, lang),
            iconUrl,
          }}
          metrics={buildItemComparisonRows(equippedComparison, item, lang)}
        />
      )}
    </IllustratedFrame>
  );
}
